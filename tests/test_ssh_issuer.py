"""Use the actual issuer CLI, two disposable agents and a loopback TLS introspection fixture."""

import base64
from concurrent.futures import ThreadPoolExecutor
from contextlib import redirect_stdout
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import sqlite3
import ssl
import subprocess
import sys
import threading
import time
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs

import yaml

from test_ssh_crypto import OpenSSHFixture
from test_tier_human_ssh import example
from tier_repo_test_support import isolated_identity_cli


ROOT = Path(__file__).resolve().parents[1]
ISSUER = ROOT / "tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py"
CLIENT = ISSUER.parents[2] / "audit_receipt/files/audit_receipt.py"
with patch.object(sys, "path", [str(CLIENT.parent), str(ISSUER.parent), *sys.path]):
    import audit_receipt as audit
    import ssh_issuer as broker
HELPER = ROOT / "shared/ansible/roles/workstation_ssh/files/workstation-ssh-proof.py"
SPEC = importlib.util.spec_from_file_location("workstation_ssh_proof", HELPER)
workstation = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(workstation)

TOKEN = b"temporary-synthetic-access"
SECRET = b"synthetic-client-secret"
PROFILE = dict(classification="audit-required", producer="ssh-issuer", scope="control-audit",
               endpoints=["https://receipt-1.example.test:8443", "https://receipt-2.example.test:8443"],
               stateStore="ssh-registry", qualificationKeySHA256="1" * 64, authorityCAsha256="2" * 64)


class Introspection(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        auth = "Basic " + base64.b64encode(self.server.client.encode() + b":" + SECRET).decode()
        payload = parse_qs(self.rfile.read(int(self.headers["Content-Length"])))
        if (self.path != "/realms/platform/protocol/openid-connect/token/introspect"
                or self.headers.get("Authorization") != auth
                or self.headers.get_content_type() != "application/x-www-form-urlencoded"
                or payload != {b"token": [TOKEN], b"token_type_hint": [b"access_token"]}):
            self.send_error(403)
            return
        self.server.calls += 1
        body = json.dumps(self.server.claims).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


@unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
class IssuerStaging(OpenSSHFixture):
    def test_stage_reuses_the_listener_and_enrollment_selection(self):
        destination = self.root / "private"
        destination.mkdir(mode=0o700)
        route = example(2)
        route["grants"] = route["grants"][:1]
        selected = dict(subject="person-1", device="client.example.test", review_id="review-1",
                        tpm_verified=True, grant_verified=True, device_until=int(time.time()) + 600,
                        grant_until=int(time.time()) + 600, public_key=" ".join(self.device.read_text().split()[:2]))
        play = yaml.safe_load((ROOT / "tier-0/ansible/playbooks/deployment/ssh-issuer.yml").read_text())[1]
        play.pop("vars_files")
        # Isolate issuer staging from the separately tested renderer and controller bootstrap.
        self.assertEqual(play["roles"], ["human_ssh", "ssh_issuer"])
        play["roles"] = ["ssh_issuer"]
        variables = play["vars"]
        variables.update(human_ssh=route, human_ssh_review={"path": str(self.root)},
                         control_applications_hosts={"keycloak": "id.example.test"},
                         control_applications_keycloak_realm="platform",
                         keycloak_passwordless_client="ssh-tier2", keycloak_passwordless_client_uuid="client-2",
                         keycloak_passwordless_ordinary_gate_verified=True, keycloak_passwordless_enrollment_verified=True,
                         keycloak_passwordless_users=[{"uid": "samplea", "id": "person-1"}],
                         ssh_issuer_lifetime_seconds=240, ssh_issuer_home=str(destination),
                         ssh_issuer_people={"samplea": selected})
        playbook = self.root / "source/tier-0/ansible/playbooks/deployment/check.json"
        playbook.parent.mkdir(parents=True)

        def run(approved=True):
            playbook.write_text(json.dumps([play]))
            env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ISSUER.parents[2]), ANSIBLE_NOCOLOR="1")
            result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(playbook)], env=env,
                                    cwd=self.root, timeout=90, capture_output=True, text=True)
            self.assertEqual(result.returncode == 0, approved, result.stdout + result.stderr)

        run()
        variables.update(ssh_issuer_action="stage", ssh_issuer_approval="stage ssh-tier2 " + str(destination))
        selected["subject"] = "different"
        run(False)
        self.assertFalse(list(destination.iterdir()))
        selected["subject"] = "person-1"
        run()
        self.assertEqual({p.name for p in destination.iterdir()},
                         {"policy.json", "ssh_issuer.py", "ssh_crypto.py", "audit_receipt.py"})
        self.assertEqual((destination / "audit_receipt.py").read_bytes(), CLIENT.read_bytes())
        policy = json.loads((destination / "policy.json").read_text())
        self.assertEqual(policy["human_ssh"], route)
        self.assertEqual(policy["people"]["samplea"], selected)
        self.assertNotIn("audit", policy)
        variables["ssh_issuer_audit"] = PROFILE | {"unexpected": True}
        run(False)
        self.assertEqual(json.loads((destination / "policy.json").read_text()), policy)
        variables["ssh_issuer_audit"] = PROFILE | {"witnessWaitSeconds": 121}
        run(False)
        variables["ssh_issuer_audit"] = PROFILE | {"witnessWaitSeconds": 5}
        run()
        self.assertEqual(json.loads((destination / "policy.json").read_text()),
                         policy | {"audit": variables["ssh_issuer_audit"]})
        subprocess.run([sys.executable, "-B", destination / "ssh_issuer.py", "--home", destination, "review"],
                       env=self.env, cwd=self.root, check=True, capture_output=True, timeout=15)


