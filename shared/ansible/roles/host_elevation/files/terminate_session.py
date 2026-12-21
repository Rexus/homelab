#!/usr/bin/python3 -ISB
"""Root operator only. Review or close one independently identified SSH login on EL10."""

import argparse
from contextlib import suppress
import json
import os
import stat
from pathlib import Path
import re
import subprocess
import sys
import time
import uuid

if __name__ == "__main__":
    if not (sys.flags.isolated and sys.flags.no_site and os.getresuid() == (0, 0, 0)):
        sys.exit("Use the protected operator entry point with python3 -ISB as root.")
    sys.path.insert(0, str(Path(__file__).resolve().parent))

import elevation_state as state
from elevation_state import check


PROC = Path("/proc")
CGROUP = Path("/sys/fs/cgroup")
SECOND = 1_000_000_000


class Stale(ValueError):
    """The supervised decision is outside its validity interval."""


def records(home, session):
    state.check_session(session)
    state.private(home, directory=True)
    admission = state.read(home / f"session-{session}.json")
    intent = state.read(home / f"termination-{session}.json")
    check(set(admission) == {"login", "subject", "session", "boot", "target", "audience", "jump",
                             "key_id", "serial", "admitted", "expires", "verified"})
    check(type(admission["serial"]) is int and admission["serial"] > 0
          and re.fullmatch(r"[a-f0-9]{64}", admission["key_id"])
          and admission["audience"] in ("tier0", "tier1", "tier2")
          and (admission["jump"] is None if admission["audience"] == "tier2" else
               admission["jump"] != admission["target"] and re.fullmatch(r"[a-z][a-z0-9-]{0,62}", admission["jump"])))
    check(set(intent) == {"case", "reviewer", "approved", "login", "subject", "target", "uid", "boot",
                          "session", "logind", "leader", "start_ticks", "issued", "expires", "deadline"})
    check(intent["approved"] is True and admission["verified"] is True
          and all(intent[k] == admission[k] for k in ("login", "subject", "boot", "target", "session"))
          and intent["session"] == session and intent["boot"] == state.boot_id()
          and str(uuid.UUID(intent["boot"])) == intent["boot"])
    login = intent["login"]
    check(re.fullmatch(r"[a-z][a-z0-9_-]{0,26}", login) and not login.endswith("_adm")
          and login not in {"root", "admin", "automation", "ansible", "nobody"}
          and re.fullmatch(r"[A-Za-z0-9-]{1,128}", intent["subject"])
          and re.fullmatch(r"[a-z][a-z0-9-]{0,62}", intent["target"])
          and all(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}", intent[k]) for k in ("case", "reviewer"))
          and intent["reviewer"] not in (login, login + "_adm"))
    check(all(type(intent[k]) is int and intent[k] > 0
              for k in ("uid", "leader", "start_ticks", "issued", "expires", "deadline"))
          and 1000 <= intent["uid"] < 4294967295 and intent["uid"] != 65534
          and intent["leader"] > 1 and re.fullmatch(r"c?[1-9][0-9]{0,9}", intent["logind"]))
    # Expired certificates still leave live shells. Only the operator's intent must remain fresh.
    check(all(type(admission[k]) is int for k in ("admitted", "expires"))
          and 0 < admission["admitted"] <= intent["issued"]
          and admission["admitted"] < admission["expires"] <= admission["admitted"] + 300
          and intent["issued"] < intent["expires"] <= intent["issued"] + 300)
    now = time.time_ns()
    if not intent["issued"] * SECOND <= now < intent["expires"] * SECOND:
        raise Stale()
    # Renew the operator's short review window without rewriting scope or the SLA.
    fixed = {key: value for key, value in intent.items() if key not in ("issued", "expires")}
    return intent, state.digest([admission, intent]), state.digest([admission, fixed])


def loginctl(*args):
    result = subprocess.run(["/usr/bin/loginctl", "--no-pager", "--no-ask-password", *args],
                            cwd="/", env={"LC_ALL": "C", "PATH": "/usr/sbin:/usr/bin"},
                            stdin=subprocess.DEVNULL, capture_output=True, timeout=10, check=True)
    check(not result.stderr)
    return result.stdout.decode("utf-8")


