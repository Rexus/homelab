"""Use the operator CLI against an isolated TLS fixture. No directory or real credentials."""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import unittest

from tier_repo_test_support import isolated_identity_cli


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tier-0/ansible/roles/identity_withdrawal/files/keycloak_withdrawal.py"
API = "/admin/realms/platform"
PERSON = API + "/users/person-1"
KEYS = PERSON + "/credentials"
ONLINE = PERSON + "/sessions"
DROP = API + "/sessions/session-1?isOffline=false"
DISCOVERY = "/realms/platform/.well-known/openid-configuration"
TOKEN = b"temporary-synthetic-token"


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        case = self.server.case
        if self.path == DISCOVERY:
            if self.headers.get("Authorization"):
                return self.send_error(403)
        elif self.headers.get("Authorization") != "Bearer " + TOKEN.decode():
            return self.send_error(403)
        if self.path not in case.data:
            return self.send_error(404)
        payload = json.dumps(case.data[self.path]).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_DELETE(self):
        case = self.server.case
        if self.headers.get("Authorization") != "Bearer " + TOKEN.decode():
            return self.send_error(403)
        case.writes.append((self.command, self.path))
        if case.fail_path == self.path:
            return self.send_error(404)
        if not case.ignore_change:
            if self.command == "POST" and self.path == PERSON + "/logout":
                case.data[ONLINE].clear()
            elif self.command == "DELETE" and self.path == KEYS + "/primary":
                case.data[KEYS].pop(0)
            elif self.command == "DELETE" and self.path == DROP:
                case.data[ONLINE].pop(0)
            else:
                return self.send_error(404)
        self.send_response(204)
        self.end_headers()

    do_POST = do_DELETE


