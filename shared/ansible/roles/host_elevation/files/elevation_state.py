"""Root-controlled target state. Never expose this CLI or its files to login accounts."""
import argparse
from contextlib import contextmanager, suppress
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time

from elevation_commands import COMMANDS, ROOT_SHELL

NAMESPACE = "homelab-admin-v1"
WINDOW = 60


def check(ok):
    if not ok:
        raise ValueError("unapproved elevation")


def encode(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode("ascii")


def digest(value):
    return hashlib.sha256(encode(value)).hexdigest()


def unique(entries):
    data = dict(entries)
    check(len(data) == len(entries))
    return data


def private(path, directory=False):
    st = path.lstat()
    check(path.is_absolute() and path.resolve() == path and st.st_uid == os.geteuid()
          and not st.st_mode & 0o077 and (stat.S_ISDIR(st.st_mode) if directory else
                                         stat.S_ISREG(st.st_mode) and st.st_nlink == 1))


def read(path):
    private(path)
    check(path.stat().st_size <= 1048576)
    return json.loads(path.read_bytes(), object_pairs_hook=unique)


def incoming():
    data = sys.stdin.buffer.read(65537)
    check(0 < len(data) <= 65536)
    return json.loads(data, object_pairs_hook=unique)


@contextmanager
def transaction(home, schema=None):
    private(home, True)
    path = home / "elevation.db"
    if schema:
        os.close(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
    private(path)
    db = sqlite3.connect(path.as_uri() + "?mode=rw", isolation_level=None, uri=True)
    try:
        if schema:
            # A failed profile pin must not leave a usable local-only registry.
            db.executescript("BEGIN IMMEDIATE;\n" + schema)
        else:
            db.execute("BEGIN IMMEDIATE")
        yield db
        db.commit()
    finally:
        db.close()


def initialize(home):
    # Broker staging reuses the request contract without installing the target adapter.
    import target_receipt as receipts

    with transaction(home, """
        CREATE TABLE pending(session PRIMARY KEY, body BLOB, ready INTEGER);
        CREATE TABLE switched(session PRIMARY KEY, binding TEXT, nonce TEXT, until INTEGER);
        CREATE TABLE closed(boot TEXT, session TEXT, PRIMARY KEY(boot,session));
        CREATE TABLE audit(at INTEGER, session TEXT, operation TEXT, reference TEXT, outcome TEXT);
        CREATE INDEX audit_session ON audit(session);
    """) as db:
        receipts.install(db, home)


def check_session(session):
    check(re.fullmatch(r"[1-9][0-9]{0,9}", session) and int(session) < 4294967295)


def context(scope, admission, now):
    """Match independently maintained route, grant and admission before either authority acts."""
    login = admission["login"]
    check(re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", login) and not login.endswith("_adm")
          and login not in {"root", "admin", "automation", "ansible", "nobody"})
    grant = scope["grants"][login]
    role = login + "_adm"
    check(grant["admin"] == role and grant["subject"] == admission["subject"]
          and re.fullmatch(r"[A-Za-z0-9-]{1,128}", grant["subject"])
          and re.fullmatch(r"[A-Za-z0-9-]{1,128}", grant["admin_subject"])
          and grant["subject"] != grant["admin_subject"]
          and grant["paired"] is True and type(grant["root_shell"]) is bool
          and isinstance(grant["commands"], list) and set(grant["commands"]) <= COMMANDS.keys())
    check_session(admission["session"])
    check(set(admission) == {"login", "subject", "session", "boot", "target", "audience", "jump",
                             "key_id", "serial", "admitted", "expires", "verified"})
    check(admission["verified"] is True and re.fullmatch(r"[0-9a-f]{64}", admission["key_id"])
          and type(admission["serial"]) is int and admission["serial"] > 0
          and all(admission[k] == scope[k] for k in ("target", "audience", "jump"))
          and scope["audience"] in ("tier0", "tier1", "tier2")
          and re.fullmatch(r"[a-z][a-z0-9-]{0,62}", scope["target"])
          and (scope["jump"] is None if scope["audience"] == "tier2" else
               scope["jump"] != scope["target"] and re.fullmatch(r"[a-z][a-z0-9-]{0,62}", scope["jump"])))
    check(all(type(t) is int for t in (admission["admitted"], admission["expires"], grant["until"]))
          and admission["admitted"] <= now < admission["expires"] <= admission["admitted"] + 300
          and now < grant["until"])
    return grant


def boot_id():
    return Path("/proc/sys/kernel/random/boot_id").read_text().strip()


def selection(home, session, now):
    check_session(session)
    scope = read(home / "policy.json")
    admitted = read(home / f"session-{session}.json")
    check(admitted["boot"] == boot_id() and admitted["session"] == session)
    grant = context(scope, admitted, now)
    authority = home / "broker.pub"
    private(authority)
    return admitted, grant, digest([scope, admitted, authority.read_text()]), digest(scope)


def current_switch(home, db, session, binding, now):
    import target_receipt as receipts

    row = db.execute("SELECT binding,nonce,until FROM switched WHERE session=?", (session,)).fetchone()
    check(row and row[0] == binding and now < row[2])
    check(receipts.accepted_switch(db, home, digest(row[1]), row[2], binding))
    return row[1], row[2]


def request(home, session, action, command=None):
    import target_receipt as receipts

    with transaction(home) as db:
        receipts.selection(db, home)
        now = int(time.time())
        admission, grant, binding, policy = selection(home, session, now)
        check(not db.execute("SELECT 1 FROM closed WHERE boot=? AND session=?",
                             (admission["boot"], session)).fetchone())
        check(action in ("switch", "sudo", "rootShell") and (command is not None) == (action == "sudo"))
        until = min(admission["expires"], grant["until"])
        switch = None
        if action == "switch":
            check(not db.execute("SELECT 1 FROM switched WHERE session=? AND until>?", (session, now)).fetchone())
        else:
            switch, until = current_switch(home, db, session, binding, now)
        if action == "sudo":
            check(command in grant["commands"])
        if action == "rootShell":
            check(grant["root_shell"] is True)
        body = dict(login=admission["login"], admin=grant["admin"], admin_subject=grant["admin_subject"],
                    session=session, admission=admission,
                    action=action, command=command, argv=COMMANDS[command] if command else
                    (ROOT_SHELL if action == "rootShell" else []), policy=policy, binding=binding,
                    nonce=secrets.token_hex(32), switch=switch, created=now, expires=min(now + WINDOW, until))
        db.execute("INSERT OR REPLACE INTO pending VALUES (?,?,?)", (session, encode(body), int(action == "sudo")))
        log(db, body, "requested")
        return body


def log(db, body, outcome):
    values = (int(time.time()), body["session"], body["command"] or body["action"], digest(body), outcome)
    check(db.execute("INSERT INTO audit VALUES(?,?,?,?,?)", values).rowcount == 1)


def check_current(home, db, session, body, outcome):
    # A newer request supersedes this one even when it has already been consumed.
    latest = db.execute("SELECT operation,reference,outcome FROM audit WHERE session=? "
                        "ORDER BY rowid DESC LIMIT 1", (session,)).fetchone()
    check(latest == (body["command"] or body["action"], digest(body), outcome))
    now = int(time.time())
    admission, grant, binding, policy = selection(home, session, now)
    check(not db.execute("SELECT 1 FROM closed WHERE boot=? AND session=?",
                         (admission["boot"], session)).fetchone())
    check(body["binding"] == binding and body["policy"] == policy and body["admission"] == admission
          and body["session"] == session and body["login"] == admission["login"]
          and body["admin"] == grant["admin"] and body["admin_subject"] == grant["admin_subject"]
          and body["created"] <= now < body["expires"] <= body["created"] + WINDOW)
    action, command = body["action"], body["command"]
    if action == "switch":
        check(body["switch"] is None and command is None and body["argv"] == [])
        check(not db.execute("SELECT 1 FROM switched WHERE session=? AND until>?", (session, now)).fetchone())
        if outcome != "requested":
            check(now < body["until"] <= min(grant["until"], admission["expires"]))
    else:
        check(current_switch(home, db, session, binding, now)[0] == body["switch"])
        if action == "sudo":
            check(command in grant["commands"] and body["argv"] == COMMANDS[command])
        else:
            check(action == "rootShell" and grant["root_shell"] and command is None and body["argv"] == ROOT_SHELL)


def pending(home, db, session, ready):
    import target_receipt as receipts

    receipts.selection(db, home)
    row = db.execute("SELECT body,ready FROM pending WHERE session=?", (session,)).fetchone()
    check(row and row[1] == ready)
    body = json.loads(row[0], object_pairs_hook=unique)
    check_current(home, db, session, body, "approved" if ready and body["action"] == "switch" else "requested")
    return body


def verify(home, decision, signature):
    pin = (home / "broker.pub").read_text("ascii").strip()
    check(re.fullmatch(r"ecdsa-sha2-nistp256 [A-Za-z0-9+/]+=*", pin) and len(signature) <= 8192)
    with tempfile.TemporaryDirectory(dir=home) as tmp:
        allowed, proof = Path(tmp) / "allowed", Path(tmp) / "signature"
        allowed.write_text("approval " + pin + "\n", encoding="ascii")
        proof.write_text(signature, encoding="ascii")
        subprocess.run(["/usr/bin/ssh-keygen", "-Y", "verify", "-I", "approval", "-n", NAMESPACE,
                        "-f", allowed, "-s", proof], env={"LC_ALL": "C"}, input=encode(decision),
                       timeout=10, capture_output=True, check=True)


def accept(home, session, response):
    with transaction(home) as db:
        body = pending(home, db, session, 0)
        decision = response["decision"]
        check(decision["request"] == digest(body) and type(decision["until"]) is int
              and body["action"] in ("switch", "rootShell"))
        verify(home, decision, response["signature"])
        check(body == pending(home, db, session, 0) and int(time.time()) < decision["until"])
        if body["action"] == "rootShell":
            db.execute("DELETE FROM pending WHERE session=?", (session,))
            log(db, body, "assessed-only")
            return {"status": "assessed-only", "execution": "disabled"}
        bound = selection(home, session, int(time.time()))[1]["until"]
        body["until"] = min(decision["until"], body["admission"]["expires"], bound)
        db.execute("UPDATE pending SET ready=1,body=? WHERE session=?", (encode(body), session))
        log(db, body, "approved")
        return {"status": "ready"}


def consume(home, login, session, action, admin, validate=None):
    """Only PAM and the no-argument dispatcher call this after checking actual OS identities."""
    import target_receipt as receipts

    def apply(db, outcome):
        # Owner, credential and OS checks can themselves span a deadline.
        deadline = min(body["expires"], body["until"]) if action == "switch" else body["expires"]
        check(body["created"] <= int(time.time()) < deadline)
        if action == "switch":
            row = (session, body["binding"], body["nonce"], body["until"])
            check(db.execute("INSERT OR REPLACE INTO switched VALUES(?,?,?,?)", row).rowcount == 1)
            check(db.execute("SELECT * FROM switched WHERE session=?", (session,)).fetchone() == row)
        log(db, body, outcome)

    with transaction(home) as db:
        body = pending(home, db, session, 1)
        check(action in ("switch", "sudo") and body["action"] == action
              and body["admin"] == admin and body["login"] == login)
        if validate:
            validate(body)
        check(db.execute("DELETE FROM pending WHERE session=?", (session,)).rowcount == 1)
        if receipts.selection(db, home) is None:
            apply(db, "consumed")
            return body
        # A failed owner commit or a lost reply must never restore a one-use permit.
        log(db, body, "withheld")

    with transaction(home) as db:
        check_current(home, db, session, body, "withheld")
        # Exclude command text, signatures and account names from the receipt exchange.
        state = dict(route="switch" if action == "switch" else "command", session=session,
                     boot=body["admission"]["boot"], requestHash=digest(body), bindingHash=body["binding"],
                     argvHash=digest(body["argv"]), expires=body["expires"])
        if action == "switch":
            state.update(switchHash=digest(body["nonce"]), switchUntil=body["until"])
        log(db, body, "authorized")
        operation = receipts.stage(db, home, receipts.PERMIT, state["requestHash"], state)
        check(operation)

    released = False

    def release(db, kind, stored):
        nonlocal released
        check(db.in_transaction and kind == receipts.PERMIT and stored == state and not released)
        check(not db.execute("SELECT 1 FROM pending WHERE session=?", (session,)).fetchone())
        if validate:
            validate(body)
        check_current(home, db, session, body, "authorized")
        apply(db, "released")
        released = True

    # Only this invocation can release. Later reconciliation recovers evidence alone.
    receipts.reconcile(home, operation, release=release)
    check(released)
    return body


def check_handoff(home, body):
    """A closed session or a changed grant during PAM handoff cancels the switch."""
    with transaction(home) as db:
        now = int(time.time())
        session = body["session"]
        admission, _, binding, _ = selection(home, session, now)
        check(not db.execute("SELECT 1 FROM closed WHERE boot=? AND session=?",
                             (admission["boot"], session)).fetchone())
        check(current_switch(home, db, session, binding, now) == (body["nonce"], body["until"]))


def cancel_handoff(home, body):
    """Do not revoke a newer switch or discard evidence for a failed transition."""
    with transaction(home) as db:
        if db.execute("DELETE FROM switched WHERE session=? AND nonce=? AND binding=?",
                      (body["session"], body["nonce"], body["binding"])).rowcount:
            log(db, body, "handoff-failed")


def close(home, session):
    check_session(session)
    with transaction(home) as db:
        db.execute("INSERT OR IGNORE INTO closed VALUES(?,?)", (boot_id(), session))
        db.execute("DELETE FROM pending WHERE session=?", (session,))
        db.execute("DELETE FROM switched WHERE session=?", (session,))
        db.execute("INSERT INTO audit VALUES(?,?,?,?,?)", (int(time.time()), session, "close", "", "closed"))


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--home", required=True, type=Path)
    commands = parser.add_subparsers(dest="operation", required=True)
    commands.add_parser("init")
    for name in ("request", "accept", "close"):
        sub = commands.add_parser(name)
        sub.add_argument("--session", required=True)
        if name == "request":
            sub.add_argument("--action", required=True, choices=["switch", "sudo", "rootShell"])
            sub.add_argument("--command", choices=list(COMMANDS))
    args = parser.parse_args()
    if args.operation == "init":
        initialize(args.home)
    elif args.operation == "request":
        sys.stdout.buffer.write(encode(request(args.home, args.session, args.action, args.command)))
    elif args.operation == "accept":
        outcome = "refused"
        try:
            result = accept(args.home, args.session, incoming())
            outcome = result["status"]
            sys.stdout.buffer.write(encode(result))
        finally:
            with suppress(OSError, subprocess.SubprocessError):
                helper = Path("/usr/local/libexec/homelab/identity_event.py")
                for component in (*reversed(helper.parents), helper):
                    info = component.lstat()
                    kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                    if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                        raise PermissionError("Untrusted event adapter")
                subprocess.run([str(helper),
                                "target-authorization", "accept", outcome],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               env={}, timeout=1, check=False)
    else:
        close(args.home, args.session)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit("Target refused the operation.")
