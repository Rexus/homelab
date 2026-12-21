#!/usr/bin/python3 -IB
"""Commit a reviewed local PAM withdrawal before asking for its independent receipt."""

import argparse
from contextlib import contextmanager
import fcntl
import importlib.util
import json
import os
from pathlib import Path
import re
import socket
import stat
import sys
import tempfile

LIB = Path("/usr/local/libexec/homelab/workstation_fido2")
ROOT = Path("/etc/homelab-fido2")
PAM = Path("/etc/pam.d")
GLOBAL = Path("/etc/security/pam_u2f.conf")
SERVICES = ("login", "gdm-password")
KIND = "workstation.withdraw"
DECISION = "withdrawn"


def require(condition):
    if not condition:
        raise ValueError("Unqualified workstation mapping")


def trusted(name):
    """Use only the installed owner and client sources, never the caller's import path."""
    path = LIB / (name + ".py")
    for component in (*reversed(path.parents), path):
        st = component.lstat()
        require(st.st_uid == 0 and not st.st_mode & 0o022)
        require(stat.S_ISDIR(st.st_mode) if component != path else stat.S_ISREG(st.st_mode) and st.st_nlink == 1)
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sync(path):
    fd = os.open(path, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def seal(path, content):
    with path.open("xb") as file:
        os.fchmod(file.fileno(), 0o400)
        file.write(content)
        file.flush()
        os.fsync(file.fileno())


def publish_file(path, content):
    """Install a complete policy or acknowledgment once under the directory lock."""
    if os.path.lexists(path):
        require(mapping.read(path, {0o400}) == content)
        return
    with tempfile.TemporaryDirectory(dir=ROOT) as temporary:
        temp = Path(temporary) / "record"
        seal(temp, content)
        os.rename(temp, path)
    sync(path.parent)


@contextmanager
def locked():
    audit.private(ROOT, True)
    fd = os.open(ROOT, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        require(not os.path.lexists(GLOBAL))
        yield
    finally:
        os.close(fd)


def policy():
    raw = mapping.read(ROOT / "policy.json", {0o400})
    value = json.loads(raw, object_pairs_hook=audit.unique)
    require(audit.canonical(value) == raw and set(value) == {"host", "profile", "auth", "vendor"})
    require(value["host"] == socket.getfqdn() and value["profile"]["producer"] == "workstation")
    audit.validate_profile(ROOT, value["profile"])
    for directory in ("generations", "receipts"):
        audit.private(ROOT / directory, True)
    return value


def services(selection, bootstrap=False):
    """Compare the leading decision and the vendor account/session tail on both routes."""
    for name in SERVICES:
        data = mapping.read(PAM / name, {0o600, 0o644})
        if bootstrap and audit.digest(data) == selection["vendor"][name]:
            continue
        block = mapping.active_block(name, selection["host"], ROOT / "current/mapping")
        require(block == selection["auth"])
        tail = data.split(b"# END HOMELAB LOCAL FIDO2\n", 1)[1]
        require(audit.digest(tail) == selection["vendor"][name])


def select(request, auth):
    """Opt in before first enrollment. Never adopt a prior or partially managed login."""
    host, profile = request["host"], request["audit"]
    require(host == socket.getfqdn() and re.fullmatch(r"[a-z0-9][a-z0-9.-]{1,250}[a-z0-9]", host))
    require(profile["producer"] == "workstation")
    audit.validate_profile(ROOT, profile)
    if os.path.lexists(ROOT / "policy.json"):
        current = policy()
        require(current["auth"] == auth and current["host"] == host and current["profile"] == profile)
        services(current, bootstrap=not os.path.lexists(ROOT / "current"))
        return {"status": "selected"}
    require(not any(ROOT.glob("approved-*")) and not os.path.lexists(ROOT / "current"))
    vendor = {}
    for name in SERVICES:
        data = mapping.read(PAM / name, {0o644, 0o600})
        require(b"HOMELAB LOCAL FIDO2" not in data and b"pam_u2f.so" not in data)
        vendor[name] = audit.digest(data)
    for name in ("generations", "receipts"):
        path = ROOT / name
        path.mkdir(mode=0o700, exist_ok=True)
        require(not any(audit.private(path, True).iterdir()))
    publish_file(ROOT / "policy.json", audit.canonical(dict(host=host, profile=profile, auth=auth, vendor=vendor)))
    return {"status": "installed"}


def terminal(record):
    return audit.terminal(record["operationIdentity"], record["eventIdentity"], KIND, DECISION,
                          audit.digest(audit.canonical(record)))


def load_generation(selection, key):
    require(audit.identity(key))
    path = audit.private(ROOT / "generations" / key, True)
    raw = mapping.read(path / "record.json", {0o400})
    record = json.loads(raw, object_pairs_hook=audit.unique)
    require(audit.canonical(record) == raw and audit.digest(raw) == key and
            set(record) == {"policy", "mapping", "previous", "withdrawn", "operationIdentity", "eventIdentity"})
    require(record["policy"] == audit.digest(audit.canonical(selection)))
    data = mapping.read(path / "mapping", {0o400})
    require(audit.digest(data) == record["mapping"])
    require(mapping.read(ROOT / ("approved-" + record["mapping"]), {0o600}) == data)
    if record["previous"] is None:
        require(record["operationIdentity"] is record["eventIdentity"] is record["withdrawn"] is None)
        require(not os.path.lexists(path / "terminal.json"))
    else:
        require(audit.identity(record["previous"]) and record["operationIdentity"] != record["eventIdentity"])
        require(mapping.read(path / "terminal.json", {0o400}) == terminal(record))
    return record, data


def history(selection, preparing=False):
    """Follow the selected ancestry and verify each later roster only removed the stated UID."""
    extra = {entry.name for entry in (ROOT / "generations").iterdir()}
    chain, identities = [], set()
    if os.path.lexists(ROOT / "current"):
        key = mapping.current_generation().name
        while key is not None:
            extra.remove(key)
            record, data = load_generation(selection, key)
            if chain:
                rows = mapping.roster(data)
                del rows[chain[-1][1]["withdrawn"]]
                require(rows and "".join(rows.values()).encode() == chain[-1][2])
            if record["previous"] is not None:
                for identity in (record["operationIdentity"], record["eventIdentity"]):
                    require(identity not in identities)
                    identities.add(identity)
            chain.append((key, record, data))
            key = record["previous"]
        require((ROOT / "current/mapping").read_bytes() == chain[0][2])
    require(preparing or chain)
    require(not extra or (preparing and len(extra) == 1))
    return chain, identities, next(iter(extra), None)


def commit(selection, approved, removed, previous, identities, interrupted):
    """Publish a complete generation. Reuse an interrupted preparation only for the identical approval."""
    data = mapping.read(ROOT / ("approved-" + approved), {0o600})
    require(audit.digest(data) == approved)
    fields = dict(policy=audit.digest(audit.canonical(selection)), mapping=approved,
                  previous=previous, withdrawn=removed)
    if interrupted:
        record, staged = load_generation(selection, interrupted)
        require(staged == data and all(record[k] == v for k, v in fields.items()))
    else:
        op, event = (os.urandom(32).hex(), os.urandom(32).hex()) if removed else (None, None)
        record = dict(fields, operationIdentity=op, eventIdentity=event)
    op, event = record["operationIdentity"], record["eventIdentity"]
    require(not removed or (op != event and not identities.intersection((op, event))))
    require(not removed or not os.path.lexists(ROOT / "receipts" / (op + ".json")))
    raw = audit.canonical(record)
    key = audit.digest(raw)
    target = ROOT / "generations" / key
    with tempfile.TemporaryDirectory(dir=ROOT) as temporary:
        base = Path(temporary)
        if not interrupted:
            ready = base / "ready"
            ready.mkdir(mode=0o700)
            seal(ready / "mapping", data)
            seal(ready / "record.json", raw)
            if removed:
                seal(ready / "terminal.json", terminal(record))
            sync(ready)
            os.rename(ready, target)
            sync(target.parent)
        require(load_generation(selection, key) == (record, data))
        selector = base / "selector"
        selector.symlink_to(target.relative_to(ROOT))
        os.replace(selector, ROOT / "current")
        sync(ROOT)
    return op


def activate(request, auth):
    selected = policy()
    host, users, reviewed = request["host"], request["uids"], request["reviewed_sha256"]
    require(host == selected["host"] and auth == selected["auth"] and request["audit"] == selected["profile"])
    require(request["action"] == "activate" and request["approval"] == "activate " + host)
    require(all(request[k] is True for k in ("both_keys_verified", "recovery_verified", "alternate_routes_closed")))
    require(audit.identity(reviewed))
    pending = ROOT / ("pending-" + audit.digest(":".join([host, *users]).encode("ascii")))
    data = mapping.read(pending, {0o600})
    require(audit.digest(data) == reviewed and mapping.read(ROOT / ("approved-" + reviewed), {0o600}) == data)
    expected = auth.replace("authfile=" + str(ROOT / "current/mapping"), "authfile=" + str(pending))
    require(mapping.read(PAM / "homelab-fido2-test", {0o644}) == expected.encode())
    mapping.verify_accounts(mapping.roster(data), users)
    removal = request.get("withdraw")
    chain, identifiers, interrupted = history(selected, preparing=True)
    services(selected, bootstrap=removal is None)
    if removal is None:
        if chain:
            require(len(chain) == 1 and chain[0][2] == data and not interrupted)
            return {"status": "unchanged"}
        commit(selected, reviewed, None, None, identifiers, interrupted)
        require(history(selected)[0][0][2] == data)
        return {"status": "initialized"}
    require(chain and set(removal) == {"uid", "approved_sha256"})
    previous, record, old = chain[0]
    require(removal["approved_sha256"] == record["mapping"])
    require(mapping.reduced(old, removal["uid"], users) == data)
    operation = commit(selected, reviewed, removal["uid"], previous, identifiers, interrupted)
    require(history(selected)[0][0][1]["operationIdentity"] == operation)
    return {"status": "committed", "operationIdentity": operation}


def evidence(operation=None):
    """Only prove a committed withdrawal that still holds on both active paths."""
    selected = policy()
    services(selected)
    chain, _, _ = history(selected)
    current = chain[0][2]
    for _, record, _ in chain:
        op = record["operationIdentity"]
        if op and operation in (None, op):
            require(record["withdrawn"] not in mapping.roster(current))
            profile = selected["profile"]
            body = terminal(record)
            expected = dict(operationIdentity=op, eventIdentity=record["eventIdentity"],
                            contentIdentity=audit.digest(body), authenticatedProducerIdentity=profile["producer"],
                            receiverScopeIdentity=profile["scope"])
            return profile, body, expected
    raise ValueError("No matching committed withdrawal")


def describe(operation=None):
    with locked():
        _, _, expected = evidence(operation)
        return expected


def confirm(operation, reconcile=False):
    """Drop the owner lock for transport. A second withdrawal must never wait for the first receipt."""
    require(audit.identity(operation))
    with locked():
        profile, body, expected = evidence(operation)
    live = audit.confirm(ROOT, profile, operation, body)
    with locked():
        require(evidence(operation) == (profile, body, expected))
        rid = live.get("receiptIdentity")
        require(audit.identity(rid) and live == dict(expected, receiptIdentity=rid))
        live.check_current()
        publish_file(ROOT / "receipts" / (operation + ".json"), audit.canonical(live))
        require(evidence(operation) == (profile, body, expected))
        live.check_current()
    return dict(status="reconciled" if reconcile else "withdrawn", **live)


def execute(action, operation=None, payload=None):
    if action == "describe":
        return describe(operation)
    if action == "reconcile":
        return confirm(operation, reconcile=True)
    with locked():
        request, auth = payload["selection"], payload["auth"]
        if action == "select":
            return select(request, auth)
        if action == "verify":
            selected = policy()
            require(request["action"] == "activate" and "withdraw" not in request)
            require(request["host"] == selected["host"] and request["audit"] == selected["profile"]
                    and auth == selected["auth"])
            services(selected)
            chain, _, _ = history(selected)
            require(len(chain) == 1 and chain[0][1]["mapping"] == request["reviewed_sha256"])
            return {"status": "verified"}
        require(action == "activate")
        result = activate(request, auth)
    if result["status"] != "committed":
        return result
    return confirm(result["operationIdentity"])


def main():
    global audit, mapping
    parser = argparse.ArgumentParser(allow_abbrev=False)
    parser.add_argument("action", choices=["select", "activate", "verify", "describe", "reconcile"])
    parser.add_argument("--operation-id")
    args = parser.parse_args()
    require(os.getresuid() == (0, 0, 0) and sys.flags.isolated and Path(__file__) == LIB / "mapping_receipt.py")
    os.umask(0o077)
    audit = trusted("audit_receipt")
    mapping = trusted("withdraw_mapping")
    payload = None
    if args.action in ("select", "activate", "verify"):
        require(args.operation_id is None)
        payload = json.loads(sys.stdin.buffer.read(65537), object_pairs_hook=audit.unique)
    print(audit.canonical(execute(args.action, args.operation_id, payload)).decode("ascii"))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        sys.exit("Selection refused or receipt pending. Inspect the active roster and use describe before recovery.")
