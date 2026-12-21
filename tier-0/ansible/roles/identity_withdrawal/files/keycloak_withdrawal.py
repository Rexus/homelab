#!/usr/bin/env python3
"""Review or withdraw a named person's Keycloak registration and online sessions.

Run only under the independent issuer operator's account. A successful readback
cannot establish consumer logout, offline access removal or directory disablement.
"""

import argparse
from contextlib import closing, suppress
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import ssl
import stat
import subprocess
import sys
import time
from urllib.parse import urlsplit


PASSWORDLESS = "webauthn-passwordless"
LIMIT = 1048576


def require(condition):
    if not condition:
        raise ValueError("Withdrawal check failed")


def unique(pairs):
    result = dict(pairs)
    require(len(pairs) == len(result))
    return result


def parse(data):
    require(len(data) <= LIMIT)
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique)


def private_inputs(home):
    info = home.lstat()
    require(home.is_absolute() and home.resolve() == home and stat.S_ISDIR(info.st_mode)
            and info.st_uid == os.geteuid() and stat.S_IMODE(info.st_mode) == 0o700)
    inputs = []
    for name in ("authority.json", "withdrawal.json", "ca.pem"):
        fd = os.open(home / name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        with os.fdopen(fd, "rb") as stream:
            info = os.fstat(fd)
            require(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and info.st_uid == os.geteuid()
                    and stat.S_IMODE(info.st_mode) == 0o600 and 0 < info.st_size <= LIMIT)
            inputs.append(stream.read(LIMIT + 1))
    return inputs


def identifier(value, pattern=r"[a-zA-Z0-9_-]{1,128}"):
    require(isinstance(value, str) and re.fullmatch(pattern, value))
    return value


def validate(authority, request, recovery=False):
    audited = "audit" in authority
    require(set(authority) - {"audit"} == {"issuer", "keycloak_passwordless_users", "keycloak_passwordless_federation_id"})
    require(set(request) == {"case_id", "issuer", "uid", "subject", "credential_id",
                             "session_ids", "departure", "expires"} | ({"disable_user"} if audited else set()))
    identifier(request["case_id"])
    issuer = identifier(authority["issuer"], r"https://[a-z0-9][a-z0-9.-]*(?::[1-9][0-9]{0,4})?/realms/[a-zA-Z0-9_-]+")
    require(issuer == request["issuer"] and not issuer.lower().endswith("/master"))
    identifier(authority["keycloak_passwordless_federation_id"])
    people = authority["keycloak_passwordless_users"]
    require(isinstance(people, list) and people)
    uids, subjects, registrations = set(), set(), set()
    for person in people:
        require(set(person) == {"uid", "id", "primary", "spare"})
        uid = identifier(person["uid"], r"[a-z][a-z0-9_-]{0,26}")
        require(uid not in {"root", "admin", "automation", "ansible", "nobody"} and not uid.endswith("_adm"))
        require(uid not in uids and identifier(person["id"]) not in subjects)
        uids.add(uid)
        subjects.add(person["id"])
        for field in ("primary", "spare"):
            require(identifier(person[field]) not in registrations)
            registrations.add(person[field])
    require(request["uid"] in uids)
    selected = next(p for p in people if p["uid"] == request["uid"])
    require(request["subject"] == selected["id"])
    credential = request["credential_id"]
    require(credential is None or credential in (selected["primary"], selected["spare"]))
    sessions = request["session_ids"]
    require(isinstance(sessions, list) and len({identifier(s) for s in sessions}) == len(sessions))
    disable = request.get("disable_user", False)
    require(type(disable) is bool and (not disable or request["departure"]))
    require(type(request["departure"]) is bool and (sessions or credential or disable))
    require(type(request["expires"]) is int and (recovery or time.time() < request["expires"]))
    require(not recovery or audited)


class Keycloak:
    def __init__(self, authority, request, ca, token):
        self.issuer = urlsplit(authority["issuer"])
        self.api = "/admin" + self.issuer.path
        self.user = self.api + "/users/" + request["subject"]
        self.federation = authority["keycloak_passwordless_federation_id"]
        self.context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        self.context.load_verify_locations(cadata=ca.decode("ascii"))
        self.token = token

    def call(self, method, path, *, authenticated=True):
        conn = http.client.HTTPSConnection(self.issuer.hostname, self.issuer.port, context=self.context, timeout=8)
        try:
            headers = {"Accept": "application/json", "Cache-Control": "no-store"}
            if authenticated:
                headers["Authorization"] = "Bearer " + self.token
            body = None
            if method == "PUT":
                require(path == self.user)
                headers["Content-Type"] = "application/json"
                body = b'{"enabled":false}'
            conn.request(method, path, body=body, headers=headers)
            response = conn.getresponse()
            if method == "GET":
                require(response.status == 200 and response.headers.get_content_type() == "application/json")
                return parse(response.read(LIMIT + 1))
            require(response.status == 204)
        finally:
            conn.close()

    def inventory(self, request):
        discovery = self.call("GET", self.issuer.path + "/.well-known/openid-configuration", authenticated=False)
        require(discovery["issuer"] == request["issuer"])
        profile = self.call("GET", self.user)
        require(profile["id"] == request["subject"] and profile["username"] == request["uid"]
                and profile["federationLink"] == self.federation)
        self.enabled = profile.get("enabled")
        require("disable_user" not in request or type(self.enabled) is bool)
        credentials, sessions = {}, {}
        registrations = self.call("GET", self.user + "/credentials")
        online = self.call("GET", self.user + "/sessions")
        require(isinstance(registrations, list) and isinstance(online, list))
        for record in registrations:
            key = identifier(record["id"])
            require(key not in credentials)
            credentials[key] = identifier(record["type"])
        for record in online:
            key = identifier(record["id"])
            require(key not in sessions and record["userId"] == profile["id"]
                    and record["username"] == profile["username"] and type(record["start"]) is int)
            sessions[key] = record["start"]
        return credentials, sessions


def run(home, approval, token, mode="apply"):
    inputs = private_inputs(home)
    authority, request = map(parse, inputs[:2])
    recovery = mode in ("describe", "reconcile")
    validate(authority, request, recovery)
    audited = "audit" in authority
    if audited:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import realm_receipt as receipts
        selection = receipts.selection(authority)

    def current():
        require(private_inputs(home) == inputs and (recovery or time.time() < request["expires"]))

    client = Keycloak(authority, request, inputs[2], token)
    selected = request["session_ids"]
    credential = request["credential_id"]
    disable = request.get("disable_user", False)
    if recovery:
        case = receipts.case_id(inputs, approval)
        def verify_denial():
            credentials, sessions = client.inventory(request)
            require(credential not in credentials and not set(selected).intersection(sessions)
                    and (not request["departure"] or not sessions) and (not disable or not client.enabled))
        with closing(receipts.connect(home, authority)) as db:
            return receipts.collect(db, home, authority, request, case, current, mode, verify_denial)

    credentials, sessions = client.inventory(request)
    enabled = client.enabled
    require(not disable or enabled is True)
    require(credential is None or credentials.get(credential) == PASSWORDLESS)
    require(set(selected) <= sessions.keys() and (not request["departure"] or set(selected) == sessions.keys()))
    # Bind approval to both immutable selectors and the complete reviewed set of online sessions.
    state = [[hashlib.sha256(data).hexdigest() for data in inputs], credentials, sessions]
    if audited:
        state.append(enabled)
    digest = hashlib.sha256(json.dumps(state, sort_keys=True).encode()).hexdigest()
    result = dict(case_id=request["case_id"], review_sha256=digest, credential_selected=credential is not None,
                  online_sessions_selected=len(selected), departure=request["departure"])

    if audited:
        result.update(policy_sha256=selection, disable_user=disable)

    current()
    if approval is None:
        return dict(result, status="reviewed")
    require(approval == digest)
    if audited:
        case = receipts.case_id(inputs, approval)
        with closing(receipts.connect(home, authority)) as db:
            receipts.reserve(db, authority, request, case, sessions)

    def change(method, path):
        current()
        client.call(method, path)
        require(client.inventory(request) == (credentials, sessions))
        require(not audited or client.enabled == enabled)
        current()

    if credential:
        del credentials[credential]
        change("DELETE", client.user + "/credentials/" + credential)
    if request["departure"] and selected:
        sessions.clear()
        change("POST", client.user + "/logout")
    else:
        for session in selected:
            del sessions[session]
            change("DELETE", client.api + "/sessions/" + session + "?isOffline=false")
    if disable:
        enabled = False
        change("PUT", client.user)
    if audited:
        # Contain every selected path before waiting for any external witness.
        def verify_inventory():
            require(client.inventory(request) == (credentials, sessions) and client.enabled == enabled)
        with closing(receipts.connect(home, authority)) as db:
            outcome = receipts.collect(db, home, authority, request, case, current, mode, verify_inventory)
        return dict(result, **outcome)
    return dict(result, status="verified", receipt_status="unselected")


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--home", required=True, type=Path)
    actions = parser.add_mutually_exclusive_group()
    for action in ("apply", "describe", "reconcile"):
        actions.add_argument("--" + action, metavar="REVIEW_SHA256")
    args = parser.parse_args()
    outcome = "unverified"
    try:
        mode = "describe" if args.describe is not None else "reconcile" if args.reconcile is not None else "apply"
        token = None
        if mode != "describe":
            require(not sys.stdin.isatty())
            token = sys.stdin.buffer.read(32770).decode("ascii").removesuffix("\n")
            require(re.fullmatch(r"[a-zA-Z0-9_.~-]{1,32768}", token))
        result = run(args.home, getattr(args, mode), token, mode)
        if result["status"] == "verified":
            outcome = "verified"
        print(json.dumps(result, sort_keys=True))
        return int(result["status"] == "pending")
    except Exception:
        # Database and API exceptions can include protected fields.
        print("Keycloak withdrawal unverified. Reconcile current state before retrying.", file=sys.stderr)
        return 1
    finally:
        if args.apply is not None:
            with suppress(OSError, subprocess.SubprocessError):
                helper = Path("/usr/local/libexec/homelab/identity_event.py")
                for component in (*reversed(helper.parents), helper):
                    info = component.lstat()
                    kind = stat.S_ISREG if component == helper else stat.S_ISDIR
                    if info.st_uid != 0 or info.st_mode & 0o022 or not kind(info.st_mode):
                        raise PermissionError("Untrusted event adapter")
                subprocess.run([str(helper),
                                "keycloak-withdrawal", "apply", outcome],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               env={}, timeout=1, check=False)
    return 0


if __name__ == "__main__":
    sys.exit(main())
