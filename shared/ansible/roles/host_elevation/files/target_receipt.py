#!/usr/bin/python3 -ISB
"""Bind the target's protected journal to the shared audit client. No operator release path."""

import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import sqlite3
import sys

if __name__ == "__main__":
    if not (sys.flags.isolated and sys.flags.no_site):
        sys.exit("Use python3 -ISB.")
    sys.path.insert(0, str(Path(__file__).resolve().parent))

import elevation_state as owner
from elevation_state import check

PERMIT = "target.authorize"
END = "session.terminate"
ALLOWED = {PERMIT: "authorized", END: "terminated"}


def client():
    # Staged beside this module from the single Tier 0 source. Import only for
    # selected targets so withdrawal can freeze access before checking delivery.
    import audit_receipt
    return audit_receipt


def profile(path):
    value = owner.read(path)
    client().validate_fields(value)
    check(value["producer"] == "target")
    return value


def install(db, home):
    if os.path.lexists(home / "audit.json"):
        client().install(db, home, profile(home / "audit.json"))
        db.execute("""CREATE TABLE target_outcomes(
            reference TEXT PRIMARY KEY NOT NULL, operation_id TEXT UNIQUE NOT NULL,
            owner_hash TEXT NOT NULL, switch_hash TEXT UNIQUE,
            released INTEGER NOT NULL DEFAULT 0 CHECK(released IN (0,1)))""")
        db.execute("CREATE INDEX target_history ON audit(reference, outcome)")
    selection(db, home)


def selection(db, home):
    tables = db.execute("SELECT name FROM sqlite_master WHERE type='table' AND "
                        "name IN ('audit_selection','audit_outbox','target_outcomes')").fetchall()
    if not os.path.lexists(home / "audit.json"):
        check(not tables)
        return None
    check(len(tables) == 3)
    return client().selection(db, home, profile(home / "audit.json"))


def owner_hash(db, kind, reference, state):
    """Check the committed local decision independently of the portable terminal."""
    audit = client()
    check(audit.identity(reference))
    owner.check_session(state["session"])
    rows = db.execute("SELECT at,session,operation FROM audit WHERE reference=? AND outcome=?",
                      (reference, ALLOWED[kind])).fetchall()
    check(len(rows) == 1 and rows[0][1] == state["session"])
    at, _, action = rows[0]
    if kind == END:
        check(state["scope"] == reference and action == "terminate" and at == state["observed"])
    else:
        check(state["requestHash"] == reference and
              ((state["route"] == "switch" and action == "switch" and audit.identity(state["switchHash"]))
               or (state["route"] == "command" and audit.identity(state["argvHash"]))))
    return audit.digest(audit.canonical([kind, reference, state, rows[0]]))


def stage(db, home, kind, reference, state):
    selected = selection(db, home)
    if selected is None:
        return None
    fingerprint = owner_hash(db, kind, reference, state)
    if kind == PERMIT and state["route"] == "command":
        # Pin the vector at decision time. Removing it from the live catalog
        # later must not prevent evidence-only recovery of this original.
        action, = db.execute("SELECT operation FROM audit WHERE reference=? AND outcome='authorized'",
                             (reference,)).fetchone()
        check(action in owner.COMMANDS and state["argvHash"] == owner.digest(owner.COMMANDS[action]))
    operation = client().stage(db, selected, kind, ALLOWED[kind], state)
    db.execute("INSERT INTO target_outcomes(reference,operation_id,owner_hash,switch_hash) VALUES(?,?,?,?)",
               (reference, operation, fingerprint, state.get("switchHash")))
    check(find(db, home, kind, reference) == (operation, state))
    return operation


def original(db, selected, operation):
    audit = client()
    check(selected is not None)
    expected = audit.describe(db, selected, operation, ALLOWED)
    rows = db.execute("""SELECT reference,owner_hash,released,kind,state,receipt_id,switch_hash
                         FROM target_outcomes JOIN audit_outbox USING(operation_id)
                         WHERE operation_id=?""", (operation,)).fetchall()
    check(len(rows) == 1)
    reference, fingerprint, released, kind, raw, receipt, switch_hash = rows[0]
    state = json.loads(raw, object_pairs_hook=audit.unique)
    check(state.get("switchHash") == switch_hash)
    check(fingerprint == owner_hash(db, kind, reference, state))
    releases = db.execute("SELECT session FROM audit WHERE reference=? AND outcome='released'",
                          (reference,)).fetchall()
    check(releases == ([(state["session"],)] if released else []))
    check(not released or (kind == PERMIT and receipt is not None))
    return kind, state, bool(released), receipt, expected


