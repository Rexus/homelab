"""Real temporary SSH user and approval agents with a simulated target admission and admin key."""
import base64
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import time
import unittest
from unittest.mock import patch
import test_ssh_issuer

from test_admin_webauthn import AdminKey
from test_ssh_crypto import OpenSSHFixture
from test_ssh_issuer import IssuanceFixture
from tier_repo_test_support import isolated_identity_cli


ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "shared/ansible/roles"
TIER = ROOT / "tier-0/ansible/roles"
ROLE_PATHS = [str(role / "files") for role in
              (SHARED / "host_elevation", TIER / "admin_approval", TIER / "ssh_issuer", TIER / "audit_receipt")]
sys.path[:0] = ROLE_PATHS
import admin_approval as broker
import audit_receipt
import elevation_state as target


def write(path, data):
    path.write_bytes(target.encode(data))
    path.chmod(0o600)


def receipt_profile():
    return dict(classification="audit-required", producer="admin-broker", scope="control-audit",
                endpoints=["https://receipt-1.example.test:8443", "https://receipt-2.example.test:8443"],
                stateStore="broker-registry", qualificationKeySHA256="1" * 64, authorityCAsha256="2" * 64)


def receipt(profile, operation, terminal, receipt_id):
    return VerifiedReceipt(operationIdentity=operation, eventIdentity=json.loads(terminal)["eventIdentity"],
                           contentIdentity=hashlib.sha256(terminal).hexdigest(),
                           authenticatedProducerIdentity=profile["producer"], receiverScopeIdentity=profile["scope"],
                           receiptIdentity=receipt_id)


