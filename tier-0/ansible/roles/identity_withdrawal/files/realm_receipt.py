"""Transactional realm withdrawals. Keep private subjects, targets and tokens off the receipt wire."""
import json
import os
from pathlib import Path
import re
import sys

# The isolated controller CLI loads only the installed sibling client.
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "audit_receipt" / "files"))
import audit_receipt as audit
from audit_receipt import canonical, digest, require

KIND = "keycloak.withdraw"
ROUTES = {"session": "logout", "credential": "credential-removal", "disable": "disable-user"}


def selection(authority):
    config = authority["audit"]
    require(set(config) == {"realm_id", "app_role", "profile", "database"})
    db = config["database"]
    require(set(db) == {"host", "user", "ca_sha256"}
            and re.fullmatch(r"[a-z0-9][a-z0-9.-]{0,252}", db["host"])
            and re.fullmatch(r"[A-Za-z0-9_-]{1,128}", config["realm_id"])
            and all(re.fullmatch(r"[a-z][a-z0-9_]{0,62}", name) for name in (db["user"], config["app_role"]))
            and db["user"] != config["app_role"] and audit.identity(db["ca_sha256"]))
    audit.validate_fields(config["profile"])
    require(config["profile"]["producer"] == "realm")
    return digest(canonical([authority["issuer"], authority["keycloak_passwordless_federation_id"], config]))


def connect(home, authority):
    import psycopg
    selection(authority)
    settings = authority["audit"]["database"]
    root = audit.private(home / "database", True)
    ca, cert, key = [audit.private(root / name) for name in ("ca.pem", "client.pem", "client.key")]
    require(digest(ca.read_bytes()) == settings["ca_sha256"])
    require(not any(k.startswith("PG") for k in os.environ))
    return psycopg.connect(host=settings["host"], port=5432, dbname="keycloak", user=settings["user"],
                           connect_timeout=5, sslmode="verify-full", gssencmode="disable", sslrootcert=str(ca),
                           sslcert=str(cert), sslkey=str(key), target_session_attrs="read-write",
                           options="-c search_path=pg_catalog -c statement_timeout=5000 -c lock_timeout=3000",
                           autocommit=True)


def policy(db, authority):
    config = authority["audit"]
    expected = (config["realm_id"], authority["issuer"].rsplit("/", 1)[1],
                authority["keycloak_passwordless_federation_id"], selection(authority),
                config["app_role"], config["database"]["user"])
    require(db.autocommit and db.execute(
        "SELECT realm_id,realm_name,federation_id,profile_hash,app_role::text,current_user::text "
        "FROM homelab.policy WHERE singleton").fetchall() == [expected])
    return expected[3]


def effects(request):
    if request["credential_id"]:
        yield "credential", request["credential_id"]
    for session in request["session_ids"]:
        yield "session", session
    if request["disable_user"]:
        yield "disable", request["subject"]


def case_id(inputs, review):
    require(audit.identity(review))
    return digest(canonical([review, *map(digest, inputs)]))


def reserve(db, authority, request, case, sessions):
    """Register every approved selector before the first API call. Never replay a batch."""
    with db.transaction():
        policy(db, authority)
        for effect, target in effects(request):
            start = None
            if effect == "session":
                require(sessions[target] > 0 and sessions[target] % 1000 == 0)
                start = sessions[target] // 1000
            operation = digest(canonical([case, effect, target]))
            db.execute("INSERT INTO homelab.intent "
                       "(operation_id,case_hash,subject,uid,effect,target,started,expires) "
                       "VALUES (%s,%s,%s,%s,%s,%s,%s,%s)",
                       (operation, case, request["subject"], request["uid"], effect,
                        target, start, request["expires"]))


