"""Verify the owner commit and obtain its independent, live Tier 0 acknowledgment."""
import base64
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import ssl
import stat
import time
from urllib.parse import urlsplit


def require(condition):
    if not condition:
        raise ValueError("Unqualified audit receipt")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def identity(value):
    return isinstance(value, str) and re.fullmatch("[a-f0-9]{64}", value) is not None


def canonical(value):
    return json.dumps(value, separators=(",", ":"), sort_keys=True, allow_nan=False).encode("ascii")


def unique(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs))
    return obj


def terminal(operation_id, event_id, kind, decision, outcome_id):
    require(all(identity(v) for v in (operation_id, event_id, outcome_id)))
    require(re.fullmatch(r"[a-z][a-z0-9-]{0,62}\.[a-z][a-z0-9-]{0,62}", kind)
            and re.fullmatch("[a-z][a-z0-9-]{0,62}", decision))
    return canonical(dict(version=1, status="committed", kind=kind, decision=decision,
                          operationIdentity=operation_id, eventIdentity=event_id, outcomeIdentity=outcome_id))


def private(path, directory=False):
    st = path.lstat()
    require(path.is_absolute() and path.resolve() == path and st.st_uid == os.geteuid()
            and not st.st_mode & 0o077 and (stat.S_ISDIR(st.st_mode) if directory else
                                          stat.S_ISREG(st.st_mode) and st.st_nlink == 1 and st.st_size <= 65536))
    return path


def validate_profile(home, profile):
    private(Path(home), True)
    validate_fields(profile)


def validate_fields(profile):
    """Validate the public selection independently of private runtime custody."""
    require(isinstance(profile, dict) and set(profile) - {"witnessWaitSeconds"} == {
        "classification", "producer", "scope", "endpoints", "stateStore",
        "qualificationKeySHA256", "authorityCAsha256"})
    require(profile["classification"] == "audit-required"
            and all(re.fullmatch("[a-z0-9][a-z0-9-]{0,62}", profile[k]) for k in ("producer", "scope", "stateStore"))
            and identity(profile["qualificationKeySHA256"]) and identity(profile["authorityCAsha256"]))
    wait = profile.get("witnessWaitSeconds", 0)
    require(type(wait) is int and 0 <= wait <= 120)
    urls = profile["endpoints"]
    require(isinstance(urls, list) and 2 <= len(urls) <= 16)
    for url in urls:
        require(re.fullmatch(r"https://[a-z0-9][a-z0-9.-]*:[1-9][0-9]{0,4}", url)
                and urlsplit(url).port is not None)
    require(len({urlsplit(url).hostname for url in urls}) == len(urls))


def qualification(root, profile, expected):
    """An independent reviewer attests to the exact commit and its storage boundary."""
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

    public = private(root / "qualification.pem").read_bytes()
    require(digest(public) == profile["qualificationKeySHA256"])
    key = serialization.load_pem_public_key(public)
    require(isinstance(key, Ed25519PublicKey))
    path = root / (expected["operationIdentity"] + ".json")
    signed = json.loads(private(path).read_bytes(), object_pairs_hook=unique)
    require(set(signed) == {"claim", "signature"})
    claim = signed["claim"]
    key.verify(base64.b64decode(signed["signature"], validate=True),
               b"homelab-control-qualification-v1\n" + canonical(claim))
    assertions = {**expected, "profileSHA256": digest(canonical(profile)), "stateStore": profile["stateStore"],
                  "operationDurable": True, "outboxDurable": True, "writerFenced": True,
                  "oneHostLossQualified": True, "degradedWritesQualified": True,
                  "independentIntakeQualified": True, "noBypassVerified": True}
    require(set(claim) == set(assertions) | {"evidenceSHA256", "issuedAt", "expiresAt"}
            and all(type(claim[k]) is type(v) and claim[k] == v for k, v in assertions.items())
            and identity(claim["evidenceSHA256"])
            and type(claim["issuedAt"]) is int and type(claim["expiresAt"]) is int
            and 0 < claim["issuedAt"] <= time.time() < claim["expiresAt"])
    return signed


class VerifiedReceipt(dict):
    """Keep the live witness check local. Only the six receipt fields are serialized."""

    def __init__(self, receipt, root, profile, expected, witness):
        super().__init__(receipt)
        self._inputs = root, profile, expected
        self._witness = witness

    def check_current(self):
        require(qualification(*self._inputs) == self._witness)

    @property
    def evidence_sha256(self):
        """Bind owner-specific evidence to the exact independently signed witness."""
        return self._witness["claim"]["evidenceSHA256"]