def find(db, home, kind, reference):
    selected = selection(db, home)
    if selected is None:
        return None
    row = db.execute("SELECT operation_id FROM target_outcomes WHERE reference=?", (reference,)).fetchone()
    if row is None:
        return None
    actual, state, *_ = original(db, selected, row[0])
    check(actual == kind)
    return row[0], state


def accepted_switch(db, home, nonce_hash, until, binding):
    selected = selection(db, home)
    if selected is None:
        return True

    # Keep the release check bounded even on a target with a long command history.
    row = db.execute("SELECT operation_id FROM target_outcomes WHERE switch_hash=?", (nonce_hash,)).fetchone()
    if not row:
        return False
    kind, saved, released, _, _ = original(db, selected, row[0])
    return (kind == PERMIT and released and saved["route"] == "switch"
            and saved["switchUntil"] == until and saved["bindingHash"] == binding)


def crypto_paths():
    # EL10's system Python uses -ISB. Load only distribution modules, without
    # running site initialization, .pth hooks or user-supplied import paths.
    if sys.flags.no_site and sys.flags.isolated:
        from linux_elevation import protected
        version = f"python{sys.version_info.major}.{sys.version_info.minor}"
        for lib in ("lib64", "lib"):
            path = Path("/usr") / lib / version / "site-packages"
            if path.exists() and str(path) not in sys.path:
                protected(path, directory=True)
                sys.path.append(str(path))


def reconcile(home, operation, *, release=None, verify=None, observe=None):
    """Only the calling transition can release. Never repeat an external action here."""
    audit = client()
    with owner.transaction(home) as db:
        selected = selection(db, home)
        kind, state, _, previous, expected = original(db, selected, operation)
        check((kind == END) == (verify is not None) == (observe is not None))
        check(release is None or (kind == PERMIT and previous is None))
    crypto_paths()
    path = home / "elevation.db"
    owner.private(path)
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True, isolation_level=None)) as reader:
        live = audit.obtain(reader, home, selected, operation, ALLOWED)
    if observe:
        observe()
    with owner.transaction(home) as db:
        check(selection(db, home) == selected)
        current, saved, _, receipt, description = original(db, selected, operation)
        check(current == kind and state == saved and description == expected)
        check(release is None or receipt is None)

        def recheck(actual, retained):
            check(actual == kind and retained == state)
            if verify:
                check(verify(db, kind, retained) is not False)
            if release:
                check(release(db, kind, retained) is not False)
                check(db.execute("UPDATE target_outcomes SET released=1 WHERE operation_id=? AND released=0",
                                 (operation,)).rowcount == 1)
            original(db, selected, operation)

        return audit.finish(db, home, selected, operation, ALLOWED, live, recheck)


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    sub = parser.add_subparsers(dest="action", required=True)
    sub.add_parser("check").add_argument("path", type=Path)
    for action in ("pending", "describe", "reconcile"):
        command = sub.add_parser(action, allow_abbrev=False)
        command.add_argument("--home", required=True, type=Path)
        if action != "pending":
            command.add_argument("--operation", required=True)
    args = parser.parse_args()
    if args.action == "check":
        profile(args.path)
        return
    from linux_elevation import protected
    check(os.getresuid() == (0, 0, 0))
    protected(args.home, directory=True)
    if args.action == "reconcile":
        # Closure observations belong to terminate_session.py --check-closed.
        result = reconcile(args.home, args.operation)
    else:
        with owner.transaction(args.home) as db:
            selected = selection(db, args.home)
            check(selected is not None)
            if args.action == "pending":
                result = [dict(operationIdentity=op, kind=kind) for op, kind in db.execute(
                    "SELECT operation_id,kind FROM audit_outbox WHERE receipt_id IS NULL ORDER BY rowid")]
            else:
                result = original(db, selected, args.operation)[-1]
    print(json.dumps(result, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit("Target audit evidence unavailable.")