class Withdrawal(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        work = tempfile.TemporaryDirectory()
        cls.addClassCleanup(work.cleanup)
        cls.withdrawal_cli = isolated_identity_cli(CLI, work.name)
        cert, key = Path(work.name) / "fixture.pem", Path(work.name) / "fixture.key"
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                        "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                        "-keyout", key, "-out", cert], check=True, capture_output=True, timeout=15)
        cls.cert = cert.read_bytes()
        server = cls.server = ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
        cls.addClassCleanup(server.server_close)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        cls.addClassCleanup(server.shutdown)
        cls.issuer = f"https://localhost:{server.server_port}/realms/platform"

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.server.case = self
        self.authority = dict(issuer=self.issuer, keycloak_passwordless_federation_id="directory",
                              keycloak_passwordless_users=[dict(uid="alice", id="person-1",
                                                               primary="primary", spare="spare")])
        self.request = dict(case_id="lost-1", issuer=self.issuer, uid="alice", subject="person-1",
                            credential_id="primary", session_ids=["session-1"], departure=False,
                            expires=int(time.time()) + 600)
        self.data = {
            DISCOVERY: dict(issuer=self.issuer),
            PERSON: dict(id="person-1", username="alice", federationLink="directory"),
            KEYS: [dict(id="primary", type="webauthn-passwordless"), dict(id="spare", type="webauthn-passwordless"),
                   dict(id="unrelated", type="otp")],
            ONLINE: [dict(id=f"session-{n}", userId="person-1", username="alice", start=n) for n in (1, 2)],
        }
        self.writes = []
        self.fail_path = None
        self.ignore_change = False
        for name, value in (("authority.json", self.authority), ("withdrawal.json", self.request), ("ca.pem", self.cert)):
            path = self.home / name
            path.write_bytes(value if isinstance(value, bytes) else json.dumps(value).encode())
            path.chmod(0o600)

    def cli(self, digest=None, *, reject=False, token=TOKEN):
        command = [sys.executable, "-I", "-B", self.withdrawal_cli, "--home", self.home]
        if digest is not None:
            command.extend(["--apply", digest])
        result = subprocess.run(command, input=token, capture_output=True, timeout=15)
        self.assertNotIn(TOKEN, result.stderr + result.stdout)
        self.assertNotIn(b"Traceback", result.stderr)
        if reject:
            self.assertEqual(result.returncode, 1)
            self.assertFalse(result.stdout)
            self.assertIn(b"unverified", result.stderr)
            return
        self.assertEqual(result.returncode, 0, result.stderr)
        record = json.loads(result.stdout)
        self.assertEqual(record["status"], "reviewed" if digest is None else "verified")
        return record["review_sha256"]

    def change_request(self, **fields):
        (self.home / "withdrawal.json").write_text(json.dumps(self.request | fields))

    def test_scoped_removal_preserves_spare_other_credentials_and_other_sessions(self):
        digest = self.cli()
        self.assertFalse(self.writes)
        self.assertEqual(self.cli(digest), digest)
        self.cli(digest, reject=True)
        self.assertEqual(self.writes, [("DELETE", KEYS + "/primary"), ("DELETE", DROP)])
        self.assertEqual([r["id"] for r in self.data[KEYS]], ["spare", "unrelated"])
        self.assertEqual([r["id"] for r in self.data[ONLINE]], ["session-2"])

    def test_only_departure_and_complete_session_selection_allow_logout(self):
        self.change_request(credential_id=None, departure=True)
        self.cli(reject=True)
        self.change_request(credential_id=None, departure=True, session_ids=["session-1", "session-2"])
        self.cli(self.cli())
        self.assertEqual(self.writes, [("POST", PERSON + "/logout")])
        self.assertFalse(self.data[ONLINE])

    def test_review_binds_request_and_live_inventory(self):
        digest = self.cli()
        self.cli("0" * 64, reject=True)
        self.change_request(session_ids=["session-2"])
        self.cli(digest, reject=True)
        self.change_request()
        self.data[ONLINE][0]["start"] += 1
        self.cli(digest, reject=True)
        self.assertFalse(self.writes)

    def test_refuse_wrong_issuer_subject_registration_scope_or_expired_request(self):
        for change in (dict(issuer=self.issuer.replace("platform", "master")), dict(subject="different"),
                       dict(uid="alice_adm"), dict(credential_id="unrelated"), dict(expires=int(time.time())),
                       dict(session_ids=["unknown"]), dict(session_ids=["session-1"] * 2),
                       dict(session_ids=["../logout"]), dict(session_ids=[], credential_id=None)):
            with self.subTest(change=change):
                self.change_request(**change)
                self.cli(reject=True)
        self.assertFalse(self.writes)

    def test_refuse_untrusted_or_ambiguous_evidence(self):
        for path, invalid in ((DISCOVERY, dict(issuer="https://other.invalid/realms/platform")),
                              (PERSON, self.data[PERSON] | dict(federationLink="other")),
                              (PERSON, self.data[PERSON] | dict(username="eve")),
                              (ONLINE, [self.data[ONLINE][0] | dict(userId="other")]),
                              (ONLINE, self.data[ONLINE] * 2), (KEYS, self.data[KEYS] * 2),
                              (KEYS, [dict(id="primary", type="password")])):
            original, self.data[path] = self.data[path], invalid
            self.cli(reject=True)
            self.data[path] = original
        self.cli(reject=True, token=b"wrong")
        (self.home / "ca.pem").write_bytes(b"invalid")
        self.cli(reject=True)
        self.assertFalse(self.writes)

    def test_refuse_unprotected_policy(self):
        (self.home / "authority.json").chmod(0o644)
        self.cli(reject=True)
        self.assertFalse(self.writes)

    def test_stop_after_unconfirmed_mutation_or_partial_removal(self):
        digest = self.cli()
        self.ignore_change = True
        self.cli(digest, reject=True)
        self.assertEqual(self.writes, [("DELETE", KEYS + "/primary")])
        self.ignore_change = False
        self.fail_path = DROP
        self.cli(digest, reject=True)
        self.assertEqual(self.writes[-1], ("DELETE", DROP))
        self.assertEqual([r["id"] for r in self.data[ONLINE]], ["session-1", "session-2"])
        self.cli(digest, reject=True)


if __name__ == "__main__":
    unittest.main()