def read_reply(response):
    require(response.status == 200 and response.headers.get_all("Content-Type") == ["application/json"])
    size = response.getheader("Content-Length", "")
    require(re.fullmatch("[1-9][0-9]{0,3}", size) and int(size) <= 4096
            and "Transfer-Encoding" not in response.headers and "Content-Encoding" not in response.headers)
    raw = response.read(int(size))
    require(len(raw) == int(size))
    return json.loads(raw, object_pairs_hook=unique)


def await_witness(root, profile, expected):
    """Allow an independent observer to publish the proof after seeing the commit."""
    deadline = time.monotonic() + profile.get("witnessWaitSeconds", 0)
    path = root / (expected["operationIdentity"] + ".json")
    while True:
        try:
            path.lstat()
            break
        except FileNotFoundError:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise
            time.sleep(min(remaining, 0.1))
    # Never wait through an invalid, stale or conflicting proof.
    return qualification(root, profile, expected)


def confirm(home, profile, operation_id, event, evidence_digest=None):
    """A stored JSON receipt is a correlation handle. Reconcile online before success."""
    validate_profile(home, profile)
    root = private(Path(home) / "audit", True)
    obj = json.loads(event, object_pairs_hook=unique)
    require(event == terminal(operation_id, obj["eventIdentity"], obj["kind"], obj["decision"], obj["outcomeIdentity"]))
    expected = dict(operationIdentity=operation_id, eventIdentity=obj["eventIdentity"],
                    contentIdentity=digest(event), authenticatedProducerIdentity=profile["producer"],
                    receiverScopeIdentity=profile["scope"])
    witness = await_witness(root, profile, expected)
    if evidence_digest is not None:
        require(evidence_digest() == witness["claim"]["evidenceSHA256"])
    ca = private(root / "authority-ca.pem").read_bytes()
    require(digest(ca) == profile["authorityCAsha256"])
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    ctx.hostname_checks_common_name = False
    ctx.load_verify_locations(cadata=ca.decode("ascii"))
    ctx.load_cert_chain(private(root / "client.pem"), private(root / "client.key"), password=lambda: b"")
    payload = canonical({**expected, "terminal": base64.b64encode(event).decode("ascii")})
    for url in profile["endpoints"]:
        peer = urlsplit(url)
        conn = http.client.HTTPSConnection(peer.hostname, peer.port, context=ctx, timeout=20)
        try:
            conn.request("POST", "/v1/receipts", payload, {"Content-Type": "application/json"})
            response = conn.getresponse()
            if response.status == 503:
                continue
            receipt = read_reply(response)
        except (OSError, http.client.HTTPException):
            continue
        finally:
            conn.close()
        require(isinstance(receipt, dict) and identity(receipt.get("receiptIdentity"))
                and receipt == {**expected, "receiptIdentity": receipt["receiptIdentity"]})
        verified = VerifiedReceipt(receipt, root, profile, expected, witness)
        verified.check_current()
        return verified
    raise TimeoutError("Receipt pending")


class Pending(Exception):
    """The owner committed a write but cannot yet report its confirmed outcome."""

    def __init__(self, operation):
        super().__init__("Audit receipt pending")
        self.identities = {"operationIdentity": operation}


def install(db, home, profile):
    """Called only in the owner's fresh-registry transaction."""
    if profile is None:
        return
    require(db.in_transaction)
    validate_profile(home, profile)
    db.execute("CREATE TABLE audit_selection (profile_hash TEXT PRIMARY KEY NOT NULL)")
    db.execute("INSERT INTO audit_selection VALUES (?)", (digest(canonical(profile)),))
    db.execute("""CREATE TABLE audit_outbox (
        operation_id TEXT PRIMARY KEY NOT NULL, event_id TEXT UNIQUE NOT NULL,
        kind TEXT NOT NULL, decision TEXT NOT NULL, state BLOB NOT NULL,
        terminal BLOB NOT NULL, receipt_id TEXT UNIQUE, receipt BLOB,
        CHECK ((receipt_id IS NULL) = (receipt IS NULL)))""")
    selection(db, home, profile)