class Elevation(IssuanceFixture):
    def setUp(self):
        super().setUp()
        self.cli(*self.proof("enroll"))
        issued = json.loads(self.cli(*self.proof("issue")))
        self.host, self.rp = self.root / "host", self.root / "approval"
        self.host.mkdir(mode=0o700)
        self.rp.mkdir(mode=0o700)
        ca = self.generate("approval-key")
        self.start_agent("approval-key")
        pin = " ".join(ca.read_text().split()[:2])
        for path in (self.host / "broker.pub", self.rp / "approval.pub"):
            path.write_text(pin + "\n")
            path.chmod(0o600)
        self.now = int(time.time())
        self.session = "42"
        self.grant = dict(subject="person-1", admin="samplea_adm", admin_subject="operator-1",
                          commands=["showEffectiveUid"],
                          root_shell=False, paired=True, until=self.now + 170)
        self.scope = dict(target="beta", jump="jump1", audience="tier1", grants={"samplea": self.grant})
        key = " ".join(self.device.read_text().split()[:2])
        self.entry = dict(subject="person-1", login="samplea", verified=True, session=self.session,
                          boot=Path("/proc/sys/kernel/random/boot_id").read_text().strip(),
                          target="beta", jump="jump1", audience="tier1", admitted=self.now,
                          expires=issued["expires"], serial=issued["serials"]["beta"],
                          key_id=hashlib.sha256(key.encode()).hexdigest())
        self.keys = dict(primary=AdminKey(), spare=AdminKey())
        self.keys["spare"].credential["user_handle"] = self.keys["primary"].credential["user_handle"]
        self.person = dict(subject="person-1", admin_subject="operator-1",
                           ordinary_ids=["ordinary-main", "ordinary-spare"],
                           pin_policy_verified=True, hardware_reviewed=True,
                           **{name: dict(k.credential, counter=0, until=self.now + 200)
                              for name, k in self.keys.items()})
        self.policy = dict(issuer_home=str(self.home), origin="https://approval.example.test",
                           scopes={"beta": self.scope}, admins={"samplea_adm": self.person})
        self.save()
        target.initialize(self.host)
        broker.initialize(self.rp)

    def save(self):
        write(self.rp / "policy.json", self.policy)
        write(self.host / "policy.json", self.scope)
        write(self.host / "session-42.json", self.entry)

    def begin(self, action="switch", slot="primary", count=1):
        body = target.request(self.host, self.session, action)
        options = broker.begin(self.rp, body, slot)["publicKey"]
        challenge = base64.urlsafe_b64decode(options["challenge"] + "===")
        return body, self.keys[slot].assertion(challenge, self.policy["origin"], count)

    def complete(self, body, proof):
        with patch.dict(os.environ, self.env, clear=True):
            return broker.complete(self.rp, body["nonce"], proof)

    def consume(self, action):
        return target.consume(self.host, "samplea", self.session, action, "samplea_adm")

    def switch(self, slot="primary"):
        reply = self.complete(*self.begin(slot=slot))
        self.assertEqual(target.accept(self.host, self.session, reply), {"status": "ready"})
        self.consume("switch")
        return reply

    def select_profile(self, field="audit", audited_issuer=True):
        previous, self.rp = self.rp, self.root / field
        self.rp.mkdir(mode=0o700)
        shutil.copyfile(previous / "approval.pub", self.rp / "approval.pub").chmod(0o600)
        self.policy.pop("retirement", None)
        self.policy[field] = receipt_profile()
        if field == "audit" and audited_issuer:
            issuer = test_ssh_issuer.AuditedSSH()
            issuer.tier = 1
            self.addCleanup(issuer.doCleanups)
            issuer.setUp()
            issuer.enroll()
            with patch.object(audit_receipt, "confirm", side_effect=issuer.receipt):
                issued = issuer.complete(issuer.proof("issue"))
            self.policy["issuer_home"] = str(issuer.home)
            self.entry.update(key_id=issuer.key_id, serial=issued["serials"]["beta"],
                              expires=issued["expires"], admitted=int(time.time()))
        self.save()
        broker.initialize(self.rp)

    def test_audited_switch_refuses_local_only_ssh_issuer(self):
        self.select_profile(audited_issuer=False)
        with self.assertRaises(ValueError):
            self.begin()

    def confirm(self, home, profile, operation, terminal):
        self.assertEqual((home, profile), (self.rp, self.policy["audit"]))
        return receipt(profile, operation, terminal, audit_receipt.digest(operation.encode()))

    def test_broker_profiles_cannot_swap_or_downgrade(self):
        self.select_profile("retirement")
        # A v2 profile selects retirement only and cannot opt in after initialization.
        with patch.object(audit_receipt, "confirm") as confirm:
            self.complete(*self.begin())
            confirm.assert_not_called()
        base = {k: v for k, v in self.policy.items() if k != "retirement"}
        write(self.rp / "policy.json", base | {"audit": receipt_profile()})
        with self.assertRaises(ValueError):
            self.begin()
        self.select_profile()
        for change in ({}, {"audit": None}, {"retirement": receipt_profile()},
                       {"audit": receipt_profile() | {"producer": "other"}},
                       {"audit": receipt_profile(), "retirement": receipt_profile()}):
            write(self.rp / "policy.json", base | change)
            with self.assertRaises(ValueError):
                self.begin()
            with self.assertRaises(ValueError):
                broker.retire(self.rp, **self.retirement())
        with target.transaction(self.rp) as db:
            db.execute("PRAGMA user_version=2")
        write(self.rp / "policy.json", base | {"retirement": receipt_profile()})
        with self.assertRaises(ValueError):
            self.begin()

    def test_one_profile_gates_switch_root_assessment_and_retirement(self):
        self.grant["root_shell"] = True
        self.select_profile()
        with patch.object(audit_receipt, "confirm", side_effect=self.confirm) as confirm:
            switched = self.switch()
            with target.transaction(self.rp) as db:
                [(original,)] = db.execute("SELECT challenge FROM requests").fetchall()
                db.execute("UPDATE requests SET challenge=X'00'")
            with self.assertRaises(ValueError):
                self.begin("rootShell", count=2)
            with target.transaction(self.rp) as db:
                db.execute("UPDATE requests SET challenge=?", (original,))
            body, proof = self.begin("rootShell", count=2)
            assessed = self.complete(body, proof)
            self.assertEqual(target.accept(self.host, self.session, assessed),
                             {"status": "assessed-only", "execution": "disabled"})
            with self.assertRaises(ValueError):
                self.consume("rootShell")
            self.assertEqual(broker.retire(self.rp, **self.retirement())["status"], "retired")
        terminals = [json.loads(call.args[3]) for call in confirm.call_args_list]
        self.assertEqual([(t["kind"], t["decision"]) for t in terminals],
                         [("admin-approval.switch", "approved"), ("admin-approval.root-shell", "approved"),
                          ("admin-approval.retire", "retired")])
        with target.transaction(self.rp) as db:
            rows = db.execute("SELECT state,terminal,receipt_id FROM audit_outbox ORDER BY rowid").fetchall()
            self.assertEqual(db.execute("SELECT released FROM approvals").fetchall(), [(1,), (1,)])
        self.assertEqual(len(rows), 2)
        for (state, terminal, rid), reply in zip(rows, (switched, assessed)):
            self.assertTrue(rid)
            self.assertEqual(json.loads(state)["signatureHash"], audit_receipt.digest(reply["signature"].encode()))
            self.assertEqual(json.loads(state)["decisionHash"], target.digest(reply["decision"]))
            self.assertNotIn(b"SSH SIGNATURE", state + terminal)
            self.assertNotIn(proof["response"]["signature"].encode(), state + terminal)
            self.assertNotIn(body["nonce"].encode(), terminal)

    def test_lost_approval_reply_reconciles_evidence_after_expiry_without_release(self):
        self.grant["root_shell"] = True
        self.select_profile()
        body, proof = self.begin()

        def lost(home, profile, operation, terminal):
            # A second writer must already see the decision and outbox together.
            with target.transaction(home) as db:
                self.assertEqual(db.execute("SELECT operation_id,terminal FROM audit_outbox").fetchall(),
                                 [(operation, terminal)])
                self.assertEqual(db.execute("SELECT nonce,released FROM approvals").fetchall(), [(body["nonce"], 0)])
            raise TimeoutError("lost reply")

        with patch.object(audit_receipt, "confirm", side_effect=lost) as first:
            with self.assertRaises(audit_receipt.Pending) as pending:
                self.complete(body, proof)
        self.assertIsInstance(pending.exception.__cause__, TimeoutError)
        operation = pending.exception.identities["operationIdentity"]
        with self.assertRaises(ValueError):
            self.complete(body, proof)
        with patch.object(broker, "sign") as sign, patch.object(broker.rp, "verify_assertion") as verify, \
                patch.object(audit_receipt, "confirm", side_effect=self.confirm) as confirm, \
                patch.object(time, "time", return_value=body["expires"] + 1):
            for _ in range(2):
                result = broker.reconcile(self.rp, operation)
                self.assertEqual(confirm.call_args, first.call_args)
                self.assertEqual(set(result), {"status", "operationIdentity", "eventIdentity",
                                               "contentIdentity", "receiptIdentity"})
                self.assertEqual(result["status"], "reconciled")
            sign.assert_not_called()
            verify.assert_not_called()
        with target.transaction(self.rp) as db:
            self.assertEqual(db.execute("SELECT released FROM approvals").fetchall(), [(0,)])
        # Even with a valid clock and matching admission, a reconciled-only
        # decision is never a released switch authorizing a root assessment.
        attempted = dict(body, action="rootShell", argv=target.ROOT_SHELL, switch=body["nonce"], nonce="f" * 64)
        with self.assertRaises(ValueError):
            broker.begin(self.rp, attempted, "primary")
        with self.assertRaises(ValueError):
            self.consume("switch")

    def test_consumed_approval_cannot_escape_outbox_failure_or_expiry(self):
        self.select_profile()
        body, proof = self.begin()
        with target.transaction(self.rp) as db:
            db.execute("CREATE TRIGGER blocked BEFORE INSERT ON audit_outbox BEGIN SELECT RAISE(IGNORE); END")
        with patch.object(audit_receipt, "confirm") as confirm:
            for _ in range(2):
                with self.assertRaises(ValueError):
                    self.complete(body, proof)
            confirm.assert_not_called()
        with target.transaction(self.rp) as db:
            self.assertEqual(db.execute("SELECT outcome FROM requests").fetchall(), [("withheld",)])
            self.assertEqual(db.execute("SELECT * FROM approvals").fetchall(), [])
            db.execute("DROP TRIGGER blocked")
        body, proof = self.begin(count=2)
        with patch.object(time, "time", return_value=body["created"]) as clock:
            def expired(*args):
                clock.return_value = body["expires"]
                return self.confirm(*args)

            with patch.object(audit_receipt, "confirm", side_effect=expired):
                with self.assertRaises(audit_receipt.Pending):
                    self.complete(body, proof)
        with target.transaction(self.rp) as db:
            self.assertEqual(db.execute("SELECT released FROM approvals").fetchall(), [(0,)])

    def test_no_approval_after_withdrawal_or_owner_drift_during_confirmation(self):
        self.select_profile()
        body, proof = self.begin()

        def withdraw(*args):
            with patch.object(audit_receipt, "confirm", side_effect=self.confirm):
                broker.retire(self.rp, **self.retirement())
            return self.confirm(*args)

        with patch.object(audit_receipt, "confirm", side_effect=withdraw):
            with self.assertRaises(audit_receipt.Pending) as pending:
                self.complete(body, proof)
        operation = pending.exception.identities["operationIdentity"]
        with target.transaction(self.rp) as db:
            self.assertEqual(db.execute("SELECT released FROM approvals").fetchall(), [(0,)])
            db.execute("UPDATE requests SET selection='changed'")
        with patch.object(audit_receipt, "confirm", side_effect=self.confirm):
            with self.assertRaises(audit_receipt.Pending):
                broker.reconcile(self.rp, operation)
        with target.transaction(self.rp) as db:
            self.assertEqual(db.execute("SELECT receipt FROM audit_outbox").fetchall(), [(None,)])

    def test_audited_approval_cli_never_discloses_material_when_witness_is_missing(self):
        self.select_profile()
        body, proof = self.begin()
        env = dict(self.env, PYTHONPATH=os.pathsep.join([*ROLE_PATHS, os.environ.get("PYTHONPATH", "")]))
        cmd = [sys.executable, "-B", isolated_identity_cli(broker.__file__, self.root), "--home", self.rp]
        response = subprocess.run([*cmd, "complete", "--nonce", body["nonce"]], env=env, input=target.encode(proof),
                                  capture_output=True, timeout=15)
        self.assertEqual((response.returncode, response.stdout), (2, b""), response.stderr)
        operation = json.loads(response.stderr)["operationIdentity"]
        self.assertEqual(json.loads(response.stderr), dict(status="pending", operationIdentity=operation))
        described = subprocess.run([*cmd, "describe", "--operation-id", operation], env=env, timeout=15,
                                   capture_output=True, check=True)
        self.assertEqual(set(json.loads(described.stdout)), {"operationIdentity", "eventIdentity", "contentIdentity",
                                                           "authenticatedProducerIdentity", "receiverScopeIdentity"})
        repeated = subprocess.run([*cmd, "reconcile", "--operation-id", operation], env=env, timeout=15,
                                  capture_output=True)
        self.assertEqual((repeated.returncode, repeated.stdout, repeated.stderr), (2, b"", response.stderr))

    def test_exact_command_once_after_switch_only(self):
        def command(name):
            return target.request(self.host, self.session, "sudo", name)
        with self.assertRaises(ValueError):
            command("showEffectiveUid")
        reply = self.switch()
        with self.assertRaises(ValueError):
            target.accept(self.host, self.session, reply)
        for name in ("checkSshService", "showEffectiveUid --help", "shell", "/usr/bin/id"):
            with self.assertRaises(ValueError):
                command(name)
        with self.assertRaises(ValueError):
            target.request(self.host, self.session, "rootShell")
        command("showEffectiveUid")

        def consume_once(_):
            try:
                return self.consume("sudo")["argv"]
            except ValueError:
                return None

        with ThreadPoolExecutor(max_workers=2) as pool:
            self.assertCountEqual(pool.map(consume_once, range(2)), [None, ["/usr/bin/id", "-u"]])
        command("showEffectiveUid")
        target.close(self.host, self.session)
        with self.assertRaises(ValueError):
            self.consume("sudo")
        with self.assertRaises(ValueError):
            target.request(self.host, self.session, "switch")

    def test_only_one_service_can_complete_the_same_approval(self):
        body, proof = self.begin()

        def finish(_):
            try:
                return broker.complete(self.rp, body["nonce"], proof)
            except ValueError:
                return None

        with patch.dict(os.environ, self.env, clear=True), ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(finish, range(2)))
        [accepted] = [result for result in results if result]
        target.accept(self.host, self.session, accepted)
        self.consume("switch")
        with self.assertRaises(ValueError):
            self.consume("switch")

    def test_login_alone_and_another_session_have_no_switch(self):
        with patch.dict(self.scope, {"grants": {}}):
            self.save()
            with self.assertRaises(KeyError):
                self.begin()
        self.save()
        approval = self.complete(*self.begin())
        write(self.host / "session-43.json", dict(self.entry, session="43"))
        target.request(self.host, "43", "switch")
        with self.assertRaises(ValueError):
            target.accept(self.host, "43", approval)
        with self.assertRaises(ValueError):
            target.consume(self.host, "samplea", "43", "switch", "samplea_adm")

    def test_spare_and_unrestricted_assessment_never_dispatch_a_shell(self):
        self.grant["root_shell"] = True
        self.save()
        old = self.switch("spare")
        request, response = self.begin("rootShell", "spare", 2)
        with self.assertRaises(ValueError):
            target.accept(self.host, self.session, old)
        result = target.accept(self.host, self.session, self.complete(request, response))
        self.assertEqual(result, {"status": "assessed-only", "execution": "disabled"})
        for action in ("rootShell", "sudo"):
            with self.assertRaises(ValueError):
                self.consume(action)

    def test_changed_assertion_burns_challenge_and_failed_counter_stays_withheld(self):
        body, response = self.begin()
        with self.assertRaises(ValueError):
            self.complete(body, dict(response, id="unknown"))
        with self.assertRaises(ValueError):
            self.complete(body, response)
        self.complete(*self.begin())
        with self.assertRaises(ValueError):
            self.complete(*self.begin(count=1))
        with self.assertRaises(ValueError):
            self.consume("switch")

    def test_reject_unverified_or_wrong_owner_and_unauthorized_session(self):
        for record, field, wrong in ((self.grant, "admin", "another_adm"), (self.grant, "paired", False),
                                     (self.entry, "verified", False), (self.entry, "jump", "jump0"),
                                     (self.entry, "boot", "other"), (self.entry, "login", "root"),
                                     (self.entry, "serial", 987654), (self.entry, "subject", "other"),
                                     (self.person, "hardware_reviewed", False),
                                     (self.person, "pin_policy_verified", False),
                                     (self.person, "spare", self.person["primary"]),
                                     (self.person, "ordinary_ids", ["other", self.person["primary"]["id"]])):
            with self.subTest(field=field), patch.dict(record, {field: wrong}):
                self.save()
                with self.assertRaises((ValueError, KeyError)):
                    self.begin()

    def test_broker_cannot_approve_withdrawn_ssh_device(self):
        request, response = self.begin()
        self.cli("withdraw", "--uid", "samplea")
        with self.assertRaises(ValueError):
            self.complete(request, response)
        with self.assertRaises(ValueError):
            self.consume("switch")

    def retirement(self, slot="primary"):
        key = self.keys[slot].credential
        return dict(admin="samplea_adm", subject="person-1", admin_subject="operator-1", slot=slot,
                    credential_sha256=hashlib.sha256(key["id"].encode("ascii")).hexdigest(), case_id="loss-1")

    def test_retirement_requires_exact_approvals_and_preserves_spare(self):
        body, proof = self.begin()
        fields = self.retirement()
        for field, value in (("subject", "other"), ("admin", "other_adm"), ("admin_subject", "recreated"),
                             ("slot", "spare"), ("credential_sha256", "0" * 64), ("case_id", "")):
            with self.subTest(field=field), self.assertRaises((ValueError, KeyError)):
                broker.retire(self.rp, **(fields | {field: value}))
        env = dict(os.environ, PYTHONPATH=os.pathsep.join(filter(None, [*ROLE_PATHS, os.getenv("PYTHONPATH")])))
        command = [sys.executable, "-B", isolated_identity_cli(broker.__file__, self.root), "--home", self.rp, "retire"]
        for field, value in fields.items():
            command.extend(["--" + field.replace("_", "-"), value])
        receipt = subprocess.run(command, env=env, capture_output=True, timeout=15, check=True)
        self.assertEqual(json.loads(receipt.stdout)["status"], "retired")
        self.assertNotIn(self.keys["primary"].credential["id"].encode(), receipt.stdout)
        with self.assertRaises(ValueError):
            broker.retire(self.rp, **fields)
        with self.assertRaises(ValueError):
            self.complete(body, proof)
        with self.assertRaises(ValueError):
            self.begin()
        self.switch("spare")

    def test_retirement_beats_signing_and_restored_policy_or_relabelled_key(self):
        body, proof = self.begin()
        signer = broker.sign

        def lose_key(home, decision):
            signature = signer(home, decision)
            broker.retire(home, **self.retirement())
            return signature

        with patch.object(broker, "sign", lose_key), self.assertRaises(ValueError):
            self.complete(body, proof)
        primary = self.person["primary"]
        fresh = AdminKey().credential
        for changes in (dict(id=fresh["id"]), dict(public_key=fresh["public_key"]), {}):
            with self.subTest(changed=list(changes)), patch.dict(primary, changes):
                self.save()
                with self.assertRaises(ValueError):
                    self.begin()
        self.switch("spare")

    def test_original_registry_keeps_counters_and_cannot_recreate_missing_retirements(self):
        self.complete(*self.begin(slot="spare"))
        with target.transaction(self.rp) as db:
            # Reproduce the original three-table schema on this disposable registry.
            db.execute("DROP TABLE retired")
            db.execute("PRAGMA user_version=0")
        broker.retire(self.rp, **self.retirement())
        with self.assertRaises(ValueError):
            self.complete(*self.begin(slot="spare"))
        self.complete(*self.begin(slot="spare", count=2))
        with target.transaction(self.rp) as db:
            db.execute("DROP TABLE retired")
        with self.assertRaises(sqlite3.OperationalError):
            self.begin()

    def test_replacement_does_not_inherit_retired_keys_switch(self):
        self.grant["root_shell"] = True
        self.save()
        self.switch()
        broker.retire(self.rp, **self.retirement())
        self.keys["primary"] = AdminKey()
        self.person["primary"].update(self.keys["primary"].credential,
                                      user_handle=self.person["spare"]["user_handle"])
        self.save()
        with self.assertRaises(ValueError):
            self.begin("rootShell")

    def test_recreated_account_cannot_inherit_the_previous_credential(self):
        self.complete(*self.begin())
        self.person["admin_subject"] = "replacement-id"
        self.save()
        with self.assertRaises(ValueError):
            self.begin(count=2)
        self.grant["admin_subject"] = "replacement-id"
        self.save()
        with self.assertRaises(ValueError):
            self.complete(*self.begin(count=2))

    def test_tampering_session_closure_and_expiry(self):
        body, proof = self.begin()
        approval = self.complete(body, proof)
        with self.assertRaises(ValueError):
            self.complete(body, proof)
        with self.assertRaises(sqlite3.IntegrityError):
            broker.begin(self.rp, body, "primary")
        forged = deepcopy(approval)
        forged["decision"]["until"] += 1
        with self.assertRaises(subprocess.CalledProcessError):
            target.accept(self.host, self.session, forged)
        target.accept(self.host, self.session, approval)
        with patch.object(time, "time", return_value=body["expires"]):
            with self.assertRaises(ValueError):
                self.consume("switch")
        (self.host / "session-42.json").unlink()
        with self.assertRaises(FileNotFoundError):
            self.consume("switch")

    def test_recheck_grant_before_consumption(self):
        self.switch()
        target.request(self.host, self.session, "sudo", "showEffectiveUid")
        self.grant["commands"] = []
        self.save()
        with self.assertRaises(ValueError):
            self.consume("sudo")

    @unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
    def test_stage_broker_with_reused_issuer_and_target_contracts(self):
        play = ROOT / "tier-0/ansible/playbooks/deployment/admin-approval.yml"
        import yaml
        isolated = self.root / "review.json"
        isolated.write_text(json.dumps([yaml.safe_load(play.read_text())[-1]]))
        env = dict(os.environ, ANSIBLE_ROLES_PATH=f"{TIER}:{SHARED}", TMPDIR=str(self.root))
        result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(isolated)],
                                env=env, cwd=self.root, timeout=120, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        [review] = self.root.glob("homelab-admin-approval.*")
        self.assertEqual({p.name for p in review.iterdir()},
                         {"admin_approval.py", "admin_webauthn.py", "elevation_commands.py",
                          "elevation_state.py", "ssh_issuer.py", "ssh_crypto.py", "requirements.txt",
                          "audit_receipt.py"})
        subprocess.run([sys.executable, "-B", review / "admin_approval.py", "--help"],
                       cwd=self.root, check=True, capture_output=True, timeout=15)


