"""Exercise the real Ansible role against a private, disposable loopback TLS API."""

import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import ssl
import subprocess
import tempfile
import threading
import unittest


ROOT = Path(__file__).resolve().parents[1]
ROLE = ROOT / "tier-0/ansible/roles"
API = "/admin/realms/platform"
CLIENT = API + "/clients/client-1"
FLOWS = API + "/authentication/flows"
STEPS = FLOWS + "/homelab-ordinary-client-1/executions"
MODEL = "12345678-9abc-1234-abcd-123456789abc"
TOKEN = "temporary-synthetic-token"
REDIRECT = "http://localhost:8000"


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        case = self.server.case
        if self.headers.get("Authorization") != "Bearer " + TOKEN:
            self.send_error(403)
            return
        if self.path not in case.data:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(case.data[self.path]).encode())

    def do_POST(self):
        case = self.server.case
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        case.writes.append((self.command, self.path, payload))
        if self.path == FLOWS:
            case.data[FLOWS].append(dict(payload, id="flow-1"))
        elif self.path == STEPS + "/execution":
            case.data[STEPS].append(dict(id="step-1", providerId=payload["provider"], level=0,
                                         requirement="DISABLED"))
        elif self.path == STEPS:
            case.data[STEPS] = [payload]
        elif self.path == CLIENT and not case.ignore_client_write:
            case.data[CLIENT].update(payload)
        self.send_response(201 if self.command == "POST" else 204)
        self.end_headers()

    do_PUT = do_POST


@unittest.skipUnless(os.name != "nt" and shutil.which("ansible-playbook") and shutil.which("openssl"),
                     "Requires Linux Ansible and OpenSSL")