class IssuanceFixture(OpenSSHFixture):
    tier = 1
    audited = False

    def setUp(self):
        super().setUp()
        self.issuer_cli = isolated_identity_cli(ISSUER, self.root)
        shutil.copyfile(ISSUER.with_name("ssh_crypto.py"), self.issuer_cli.with_name("ssh_crypto.py"))
        shutil.copyfile(CLIENT, self.issuer_cli.with_name("audit_receipt.py"))
        self.home = self.root / "issuer"
        self.home.mkdir(mode=0o700)
        cert, key = self.root / "fixture.pem", self.root / "fixture.key"
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                        "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                        "-keyout", key, "-out", cert], cwd=self.root, capture_output=True,
                       env=self.env, check=True, timeout=15)
        server = self.server = ThreadingHTTPServer(("127.0.0.1", 0), Introspection)
        self.addCleanup(server.server_close)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(cert, key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.shutdown)
        self.issuer = f"https://localhost:{server.server_port}/realms/platform"
        now = int(time.time())
        server.calls = 0
        server.client = f"ssh-tier{self.tier}"
        server.claims = dict(active=True, iss=self.issuer, typ="Bearer", azp=server.client,
                             aud=[server.client], sub="person-1", preferred_username="samplea",
                             amr=["webauthn-passwordless"], sid="session-1",
                             iat=now, auth_time=now, exp=now + 180)

        self.start_agent("ca")
        self.issuer_env = dict(self.env, SSL_CERT_FILE=str(cert))
        self.start_agent("device")
        self.device.chmod(0o600)
        route = example(self.tier)
        route["grants"] = route["grants"][:1]
        person = dict(subject="person-1", device="client.example.test", review_id="review-1",
                      tpm_verified=True, grant_verified=True, public_key=self.device.read_text().strip(),
                      device_until=now + 600, grant_until=now + 600)
        policy = dict(issuer=self.issuer, client_id=server.client, lifetime_seconds=300,
                      human_ssh=route, people={"samplea": person})
        if self.audited:
            policy["audit"] = PROFILE
        for name, data in (("policy.json", json.dumps(policy).encode()), ("client.secret", SECRET),
                           ("user-ca.pub", self.ca.read_bytes())):
            path = self.home / name
            path.write_bytes(data)
            path.chmod(0o600)
        self.cli("init")

    def cli(self, *args, refused=False):
        response = subprocess.run([sys.executable, "-B", self.issuer_cli, "--home", self.home, *args],
                                  env=self.issuer_env, cwd=self.home, capture_output=True, timeout=20,
                                  input=TOKEN + b"\n" if args[0] in ("challenge", "complete") else b"")
        for secret in (TOKEN, SECRET):
            self.assertNotIn(secret, response.stdout + response.stderr)
        self.assertNotIn(b"Traceback", response.stderr)
        if refused:
            self.assertNotEqual(response.returncode, 0)
            self.assertNotIn(b"-cert-v01@", response.stdout + response.stderr)
        else:
            self.assertEqual(response.returncode, 0, response.stderr)
        return response.stdout

    def proof(self, purpose):
        request = ["challenge", "--purpose", purpose, "--uid", "samplea"]
        if purpose == "issue":
            request.extend(["--target", "beta"])
        challenge = self.cli(*request)
        nonce = json.loads(challenge)["nonce"]
        path = self.root / nonce
        path.write_bytes(challenge)
        path.chmod(0o600)
        args = SimpleNamespace(uid="samplea", device="client.example.test", audience=f"tier{self.tier}",
                               issuer=self.issuer, subject="person-1", purpose=purpose, challenge=path,
                               target="beta" if purpose == "issue" else None,
                               jump=f"jump{self.tier}" if purpose == "issue" and self.tier != 2 else None)
        # Exercise the actual proof dialog and SSH agent. No local account or TPM provisioning.
        with patch.dict(os.environ, self.env, clear=True), patch("builtins.input", return_value=purpose), \
                redirect_stdout(io.StringIO()):
            workstation.prove(args, self.root)
        return ("complete", "--nonce", nonce, "--signature", str(path) + ".sig")

    def assert_lifecycle(self, listeners):
        enrollment = self.proof("enroll")
        self.assertEqual(json.loads(self.cli(*enrollment))["status"], "enrolled")
        self.cli(*enrollment, refused=True)
        count = self.server.calls
        issue = self.proof("issue")
        reply = json.loads(self.cli(*issue))
        self.assertEqual(self.server.calls, count + 2)
        self.assertEqual(reply["status"], "issued")
        self.assertEqual(set(reply["certificates"]), set(listeners))
        self.assertEqual(set(reply["serials"]), set(listeners))
        self.assertEqual(len(set(reply["serials"].values())), len(listeners))
        for name, (role, source) in listeners.items():
            path = self.root / (name + "-cert.pub")
            path.write_text(reply["certificates"][name] + "\n")
            details = self.openssh("ssh-keygen", "-L", "-f", path).decode()
            self.assertIn(f"samplea@tier{self.tier}:{role}:{name}\n", details)
            self.assertIn(f"source-address {source}/32", details)
            extension = "permit-pty" if role == "target" else "permit-port-forwarding"
            self.assertEqual(details.split("Extensions:", 1)[1].split(), [extension])
            expiry = time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(self.server.claims["exp"]))
            self.assertIn(f" to {expiry}", details)
        self.cli(*issue, refused=True)
        pending = self.proof("issue")
        self.cli("withdraw", "--uid", "samplea")
        self.cli(*pending, refused=True)
        self.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)
        self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)