def selection(db, home, profile):
    tables = db.execute("SELECT name FROM sqlite_master WHERE type='table' "
                        "AND name IN ('audit_selection','audit_outbox')").fetchall()
    if profile is None:
        require(not tables)
        return None
    validate_profile(home, profile)
    require(len(tables) == 2 and db.execute("SELECT profile_hash FROM audit_selection").fetchall()
            == [(digest(canonical(profile)),)])
    return profile


def _terminal(profile, operation, event, kind, decision, state):
    require(isinstance(state, dict) and state and operation != event)
    outcome = digest(canonical([profile, operation, event, kind, decision, state]))
    return terminal(operation, event, kind, decision, outcome)


def _entry(db, profile, operation, allowed):
    require(identity(operation) and profile is not None)
    rows = db.execute("SELECT event_id,kind,decision,state,terminal,receipt_id,receipt "
                      "FROM audit_outbox WHERE operation_id=?", (operation,)).fetchall()
    require(len(rows) == 1)
    event, kind, decision, raw, body, rid, saved = rows[0]
    state = json.loads(raw, object_pairs_hook=unique)
    require(kind in allowed and decision == allowed[kind] and canonical(state) == raw
            and body == _terminal(profile, operation, event, kind, decision, state))
    expected = dict(operationIdentity=operation, eventIdentity=event, contentIdentity=digest(body),
                    authenticatedProducerIdentity=profile["producer"], receiverScopeIdentity=profile["scope"])
    require((rid is None and saved is None)
            or (identity(rid) and saved == canonical(dict(expected, receiptIdentity=rid))))
    return kind, state, body, expected, rid


def stage(db, profile, kind, decision, state):
    """Commit this row with the owner's durable change. Never include a bearer credential."""
    require(db.in_transaction and db.execute("SELECT profile_hash FROM audit_selection").fetchall()
            == [(digest(canonical(profile)),)])
    operation, event = os.urandom(32).hex(), os.urandom(32).hex()
    body = _terminal(profile, operation, event, kind, decision, state)
    db.execute("INSERT INTO audit_outbox(operation_id,event_id,kind,decision,state,terminal) "
               "VALUES(?,?,?,?,?,?)", (operation, event, kind, decision, canonical(state), body))
    _, _, stored, _, rid = _entry(db, profile, operation, {kind: decision})
    require(stored == body and rid is None)
    return operation


def describe(db, profile, operation, allowed):
    """Return correlation fields only, for the independent reviewer's private lookup."""
    return _entry(db, profile, operation, allowed)[3]


def obtain(db, home, profile, operation, allowed):
    """No write lock or uncommitted outcome may cross the network boundary."""
    require(not db.in_transaction)
    selection(db, home, profile)
    _, _, body, _, _ = _entry(db, profile, operation, allowed)
    try:
        return confirm(home, profile, operation, body)
    except Exception as error:
        raise Pending(operation) from error


def finish(db, home, profile, operation, allowed, live, verify):
    """The caller owns the transaction and rechecks the affected owner record under lock."""
    require(db.in_transaction)
    selection(db, home, profile)
    kind, state, _, expected, previous = _entry(db, profile, operation, allowed)
    rid = live.get("receiptIdentity")
    require(identity(rid) and live == dict(expected, receiptIdentity=rid) and previous in (None, rid))
    if previous is None:
        db.execute("UPDATE audit_outbox SET receipt_id=?, receipt=? "
                   "WHERE operation_id=? AND receipt_id IS NULL", (rid, canonical(live), operation))
    require(_entry(db, profile, operation, allowed)[3:] == (expected, rid))
    require(verify(kind, state) is not False)
    live.check_current()
    return dict(status="reconciled", operationIdentity=operation, eventIdentity=expected["eventIdentity"],
                contentIdentity=expected["contentIdentity"], receiptIdentity=rid)


def accepted(db, profile, kind, decision, field, value, verify=None):
    """Require one original accepted record before its enrollment or serial can be used."""
    matches = []
    for (op,) in db.execute("SELECT operation_id FROM audit_outbox WHERE kind=?", (kind,)):
        _, state, _, _, rid = _entry(db, profile, op, {kind: decision})
        if field in state and type(state[field]) is type(value) and state[field] == value:
            if rid and verify is not None:
                require(verify(op, kind, state) is not False)
            matches.append(rid)
    return len(matches) == 1 and matches[0] is not None
