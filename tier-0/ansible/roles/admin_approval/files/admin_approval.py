"""Protected Tier 0 approval exchange. Never expose this operator CLI to SSH clients."""
import argparse
from contextlib import closing, suppress
import hashlib
import json
import os
import stat
from pathlib import Path
import re
import secrets
import sqlite3
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit

import admin_webauthn as rp
import audit_receipt as audit
import ssh_issuer as ssh
from elevation_state import (NAMESPACE, ROOT_SHELL, WINDOW, check, context, digest, encode,
                             incoming, private, read, transaction)

KINDS = {"switch": "admin-approval.switch", "rootShell": "admin-approval.root-shell"}
APPROVED = {kind: "approved" for kind in KINDS.values()}


def authority(home):
    path = home / "approval.pub"
    private(path)
    return ssh.normalize_key(path.read_text("ascii"))


def receipt_policy(home, policy):
    """Keep local, retirement-only and full broker profiles mutually exclusive."""
    check(not ("audit" in policy and "retirement" in policy))
    for field, version in (("audit", 3), ("retirement", 2)):
        if field in policy:
            profile = policy[field]
            audit.validate_profile(home, profile)
            # Preserve the original v2 pin, distinguish the scope of a v3 selection.
            selection = audit.digest(audit.canonical({field: profile} if version == 3 else profile))
            return version, selection
    return 1, None


def initialize(home):
    policy = read(home / "policy.json")
    version, selection = receipt_policy(home, policy)
    with transaction(home, """
        CREATE TABLE authority(pin TEXT, origin TEXT);
        CREATE TABLE counters(id PRIMARY KEY, binding TEXT, value INTEGER);
        CREATE TABLE requests(nonce PRIMARY KEY, request BLOB, slot TEXT, challenge BLOB,
                              selection TEXT, outcome TEXT, updated INTEGER);
    """) as db:
        db.execute("INSERT INTO authority VALUES(?,?)", (authority(home), policy["origin"]))
        retirement_store(db)
        audit.install(db, home, policy.get("audit"))
        if selection:
            # Only a fresh registry can pin the owner policy. Never upgrade an existing
            # exercise or claim that a SQLite commit qualifies the protected state.
            db.execute("CREATE TABLE retirement_profile(selection_hash TEXT NOT NULL)")
            db.execute("INSERT INTO retirement_profile VALUES(?)", (selection,))
            db.execute("""CREATE TABLE retirement_outbox(
                case_id TEXT PRIMARY KEY NOT NULL, request_hash TEXT NOT NULL,
                credential_hash TEXT NOT NULL UNIQUE, operation_id TEXT NOT NULL UNIQUE,
                event_id TEXT NOT NULL UNIQUE, terminal BLOB NOT NULL, original BLOB NOT NULL,
                receipt_id TEXT UNIQUE, receipt BLOB,
                CHECK ((receipt_id IS NULL) = (receipt IS NULL)))""")
            if version == 3:
                # Local approval and release to the target are distinct decisions.
                db.execute("""CREATE TABLE approvals(
                    nonce TEXT PRIMARY KEY NOT NULL, operation_id TEXT UNIQUE NOT NULL,
                    state_hash TEXT NOT NULL, released INTEGER NOT NULL DEFAULT 0 CHECK (released IN (0,1)))""")
            db.execute("PRAGMA user_version=3" if version == 3 else "PRAGMA user_version=2")
        check(retirement_policy(home, db)[0] == policy)


