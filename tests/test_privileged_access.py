"""Synthetic, independently supplied SSH and hardware proof findings. No commands run."""

from copy import deepcopy
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_privileged_access as gate


def example(action="login", tier=0):
    """One bounded target grant and one session, with placeholder public handles."""
    now = datetime.now(timezone.utc)

    def stamp(seconds):
        return (now + timedelta(seconds=seconds)).isoformat()

    route = dict(client="workstation", target="server", jump="jump" if tier != 2 else None)
    issuer = dict(issuer="ssh-authority", deviceKey="host-key")
    admin = dict(uid="alice_adm", credential="admin-handle", switchAllowed=True,
                 commands=["showEffectiveUid"], rootShell=False)
    policy = dict(**route, **issuer, owner="target-owner", approved=True, approvedAt=stamp(-100),
                  expiresAt=stamp(120), maxAgeSeconds=60, uid="alice", tier=tier, sshAllowed=True,
                  loginCredential="user-handle", admin=admin)
    elevated = action in ("sudo", "rootShell")
    nonce = action + "-nonce"
    argv = {"sudo": ["/usr/bin/id", "-u"], "rootShell": ["/usr/bin/sudo", "-i"]}.get(action, [])
    request = dict(**route, login="alice", account="alice" if action == "login" else admin["uid"],
                   session="session", nonce=nonce, action=action, argv=argv)
    session = dict(**route, **issuer, id="session", tier=tier, login="alice",
                   account=admin["uid"] if elevated else "alice", loginNonce="login-nonce",
                   switchNonce="switch-nonce" if elevated else None, switchVerified=elevated,
                   current=True, normalLoginVerified=True, routeVerified=True, hostKeysVerified=True, forwarding=False)

    def proof(purpose, uid, credential, seconds):
        return dict(**issuer, client=route["client"], target=route["target"], session=session["id"],
                    purpose=purpose, uid=uid, credential=credential, nonce=purpose + "-nonce",
                    verifiedAt=stamp(seconds), expiresAt=stamp(20), verified=True, yubiKeyFido2=True,
                    pinVerified=True, userPresent=True, userVerified=True, clientBound=True, credentialCurrent=True)

    evidence = dict(observedAt=stamp(-1), expiresAt=stamp(15), nonce=nonce,
                    policyVerified=True, grantsCurrent=True, operationBound=True, nonceConsumedOnce=True,
                    device=dict(client=route["client"], key=issuer["deviceKey"], enrolled=True, proofVerified=True),
                    session=session, loginProof=proof("login", "alice", policy["loginCredential"], -30),
                    stepUp=proof("switch", admin["uid"], admin["credential"], -10) if action != "login" else None)
    if action == "rootShell":
        evidence["rootProof"] = proof("rootShell", admin["uid"], admin["credential"], -3)
    return policy, request, evidence