def inventory():
    rows = json.loads(loginctl("--json=short", "list-sessions"), object_pairs_hook=state.unique)
    check(isinstance(rows, list) and all(isinstance(row["session"], str) and row["session"] for row in rows))
    return state.unique([(row["session"], row) for row in rows])


def scope(intent):
    return f"/user.slice/user-{intent['uid']}.slice/session-{intent['logind']}.scope"


def independent_operator(intent):
    own = (PROC / "self/sessionid").read_text().strip()
    state.check_session(own)
    check(own != intent["session"])


def verify_live(intent):
    independent_operator(intent)
    identifier = intent["logind"]
    row = inventory()[identifier]
    check(row["uid"] == intent["uid"] and row["user"] == intent["login"] and row["leader"] == intent["leader"])
    expected = dict(Id=identifier, Name=intent["login"], Audit=intent["session"], Leader=str(intent["leader"]),
                    Scope=f"session-{identifier}.scope", Service="sshd", Remote="yes")
    output = loginctl(*(f"--property={key}" for key in expected), "show-session", identifier)
    check(state.unique([line.split("=", 1) for line in output.splitlines()]) == expected)
    leader = PROC / str(intent["leader"])
    check((leader / "loginuid").read_text().strip() == str(intent["uid"])
          and (leader / "sessionid").read_text().strip() == intent["session"]
          and (leader / "cgroup").read_text().splitlines() == ["0::" + scope(intent)])
    # Field 2 is a parenthesized name which can itself contain whitespace and ')' characters.
    prefix, end, fields = (leader / "stat").read_bytes().rpartition(b")")
    check(end and prefix.startswith(f"{intent['leader']} (".encode())
          and int(fields.split()[19]) == intent["start_ticks"])


def verify_absent(intent):
    # A failed show-session cannot establish absence. Require the authoritative inventory.
    check(intent["logind"] not in inventory())
    (CGROUP / "cgroup.controllers").read_text()
    group = CGROUP / scope(intent).lstrip("/")
    try:
        events = (group / "cgroup.events").read_text().splitlines()
        check(state.unique([line.split() for line in events])["populated"] == "0")
    except FileNotFoundError:
        check(not group.exists())
    # A process can leave its original cgroup. Never target it by PID or broaden to its UID.
    independent_operator(intent)
    for pid in PROC.iterdir():
        if pid.name.isdecimal():
            try:
                session = (pid / "sessionid").read_text().strip()
                check(session.isascii() and session.isdecimal() and int(session) != int(intent["session"]))
            except FileNotFoundError:
                check(not pid.exists())  # A process exited during the scan.


def recorded_scope(db, intent):
    return db.execute("SELECT reference FROM audit WHERE session=? AND operation='terminate-scope' "
                      "AND outcome='reserved' AND reference LIKE ?",
                      (intent["session"], intent["boot"] + ":%")).fetchall()


def frozen(db, intent, fingerprint):
    session = intent["session"]
    check(db.execute("SELECT 1 FROM closed WHERE boot=? AND session=?", (intent["boot"], session)).fetchone())
    check(not db.execute("SELECT 1 FROM pending WHERE session=? UNION ALL "
                         "SELECT 1 FROM switched WHERE session=?", (session, session)).fetchone())
    check(recorded_scope(db, intent) == [(intent["boot"] + ":" + fingerprint,)])


