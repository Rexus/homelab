"""Exercise atomic mapping withdrawal with private synthetic accounts and a simulated receipt authority."""

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import socket
import sys
import tempfile
import types
import unittest
from unittest.mock import patch

import yaml

import test_tier_workstation_fido2 as enrollment
import test_withdraw_mapping as reduction
from tier_repo_test_support import UPSTREAM

ROLE = enrollment.ROLE
HOST = enrollment.HOST
CLIENT = UPSTREAM / "tier-0/ansible/roles/audit_receipt/files/audit_receipt.py"
PROFILE = dict(classification="audit-required", producer="workstation", scope="control",
               endpoints=["https://a.example.test:443", "https://b.example.test:443"], stateStore="client-1",
               qualificationKeySHA256="a" * 64, authorityCAsha256="b" * 64)


def load(path):
    spec = importlib.util.spec_from_file_location(path.stem, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def private(path, data):
    path.write_bytes(data)
    path.chmod(0o600)


def account(name):
    return types.SimpleNamespace(pw_name=name, pw_uid=1000 + ord(name[-1]))


def digest(data):
    return hashlib.sha256(data).hexdigest()


class Live(dict):
    def check_current(self):
        pass


@unittest.skipUnless(sys.platform == "linux" and os.geteuid(), "Use a private unprivileged Linux fixture")
class MappingReceipt(unittest.TestCase):
    def setUp(self, *, profile_factory=None):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        base = Path(temporary.name)
        self.root, self.pam = base / "mapping", base / "pam"
        self.root.mkdir(mode=0o700)
        self.pam.mkdir()
        self.worker = load(ROLE / "files/mapping_receipt.py")
        self.worker.audit = load(CLIENT)
        self.worker.mapping = load(ROLE / "files/withdraw_mapping.py")
        self.worker.ROOT = self.worker.mapping.ROOT = self.root
        self.worker.PAM = self.worker.mapping.PAM = self.pam
        self.worker.GLOBAL = base / "unwanted-defaults"
        for mock in (patch.object(socket, "getfqdn", return_value=HOST),
                     patch.object(self.worker.mapping.pwd, "getpwnam", account)):
            mock.start()
            self.addCleanup(mock.stop)
        self.selector = self.root / "current"
        self.active = self.selector / "mapping"
        self.users = ["samplea", "sampleb", "samplec"]
        self.rows = {uid: reduction.mapping_row(uid, i * 2 + 1) for i, uid in enumerate(self.users)}
        self.vendor = b"auth substack system-auth\naccount include system-auth\n"
        for name in self.worker.SERVICES:
            private(self.pam / name, self.vendor)
        self.auth = (ROLE / "templates/auth.j2").read_text().replace(
            "/etc/homelab-fido2/{{ mapping }}", str(self.active)).replace("{{ workstation_fido2.host }}", HOST)
        self.profile = profile_factory(self.root, "workstation", "client-1") if profile_factory else PROFILE
        self.execute("select", dict(host=HOST, audit=self.profile))
        self.initial = self.approval(self.users)
        self.execute("activate", self.initial)
        for name in self.worker.SERVICES:
            policy = "# BEGIN HOMELAB LOCAL FIDO2\n" + self.auth + "# END HOMELAB LOCAL FIDO2\n"
            private(self.pam / name, policy.encode() + self.vendor)
        self.execute("verify", self.initial)
        if not profile_factory:
            self.sender = patch.object(self.worker.audit, "confirm", side_effect=self.reply)
            self.confirm = self.sender.start()
            self.addCleanup(self.sender.stop)

    def execute(self, action, request):
        return self.worker.execute(action, payload=dict(selection=request, auth=self.auth))

    def approval(self, users, removed=None):
        data = b"".join(self.rows[uid] for uid in users)
        request = dict(action="activate", host=HOST, uids=users, audit=dict(self.profile), approval="activate " + HOST,
                       reviewed_sha256=digest(data), alternate_routes_closed=True,
                       recovery_verified=True, both_keys_verified=True)
        pending = self.root / ("pending-" + digest(":".join([HOST, *users]).encode()))
        isolated = self.pam / "homelab-fido2-test"
        isolated.write_text(self.auth.replace(str(self.active), str(pending)))
        isolated.chmod(0o644)
        if removed:
            source = digest(self.active.read_bytes())
            request["withdraw"] = dict(uid=removed, approved_sha256=source)
            review = self.worker.mapping.prepare(HOST, removed, source, users)
            self.assertEqual(self.worker.mapping.prepare(HOST, removed, source, users, review), digest(data))
        else:
            private(pending, data)
        private(self.root / ("approved-" + digest(data)), data)
        return request

    def reply(self, root, profile, operation, body):
        self.assertEqual(root, self.root)
        self.assertEqual(profile, PROFILE)
        self.assertNotIn(b"sample", body)
        event = json.loads(body)
        self.assertEqual(event["kind"], "workstation.withdraw")
        self.assertEqual(event["decision"], "withdrawn")
        return Live(operationIdentity=operation, eventIdentity=event["eventIdentity"], contentIdentity=digest(body),
                    authenticatedProducerIdentity=profile["producer"], receiverScopeIdentity=profile["scope"],
                    receiptIdentity=digest(operation.encode()))

    def test_denial_survives_pending_and_reconciliation_never_replays_activation(self):
        before = [p.read_bytes() for p in (self.pam / name for name in self.worker.SERVICES)]
        first = self.approval(["samplea", "samplec"], "sampleb")
        self.confirm.side_effect = TimeoutError()
        with self.assertRaises(TimeoutError):
            self.execute("activate", first)
        self.assertEqual(self.active.read_bytes(), self.rows["samplea"] + self.rows["samplec"])
        expected = self.worker.execute("describe")
        operation = expected["operationIdentity"]
        original = self.confirm.call_args.args
        self.assertEqual(self.selector.readlink().parts[0], "generations")
        self.assertEqual((self.selector / "terminal.json").read_bytes(), original[3])
        self.assertEqual(expected["contentIdentity"], digest(original[3]))
        with self.assertRaises(ValueError):
            self.execute("activate", first)
        with self.assertRaises(ValueError):
            self.execute("verify", {key: value for key, value in first.items() if key != "withdraw"})
        self.assertEqual(self.confirm.call_count, 1)
        second = self.approval(["samplea"], "samplec")
        self.confirm.side_effect = self.reply
        confirmed = self.execute("activate", second)
        self.assertEqual(confirmed["status"], "withdrawn")
        self.assertNotEqual(confirmed["operationIdentity"], operation)
        self.assertEqual(self.active.read_bytes(), self.rows["samplea"])
        self.assertEqual(before, [(self.pam / name).read_bytes() for name in self.worker.SERVICES])
        self.assertEqual(self.worker.describe(operation), expected)
        with patch.object(self.worker, "commit", side_effect=AssertionError("replayed")):
            for _ in range(2):
                result = self.worker.execute("reconcile", operation)
                self.assertEqual(result["status"], "reconciled")
                self.assertEqual(self.confirm.call_args.args, original)
        self.assertEqual(self.active.read_bytes(), self.rows["samplea"])
        self.assertEqual(len(list((self.root / "receipts").iterdir())), 2)
        with self.assertRaises(ValueError):
            self.worker.execute("reconcile", "0" * 64)

    def test_interruption_before_selector_swap_retains_the_exact_original_event(self):
        first = self.approval(["samplea", "samplec"], "sampleb")
        old = self.selector.readlink()
        with patch.object(os, "replace", side_effect=InterruptedError()), self.assertRaises(InterruptedError):
            self.execute("activate", first)
        self.assertEqual(self.selector.readlink(), old)
        terminal, = (self.root / "generations").glob("*/terminal.json")
        original = terminal.read_bytes()
        with self.assertRaises(ValueError):
            self.worker.describe()
        self.confirm.assert_not_called()
        result = self.execute("activate", first)
        self.assertEqual(self.confirm.call_args.args[3], original)
        self.assertEqual(result["contentIdentity"], digest(original))

    def test_freshness_identity_collision_and_witness_are_enforced_after_commit(self):
        request = self.approval(["samplea", "samplec"], "sampleb")
        with patch.object(Live, "check_current", side_effect=ValueError("expired")), self.assertRaises(ValueError):
            self.execute("activate", request)
        details = self.worker.describe()
        operation = details["operationIdentity"]
        self.assertNotIn(b"sampleb", self.active.read_bytes())
        for field in [*details, "receiptIdentity"]:
            def changed(*args):
                live = self.reply(*args)
                live[field] = "wrong"
                return live

            self.confirm.side_effect = changed
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.worker.execute("reconcile", operation)
        self.confirm.side_effect = self.reply
        self.worker.execute("reconcile", operation)
        original = (self.root / "receipts" / (operation + ".json")).read_bytes()
        self.confirm.side_effect = lambda *args: Live(self.reply(*args) | dict(receiptIdentity="f" * 64))
        with self.assertRaises(ValueError):
            self.worker.execute("reconcile", operation)
        self.assertEqual((self.root / "receipts" / (operation + ".json")).read_bytes(), original)
        other = self.approval(["samplea"], "samplec")
        with patch.object(os, "urandom", side_effect=[bytes.fromhex(operation), b"g" * 32]), \
                self.assertRaises(ValueError):
            self.execute("activate", other)
        self.assertIn(b"samplec", self.active.read_bytes())

    def test_changed_selection_route_or_roster_cannot_be_substituted(self):
        active = self.active.read_bytes()
        current = self.selector.readlink()
        request = self.approval(["samplea", "samplec"], "sampleb")
        for change in (dict(recovery_verified=False), dict(both_keys_verified=False), dict(alternate_routes_closed=False),
                       dict(withdraw=None), dict(withdraw=dict(uid="samplea", approved_sha256=digest(active))),
                       dict(withdraw=dict(uid="sampleb", approved_sha256="a" * 64)),
                       dict(audit=dict(PROFILE, scope="other")), dict(approval="activate other")):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.execute("activate", request | change)
        for name in self.worker.SERVICES:
            path = self.pam / name
            original = path.read_bytes()
            for replacement in (b"auth sufficient pam_permit.so\n" + original,
                                original.replace(b"current/mapping", b"alternate"),
                                original.replace(b"pinverification=1", b"pinverification=0")):
                path.write_bytes(replacement)
                with self.assertRaises(ValueError):
                    self.execute("activate", request)
            path.write_bytes(original)
        self.worker.GLOBAL.touch()
        with self.assertRaises(ValueError):
            self.execute("activate", request)
        self.assertEqual(self.selector.readlink(), current)
        self.assertEqual(self.active.read_bytes(), active)
        self.confirm.assert_not_called()

    def test_concurrent_newer_withdrawal_does_not_restore_either_removed_pair(self):
        first = self.approval(["samplea", "samplec"], "sampleb")

        def advancing(*args):
            self.confirm.side_effect = self.reply
            newer = self.approval(["samplea"], "samplec")
            self.execute("activate", newer)
            return self.reply(*args)

        self.confirm.side_effect = advancing
        self.assertEqual(self.execute("activate", first)["status"], "withdrawn")
        self.assertEqual(self.active.read_bytes(), self.rows["samplea"])

    def test_rollbacks_and_tampered_frozen_records_never_attest(self):
        request = self.approval(["samplea", "samplec"], "sampleb")
        previous = self.selector.readlink()
        outcome = self.execute("activate", request)
        latest = self.selector.readlink()
        self.selector.unlink()
        self.selector.symlink_to(previous)
        with self.assertRaises(ValueError):
            self.worker.describe()
        with self.assertRaises(ValueError):
            self.execute("activate", request)
        self.selector.unlink()
        self.selector.symlink_to(latest)
        path = self.selector / "terminal.json"
        path.chmod(0o600)
        path.write_bytes(path.read_bytes() + b"\n")
        path.chmod(0o400)
        with self.assertRaises(ValueError):
            self.worker.execute("reconcile", outcome["operationIdentity"])
        self.assertEqual(self.confirm.call_count, 1)


@unittest.skipUnless(sys.platform == "linux" and os.geteuid() and shutil.which("ansible-playbook"),
                     "Requires unprivileged Linux and native Ansible")
class WorkstationRole(unittest.TestCase):
    def test_selected_role_switches_one_mapping_and_refuses_rollback_with_receipt_pending(self):
        fixture = enrollment.WorkstationFido2()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.fixture()
        # The existing role fixture redirects every system path and disables become and package management.
        # Substitute only account/host lookup, isolated module paths and the unavailable receipt transport.
        client = fixture.root / "roles/audit_receipt/files/audit_receipt.py"
        client.parent.mkdir(parents=True)
        shutil.copyfile(CLIENT, client)
        lib = fixture.root / "usr/local/libexec/homelab/workstation_fido2"
        wrapper = fixture.root / "fixture.py"
        wrapper.write_text(f"""
import json, os, sys, socket, types
from pathlib import Path
assert os.geteuid() != 0
sys.path.insert(0, {str(lib)!r})
import mapping_receipt as worker
import audit_receipt, withdraw_mapping
worker.audit, worker.mapping = audit_receipt, withdraw_mapping
worker.PAM = withdraw_mapping.PAM = Path({str(fixture.pam)!r})
worker.ROOT = withdraw_mapping.ROOT = Path({str(fixture.mapping)!r})
worker.GLOBAL = worker.ROOT / 'no-global-config'
socket.getfqdn = lambda: {HOST!r}
withdraw_mapping.pwd.getpwnam = lambda name: types.SimpleNamespace(pw_name=name, pw_uid=1000+ord(name[-1]))
def offline(*args):
    raise TimeoutError('no external contact')
audit_receipt.confirm = offline
try:
    result = worker.execute(sys.argv[1], payload=json.load(sys.stdin))
except Exception as error:
    Path({str(fixture.root / "outcome")!r}).write_text(type(error).__name__)
    raise
print(json.dumps(result))
""")
        task_file = fixture.root / "roles/workstation_fido2/tasks/main.yml"
        tasks = yaml.safe_load(task_file.read_text())
        for task in tasks:
            for step in task.get("block", [task]):
                if command := step.get("ansible.builtin.command"):
                    argv = command["argv"]
                    self.assertEqual(argv[2], str(lib / "mapping_receipt.py"))
                    argv[:3] = [sys.executable, "-IB", str(wrapper)]
        task_file.write_text(yaml.safe_dump(tasks, sort_keys=False))
        fixture.run_play("stage", audit=PROFILE)
        self.assertEqual((lib / "audit_receipt.py").read_bytes(), CLIENT.read_bytes())
        pending = Path((fixture.pam / "homelab-fido2-test").read_text().split("authfile=")[1].split()[0])
        first = reduction.mapping_row("samplea", 1)
        full = first + reduction.mapping_row("sampleb", 3)
        private(pending, full)
        approval = dict(approval="activate " + HOST, recovery_verified=True, both_keys_verified=True,
                        alternate_routes_closed=True, reviewed_sha256=digest(full), audit=PROFILE)
        fixture.run_play("activate", **approval)
        policies = [service.read_bytes() for service in fixture.services]
        active = fixture.mapping / "current/mapping"
        self.assertEqual(active.read_bytes(), full)
        for text in policies:
            self.assertIn(b"authfile=" + os.fsencode(active) + b" ", text)
        fixture.run_play("stage", audit=PROFILE, uids=["samplea"])
        reduction.prepare(fixture.mapping, fixture.pam, HOST, "sampleb", digest(full), ["samplea"], digest(first))
        approval.update(uids=["samplea"], reviewed_sha256=digest(first),
                        withdraw=dict(uid="sampleb", approved_sha256=digest(full)))
        fixture.run_play("activate", reject=True, **approval)
        self.assertEqual((fixture.root / "outcome").read_text(), "TimeoutError")
        self.assertEqual(active.read_bytes(), first)
        fixture.run_play("rollback", reject=True, uids=[], approval="rollback " + HOST, recovery_verified=True)
        self.assertEqual([p.read_bytes() for p in fixture.services], policies)
        self.assertEqual(active.read_bytes(), first)