class PrivilegedAccess(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.paths = [Path(directory.name) / key for key in ("policy", "request", "evidence")]

    def evaluate(self, policy, request, evidence):
        policy_path, request_path, evidence_path = self.paths
        policy_path.write_text(json.dumps(policy))
        request_path.write_text(json.dumps(request))
        data = dict(policySHA256=gate.fingerprint(policy_path.read_bytes()),
                    requestSHA256=gate.fingerprint(request_path.read_bytes()), **evidence)
        evidence_path.write_text(json.dumps(data))
        return gate.evaluate(*self.paths)

    def denied(self, records, *changes):
        """Rebind hashes after each variation so it reaches the actual policy decision."""
        for path, replacement in changes:
            with self.subTest(path=path, replacement=replacement):
                variant = deepcopy(records)
                root, *parents, field = path.split(".")
                row = variant[("policy", "request", "evidence").index(root)]
                for parent in parents:
                    row = row[parent]
                row[field] = replacement
                with self.assertRaises(gate.Rejected):
                    self.evaluate(*variant)

    def test_allowed_scopes_remain_distinct(self):
        for tier in (0, 1, 2):
            for action in ("login", "switch", "sudo", "rootShell"):
                with self.subTest(tier=tier, action=action):
                    records = example(action, tier)
                    if action == "login":
                        records[0]["admin"] = None
                    if action == "rootShell":
                        records[0]["admin"].update(commands=[], rootShell=True)
                    result = self.evaluate(*records)
                    self.assertEqual((result["status"], result["action"]), ("matched", action))
                    self.assertEqual(result["enforcement"], "unassessed")

    def test_only_normal_login_from_enrolled_workstation(self):
        self.denied(example(), ("request.login", "root"), ("request.login", "alice_adm"),
                    ("request.account", "alice_adm"), ("evidence.session.account", "root"),
                    ("policy.sshAllowed", False), ("evidence.device.enrolled", False),
                    ("evidence.device.key", "user-handle"), ("evidence.device.proofVerified", False),
                    ("evidence.session.forwarding", True), ("evidence.session.hostKeysVerified", False),
                    ("evidence.session.normalLoginVerified", False), ("evidence.session.current", False),
                    ("evidence.session.switchVerified", True),
                    ("request.admin", True), ("request.role", "admin"), ("request.forwarding", True),
                    ("request.argv", ["/usr/bin/id"]))

    def test_reserved_names_and_overlong_logins_fail_even_when_all_records_agree(self):
        for uid in ("root", "admin", "automation", "ansible", "nobody", "alice_adm", "u" * 28):
            with self.subTest(uid=uid), self.assertRaisesRegex(gate.Rejected, "normal-login-required"):
                policy, request, evidence = example()
                policy["uid"] = request["login"] = request["account"] = uid
                evidence["session"].update(login=uid, account=uid)
                evidence["loginProof"]["uid"] = uid
                self.evaluate(policy, request, evidence)

    def test_route_cannot_be_chosen_by_caller_or_wrong_receiver(self):
        for tier in (0, 1, 2):
            operation = example("sudo", tier)
            wrong = "jump" if tier == 2 else None
            self.denied(operation, ("request.jump", wrong), ("request.target", "other"),
                        ("evidence.session.jump", "other"), ("evidence.session.routeVerified", False),
                        ("evidence.session.tier", False), ("evidence.session.client", "other"))
            operation[0]["jump"] = operation[1]["jump"] = operation[2]["session"]["jump"] = wrong
            with self.assertRaises(gate.Rejected):
                self.evaluate(*operation)

    def test_hardware_proofs_are_distinct_current_and_bound(self):
        records = example("switch")
        for field in ("loginProof", "stepUp"):
            for flag in ("verified", "yubiKeyFido2", "pinVerified", "userPresent", "userVerified",
                         "clientBound", "credentialCurrent"):
                self.denied(records, ("evidence." + field + "." + flag, False))
            for binding in ("client", "deviceKey", "target", "issuer", "session", "nonce", "purpose", "uid", "credential"):
                self.denied(records, ("evidence." + field + "." + binding, "foreign"))
        self.denied(records, ("policy.admin", None), ("policy.admin.uid", "bob_adm"),
                    ("policy.admin.switchAllowed", False), ("request.account", "bob_adm"),
                    ("evidence.stepUp", None), ("evidence.stepUp", records[2]["loginProof"]),
                    ("evidence.stepUp.verifiedAt", records[2]["loginProof"]["verifiedAt"]))
        records[0]["admin"]["credential"] = records[2]["stepUp"]["credential"] = "user-handle"
        with self.assertRaises(gate.Rejected):
            self.evaluate(*records)

    def test_account_suffix_does_not_confer_authority(self):
        records = example("switch")
        records[0]["admin"]["uid"] = records[1]["account"] = records[2]["stepUp"]["uid"] = "bob_adm"
        with self.assertRaisesRegex(gate.Rejected, "unapproved-admin-mapping"):
            self.evaluate(*records)
        records = example()
        records[0]["uid"] = records[1]["login"] = records[1]["account"] = "root"
        records[2]["session"].update(login="root", account="root")
        records[2]["loginProof"]["uid"] = "root"
        with self.assertRaisesRegex(gate.Rejected, "normal-login-required"):
            self.evaluate(*records)

    def test_command_does_not_imply_shell_or_other_command(self):
        records = example("sudo")
        for argv in (["/usr/bin/sudo", "-i"], ["/usr/bin/su"], ["/bin/sh"],
                     ["/usr/bin/env", "/usr/bin/id", "-u"], ["/usr/bin/id", "-u", "root"],
                     ["/usr/bin/id", "-u; /bin/sh"], ["id", "-u"], gate.COMMANDS["checkSshService"]):
            self.denied(records, ("request.argv", argv))
        self.denied(records, ("policy.admin.commands", ["*"]), ("policy.admin.commands", []),
                    ("evidence.session.account", "alice"), ("evidence.session.switchVerified", False),
                    ("evidence.session.switchNonce", "stale"), ("evidence.stepUp", None))
        root = example("rootShell")
        with self.assertRaisesRegex(gate.Rejected, "root-shell-not-granted"):
            self.evaluate(*root)
        root[0]["admin"]["rootShell"] = True
        self.denied(root, ("request.argv", ["/usr/bin/sudo", "su"]), ("request.argv", []),
                    ("evidence.session.switchVerified", False), ("policy.admin.rootShell", 1))

    def test_root_requires_another_fresh_admin_proof_bound_to_this_request(self):
        records = example("rootShell")
        records[0]["admin"]["rootShell"] = True
        evidence = records[2]
        stale = (datetime.now(timezone.utc) - timedelta(seconds=70)).isoformat()
        self.denied(records, ("evidence.rootProof", evidence["stepUp"]),
                    ("evidence.rootProof.verifiedAt", evidence["stepUp"]["verifiedAt"]),
                    ("evidence.rootProof.verifiedAt", stale), ("evidence.rootProof.expiresAt", stale),
                    ("evidence.rootProof.nonce", "switch-nonce"), ("evidence.rootProof.purpose", "switch"),
                    ("evidence.rootProof.session", "other"), ("evidence.rootProof.target", "other"),
                    ("evidence.rootProof.credential", "user-handle"), ("evidence.rootProof.uid", "alice"),
                    ("evidence.rootProof.pinVerified", False), ("evidence.rootProof.userPresent", False),
                    ("evidence.rootProof.userVerified", False))
        proof = evidence.pop("rootProof")
        with self.assertRaises(gate.Rejected):
            self.evaluate(*records)
        for action in ("login", "switch", "sudo"):
            self.denied(example(action), ("evidence.rootProof", proof))

    def test_replay_expiry_and_withdrawal(self):
        stale = (datetime.now(timezone.utc) - timedelta(seconds=70)).isoformat()
        future = (datetime.now(timezone.utc) + timedelta(seconds=10)).isoformat()
        records = example("sudo")
        self.denied(records, ("policy.approved", False), ("policy.expiresAt", stale),
                    ("evidence.observedAt", stale), ("evidence.observedAt", future),
                    ("evidence.expiresAt", stale), ("evidence.loginProof.verifiedAt", stale),
                    ("evidence.stepUp.verifiedAt", future), ("evidence.stepUp.expiresAt", stale),
                    ("evidence.grantsCurrent", False), ("evidence.operationBound", False),
                    ("evidence.nonceConsumedOnce", False), ("evidence.policyVerified", False))
        records[1]["nonce"] = records[2]["nonce"] = "switch-nonce"
        with self.assertRaises(gate.Rejected):
            self.evaluate(*records)

    def test_cli_withholds_missing_changed_and_ambiguous_evidence(self):
        records = example("switch")
        cmd = [sys.executable, gate.__file__, "--policy", self.paths[0],
               "--request", self.paths[1], "--evidence", self.paths[2]]
        for path, data in zip(self.paths, ("{}", '{"action":"login","action":"switch"}', "{}")):
            self.evaluate(*records)
            path.write_text(data)
            result = subprocess.run(cmd, text=True, capture_output=True)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(json.loads(result.stdout)["status"], "withheld")
            self.assertNotIn("alice", result.stdout)
            self.assertNotIn(str(path), result.stdout)


if __name__ == "__main__":
    unittest.main()