class DirectIssuance(IssuanceFixture):
    tier = 2

    def test_only_the_local_target_receives_a_certificate(self):
        self.assert_lifecycle({"beta": ("target", "192.0.2.10")})


class ControlIssuance(IssuanceFixture):
    tier = 0

    def test_control_uses_its_own_jump_and_target(self):
        self.assert_lifecycle({"jump0": ("jump", "192.0.2.10"), "beta": ("target", "10.27.0.2")})


class FixtureReceipt(dict):
    def check_current(self):
        pass


class AuditedSSH(IssuanceFixture):
    tier = 0
    audited = True

    def setUp(self):
        super().setUp()
        self.registry = self.home / "registry.db"
        self.key_id = broker.digest(broker.normalize_key(self.device.read_text()).encode("ascii"))

    def sql(self, query, parameters=()):
        db = sqlite3.connect(self.registry, isolation_level=None, timeout=1)
        try:
            return db.execute(query, parameters).fetchall()
        finally:
            db.close()

    def receipt(self, home, profile, operation, terminal):
        # A separate writer can enter during transport. Both hops are committed
        # before this synthetic observer sees the single terminal event.
        self.sql("BEGIN IMMEDIATE")
        self.assertEqual((home, profile), (self.home, PROFILE))
        [(saved,)] = self.sql("SELECT terminal FROM audit_outbox WHERE operation_id=?", (operation,))
        self.assertEqual(saved, terminal)
        return FixtureReceipt(operationIdentity=operation, eventIdentity=json.loads(terminal)["eventIdentity"],
                              contentIdentity=audit.digest(terminal), authenticatedProducerIdentity=profile["producer"],
                              receiverScopeIdentity=profile["scope"], receiptIdentity=audit.digest(operation.encode()))

    def action(self, action, **args):
        with patch.dict(os.environ, self.issuer_env, clear=True):
            return broker.execute(SimpleNamespace(home=self.home, action=action, **args), TOKEN.decode())

    def complete(self, proof):
        return self.action("complete", nonce=proof[2], signature=Path(proof[4]))

    def enroll(self):
        with patch.object(audit, "confirm", side_effect=self.receipt):
            self.assertEqual(self.complete(self.proof("enroll")), {"status": "enrolled"})

    def test_enrollment_remains_unusable_until_its_original_receipt(self):
        proof = self.proof("enroll")
        response = subprocess.run([sys.executable, "-B", self.issuer_cli, "--home", self.home, *proof],
                                  env=self.issuer_env, input=TOKEN, capture_output=True, timeout=20)
        self.assertEqual((response.returncode, response.stdout), (2, b""))
        [(op,)] = self.sql("SELECT operation_id FROM audit_outbox WHERE kind='ssh-issuer.enroll'")
        self.assertEqual(json.loads(response.stderr), {"status": "pending", "operationIdentity": op})
        self.cli(*proof, refused=True)
        self.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)
        description = json.loads(self.cli("describe", "--operation-id", op))
        self.assertEqual(description["operationIdentity"], op)
        self.assertEqual(description["authenticatedProducerIdentity"], PROFILE["producer"])
        self.cli("reconcile", "--operation-id", op, refused=True)
        with patch.object(audit, "confirm", side_effect=self.receipt):
            evidence = self.action("reconcile", operation_id=op)
        self.assertEqual(evidence["status"], "reconciled")
        self.assertEqual(evidence["contentIdentity"], description["contentIdentity"])
        self.proof("issue")

    def test_both_certificates_release_once_and_reconcile_only_evidence_after_expiry(self):
        self.enroll()
        proof = self.proof("issue")
        with patch.object(audit, "confirm", side_effect=self.receipt) as confirm:
            result = self.complete(proof)
        confirm.assert_called_once()
        self.assertEqual(set(result["certificates"]), {"beta", "jump0"})
        self.cli(*proof, refused=True)
        [(op, raw, terminal)] = self.sql(
            "SELECT operation_id,state,terminal FROM audit_outbox WHERE kind='ssh-issuer.issue'")
        state = json.loads(raw)
        self.assertEqual(state["target_serial"], result["serials"]["beta"])
        self.assertEqual([row[0] for row in state["events"]], list(result["serials"].values()))
        for value in (TOKEN, SECRET, Path(proof[4]).read_bytes(), self.device.read_bytes(),
                      *(c.encode() for c in result["certificates"].values())):
            self.assertNotIn(value, raw + terminal)
        with patch.object(audit, "confirm", side_effect=self.receipt), \
                patch.object(time, "time", return_value=result["expires"] + 60), \
                patch.object(broker, "sign_certificate") as sign, patch.object(broker, "introspect") as inspect:
            reply = self.action("reconcile", operation_id=op)
            self.assertEqual(set(reply), {"status", "operationIdentity", "eventIdentity",
                                          "contentIdentity", "receiptIdentity"})
            self.assertEqual(reply["status"], "reconciled")
            sign.assert_not_called()
            inspect.assert_not_called()
        self.sql("UPDATE events SET outcome='reserved' WHERE serial=?", (result["serials"]["jump0"],))
        with patch.object(audit, "confirm", side_effect=self.receipt), self.assertRaises(audit.Pending):
            self.action("reconcile", operation_id=op)
        db = sqlite3.connect(self.registry)
        try:
            with self.assertRaises(ValueError):
                broker.require_receipt(db, {"audit": PROFILE}, self.key_id, result["serials"]["beta"])
        finally:
            db.close()

    def test_owner_rollback_and_recheck_of_an_already_accepted_enrollment(self):
        proof = self.proof("enroll")
        self.sql("CREATE TRIGGER blocked BEFORE INSERT ON audit_outbox BEGIN SELECT RAISE(IGNORE); END")
        with patch.object(audit, "confirm") as confirm, self.assertRaises(ValueError):
            self.complete(proof)
        confirm.assert_not_called()
        self.cli(*proof, refused=True)
        self.assertFalse(self.sql("SELECT * FROM devices"))
        self.assertFalse(self.sql("SELECT * FROM events WHERE operation='enroll'"))
        self.sql("DROP TRIGGER blocked")
        self.enroll()
        self.sql("UPDATE events SET outcome='refused' WHERE operation='enroll'")
        self.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)

    def test_second_hop_and_outbox_failures_burn_all_serials_and_proof(self):
        self.enroll()
        failed = self.proof("issue")
        with patch.object(broker, "sign_certificate", side_effect=["discard", RuntimeError("unavailable")]), \
                self.assertRaises(RuntimeError):
            self.complete(failed)
        self.cli(*failed, refused=True)
        self.sql("CREATE TRIGGER blocked BEFORE INSERT ON audit_outbox BEGIN SELECT RAISE(IGNORE); END")
        suppressed = self.proof("issue")
        with patch.object(audit, "confirm") as confirm, self.assertRaises(ValueError):
            self.complete(suppressed)
        confirm.assert_not_called()
        self.cli(*suppressed, refused=True)
        self.assertFalse(self.sql("SELECT 1 FROM audit_outbox WHERE kind='ssh-issuer.issue'"))
        reserved = self.sql("SELECT serial,outcome FROM events WHERE operation='issue'")
        self.assertEqual([outcome for _, outcome in reserved], ["reserved"] * 4)
        self.sql("DROP TRIGGER blocked")
        with patch.object(audit, "confirm", side_effect=self.receipt):
            result = self.complete(self.proof("issue"))
        self.assertGreater(min(result["serials"].values()), max(s for s, _ in reserved))

    def test_hold_both_hops_when_the_session_or_device_changes_during_confirmation(self):
        self.enroll()

        def terminate(*args):
            self.server.claims["active"] = False
            return self.receipt(*args)

        def withdraw(*args):
            self.cli("withdraw", "--uid", "samplea", "--key-id", self.key_id, refused=True)
            return self.receipt(*args)

        policy = self.home / "policy.json"
        original = policy.read_bytes()

        def shorten(*args):
            policy.write_bytes(broker.encode(json.loads(original) | {"lifetime_seconds": 30}))
            return self.receipt(*args)

        for change in (terminate, shorten, withdraw):
            proof = self.proof("issue")
            with patch.object(audit, "confirm", side_effect=change), self.assertRaises(audit.Pending) as pending:
                self.complete(proof)
            self.server.claims["active"] = True
            policy.write_bytes(original)
            self.cli(*proof, refused=True)
            op = pending.exception.identities["operationIdentity"]
            self.assertEqual(self.sql("SELECT receipt_id FROM audit_outbox WHERE operation_id=?", (op,)), [(None,)])
            with patch.object(audit, "confirm", side_effect=self.receipt):
                reply = self.action("reconcile", operation_id=op)
            self.assertNotIn("certificates", reply)
        self.assertEqual(self.sql("SELECT retired FROM devices"), [(1,)])

    def test_withdrawal_is_immediate_and_retry_cannot_retire_a_replacement(self):
        self.enroll()
        proof = self.proof("issue")
        self.cli("withdraw", "--uid", "samplea", refused=True)
        self.cli("withdraw", "--uid", "samplea", "--key-id", "0" * 64, refused=True)
        self.assertEqual(self.sql("SELECT retired FROM devices"), [(0,)])
        with patch.object(audit, "confirm", side_effect=TimeoutError), self.assertRaises(audit.Pending) as pending:
            self.action("withdraw", uid="samplea", key_id=self.key_id)
        self.assertEqual(self.sql("SELECT retired FROM devices"), [(1,)])
        self.cli(*proof, refused=True)
        self.sql("INSERT INTO devices(key_id,uid,binding) VALUES(?,'samplea','replacement')", ("a" * 64,))
        with patch.object(audit, "confirm", side_effect=self.receipt):
            evidence = self.action("withdraw", uid="samplea", key_id=self.key_id)
        self.assertEqual(evidence["status"], "reconciled")
        self.assertEqual(evidence["operationIdentity"], pending.exception.identities["operationIdentity"])
        self.assertEqual(self.sql("SELECT key_id FROM devices WHERE retired=0"), [("a" * 64,)])
        self.assertEqual(self.sql("SELECT count(*) FROM audit_outbox WHERE kind='ssh-issuer.withdraw'"), [(1,)])

    def test_audited_registry_cannot_change_or_drop_its_profile(self):
        path = self.home / "policy.json"
        policy = json.loads(path.read_text())
        del policy["audit"]
        for values in ({}, {"audit": None}, {"audit": PROFILE | {"scope": "other"}},
                       {"audit": PROFILE | {"classification": "unknown"}}):
            path.write_text(json.dumps(policy | values))
            self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)
        self.assertFalse(self.sql("SELECT * FROM pending"))


