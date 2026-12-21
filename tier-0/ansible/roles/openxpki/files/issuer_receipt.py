"""Issuer-local receipt worker for the selected OpenXPKI Local workflows."""
from contextlib import closing
import json
from pathlib import Path
import pwd
import re
import socket
import struct
import sys
import time

import audit_receipt as audit
from audit_receipt import require

HOME = Path("/etc/homelab-issuer")
SOCKET = "/run/mysqld/mysqld.sock"
OPERATIONS = {
    "issuer.issue": ("certificate_signing_request_v2", "issued", "ISSUED"),
    "issuer.revoke": ("certificate_revocation_request_v2", "revoked", "REVOKED"),
}


GENERATION = "issuer,root_id,issuer_pem_sha256,root_pem_sha256"


def read_policy(home, db):
    audit.private(home, True)
    policy = json.loads(audit.private(home / "policy.json").read_bytes(), object_pairs_hook=audit.unique)
    require(set(policy) == {"realm", "profile"})
    with db.cursor() as cursor:
        generation = one(cursor, f"SELECT {GENERATION} FROM homelab_policy WHERE singleton=1")
    return validate_policy(dict(policy, **generation))


def validate_policy(policy):
    require(set(policy) == {"realm", "profile", *GENERATION.split(",")}
            and all(audit.identity(policy[k]) for k in ("issuer_pem_sha256", "root_pem_sha256"))
            and policy["issuer_pem_sha256"] != policy["root_pem_sha256"]
            and re.fullmatch("[a-z][a-z0-9-]{1,62}", policy["realm"])
            and policy["issuer"] != policy["root_id"]
            and all(len(v) <= 64 and re.fullmatch("[a-zA-Z0-9_-]{20,64}={0,2}", v)
                    for v in (policy["issuer"], policy["root_id"])))
    audit.validate_fields(policy["profile"])
    return policy


def one(cursor, sql, args=()):
    require(cursor.execute(sql, args) == 1)
    return cursor.fetchone()


def original(cursor, policy, request, mode, lock=False):
    """Reconstruct the same opaque terminal from the native transaction on every attempt."""
    require(set(request) == {"realm", "kind", "workflow", "identifier"}
            and request["realm"] == policy["realm"] and request["kind"] in OPERATIONS
            and re.fullmatch("[1-9][0-9]{0,19}", request["workflow"])
            and len(request["identifier"]) <= 64 and re.fullmatch("[A-Za-z0-9_-]+={0,2}", request["identifier"]))
    profile, kind = policy["profile"], request["kind"]
    workflow_type, decision, final = OPERATIONS[kind]
    pin = audit.digest(audit.canonical(policy))
    suffix = " FOR UPDATE" if lock else ""
    bound = one(cursor, f"SELECT realm,{GENERATION},profile_hash FROM homelab_policy WHERE singleton=1")
    require(bound == dict({k: v for k, v in policy.items() if k != "profile"}, profile_hash=pin))
    wf = one(cursor, "SELECT workflow_type,workflow_state,workflow_proc_state,workflow_reap_at,pki_realm "
             "FROM workflow WHERE workflow_id=%s" + suffix,
             (request["workflow"],))
    require(wf["workflow_type"] == workflow_type and wf["pki_realm"] == request["realm"])
    if mode == "serve":
        require(wf["workflow_state"] == "CHECK_RECEIPT" and wf["workflow_proc_state"] == "running"
                and wf["workflow_reap_at"] > time.time())
    cert = one(cursor, """SELECT pki_realm,issuer_identifier,identifier,cert_key,req_key,notbefore,notafter,
                          status,reason_code,revocation_id,revocation_time,invalidity_time,SHA2(data,256) AS leaf
                          FROM certificate WHERE identifier=%s""" + suffix, (request["identifier"],))
    row = one(cursor, "SELECT * FROM homelab_outbox WHERE workflow_id=%s" + suffix, (request["workflow"],))
    require(row["identifier"] == request["identifier"] == cert["identifier"] and row["kind"] == kind
            and str(row["workflow_id"]) == request["workflow"] and cert["pki_realm"] == request["realm"]
            and cert["issuer_identifier"] == policy["issuer"] and row["operation_id"] != row["event_id"])
    item = json.loads(row["original"], object_pairs_hook=audit.unique)
    require(audit.identity(item["leaf"]))
    expected = dict(policy=pin, realm=request["realm"], issuer=policy["issuer"], identifier=row["identifier"],
                    serial=str(cert["cert_key"]), csr=str(cert["req_key"]), leaf=item["leaf"],
                    start=cert["notbefore"], end=cert["notafter"])
    if kind == "issuer.revoke":
        expected.update(revocation=cert["revocation_id"], reason=cert["reason_code"],
                        revokedAt=cert["revocation_time"], invalidity=cert["invalidity_time"])
        require(cert["status"] == final)
    elif mode == "serve":
        require(cert["status"] == final and cert["notbefore"] <= time.time() < cert["notafter"])
    require(audit.canonical(item) == audit.canonical(expected))
    if cert["leaf"] is None:
        sealed = one(cursor, "SELECT SHA2(pem,256) AS fingerprint FROM homelab_escrow WHERE identifier=%s" + suffix,
                     (row["identifier"],))
        require(sealed["fingerprint"] == item["leaf"] and not (kind == "issuer.issue" and row["confirmed"]))
    else:
        require(cert["leaf"] == item["leaf"] and (kind != "issuer.issue" or row["confirmed"] == 1))
    outcome = audit.digest(audit.canonical([request, item, final]))
    body = audit.terminal(row["operation_id"], row["event_id"], kind, decision, outcome)
    fields = dict(operationIdentity=row["operation_id"], eventIdentity=row["event_id"],
                  contentIdentity=audit.digest(body), authenticatedProducerIdentity=profile["producer"],
                  receiverScopeIdentity=profile["scope"])
    rid = row["receipt_id"]
    require((rid is None and row["receipt"] is None and not row["confirmed"]) or
            (audit.identity(rid) and row["receipt"] == audit.canonical(dict(fields, receiptIdentity=rid))))
    return fields, body, rid, cert["leaf"] is None