def confirm_closure(home, intent, digest, fingerprint, report):
    # Never make the freeze or logind call depend on a working audit client.
    import target_receipt as receipts

    session = intent["session"]
    with state.transaction(home) as db:
        frozen(db, intent, fingerprint)
        check(records(home, session)[1] == digest)
        observed = (time.time_ns() + SECOND - 1) // SECOND
        outcome = dict(session=session, scope=fingerprint, observed=observed, deadline=intent["deadline"])
        operation = None
        if receipts.selection(db, home) is not None:
            previous = receipts.find(db, home, receipts.END, fingerprint)
            if previous is None:
                # Preserve the first confirmed absence and its deadline with the terminal event.
                check(not db.execute("SELECT 1 FROM audit WHERE operation='terminate' AND reference=?",
                                     (fingerprint,)).fetchone())
                db.execute("INSERT INTO audit VALUES(?,?,?,?,?)",
                           (observed, session, "terminate", fingerprint, "terminated"))
                operation = receipts.stage(db, home, receipts.END, fingerprint, outcome)
            else:
                operation, saved = previous
                check(type(saved["observed"]) is int and 0 < saved["observed"] <= observed)
                observed = saved["observed"]
                outcome["observed"] = observed
                check(saved == outcome)
            check(operation is not None)

    checked = observed if operation is None else None

    def observe():
        nonlocal checked
        verify_absent(intent)
        checked = (time.time_ns() + SECOND - 1) // SECOND

    def verify(db, kind, saved):
        check(kind == receipts.END and saved == outcome and checked is not None and observed <= checked)
        frozen(db, intent, fingerprint)
        check(records(home, session)[1] == digest)

    proof = {}
    try:
        if operation is not None:
            # Check live absence after the reply, outside the target-wide write lock.
            proof = receipts.reconcile(home, operation, verify=verify, observe=observe)
        # A long commit can cross the review deadline on either selection.
        check(records(home, session)[1] == digest)
    except Exception as error:
        if operation is None:
            raise
        return dict(report, status="stale" if isinstance(error, Stale) else "unconfirmed",
                    operationIdentity=operation, timing="unassessed")
    timing = "on-time" if observed <= intent["deadline"] else "late"
    return dict(proof, **report, status="closed", observed=observed, checked=checked, timing=timing,
                receipt_status="unselected" if operation is None else "verified")


def operate(home, session, approval=None, check_closed=False):
    intent, digest, fingerprint = records(home, session)
    reference = intent["boot"] + ":" + fingerprint
    report = {k: intent[k] for k in ("case", "session", "logind")}
    if approval is None and not check_closed:
        verify_live(intent)
        check(records(home, session)[1] == digest)
        return dict(report, status="reviewed", approval=digest, timing="unassessed")
    if approval is not None:
        check(not check_closed and approval == digest)
        # Freeze grants before the external action. A failed or uncertain attempt stays closed.
        state.close(home, session)
        with state.transaction(home) as db:
            check(not db.execute("SELECT 1 FROM audit WHERE operation='terminate' AND reference=?",
                                 (digest,)).fetchone())
            db.execute("INSERT INTO audit VALUES(?,?,?,?,?)",
                       (int(time.time()), session, "terminate", digest, "reserved"))
        verify_live(intent)
        # A local freeze, a failed identity check or a different case cannot prove termination.
        with state.transaction(home) as db:
            check(records(home, session)[1] == digest)
            # A renewed review window permits fresh observations only. Never resend an uncertain action.
            check(not recorded_scope(db, intent))
            db.execute("INSERT INTO audit VALUES(?,?,?,?,?)",
                       (int(time.time()), session, "terminate-scope", reference, "reserved"))
            frozen(db, intent, fingerprint)
        check(records(home, session)[1] == digest)
        loginctl("terminate-session", intent["logind"])
    with state.transaction(home) as db:
        frozen(db, intent, fingerprint)
    verify_absent(intent)
    return confirm_closure(home, intent, digest, fingerprint, report)


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--home", required=True, type=Path)
    parser.add_argument("--session", required=True)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--approve")
    group.add_argument("--check-closed", action="store_true")
    args = parser.parse_args()
    try:
        from linux_elevation import protected
        protected(args.home, directory=True)
        result = operate(args.home, args.session, args.approve, args.check_closed)
    except Exception as error:
        result = dict(status="stale" if isinstance(error, Stale) else "unconfirmed", timing="unassessed")
    if args.approve is not None or args.check_closed:
        operation = "check" if args.check_closed else "terminate"
        with suppress(OSError, subprocess.SubprocessError):
            helper = Path("/usr/local/libexec/homelab/identity_event.py")
            for component in (*reversed(helper.parents), helper):
                info = component.lstat()
                kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                    raise PermissionError("Untrusted event adapter")
            subprocess.run([str(helper),
                            "session-termination", operation, result["status"]],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                           env={}, timeout=1, check=False)
    print(json.dumps(result))
    return int(result["status"] in ("stale", "unconfirmed"))


if __name__ == "__main__":
    sys.exit(main())