class IssuanceIntegration(IssuanceFixture):
    def test_unprofiled_registry_is_never_promoted(self):
        path = self.home / "policy.json"
        path.write_text(json.dumps(json.loads(path.read_text()) | {"audit": PROFILE}))
        self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)

    def test_enrollment_issue_replay_and_withdrawal(self):
        self.assert_lifecycle({"jump1": ("jump", "192.0.2.10"), "beta": ("target", "10.27.1.2")})

    def test_session_and_approval_fail_closed(self):
        claims = self.server.claims
        now = int(time.time())
        for field, value in (("sub", "other"), ("preferred_username", "samplea_adm"),
                             ("aud", ["kubernetes-cli"]), ("azp", "ssh-tier0"),
                             ("iss", self.issuer + "-other"), ("typ", "Refresh"),
                             ("amr", ["password"]), ("exp", now), ("auth_time", now - 301)):
            with self.subTest(field=field):
                old, claims[field] = claims[field], value
                self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)
                claims[field] = old
        policy = self.home / "policy.json"
        original = json.loads(policy.read_text())
        for field, value in (("tpm_verified", False), ("grant_verified", False),
                             ("device_until", now), ("grant_until", now)):
            with self.subTest(field=field):
                selected = json.loads(json.dumps(original))
                selected["people"]["samplea"][field] = value
                policy.write_text(json.dumps(selected))
                self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)
        original["lifetime_seconds"] = 301
        policy.write_text(json.dumps(original))
        self.cli("review", refused=True)

    def test_challenge_binds_session_policy_and_once_only_signature(self):
        request = self.proof("enroll")
        self.server.claims["sid"] = "changed"
        self.cli(*request, refused=True)
        self.server.claims["sid"] = "session-1"
        self.cli(*request, refused=True)
        request = self.proof("enroll")
        self.cli(*request[:-1], self.proof("enroll")[-1], refused=True)
        self.cli(*request, refused=True)
        self.cli(*self.proof("enroll"))
        issue = self.proof("issue")
        policy = self.home / "policy.json"
        changed = json.loads(policy.read_text())
        changed["human_ssh"]["grants"][0]["targets"] = ["alpha"]
        policy.write_text(json.dumps(changed))
        self.cli(*issue, refused=True)
        self.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)

    def test_concurrent_completion_and_grant_deadline(self):
        self.cli(*self.proof("enroll"))
        policy = self.home / "policy.json"
        selected = json.loads(policy.read_text())
        limit = int(time.time()) + 65
        selected["people"]["samplea"]["grant_until"] = limit
        policy.write_text(json.dumps(selected))
        issue = self.proof("issue")

        def finish(_):
            return subprocess.run([sys.executable, "-B", self.issuer_cli, "--home", self.home, *issue],
                                  env=self.issuer_env, cwd=self.home, capture_output=True,
                                  timeout=25, input=TOKEN)

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(finish, range(2)))
        self.assertEqual(sorted(r.returncode for r in results), [0, 1])
        self.assertEqual(json.loads(next(r.stdout for r in results if not r.returncode))["expires"], limit)
        self.assertFalse(next(r.stdout for r in results if r.returncode))

    def test_recheck_live_session_and_require_trusted_tls(self):
        enrollment = self.proof("enroll")
        self.server.claims["active"] = False
        self.cli(*enrollment, refused=True)
        self.server.claims["active"] = True
        del self.issuer_env["SSL_CERT_FILE"]
        count = self.server.calls
        self.cli("challenge", "--purpose", "enroll", "--uid", "samplea", refused=True)
        self.assertEqual(self.server.calls, count)


if __name__ == "__main__":
    unittest.main()