class Passwordless(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        cert, key = self.work / "cert.pem", self.work / "key.pem"
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                        "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                        "-keyout", key, "-out", cert], capture_output=True, check=True)
        server = ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
        self.addCleanup(server.server_close)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(cert, key)
        server.socket = tls.wrap_socket(server.socket, server_side=True)
        server.case = self
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.shutdown)
        self.inputs = dict(
            control_applications_hosts={"keycloak": "localhost:" + str(server.server_port)},
            control_applications_keycloak_realm="platform", control_applications_https_ca_path=str(cert),
            keycloak_passwordless_client="kubernetes-cli", keycloak_passwordless_client_uuid="client-1",
            keycloak_passwordless_redirects=[REDIRECT], keycloak_passwordless_max_session_seconds=900,
            keycloak_passwordless_aaguids=[MODEL], keycloak_passwordless_federation_id="directory",
            keycloak_passwordless_change_approved=True, keycloak_passwordless_recovery_verified=True,
            keycloak_passwordless_ordinary_gate_verified=True, keycloak_passwordless_enrollment_verified=True,
            keycloak_passwordless_users=[dict(uid="alice", id="person", primary="one", spare="two")])
        self.data = {
            API: dict(realm="platform", enabled=True, registrationAllowed=False, resetPasswordAllowed=False,
                      browserFlow="browser", rememberMe=False, accessTokenLifespan=300,
                      ssoSessionIdleTimeout=600, ssoSessionMaxLifespan=900,
                      webAuthnPolicyPasswordlessRpId="localhost", webAuthnPolicyPasswordlessExtraOrigins=[],
                      webAuthnPolicyPasswordlessAuthenticatorAttachment="cross-platform",
                      webAuthnPolicyPasswordlessAttestationConveyancePreference="direct",
                      webAuthnPolicyPasswordlessAcceptableAaguids=[MODEL],
                      webAuthnPolicyPasswordlessAvoidSameAuthenticatorRegister=True,
                      webAuthnPolicyPasswordlessUserVerificationRequirement="required",
                      webAuthnPolicyPasswordlessResidentKey="required"),
            API + "/authentication/required-actions/webauthn-register-passwordless": dict(
                alias="webauthn-register-passwordless", enabled=True, defaultAction=False),
            CLIENT: dict(id="client-1", clientId="kubernetes-cli", enabled=True, protocol="openid-connect",
                         publicClient=True, webOrigins=[],
                         fullScopeAllowed=False, standardFlowEnabled=True, implicitFlowEnabled=False,
                         directAccessGrantsEnabled=False, serviceAccountsEnabled=False,
                         attributes={"private": "must-not-appear", "pkce.code.challenge.method": "S256"},
                         defaultClientScopes=["profile"],
                         optionalClientScopes=[], redirectUris=[REDIRECT], authenticationFlowBindingOverrides={}),
            FLOWS: [dict(alias="browser", id="unrelated")], STEPS: [],
            API + "/users/person": dict(id="person", username="alice", enabled=True,
                                         requiredActions=[], federationLink="directory"),
            API + "/users/person/credentials": [
                dict(type="webauthn-passwordless", id=k, credentialData=json.dumps(dict(aaguid=MODEL)))
                for k in ("one", "two")],
        }
        self.ignore_client_write = False
        self.writes = []

    def play(self, *actions, success=True):
        play = self.work / "play.json"
        tasks = [dict(include_role={"name": "keycloak_passwordless"},
                      vars={"keycloak_passwordless_action": action} if action else {}) for action in actions]
        play.write_text(json.dumps([dict(hosts="localhost", gather_facts=False, connection="local",
                                         vars=self.inputs, tasks=tasks)]))
        config = self.work / "ansible.cfg"
        config.write_text("[defaults]\ninterpreter_python=auto_silent\n")
        env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ROLE), ANSIBLE_CONFIG=str(config),
                   KEYCLOAK_ADMIN_TOKEN=TOKEN, ANSIBLE_NOCOLOR="1")
        result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(play)], cwd=self.work,
                                capture_output=True, text=True, env=env, timeout=180)
        output = result.stdout + result.stderr
        self.assertNotIn(TOKEN, output)
        self.assertNotIn("must-not-appear", output)
        self.assertEqual(result.returncode == 0, success, output)
        if not success:
            self.assertIn("failed=1", output)
        return output

    def test_controlled_activation_retry_and_quarantine(self):
        self.play(None, "prepare", "prepare", "activate", "activate", "verify")
        self.assertEqual([(method, path) for method, path, _ in self.writes],
                         [("POST", FLOWS), ("POST", STEPS + "/execution"), ("PUT", STEPS), ("PUT", CLIENT)])
        self.assertEqual(self.data[STEPS][0]["requirement"], "REQUIRED")
        self.assertEqual(self.writes[-1][2], {"clientId": "kubernetes-cli", "webOrigins": [],
                                              "authenticationFlowBindingOverrides": {"browser": "flow-1"}})
        self.assertEqual(self.data[CLIENT]["authenticationFlowBindingOverrides"], {"browser": "flow-1"})
        self.assertEqual(self.data[CLIENT]["attributes"],
                         {"private": "must-not-appear", "pkce.code.challenge.method": "S256"})
        self.assertIn("changed=0", self.play("verify", "activate"))
        self.play("rollback", "rollback")
        self.assertEqual(len(self.writes), 5)
        self.assertFalse(self.data[CLIENT]["enabled"])
        self.assertEqual(self.data[CLIENT]["authenticationFlowBindingOverrides"], {"browser": "flow-1"})
        self.assertEqual(self.writes[-1][2], {"clientId": "kubernetes-cli", "enabled": False,
                                               "webOrigins": [], "authenticationFlowBindingOverrides": {"browser": "flow-1"}})

    def test_confidential_https_client_preserves_only_approved_origins(self):
        callback = "https://service.example.test/login"
        self.data[CLIENT].update(clientId="service", publicClient=False, webOrigins=["*"],
                                 redirectUris=[callback], attributes={})
        self.inputs.update(keycloak_passwordless_client="service", keycloak_passwordless_redirects=[callback])
        self.play("prepare", success=False)
        self.assertEqual(self.writes, [])
        self.data[CLIENT]["webOrigins"] = ["https://service.example.test"]
        self.play("prepare", "activate", "verify")
        self.assertEqual(self.writes[-1][2]["webOrigins"], ["https://service.example.test"])

    def test_refuse_unqualified_policy_before_any_write(self):
        self.data[CLIENT]["attributes"]["oauth2.jwt.authorization.grant.enabled"] = "false"
        for obj, field, value in (
                (self.inputs, "keycloak_passwordless_recovery_verified", False),
                (self.data[API], "webAuthnPolicyPasswordlessExtraOrigins", ["https://other.example.test"]),
                (self.data[API], "webAuthnPolicyPasswordlessUserVerificationRequirement", "preferred"),
                (self.data[API], "ssoSessionMaxLifespan", 901),
                (self.data[API + "/authentication/required-actions/webauthn-register-passwordless"], "enabled", False),
                (self.data[CLIENT]["attributes"], "pkce.code.challenge.method", "plain"),
                (self.data[CLIENT]["attributes"], "oauth2.jwt.authorization.grant.enabled", "true"),
                (self.data[CLIENT], "webOrigins", ["*"]),
                (self.data[CLIENT], "directAccessGrantsEnabled", True),
                (self.data[CLIENT], "authenticationFlowBindingOverrides", {"browser": "foreign"})):
            with self.subTest(field=field):
                old, obj[field] = obj[field], value
                self.play("prepare", success=False)
                self.assertEqual(self.writes, [])
                obj[field] = old
        self.inputs["keycloak_passwordless_redirects"] = self.data[CLIENT]["redirectUris"] = ["http://localhost:9000"]
        self.play("prepare", success=False)
        self.assertEqual(self.writes, [])

    def test_ordinary_gate_credentials_and_readback(self):
        self.play("prepare")
        self.writes.clear()
        for obj, field, value in (
                (self.inputs, "keycloak_passwordless_ordinary_gate_verified", False),
                (self.inputs["keycloak_passwordless_users"][0], "uid", "alice_adm"),
                (self.inputs["keycloak_passwordless_users"][0], "uid", "automation"),
                (self.data[API + "/users/person"], "enabled", False),
                (self.data[API + "/users/person/credentials"][1], "id", "unapproved"),
                (self.data[STEPS][0], "providerId", "auth-password-form")):
            with self.subTest(field=field):
                old, obj[field] = obj[field], value
                self.play("activate", success=False)
                self.assertEqual(self.writes, [])
                obj[field] = old
        leaf = self.data[STEPS][0]
        for field, value in (("authenticationFlow", True), ("flowId", "other-flow")):
            with self.subTest(field=field):
                leaf[field] = value
                self.play("activate", success=False)
                self.assertEqual(self.writes, [])
                del leaf[field]
        self.ignore_client_write = True
        self.play("activate", success=False)
        self.assertEqual(len(self.writes), 1)


if __name__ == "__main__":
    unittest.main()