def original(db, authority, request, case, effect, target, lock=False):
    pin = policy(db, authority)
    operation = digest(canonical([case, effect, target]))
    row = db.execute(
        "SELECT i.case_hash,i.subject,i.uid,i.effect,i.target,i.started,i.expires,"
        "o.event_id,o.recorded_at,o.receipt_id,o.receipt,homelab.effect_current(i.operation_id) "
        "FROM homelab.intent i JOIN homelab.outbox o USING(operation_id) WHERE i.operation_id=%s"
        + (" FOR UPDATE OF o" if lock else ""), (operation,)).fetchone()
    require(row and row[:5] == (case, request["subject"], request["uid"], effect, target)
            and row[6] == request["expires"] and row[-1] is True)
    event, timestamp, prior, receipt = row[7:11]
    require(event != operation and 0 < timestamp <= request["expires"])
    outcome = digest(canonical([pin, list(row[:9]), request["departure"]]))
    terminal = audit.terminal(operation, event, KIND, "withdrawn", outcome)
    fields = dict(operationIdentity=operation, eventIdentity=event, contentIdentity=digest(terminal),
                  authenticatedProducerIdentity="realm", receiverScopeIdentity=authority["audit"]["profile"]["scope"])
    require((prior is None and receipt is None) or (audit.identity(prior) and
            receipt == canonical(dict(fields, receiptIdentity=prior)).decode("ascii")))
    return fields, terminal, prior


def attribution(home, fields, route):
    # Expiry also removes session rows. Require independent attribution to the
    # authorized admin action, bound to this exact operation by the signed witness.
    path = home / "audit" / (fields["operationIdentity"] + ".evidence.json")
    evidence = json.loads(audit.private(path).read_bytes(), object_pairs_hook=audit.unique)
    for name in ("adminEventSHA256", "ownerEvidenceSHA256"):
        require(audit.identity(evidence[name]))
    required = dict(fields, route=route, actorApproved=True, effectAttributed=True, denialVerified=True,
                    unrelatedPreserved=True, adminEventSHA256=evidence["adminEventSHA256"],
                    ownerEvidenceSHA256=evidence["ownerEvidenceSHA256"])
    require(canonical(required) == canonical(evidence))
    return digest(canonical(evidence))


def confirm_effect(db, home, authority, request, case, effect, target, current, describe):
    fields, terminal, _ = original(db, authority, request, case, effect, target)
    if describe:
        return fields
    operation = fields["operationIdentity"]
    live = audit.confirm(home, authority["audit"]["profile"], operation, terminal,
                         lambda: attribution(home, fields, ROUTES[effect]))
    rid = live["receiptIdentity"]
    require(audit.identity(rid) and live == dict(fields, receiptIdentity=rid))
    with db.transaction():
        again, body, previous = original(db, authority, request, case, effect, target, lock=True)
        require(again == fields and body == terminal and previous in (None, rid))
        require(attribution(home, fields, ROUTES[effect]) == live.evidence_sha256)
        if previous is None:
            require(db.execute("UPDATE homelab.outbox SET receipt_id=%s,receipt=%s "
                               "WHERE operation_id=%s AND receipt_id IS NULL",
                               (rid, canonical(live).decode("ascii"), operation)).rowcount == 1)
        require(original(db, authority, request, case, effect, target) == (fields, terminal, rid))
        current()
        live.check_current()
    return live


def collect(db, home, authority, request, case, current, mode, check_inventory):
    """Recover every observed effect independently. Unobserved effects keep the batch open."""
    results = []
    confirmed = []
    for effect, target in effects(request):
        try:
            fields = confirm_effect(db, home, authority, request, case, effect, target, current, mode == "describe")
            results.append(dict(route=ROUTES[effect], **fields))
            if mode != "describe":
                confirmed.append((effect, target, fields))
        except Exception:
            # Never include SQL, the session identifier or credentials in CLI output.
            results.append(dict(route=ROUTES[effect], status="pending"))
    require(results)
    complete = len(confirmed) == len(results)
    if complete:
        # A later network wait can outlive an earlier witness or a denial.
        # Perform network readback before rechecking the entire local batch.
        check_inventory()
        for effect, target, live in confirmed:
            fields, _, rid = original(db, authority, request, case, effect, target)
            require(live == dict(fields, receiptIdentity=rid))
            require(attribution(home, fields, ROUTES[effect]) == live.evidence_sha256)
            live.check_current()
    current()
    status = "pending"
    if complete:
        status = "verified" if mode == "apply" else "reconciled"
    elif mode == "describe" and all("status" not in row for row in results):
        status = "described"
    return dict(effects=results, status=status)
