#!/usr/bin/env python3
"""Operator-controlled SSH issuance. Only the issuer may invoke this local program."""

import argparse
import base64
from contextlib import contextmanager, suppress
import hashlib
import http.client
import ipaddress
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
import ssl
import stat
import subprocess
import sys
import time
from urllib.parse import urlencode, urlsplit

import audit_receipt as audit
from ssh_crypto import MAX_TTL, normalize_key, sign_certificate, verify_device


CHALLENGE_SECONDS = 120
NAME = r"[a-z][a-z0-9-]{0,62}"
UID = r"[a-z][a-z0-9_-]{0,26}"
SUBJECT = r"[A-Za-z0-9-]{1,128}"
ALLOWED = {"ssh-issuer.enroll": "enrolled", "ssh-issuer.issue": "issued", "ssh-issuer.withdraw": "withdrawn"}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def encode(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False) + "\n").encode("ascii")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def unique(items):
    result = dict(items)
    require(len(items) == len(result), "duplicate field")
    return result


def read_private(path):
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and info.st_uid == os.geteuid()
            and info.st_mode & 0o077 == 0 and info.st_nlink == 1, "unsafe issuer file")
    return path.read_bytes()


def identifier(text, pattern=NAME):
    require(isinstance(text, str) and re.fullmatch(pattern, text), "invalid identifier")
    return text