class VerifiedReceipt(dict):
    """Simulate a current qualification unless a test explicitly withdraws it."""

    def check_current(self):
        pass


class ReceiptRetirement(OpenSSHFixture):
    """Local owner transactions. Simulated confirmations never qualify a real site."""

    def setUp(self):
        super().setUp()
        self.home = self.root / "broker"
        self.home.mkdir(mode=0o700)
        pin = self.home / "approval.pub"
        pin.write_bytes(self.ca.read_bytes())
        pin.chmod(0o600)
        person = dict(subject="person-1", admin_subject="operator-1", hardware_reviewed=True,
                      pin_policy_verified=True, ordinary_ids=["ordinary-primary", "ordinary-spare"],
                      primary=dict(AdminKey().credential, counter=0), spare=dict(AdminKey().credential, counter=0))
        person["spare"]["user_handle"] = person["primary"]["user_handle"]
        self.person = person
        self.profile = receipt_profile()
        self.policy = dict(origin="https://approval.example.test", admins={"samplea_adm": person},
                           retirement=self.profile)
        write(self.home / "policy.json", self.policy)
        broker.initialize(self.home)
        self.request = self.selection("primary", "private-case-1")

    def selection(self, slot, case):
        fingerprint = hashlib.sha256(self.person[slot]["id"].encode("ascii")).hexdigest()
        return dict(admin="samplea_adm", subject="person-1", admin_subject="operator-1",
                    slot=slot, credential_sha256=fingerprint, case_id=case)

    def stored(self):
        with target.transaction(self.home) as db:
            return db.execute("""SELECT operation_id,event_id,terminal,original,receipt_id,receipt
                                 FROM retirement_outbox""").fetchall()

    def receipt(self, home, profile, operation, terminal):
        self.assertEqual((home, profile), (self.home, self.profile))
        return receipt(profile, operation, terminal, "e" * 64)

    def test_cli_withholds_result_until_both_authorities_qualify(self):
        script = isolated_identity_cli(broker.__file__, self.root)
        command = [sys.executable, "-B", script, "--home", self.home, "retire"]
        for field, value in self.request.items():
            command.extend(["--" + field.replace("_", "-"), value])
        env = dict(self.env, PYTHONPATH=os.pathsep.join([*ROLE_PATHS, os.environ.get("PYTHONPATH", "")]))
        for _ in range(2):
            # The real verifier must refuse without the protected state witness.
            response = subprocess.run(command, env=env, capture_output=True, timeout=15)
            self.assertEqual(response.returncode, 2, response.stderr)
            self.assertEqual(response.stdout, b"")
            [(op, event, terminal, original, acceptance, receipt)] = self.stored()
            self.assertEqual(json.loads(response.stderr), dict(status="pending", operationIdentity=op,
                             eventIdentity=event, contentIdentity=hashlib.sha256(terminal).hexdigest()))
            self.assertEqual((acceptance, receipt), (None, None))
            self.assertEqual(json.loads(original)["case_id"], self.request["case_id"])
            for value in self.request.values():
                self.assertNotIn(value.encode(), terminal + response.stderr)
            with target.transaction(self.home) as db:
                [record] = db.execute("SELECT id_hash,key_hash,binding,slot,case_id,retired_at FROM retired").fetchall()
            request_hash = target.digest([self.request[field] for field in (
                "admin", "subject", "admin_subject", "slot", "credential_sha256", "case_id")])
            self.assertEqual(terminal, audit_receipt.terminal(op, event, "admin-approval.retire", "retired",
                             target.digest([op, event, request_hash, record, json.loads(original)])))
        with target.transaction(self.home) as db:
            with self.assertRaises(ValueError):
                broker.active_registration(db, self.person["primary"])
            broker.active_registration(db, self.person["spare"])

    def test_rollback_on_outbox_write_failure(self):
        with target.transaction(self.home) as db:
            db.execute("""CREATE TRIGGER blocked BEFORE INSERT ON retirement_outbox
                          BEGIN SELECT RAISE(ABORT, 'no space'); END""")
        with patch.object(audit_receipt, "confirm") as confirm, self.assertRaises(sqlite3.IntegrityError):
            broker.retire(self.home, **self.request)
        confirm.assert_not_called()
        with target.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT * FROM retired").fetchall(), [])
        self.assertEqual(self.stored(), [])

    def test_silently_suppressed_outbox_insert_rolls_back_retirement(self):
        with target.transaction(self.home) as db:
            db.execute("""CREATE TRIGGER blocked BEFORE INSERT ON retirement_outbox
                          BEGIN SELECT RAISE(IGNORE); END""")
        with patch.object(audit_receipt, "confirm") as confirm, self.assertRaises(ValueError):
            broker.retire(self.home, **self.request)
        confirm.assert_not_called()
        self.assertEqual(self.stored(), [])
        with target.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT * FROM retired").fetchall(), [])

    def test_suppressed_or_altered_receipt_write_withholds_success(self):
        with patch.object(audit_receipt, "confirm", side_effect=self.receipt):
            for trigger in ("BEFORE UPDATE ON retirement_outbox BEGIN SELECT RAISE(IGNORE); END",
                            """AFTER UPDATE OF receipt_id ON retirement_outbox
                               BEGIN UPDATE retirement_outbox SET receipt=X'00'; END"""):
                with target.transaction(self.home) as db:
                    db.execute("CREATE TRIGGER blocked " + trigger)
                with self.assertRaises(broker.RetirementPending):
                    broker.retire(self.home, **self.request)
                [(op, event, terminal, original, acceptance, receipt)] = self.stored()
                self.assertEqual((acceptance, receipt), (None, None))
                with target.transaction(self.home) as db:
                    db.execute("DROP TRIGGER blocked")
            self.assertEqual(target.encode(broker.retire(self.home, **self.request)), original)
            self.assertEqual(self.stored()[0][:4], (op, event, terminal, original))

    def test_qualification_must_still_hold_before_confirmation_commit_and_on_retry(self):
        with patch.object(audit_receipt, "confirm", side_effect=self.receipt):
            for accepted in (False, True):
                with patch.object(VerifiedReceipt, "check_current", side_effect=ValueError("expired")) as current:
                    with self.assertRaises(broker.RetirementPending):
                        broker.retire(self.home, **self.request)
                    current.assert_called_once_with()
                self.assertEqual(self.stored()[0][-1] is not None, accepted)
                result = broker.retire(self.home, **self.request)
                self.assertEqual(target.encode(result), self.stored()[0][3])

    def test_record_and_request_remain_bound_after_slot_replacement(self):
        with patch.object(audit_receipt, "confirm", side_effect=self.receipt):
            result = broker.retire(self.home, **self.request)
        stored = self.stored()
        self.person["primary"] = dict(AdminKey().credential, counter=0,
                                      user_handle=self.person["spare"]["user_handle"])
        write(self.home / "policy.json", self.policy)
        with target.transaction(self.home) as db:
            [(key_hash, binding)] = db.execute("SELECT key_hash,binding FROM retired").fetchall()
        with patch.object(audit_receipt, "confirm", side_effect=self.receipt) as confirm:
            for changed in (("0" * 64, binding), (key_hash, "1" * 64)):
                with target.transaction(self.home) as db:
                    db.execute("UPDATE retired SET key_hash=?,binding=?", changed)
                with self.assertRaises(ValueError):
                    broker.retire(self.home, **self.request)
            changed_request = self.request | {"subject": "changed"}
            with target.transaction(self.home) as db:
                db.execute("UPDATE retired SET key_hash=?,binding=?", (key_hash, binding))
                db.execute("UPDATE retirement_outbox SET request_hash=?", (target.digest(list(changed_request.values())),))
            with self.assertRaises(ValueError):
                broker.retire(self.home, **changed_request)
            confirm.assert_not_called()
            with target.transaction(self.home) as db:
                db.execute("UPDATE retirement_outbox SET request_hash=?", (target.digest(list(self.request.values())),))
            self.assertEqual(broker.retire(self.home, **self.request), result)
            self.assertEqual(self.stored(), stored)

    def test_lost_reply_and_replacement_reconcile_only_original_retirement(self):
        def lost(*args):
            # A second connection can see both changes before any external receipt.
            [(op, _, terminal, _, _, _)] = self.stored()
            self.assertEqual((op, terminal), args[2:])
            raise TimeoutError("lost reply")

        with patch.object(audit_receipt, "confirm", side_effect=lost) as first:
            with self.assertRaises(broker.RetirementPending) as pending:
                broker.retire(self.home, **self.request)
        self.assertIsInstance(pending.exception.__cause__, TimeoutError)
        [(op, event, terminal, original, _, _)] = self.stored()
        self.person["primary"] = dict(AdminKey().credential, counter=0,
                                      user_handle=self.person["spare"]["user_handle"])
        write(self.home / "policy.json", self.policy)
        with patch.object(audit_receipt, "confirm", side_effect=self.receipt) as confirm:
            for _ in range(2):
                result = broker.retire(self.home, **self.request)
                self.assertEqual(target.encode(result), original)
                self.assertEqual(confirm.call_args, first.call_args)
        acceptance = self.receipt(self.home, self.profile, op, terminal)
        self.assertEqual(self.stored(), [(op, event, terminal, original, "e" * 64, target.encode(acceptance))])
        with target.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT count(*) FROM retired").fetchone(), (1,))
            broker.active_registration(db, self.person["primary"])
        for change in ({"receiptIdentity": "c" * 64}, {"contentIdentity": "0" * 64},
                       {"authenticatedProducerIdentity": "other"}, {"receiverScopeIdentity": "other"},
                       {"operationIdentity": event}, {"eventIdentity": op}, {"unknown": True}):
            forged = VerifiedReceipt(acceptance | change)
            with self.subTest(change=change), patch.object(audit_receipt, "confirm", return_value=forged):
                with self.assertRaises(broker.RetirementPending):
                    broker.retire(self.home, **self.request)
        with patch.object(audit_receipt, "confirm", side_effect=TimeoutError()):
            with self.assertRaises(broker.RetirementPending):
                broker.retire(self.home, **self.request)
        self.assertEqual(self.stored()[0][-1], target.encode(acceptance))

    def test_no_alternate_identity_or_second_request_for_the_same_case(self):
        with self.assertRaises(broker.RetirementPending):
            broker.retire(self.home, **self.request)
        stored = self.stored()
        with patch.object(audit_receipt, "confirm") as confirm:
            for changes in (dict(case_id="different"), dict(subject="other"), dict(admin="other_adm"),
                            dict(admin_subject="replacement"), dict(credential_sha256="7" * 64),
                            dict(slot="spare"), self.selection("spare", self.request["case_id"])):
                with self.subTest(changes=changes), self.assertRaises(ValueError):
                    broker.retire(self.home, **(self.request | changes))
        confirm.assert_not_called()
        self.assertEqual(self.stored(), stored)
        with patch.object(broker.secrets, "token_hex", side_effect=[stored[0][0], "a" * 64]):
            with self.assertRaises(sqlite3.IntegrityError):
                broker.retire(self.home, **self.selection("spare", "new-case"))
        with target.transaction(self.home) as db:
            broker.active_registration(db, self.person["spare"])

    def test_profile_is_bound_at_initialization_and_cannot_downgrade(self):
        base = {k: v for k, v in self.policy.items() if k != "retirement"}
        for changed in (base, dict(base, retirement=None), dict(base, retirement=self.profile | {"producer": "other"}),
                        dict(base, retirement=self.profile | {"classification": "unknown"})):
            write(self.home / "policy.json", changed)
            with self.assertRaises(ValueError):
                broker.retire(self.home, **self.request)
        self.assertEqual(self.stored(), [])
        other = self.root / "other"
        other.mkdir(mode=0o700)
        shutil.copyfile(self.home / "approval.pub", other / "approval.pub").chmod(0o600)
        write(other / "policy.json", dict(base, retirement={"classification": "unknown"}))
        with self.assertRaises(ValueError):
            broker.initialize(other)
        self.assertFalse((other / "elevation.db").exists())
        write(other / "policy.json", base)
        broker.initialize(other)
        write(other / "policy.json", self.policy)
        with self.assertRaises(ValueError):
            broker.retire(other, **self.request)
        with target.transaction(other) as db:
            self.assertEqual(db.execute("PRAGMA user_version").fetchone(), (1,))
        with target.transaction(self.home) as db:
            db.execute("PRAGMA user_version=1")
        write(self.home / "policy.json", base)
        with self.assertRaises(ValueError):
            broker.retire(self.home, **self.request)

    def test_concurrent_retries_return_one_outcome(self):
        def attempt(_):
            return broker.retire(self.home, **self.request)

        with patch.object(audit_receipt, "confirm", side_effect=self.receipt) as confirm:
            with ThreadPoolExecutor(max_workers=2) as pool:
                first, second = pool.map(attempt, range(2))
        self.assertEqual(first, second)
        self.assertEqual(confirm.call_args_list[0], confirm.call_args_list[1])
        self.assertEqual(len(self.stored()), 1)


if __name__ == "__main__":
    unittest.main()