def process(db, home, policy, request, mode="serve", deadline=None):
    """Release only from the active native gate. Operator retries confirm evidence only."""
    require(mode in ("serve", "describe", "reconcile") and not db.get_autocommit())
    try:
        with db.cursor() as cursor:
            fields, body, _, _ = original(cursor, policy, request, mode)
        db.rollback()  # No owner lock over witness lookup or mTLS.
        if mode == "describe":
            return fields
        live = audit.confirm(home, policy["profile"], fields["operationIdentity"], body)
        rid = live["receiptIdentity"]
        require(audit.identity(rid) and live == dict(fields, receiptIdentity=rid))
        with db.cursor() as cursor:
            current, again, previous, held = original(cursor, policy, request, mode, lock=True)
            require((fields, body) == (current, again) and previous in (None, rid))
            if deadline is not None:
                require(time.monotonic() < deadline and read_policy(home, db) == policy)
            live.check_current()
            cursor.execute("""UPDATE homelab_outbox SET receipt_id=%s,receipt=%s,
                              confirmed=IF(%s,TRUE,confirmed) WHERE operation_id=%s""",
                           (rid, audit.canonical(live), mode == "serve", fields["operationIdentity"]))
            release = mode == "serve" and held and request["kind"] == "issuer.issue"
            if release:
                require(cursor.execute("""UPDATE certificate c JOIN homelab_escrow e ON e.identifier=BINARY c.identifier
                                          SET c.data=e.pem WHERE c.identifier=%s AND c.status='ISSUED'
                                          AND c.data IS NULL AND c.notafter>UNIX_TIMESTAMP()""",
                                       (request["identifier"],)) == 1)
                require(cursor.execute("DELETE FROM homelab_escrow WHERE identifier=%s", (request["identifier"],)) == 1)
            saved, event, receipt, pending = original(cursor, policy, request, mode)
            require((saved, event, receipt) == (fields, body, rid) and not (release and pending))
            if mode == "serve":
                require(one(cursor, "SELECT confirmed FROM homelab_outbox WHERE operation_id=%s",
                            (fields["operationIdentity"],))["confirmed"] == 1)
            live.check_current()
        if deadline is not None:
            require(time.monotonic() < deadline)
        db.commit()
        return True if mode == "serve" else dict(status="reconciled", receiptIdentity=rid, **fields)
    except Exception:
        db.rollback()
        raise


def receive(sock):
    peer = sock.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i"))
    require(struct.unpack("3i", peer)[1] == pwd.getpwnam("openxpki").pw_uid)
    sock.settimeout(4)
    with sock.makefile("rb") as stream:
        raw = stream.read(1025)
    request = json.loads(raw, object_pairs_hook=audit.unique)
    require(len(raw) <= 1024 and raw == audit.canonical(request) + b"\n")
    return request


def main():
    import pymysql
    deadline = time.monotonic() + 24
    mode, = sys.argv[1:]
    require(mode in ("describe", "reconcile", "serve"))
    if mode == "serve":
        with socket.fromfd(0, socket.AF_UNIX, socket.SOCK_STREAM) as sock:
            request = receive(sock)
    else:
        request = json.loads(sys.stdin.buffer.read(1025), object_pairs_hook=audit.unique)
    with closing(pymysql.connect(user="issuer-receipt", database="openxpki", unix_socket=SOCKET,
                                 cursorclass=pymysql.cursors.DictCursor, autocommit=False, local_infile=False,
                                 connect_timeout=3, read_timeout=5, write_timeout=5,
                                 init_command="SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED")) as db:
        policy = read_policy(HOME, db)
        result = process(db, HOME, policy, request, mode, deadline=deadline if mode == "serve" else None)
    print("confirmed" if mode == "serve" else audit.canonical(result).decode("ascii"), flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        # Never put private request, query, PEM, witness or credential content in a response or journal.
        print("Issuer receipt pending", file=sys.stderr)
        sys.exit(2)