def validate(policy):
    """The reviewed human_ssh input also drives the listener and client renderer."""
    issuer = policy["issuer"]
    require(re.fullmatch(r"https://[a-z0-9][a-z0-9.-]*(?::[0-9]{1,5})?/realms/[a-zA-Z0-9_-]+", issuer)
            and not issuer.lower().endswith("/master"), "unapproved realm")
    route = policy["human_ssh"]
    tier = route["audience"]
    require(tier in ("tier0", "tier1", "tier2") and ("jump" in route) == (tier != "tier2"),
            "wrong route")
    require(policy["client_id"] == "ssh-" + tier, "dedicated client required")
    ttl = policy["lifetime_seconds"]
    require(type(ttl) is int and 0 < ttl <= MAX_TTL, "invalid lifetime")
    network = ipaddress.IPv4Network(route["management_cidr"])
    require(any(network.subnet_of(ipaddress.IPv4Network(n)) for n in
                ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")), "private management network required")
    targets, addresses = set(), set()
    for entry in route["targets"] + ([route["jump"]] if "jump" in route else []):
        name = identifier(entry["name"])
        address = ipaddress.IPv4Address(entry["address"])
        require(str(address) == entry["address"] and address in network
                and address not in (network.network_address, network.broadcast_address)
                and name not in targets and address not in addresses, "ambiguous listener")
        targets.add(name)
        addresses.add(address)
    if "jump" in route:
        targets.remove(route["jump"]["name"])
    grants = {entry["uid"]: entry for entry in route["grants"]}
    require(len(grants) == len(route["grants"]) and set(grants) == set(policy["people"]),
            "one approval per ordinary user required")
    subjects, keys = set(), set()
    for uid, person in policy["people"].items():
        identifier(uid, UID)
        require(not uid.endswith("_adm") and uid not in {"root", "admin", "automation", "ansible", "nobody"},
                "ordinary account required")
        identifier(person["subject"], SUBJECT)
        identifier(person["device"], r"[a-z0-9][a-z0-9.-]{1,250}[a-z0-9]")
        identifier(person["review_id"], r"[A-Za-z0-9_-]{1,128}")
        require(person["tpm_verified"] is True and person["grant_verified"] is True
                and all(type(person[k]) is int for k in ("device_until", "grant_until")),
                "supervised hardware review and current owner grant required")
        key = normalize_key(person["public_key"])
        require(person["subject"] not in subjects and key not in keys, "shared subject or device key")
        subjects.add(person["subject"])
        keys.add(key)
        grant = grants[uid]
        address = ipaddress.IPv4Address(grant["workstation"])
        require(str(address) == grant["workstation"] and address not in addresses
                and not (address.is_loopback or address.is_multicast or address.is_unspecified)
                and isinstance(grant["targets"], list) and grant["targets"]
                and len(set(grant["targets"])) == len(grant["targets"])
                and set(grant["targets"]) <= targets, "invalid target or source")


def introspect(home, policy, token):
    """Only the fixed Keycloak realm receives the access token. Never follow redirects."""
    secret = read_private(home / "client.secret").decode("ascii").strip()
    require(secret and 0 < len(token) <= 32768 and not any(c.isspace() for c in token), "missing token")
    target = urlsplit(policy["issuer"])
    credentials = base64.b64encode((policy["client_id"] + ":" + secret).encode("ascii")).decode("ascii")
    conn = http.client.HTTPSConnection(target.hostname, target.port, timeout=8, context=ssl.create_default_context())
    try:
        conn.request("POST", target.path + "/protocol/openid-connect/token/introspect",
                     urlencode({"token": token, "token_type_hint": "access_token"}),
                     {"Authorization": "Basic " + credentials, "Content-Type": "application/x-www-form-urlencoded"})
        response = conn.getresponse()
        require(response.status == 200 and response.headers.get_content_type() == "application/json",
                "introspection unavailable")
        body = response.read(65537)
        require(len(body) <= 65536, "oversized introspection")
        return json.loads(body, object_pairs_hook=unique)
    finally:
        conn.close()


def session_limit(claims, policy, uid, person, now):
    client = policy["client_id"]
    audience = claims["aud"]
    require(claims["active"] is True and claims["iss"] == policy["issuer"]
            and claims["typ"] == "Bearer" and claims["azp"] == client
            and (audience == client or (isinstance(audience, list) and client in audience))
            and claims["sub"] == person["subject"] and claims["preferred_username"] == uid
            and isinstance(claims["sid"], str) and claims["sid"]
            and isinstance(claims["amr"], list) and "webauthn-passwordless" in claims["amr"],
            "wrong identity, client or authentication method")
    require(all(type(claims[k]) is int for k in ("iat", "auth_time", "exp"))
            and 0 < claims["auth_time"] <= claims["iat"] <= now < claims["exp"]
            and type(claims.get("nbf", 0)) is int and claims.get("nbf", 0) <= now, "inactive session")
    # Refreshing an access token cannot renew the underlying authentication window.
    limit = min(claims["auth_time"] + MAX_TTL, claims["exp"], person["device_until"], person["grant_until"])
    require(now < limit, "expired session, grant or hardware approval")
    return limit


def identity(home, policy):
    ca = normalize_key(read_private(home / "user-ca.pub").decode("ascii"))
    values = [policy["issuer"], policy["client_id"], ca]
    if "audit" in policy:
        audit.validate_profile(home, policy["audit"])
        values.append(audit.digest(audit.canonical(policy["audit"])))
    return digest(encode(values))


def selected(home, db, policy):
    require(db.execute("SELECT binding FROM authority").fetchall() == [(identity(home, policy),)],
            "changed authority, receipt profile or CA")
    return audit.selection(db, home, policy.get("audit"))


@contextmanager
def transaction(db):
    db.execute("BEGIN IMMEDIATE")
    with db:
        yield


def database(home, policy, initialize=False):
    path = home / "registry.db"
    if initialize:
        os.close(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
    info = path.lstat()
    require(stat.S_ISREG(info.st_mode) and info.st_uid == os.geteuid()
            and info.st_mode & 0o077 == 0 and info.st_nlink == 1, "unsafe registry")
    db = sqlite3.connect(path.as_uri() + "?mode=rw", uri=True, isolation_level=None)
    try:
        if initialize:
            db.executescript("""
                BEGIN IMMEDIATE;
                CREATE TABLE authority (binding TEXT NOT NULL);
                CREATE TABLE devices (key_id TEXT PRIMARY KEY, uid TEXT, binding TEXT, retired INTEGER DEFAULT 0);
                CREATE UNIQUE INDEX current_user ON devices(uid) WHERE retired=0;
                CREATE TABLE pending (nonce TEXT PRIMARY KEY, uid TEXT, challenge BLOB, context TEXT, created INTEGER);
                CREATE TABLE events (serial INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER, uid TEXT,
                                     key_id TEXT, operation TEXT, listener TEXT, expires INTEGER, outcome TEXT);
            """)
            db.execute("INSERT INTO authority VALUES (?)", (identity(home, policy),))
            audit.install(db, home, policy.get("audit"))
            if "audit" in policy:
                db.execute("""CREATE TABLE ssh_withdrawals (
                    key_id TEXT PRIMARY KEY NOT NULL, operation_id TEXT UNIQUE NOT NULL)""")
            require(load_policy(home) == policy, "policy changed during initialization")
            selected(home, db, policy)
            db.commit()
        else:
            selected(home, db, policy)
        return db
    except Exception:
        db.close()
        raise


def require_receipt(db, policy, key_id, serial=None):
    """The broker and issuer may use only an acknowledged enrollment and issuance."""
    if "audit" in policy:
        profile = policy["audit"]
        require(not db.execute("SELECT 1 FROM ssh_withdrawals WHERE key_id=?", (key_id,)).fetchone(),
                "withdrawn device")

        def verify(op, kind, state):
            require(state["key_id"] == key_id, "wrong device")
            owner_record(db, op, kind, state)

        require(audit.accepted(db, profile, "ssh-issuer.enroll", "enrolled", "key_id", key_id, verify),
                "enrollment receipt pending")
        if serial is not None:
            require(audit.accepted(db, profile, "ssh-issuer.issue", "issued", "target_serial", serial, verify),
                    "issuance receipt pending")


def binding(person, grant):
    # A new subject, workstation, source or hardware key needs independent enrollment.
    return digest(encode([person["subject"], person["device"], grant["workstation"],
                          normalize_key(person["public_key"])]))


def event(db, uid, key_id, operation, outcome, listener=None, expires=None):
    row = [int(time.time()), uid, key_id, operation, listener, expires, outcome]
    inserted = db.execute("INSERT INTO events(at,uid,key_id,operation,listener,expires,outcome) "
                          "VALUES(?,?,?,?,?,?,?)", row)
    require(inserted.rowcount == 1, "missing owner event")
    return [inserted.lastrowid, *row]


def owner_record(db, operation, kind, state):
    """Match immutable evidence. A subsequent withdrawal does not erase historical issuance."""
    key_id, uid = state["key_id"], state["uid"]
    device = db.execute("SELECT uid,binding,retired FROM devices WHERE key_id=?", (key_id,)).fetchone()
    require(device and device[:2] == (uid, state["binding"]) and device[2] in (0, 1), "changed device record")
    if kind == "ssh-issuer.withdraw":
        require(device[2] == 1 and db.execute("SELECT operation_id FROM ssh_withdrawals WHERE key_id=?",
                                              (key_id,)).fetchall() == [(operation,)], "withdrawal changed")
    for row in state["events"]:
        actual = db.execute("SELECT serial,at,uid,key_id,operation,listener,expires,outcome "
                            "FROM events WHERE serial=?", (row[0],)).fetchone()
        require(actual == tuple(row) and actual[2:5] == (uid, key_id, kind.split(".")[1]), "changed owner event")


def stage(db, policy, uid, key_id, expected, rows, **details):
    if "audit" not in policy:
        return None
    kind = "ssh-issuer." + rows[0][4]
    state = dict(uid=uid, key_id=key_id, binding=expected, events=rows, policy_hash=digest(encode(policy)), **details)
    operation = audit.stage(db, policy["audit"], kind, ALLOWED[kind], state)
    if kind == "ssh-issuer.withdraw":
        db.execute("INSERT INTO ssh_withdrawals VALUES(?,?)", (key_id, operation))
    owner_record(db, operation, kind, state)
    return operation


def withdraw(db, policy, uid, key_id):
    # A retry naming a retired key cannot select a newer device for the same login.
    if "audit" in policy:
        identifier(key_id, r"[a-f0-9]{64}")
        old = db.execute("""SELECT w.operation_id FROM ssh_withdrawals w JOIN devices d USING(key_id)
                            WHERE d.key_id=? AND d.uid=? AND d.retired=1""", (key_id, uid)).fetchone()
        if old:
            return identifier(old[0], r"[a-f0-9]{64}"), None
    row = db.execute("SELECT key_id,binding FROM devices WHERE uid=? AND retired=0", (uid,)).fetchone()
    require(key_id is None or row and key_id == row[0], "no matching device")
    db.execute("DELETE FROM pending WHERE uid=?", (uid,))
    op = None
    if row:
        changed = db.execute("UPDATE devices SET retired=1 WHERE uid=? AND key_id=? AND retired=0", (uid, row[0]))
        require(changed.rowcount == 1, "device not retired")
        record = event(db, uid, row[0], "withdraw", "retired")
        op = stage(db, policy, uid, row[0], row[1], [record])
    return op, {"status": "withdrawn"}


def reconcile(home, db, policy, operation, token=None, authorize=None):
    """A retry can confirm evidence, never recover or regenerate a certificate."""
    profile = policy["audit"]
    try:
        live = audit.obtain(db, home, profile, operation, ALLOWED)
        # Revalidate an original proof's session outside the write lock. Evidence
        # reconciliation after expiry requires no access token, proof or signer.
        claims = introspect(home, policy, token) if authorize else None
        with transaction(db):
            current(home, db, policy)
            result = audit.finish(db, home, profile, operation, ALLOWED, live,
                                  lambda kind, state: owner_record(db, operation, kind, state))
            if authorize:
                authorize(claims)
                live.check_current()
        return result
    except Exception as error:
        raise audit.Pending(operation) from error


def challenge(policy, args, person, grant, key, now, limit):
    route = policy["human_ssh"]
    issuing = args.purpose == "issue"
    require(args.target in grant["targets"] if issuing else args.target is None, "wrong target")
    return dict(version=1, purpose=args.purpose, uid=args.uid, subject=person["subject"],
                device=person["device"], issuer=policy["issuer"], audience=route["audience"], key=key,
                target=args.target, jump=route["jump"]["name"] if issuing and "jump" in route else None,
                nonce=secrets.token_hex(32), expires=min(now + CHALLENGE_SECONDS, limit))


def issue(home, db, policy, request, grant, key_id, expected, limit):
    # Never accept a caller-selected principal, extension, certificate path, address or validity.
    uid, target = request["uid"], request["target"]
    require(target in grant["targets"], "grant withdrawn")
    route = policy["human_ssh"]
    now = int(time.time())
    until = min(limit, now + policy["lifetime_seconds"])
    source = grant["workstation"]
    listeners = []
    if "jump" in route:
        listeners.append(("jump", route["jump"]["name"], source))
        source = route["jump"]["address"]
    listeners.append(("target", target, source))
    # Persist every serial before the first signature. A failed signer or outbox
    # write leaves the entire set reserved, with no partial issuance.
    with transaction(db):
        current(home, db, policy)
        active(db, policy, uid, key_id, expected)
        require(now <= int(time.time()) < min(until, request["expires"]), "expired before signing")
        rows = [event(db, uid, key_id, "issue", "reserved", name, until) for _, name, _ in listeners]
    result, serials = {}, {}
    for (role, name, address), row in zip(listeners, rows):
        serials[name] = row[0]
        result[name] = sign_certificate(str(home / "user-ca.pub"), request["key"], uid,
                                        route["audience"], role, name, address, serials[name], now, until)
    with transaction(db):
        current(home, db, policy)
        active(db, policy, uid, key_id, expected)
        require(now <= int(time.time()) < min(until, request["expires"]), "expired during signing")
        for row in rows:
            changed = db.execute("""UPDATE events SET outcome='issued' WHERE serial=? AND at=? AND uid=?
                                    AND key_id=? AND operation=? AND listener=? AND expires=? AND outcome=?""", row)
            require(changed.rowcount == 1, "changed serial")
            row[-1] = "issued"
        op = stage(db, policy, uid, key_id, expected, rows, target_serial=serials[target],
                   certificate_hashes={name: digest(cert.encode("ascii")) for name, cert in result.items()})
    return op, {"status": "issued", "certificates": result, "serials": serials, "expires": until}


def current(home, db, policy):
    require(load_policy(home) == policy, "policy changed")
    selected(home, db, policy)


def active(db, policy, uid, key_id, expected, serial=None):
    enrolled = db.execute("SELECT uid,binding,retired FROM devices WHERE key_id=?", (key_id,)).fetchone()
    require(enrolled == (uid, expected, 0), "unbound or retired device")
    require_receipt(db, policy, key_id, serial)


def eligible(db, policy, uid, key_id, expected, purpose):
    if purpose == "issue":
        active(db, policy, uid, key_id, expected)
    else:
        require(purpose == "enroll" and not db.execute(
            "SELECT 1 FROM devices WHERE key_id=? OR (uid=? AND retired=0)", (key_id, uid)).fetchone(),
            "retired key or previous device still active")


def load_policy(home):
    return json.loads(read_private(home / "policy.json"), object_pairs_hook=unique)


def proof_context(policy, claims, token):
    return digest(encode([policy, claims["sid"], claims["auth_time"], digest(token.encode("ascii"))]))


def decide(home, db, policy, args, token):
    if args.action == "withdraw":
        with transaction(db):
            current(home, db, policy)
            op, result = withdraw(db, policy, identifier(args.uid, UID), getattr(args, "key_id", None))
        if op:
            evidence = reconcile(home, db, policy, op)
            return result or evidence
        return result

    if args.action == "complete":
        nonce = identifier(args.nonce, r"[a-f0-9]{64}")
        # A failed proof, remote query or later owner commit cannot restore the challenge.
        with transaction(db):
            row = db.execute("SELECT uid,challenge,context,created FROM pending WHERE nonce=?", (nonce,)).fetchone()
            require(row, "unknown or consumed challenge")
            uid, message, context, created = row
            require(db.execute("DELETE FROM pending WHERE nonce=?", (nonce,)).rowcount == 1, "proof not consumed")
        request = json.loads(message, object_pairs_hook=unique)
        require(created <= int(time.time()) < request["expires"] <= created + CHALLENGE_SECONDS, "stale proof")
    else:
        uid = identifier(args.uid, UID)
    validate(policy)
    person = policy["people"][uid]
    grant = next(g for g in policy["human_ssh"]["grants"] if g["uid"] == uid)
    key = normalize_key(person["public_key"])
    require(key != normalize_key(read_private(home / "user-ca.pub").decode("ascii")), "CA used as device")
    key_id = digest(key.encode("ascii"))
    expected = binding(person, grant)
    purpose = request["purpose"] if args.action == "complete" else args.purpose
    eligible(db, policy, uid, key_id, expected, purpose)
    if args.action == "complete":
        require(request["key"] == key and request["uid"] == uid and request["nonce"] == nonce, "wrong proof")
        require(args.signature.is_absolute(), "absolute signature path required")
        with os.fdopen(os.open(args.signature, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as stream:
            require(stat.S_ISREG(os.fstat(stream.fileno()).st_mode), "regular signature file required")
            signature = stream.read(8193)
        require(0 < len(signature) <= 8192, "invalid proof")
        verify_device(key, message, signature)
    claims = introspect(home, policy, token)
    now = int(time.time())
    limit = session_limit(claims, policy, uid, person, now)
    proof = proof_context(policy, claims, token)
    if args.action == "challenge":
        with transaction(db):
            current(home, db, policy)
            eligible(db, policy, uid, key_id, expected, purpose)
            request = challenge(policy, args, person, grant, key, now, limit)
            db.execute("DELETE FROM pending WHERE created <= ?", (now - CHALLENGE_SECONDS,))
            db.execute("INSERT INTO pending VALUES (?,?,?,?,?)", (request["nonce"], uid, encode(request), proof, now))
        return request
    require(now < request["expires"] and context == proof, "changed or expired proof context")
    if purpose == "enroll":
        with transaction(db):
            current(home, db, policy)
            eligible(db, policy, uid, key_id, expected, purpose)
            require(now <= int(time.time()) < min(limit, request["expires"]), "expired enrollment")
            db.execute("INSERT INTO devices(key_id,uid,binding) VALUES (?,?,?)", (key_id, uid, expected))
            row = event(db, uid, key_id, "enroll", "accepted")
            op = stage(db, policy, uid, key_id, expected, [row])
        result = {"status": "enrolled"}
    else:
        op, result = issue(home, db, policy, request, grant, key_id, expected, limit)

    if op:
        def authorize(fresh):
            serial = result["serials"][request["target"]] if purpose == "issue" else None
            active(db, policy, uid, key_id, expected, serial)
            checked = int(time.time())
            expires = session_limit(fresh, policy, uid, person, checked)
            require(now <= checked < min(request["expires"], limit) and proof == proof_context(policy, fresh, token),
                    "authorization expired during confirmation")
            if purpose == "issue":
                require(checked < result["expires"] <= expires, "certificate no longer valid")

        reconcile(home, db, policy, op, token, authorize)
    return result


def execute(args, token=""):
    home = args.home
    info = home.lstat()
    require(home.is_absolute() and home.resolve() == home and stat.S_ISDIR(info.st_mode)
            and info.st_uid == os.geteuid() and info.st_mode & 0o077 == 0, "private issuer directory required")
    policy = load_policy(home)
    if args.action in ("init", "review"):
        validate(policy)
        if "audit" in policy:
            audit.validate_profile(home, policy["audit"])
        if args.action == "review":
            return {"status": "reviewed"}
    db = database(home, policy, args.action == "init")
    try:
        if args.action == "init":
            return {"status": "initialized"}
        if args.action in ("describe", "reconcile"):
            operation = identifier(args.operation_id, r"[0-9a-f]{64}")
            description = audit.describe(db, policy["audit"], operation, ALLOWED)
            if args.action == "describe":
                return description
            return reconcile(home, db, policy, operation)
        try:
            return decide(home, db, policy, args, token)
        except audit.Pending:
            raise
        except Exception:
            with transaction(db):
                event(db, getattr(args, "uid", None), None, args.action, "refused")
            raise
    finally:
        db.close()


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--home", required=True, type=Path)
    commands = parser.add_subparsers(dest="action", required=True)
    for name in ("init", "review"):
        commands.add_parser(name)
    start = commands.add_parser("challenge")
    start.add_argument("--uid", required=True)
    start.add_argument("--purpose", required=True, choices=["enroll", "issue"])
    start.add_argument("--target")
    finish = commands.add_parser("complete")
    finish.add_argument("--nonce", required=True)
    finish.add_argument("--signature", type=Path, required=True)
    retire = commands.add_parser("withdraw", allow_abbrev=False)
    retire.add_argument("--uid", required=True)
    retire.add_argument("--key-id", help="Enrolled normalized device key SHA-256, required with audited policy")
    for action in ("describe", "reconcile"):
        commands.add_parser(action, allow_abbrev=False).add_argument("--operation-id", required=True)
    args = parser.parse_args()
    outcome = "refused"
    try:
        token = ""
        if args.action in ("challenge", "complete"):
            require(not sys.stdin.isatty(), "use protected token input")
            token = sys.stdin.buffer.read(32770).decode("ascii").removesuffix("\n")
        result = execute(args, token)
        outcome = "pending" if args.action == "challenge" else result.get("status")
        sys.stdout.buffer.write(encode(result))
    except audit.Pending as pending:
        outcome = None
        sys.stderr.buffer.write(encode(dict(status="pending", **pending.identities)))
        return 2
    except (ValueError, KeyError, TypeError, RuntimeError, OSError, sqlite3.Error,
            http.client.HTTPException, StopIteration, OverflowError):
        print("Issuer refused the operation. Check protected policy, session, device and registry.", file=sys.stderr)
        return 1
    finally:
        if args.action in ("challenge", "complete", "withdraw") and outcome not in (None, "reconciled"):
            with suppress(OSError, subprocess.SubprocessError):
                helper = Path("/usr/local/libexec/homelab/identity_event.py")
                for component in (*reversed(helper.parents), helper):
                    info = component.lstat()
                    kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                    if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                        raise PermissionError("Untrusted event adapter")
                subprocess.run([str(helper),
                                "ssh-issuer", args.action, outcome],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               env={}, timeout=1, check=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