def retirement_store(db):
    """Upgrade only the original broker schema under the caller's write lock."""
    version = db.execute("PRAGMA user_version").fetchone()[0]
    if version == 0:
        tables = {name for name, in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        check(tables == {"authority", "counters", "requests"})
        db.execute("""CREATE TABLE retired(
            id_hash TEXT PRIMARY KEY, key_hash TEXT UNIQUE, binding TEXT,
            slot TEXT, case_id TEXT, retired_at INTEGER)""")
        db.execute("PRAGMA user_version=1")
    else:
        # A missing retirement ledger on a migrated broker must never be recreated.
        check(version in (1, 2, 3))
        tables = {name for name, in db.execute(
            "SELECT name FROM sqlite_master WHERE type='table' "
            "AND name IN ('retirement_profile','retirement_outbox','approvals')")}
        expected = {"retirement_profile", "retirement_outbox"} if version >= 2 else set()
        if version == 3:
            expected.add("approvals")
        check(tables == expected)


def enrollment_binding(credential, subject, admin, admin_subject):
    return digest([credential["public_key"], credential["user_handle"], subject, admin, admin_subject])


def active_registration(db, credential):
    retirement_store(db)
    identities = (hashlib.sha256(credential["id"].encode("ascii")).hexdigest(), digest(credential["public_key"]))
    check(not db.execute("SELECT 1 FROM retired WHERE id_hash=? OR key_hash=?", identities).fetchone())
    return identities


class RetirementPending(Exception):
    """The credential is retired. Only the original operation may be reconciled."""

    def __init__(self, operation, event, terminal):
        super().__init__("Retirement confirmation pending")
        self.identities = dict(operationIdentity=operation, eventIdentity=event,
                               contentIdentity=hashlib.sha256(terminal).hexdigest())


def retirement_policy(home, db):
    retirement_store(db)
    policy, pin = read(home / "policy.json"), authority(home)
    check(db.execute("SELECT pin,origin FROM authority").fetchall() == [(pin, policy["origin"])])
    version, selection = receipt_policy(home, policy)
    check(db.execute("PRAGMA user_version").fetchone() == (version,))
    audit.selection(db, home, policy.get("audit"))
    if selection:
        check(db.execute("SELECT selection_hash FROM retirement_profile").fetchall() == [(selection,)])
    return policy, pin


def terminal_bytes(operation, event, request, retired, result):
    check(operation != event)
    # Bind the reviewed request and the entire denial record, including the key
    # and enrollment hashes that must survive replacement of the original slot.
    return audit.terminal(operation, event, "admin-approval.retire", "retired",
                          digest([operation, event, request, retired, result]))


def pending_retirement(db, request, case_id, credential, slot):
    row = db.execute("""SELECT request_hash,credential_hash,operation_id,event_id,terminal,original
                        FROM retirement_outbox WHERE case_id=?""", (case_id,)).fetchone()
    if row is None:
        return None
    stored_request, stored_credential, operation, event, terminal, original = row
    check((stored_request, stored_credential) == (request, credential))
    # A new registration may already occupy the slot. Reconcile only the recorded
    # retirement, never select the replacement or repeat a credential mutation.
    records = db.execute("""SELECT id_hash,key_hash,binding,slot,case_id,retired_at
                            FROM retired WHERE case_id=?""", (case_id,)).fetchall()
    check(len(records) == 1)
    retired = records[0]
    check((retired[0], retired[3]) == (credential, slot))
    result = dict(status="retired", case_id=case_id, credential_sha256=credential, retired_at=retired[5])
    check(original == encode(result) and terminal == terminal_bytes(operation, event, request, retired, result))
    return operation, event, terminal, result


def confirm_retirement(home, profile, pin, request, pending, slot):
    operation, event, terminal, result = pending
    awaiting = RetirementPending(operation, event, terminal)
    try:
        # Never hold the owner write lock across a network request. A lost reply
        # or an ambiguous retry must leave the original terminal evidence intact.
        receipt = audit.confirm(home, profile, operation, terminal)
        receipt_id = receipt["receiptIdentity"]
        check(re.fullmatch("[a-f0-9]{64}", receipt_id))
        check(receipt == dict(awaiting.identities, authenticatedProducerIdentity=profile["producer"],
                              receiverScopeIdentity=profile["scope"], receiptIdentity=receipt_id))
        case_id = result["case_id"]
        with transaction(home) as db:
            current, current_pin = retirement_policy(home, db)
            check(current_pin == pin and current.get("audit", current.get("retirement")) == profile)
            expected = (receipt_id, encode(receipt))
            db.execute("""UPDATE retirement_outbox SET receipt_id=?,receipt=?
                          WHERE case_id=? AND receipt_id IS NULL AND receipt IS NULL""", (*expected, case_id))
            check(pending_retirement(db, request, case_id, result["credential_sha256"], slot) == pending)
            check(db.execute("SELECT receipt_id,receipt FROM retirement_outbox WHERE case_id=?",
                             (case_id,)).fetchone() == expected)
            receipt.check_current()
    except Exception as error:
        raise awaiting from error
    return result


def retire(home, admin, subject, admin_subject, slot, credential_sha256, case_id):
    """Retire exactly one reviewed registration, even if its target grant has expired."""
    check(re.fullmatch(r"[a-z][a-z0-9_-]{0,26}_adm", admin)
          and re.fullmatch(r"[A-Za-z0-9-]{1,128}", subject)
          and re.fullmatch(r"[A-Za-z0-9-]{1,128}", admin_subject)
          and re.fullmatch(r"[a-f0-9]{64}", credential_sha256)
          and re.fullmatch(r"[A-Za-z0-9_-]{1,128}", case_id))
    request = digest([admin, subject, admin_subject, slot, credential_sha256, case_id])
    with transaction(home) as db:
        policy, pin = retirement_policy(home, db)
        profile = policy.get("audit", policy.get("retirement"))
        pending = pending_retirement(db, request, case_id, credential_sha256, slot) if profile else None
        if pending is None:
            if profile:
                check(not db.execute("SELECT 1 FROM retired WHERE case_id=?", (case_id,)).fetchone())
            grant = {"admin": admin, "subject": subject, "admin_subject": admin_subject}
            credential = registered(policy, grant, slot)
            id_hash, key_hash = active_registration(db, credential)
            check(id_hash == credential_sha256)
            binding = enrollment_binding(credential, subject, admin, admin_subject)
            previous = db.execute("SELECT binding FROM counters WHERE id=?", (credential["id"],)).fetchone()
            check(previous is None or previous == (binding,))
            now = int(time.time())
            retired = (id_hash, key_hash, binding, slot, case_id, now)
            db.execute("INSERT INTO retired VALUES(?,?,?,?,?,?)", retired)
            result = dict(status="retired", case_id=case_id, credential_sha256=id_hash, retired_at=now)
            if profile:
                operation, event = secrets.token_hex(32), secrets.token_hex(32)
                terminal = terminal_bytes(operation, event, request, retired, result)
                db.execute("""INSERT INTO retirement_outbox
                    (case_id,request_hash,credential_hash,operation_id,event_id,terminal,original)
                    VALUES(?,?,?,?,?,?,?)""", (case_id, request, id_hash, operation, event, terminal, encode(result)))
                pending = operation, event, terminal, result
                check(pending_retirement(db, request, case_id, credential_sha256, slot) == pending)
        check(read(home / "policy.json") == policy and authority(home) == pin)
    if profile:
        return confirm_retirement(home, profile, pin, request, pending, slot)
    return result


def active_device(issuer, admitted, pin, origin, now, profile):
    """Reuse the bound issuer and actual issued target serial. Admission remains a target fact."""
    private(issuer, True)
    policy = ssh.load_policy(issuer)
    ssh.validate(policy)
    if profile:
        # A local-only issuer cannot supply the prior decisions for an audited switch.
        upstream = policy.get("audit")
        check(upstream and upstream["scope"] == profile["scope"]
              and upstream["authorityCAsha256"] == profile["authorityCAsha256"]
              and upstream["producer"] != profile["producer"]
              and upstream["stateStore"] != profile["stateStore"])
    route = policy["human_ssh"]
    login = admitted["login"]
    person = policy["people"][login]
    grant = next(g for g in route["grants"] if g["uid"] == login)
    key = ssh.normalize_key(person["public_key"])
    key_id = ssh.digest(key.encode("ascii"))
    check(urlsplit(origin).hostname != urlsplit(policy["issuer"]).hostname
          and pin not in (key, ssh.normalize_key(ssh.read_private(issuer / "user-ca.pub").decode("ascii")))
          and person["subject"] == admitted["subject"] and admitted["key_id"] == key_id
          and admitted["audience"] == route["audience"] and admitted["target"] in grant["targets"]
          and admitted["jump"] == route.get("jump", {}).get("name"))
    db = ssh.database(issuer, policy)
    try:
        db.execute("BEGIN")
        check(db.execute("SELECT uid,binding,retired FROM devices WHERE key_id=?", (key_id,)).fetchone()
              == (login, ssh.binding(person, grant), 0))
        event = db.execute("""SELECT at,expires FROM events WHERE serial=? AND uid=? AND key_id=?
            AND operation='issue' AND outcome='issued' AND listener=?""",
                           (admitted["serial"], login, key_id, admitted["target"])).fetchone()
        check(event and event[0] <= admitted["admitted"] and admitted["expires"] <= event[1])
        ssh.require_receipt(db, policy, key_id, admitted["serial"])
    finally:
        db.close()
    until = min(person["device_until"], person["grant_until"], admitted["expires"])
    check(now < until)
    return until, digest(policy)


def registered(policy, grant, slot):
    """Trust only independently qualified, distinct primary and spare registrations."""
    selected = policy["admins"][grant["admin"]]
    check(selected["subject"] == grant["subject"] and selected["admin_subject"] == grant["admin_subject"]
          and selected["hardware_reviewed"] is True
          and selected["pin_policy_verified"] is True and slot in ("primary", "spare"))
    ordinary, ids, keys, handles, subjects = set(), set(), set(), set(), set()
    for person in policy["admins"].values():
        ordinary_ids = person["ordinary_ids"]
        check(isinstance(ordinary_ids, list) and len(set(ordinary_ids)) >= 2
              and all(isinstance(item, str) and item for item in ordinary_ids))
        pair = {person["subject"], person["admin_subject"]}
        check(len(pair) == 2 and subjects.isdisjoint(pair))
        subjects.update(pair)
        ordinary.update(ordinary_ids)
        handle = person["primary"]["user_handle"]
        check(handle not in handles)
        handles.add(handle)
        for key in (person["primary"], person["spare"]):
            rp.validate_credential(key)
            check(key["user_handle"] == handle and key["id"] not in ids and key["public_key"] not in keys
                  and type(key["counter"]) is int and 0 <= key["counter"] < 2**32)
            ids.add(key["id"])
            keys.add(key["public_key"])
    check(ids.isdisjoint(ordinary))
    return selected[slot]


def review(home, db, body, slot):
    now = int(time.time())
    policy, pin = retirement_policy(home, db)
    origin, profile = policy["origin"], policy.get("audit")
    admitted = body["admission"]
    scope = policy["scopes"][admitted["target"]]
    grant = context(scope, admitted, now)
    check(body["login"] == admitted["login"] and body["admin"] == grant["admin"]
          and body["admin_subject"] == grant["admin_subject"]
          and body["session"] == admitted["session"] and body["policy"] == digest(scope)
          and type(body["created"]) is int and type(body["expires"]) is int
          and admitted["admitted"] <= body["created"] <= now < body["expires"] <= body["created"] + WINDOW
          and re.fullmatch(r"[a-f0-9]{64}", body["nonce"]) and body["command"] is None)
    if body["action"] == "rootShell":
        check(grant["root_shell"] is True and body["argv"] == ROOT_SHELL)
        prior = db.execute("SELECT request,selection FROM requests WHERE nonce=? AND slot=? AND outcome='approved'",
                           (body["switch"], slot)).fetchone()
        check(prior)
        if profile:
            check(db.execute("SELECT released FROM approvals WHERE nonce=?", (body["switch"],)).fetchone() == (1,)
                  and audit.accepted(db, profile, KINDS["switch"], "approved", "nonce", body["switch"],
                                     lambda op, kind, state: verify_approval(db, op, kind, state)))
        switch = json.loads(prior[0])
        check(switch["action"] == "switch" and switch["nonce"] == body["switch"]
              and switch["binding"] == body["binding"]
              and admitted == switch["admission"] and body["nonce"] != switch["nonce"])
    else:
        check(body["action"] == "switch" and body["argv"] == [] and body["switch"] is None)
    credential = registered(policy, grant, slot)
    active_registration(db, credential)
    until, issuance = active_device(Path(policy["issuer_home"]), admitted, pin, origin, now, profile)
    check(type(credential["until"]) is int)
    until = min(until, credential["until"], grant["until"])
    check(now < until)
    selection = digest([policy, issuance, pin])
    if body["action"] == "rootShell":
        # Replacing a lost key in the same slot cannot inherit its earlier switch.
        check(prior[1] == selection)
    return credential, origin, until, selection, profile


def begin(home, body, slot):
    with transaction(home) as db:
        credential, origin, until, selection, _ = review(home, db, body, slot)
        challenge = hashlib.sha256(secrets.token_bytes(32) + encode([body, slot, selection])).digest()
        options = rp.request_options(credential, challenge, origin)
        options["timeout"] = min(until, body["expires"]) * 1000 - int(time.time() * 1000)
        check(options["timeout"] > 0)
        db.execute("INSERT INTO requests VALUES(?,?,?,?,?,'pending',?)",
                   (body["nonce"], encode(body), slot, challenge, selection, int(time.time())))
        return {"request": body, "publicKey": options}


def sign(home, decision):
    agent = os.environ["SSH_AUTH_SOCK"]
    check(os.path.isabs(agent))
    with tempfile.TemporaryDirectory(dir=home) as tmp:
        pin = Path(tmp) / "approval.pub"
        pin.write_text(authority(home) + "\n", encoding="ascii")
        result = subprocess.run(["/usr/bin/ssh-keygen", "-Y", "sign", "-f", pin, "-n", NAMESPACE],
                                input=encode(decision), capture_output=True, check=True, timeout=10,
                                start_new_session=True, env={"LC_ALL": "C", "SSH_AUTH_SOCK": agent,
                                                             "SSH_ASKPASS_REQUIRE": "never"})
        return result.stdout.decode("ascii")


def verify_approval(db, operation, kind, state):
    """Reconcile the historical decision even after expiry, withdrawal or key rotation."""
    row = db.execute("""SELECT a.state_hash,r.request,r.slot,r.challenge,r.selection,r.updated
                        FROM approvals a JOIN requests r ON a.nonce=r.nonce
                        WHERE a.operation_id=? AND a.nonce=? AND r.outcome='approved'""",
                     (operation, state["nonce"])).fetchone()
    check(row and row[0] == digest(state))
    _, request, slot, challenge, selection, updated = row
    body = json.loads(request)
    check(body["nonce"] == state["nonce"] and KINDS[body["action"]] == kind
          and audit.digest(request) == state["requestHash"]
          and (slot, audit.digest(challenge), selection, updated) ==
          (state["slot"], state["challengeHash"], state["selection"], state["at"]))


def receipt_input(home, operation, describe=False):
    private(home, True)
    path = home / "elevation.db"
    private(path)
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", isolation_level=None, uri=True)) as db:
        policy, _ = retirement_policy(home, db)
        profile = policy.get("audit")
        check(profile)
        if describe:
            return audit.describe(db, profile, operation, APPROVED)
        return audit.obtain(db, home, profile, operation, APPROVED)


def reconcile(home, operation, release=None):
    """Only a live complete() call can release a switch. Retries return evidence alone."""
    check(audit.identity(operation))
    live = None
    try:
        live = receipt_input(home, operation)
        with transaction(home) as db:
            policy, _ = retirement_policy(home, db)
            profile = policy["audit"]

            def verify(kind, state):
                verify_approval(db, operation, kind, state)
                if release:
                    check(state == release[1])

            if release:
                # The tentative mark rolls back with any receipt or live authorization failure.
                check(db.execute("UPDATE approvals SET released=1 WHERE operation_id=? AND released=0",
                                 (operation,)).rowcount == 1)
            result = audit.finish(db, home, profile, operation, APPROVED, live, verify)
            if release:
                body, state, until = release
                check(db.execute("SELECT released FROM approvals WHERE operation_id=?",
                                 (operation,)).fetchone() == (1,))
                verify_approval(db, operation, KINDS[body["action"]], state)
                credential, _, current, selection, _ = review(home, db, body, state["slot"])
                check((current, selection) == (until, state["selection"]))
                counter = db.execute("SELECT binding,value FROM counters WHERE id=?", (credential["id"],)).fetchone()
                check(counter and counter[0] == state["binding"] and counter[1] >= state["counter"])
                live.check_current()
                check(state["at"] <= time.time() < min(body["expires"], until))
        return result
    except audit.Pending:
        raise
    except Exception as error:
        if release is None and live is None:
            # An unknown lookup is not evidence that the broker committed anything.
            raise
        raise audit.Pending(operation) from error


def complete(home, nonce, response):
    # Commit consumption before checking a response. Crashes and failed attempts cannot reopen it.
    with transaction(home) as db:
        row = db.execute("SELECT request,slot,challenge,selection FROM requests "
                         "WHERE nonce=? AND outcome='pending'", (nonce,)).fetchone()
        check(row)
        check(db.execute("UPDATE requests SET outcome='withheld',updated=? WHERE nonce=? AND outcome='pending'",
                         (int(time.time()), nonce)).rowcount == 1)
        check(db.execute("SELECT outcome FROM requests WHERE nonce=?", (nonce,)).fetchone() == ("withheld",))
    body, slot, challenge, expected = row
    body = json.loads(body)
    check(body["nonce"] == nonce and row[0] == encode(body))
    with transaction(home) as db:
        credential, origin, until, selection, profile = review(home, db, body, slot)
        check(selection == expected)
        binding = enrollment_binding(credential, body["admission"]["subject"], body["admin"], body["admin_subject"])
        old = db.execute("SELECT binding,value FROM counters WHERE id=?", (credential["id"],)).fetchone()
        check(old is None or old[0] == binding)
        count = rp.verify_assertion(credential, response, challenge, origin,
                                    max(credential["counter"], old[1] if old else 0))
        db.execute("INSERT OR REPLACE INTO counters VALUES(?,?,?)", (credential["id"], binding, count))
        check(db.execute("SELECT binding,value FROM counters WHERE id=?", (credential["id"],)).fetchone()
              == (binding, count))
    decision = {"request": digest(body), "until": until}
    signature = sign(home, decision)
    with transaction(home) as db:
        check(review(home, db, body, slot)[2:] == (until, expected, profile))
        now = int(time.time())
        change = db.execute("""UPDATE requests SET outcome='approved',updated=? WHERE nonce=? AND outcome='withheld'
                               AND request=? AND slot=? AND challenge=? AND selection=?""", (now, nonce, *row))
        check(change.rowcount == 1)
        if profile:
            # Never persist an assertion or usable signature. Bind the privately retained
            # request and counter to both digests before crossing the receipt boundary.
            state = dict(nonce=nonce, requestHash=decision["request"], slot=slot, binding=binding,
                         challengeHash=audit.digest(challenge), selection=expected, counter=count, at=now,
                         decisionHash=digest(decision), signatureHash=audit.digest(signature.encode("ascii")))
            kind = KINDS[body["action"]]
            operation = audit.stage(db, profile, kind, "approved", state)
            db.execute("INSERT INTO approvals(nonce,operation_id,state_hash) VALUES(?,?,?)",
                       (nonce, operation, digest(state)))
            verify_approval(db, operation, kind, state)
    if profile:
        reconcile(home, operation, release=(body, state, until))
    return {"decision": decision, "signature": signature}


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--home", required=True, type=Path)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("init")
    commands.add_parser("begin").add_argument("--slot", choices=["primary", "spare"], required=True)
    commands.add_parser("complete").add_argument("--nonce", required=True)
    for action in ("describe", "reconcile"):
        commands.add_parser(action, allow_abbrev=False).add_argument("--operation-id", required=True)
    retirement = commands.add_parser("retire", allow_abbrev=False)
    retirement.add_argument("--slot", required=True, choices=["primary", "spare"])
    for field in ("admin", "subject", "admin-subject", "credential-sha256", "case-id"):
        retirement.add_argument("--" + field, required=True)
    args = parser.parse_args()
    os.umask(0o077)
    if args.action == "init":
        initialize(args.home)
        return
    outcome = "refused"
    try:
        if args.action in ("describe", "reconcile"):
            outcome = None
            result = (receipt_input(args.home, args.operation_id, describe=True) if args.action == "describe"
                      else reconcile(args.home, args.operation_id))
        elif args.action == "retire":
            result = retire(args.home, args.admin, args.subject, args.admin_subject, args.slot,
                            args.credential_sha256, args.case_id)
            outcome = "retired"
        elif args.action == "begin":
            result = begin(args.home, incoming(), args.slot)
            outcome = "pending"
        else:
            result = complete(args.home, args.nonce, incoming())
            outcome = "approved"
        sys.stdout.buffer.write(encode(result))
    except (RetirementPending, audit.Pending) as pending:
        # A committed local change is neither a refusal nor an acknowledged
        # Control success. Keep the private result out of the retry response.
        outcome = None
        sys.stderr.buffer.write(encode(dict(status="pending", **pending.identities)))
        raise SystemExit(2)
    finally:
        if outcome is not None:
            with suppress(OSError, subprocess.SubprocessError):
                helper = Path("/usr/local/libexec/homelab/identity_event.py")
                for component in (*reversed(helper.parents), helper):
                    info = component.lstat()
                    kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                    if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                        raise PermissionError("Untrusted event adapter")
                subprocess.run([str(helper),
                                "admin-approval", args.action, outcome],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               env={}, timeout=1, check=False)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit("Administrator approval refused.")
