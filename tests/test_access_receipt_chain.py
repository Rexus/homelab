"""Exercise the SSH, broker and target owners against one disposable receipt authority."""
from contextlib import closing, ExitStack
import json
import sqlite3
import time
import unittest
from unittest.mock import patch

import test_elevation as elevation
import test_ssh_issuer as ssh
import test_terminate_session as sessions
from test_elevation import audit_receipt as audit, broker, target, write
from test_receipt_authority_matrix import authority
import linux_elevation as gate
import target_receipt


class AccessReceiptChain(unittest.TestCase):
    def setUp(self):
        self.peer = self.enterContext(authority(self))
        self.records = {}
        self.confirm = audit.confirm
        # Supply only the independent observer's disposable witness. Exercise
        # the real client, server and owner-specific final checks on every call.
        self.enterContext(patch.object(audit, "confirm", self.witness))

    def witness(self, home, profile, operation, event):
        kind = json.loads(event)["kind"]
        path = home / ("registry.db" if profile["producer"] == "ssh-issuer" else "elevation.db")
        table = "retirement_outbox" if kind == "admin-approval.retire" else "audit_outbox"
        # A second connection can see the exact committed terminal before transport.
        with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
            self.assertEqual(db.execute(f"SELECT terminal FROM {table} WHERE operation_id=?",
                                        (operation,)).fetchall(), [(event,)])
        ids = self.peer.attest(home, profile, operation, event)
        original = (kind, path, table, ids)
        self.assertEqual(self.records.setdefault(operation, original), original)
        return self.confirm(home, profile, operation, event)

    def assert_recovered(self):
        self.peer.mode("healthy")
        self.assertEqual(self.peer.count(), len(self.records))
        receipts = set()
        for operation, (kind, path, table, ids) in self.records.items():
            with self.subTest(kind=kind), closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
                [(rid, raw)] = db.execute(f"SELECT receipt_id,receipt FROM {table} WHERE operation_id=?",
                                          (operation,)).fetchall()
                self.assertEqual(rid, self.peer.original(ids))
                self.assertEqual(json.loads(raw), dict(ids, receiptIdentity=rid))
                self.assertNotIn(rid, receipts)
                receipts.add(rid)

    def issuer(self, direct=False):
        peer = self.peer

        class Profile:
            action = ssh.AuditedSSH.action

            def cli(self, *args, **kwargs):
                if args[0] == "init":
                    path = self.home / "policy.json"
                    profile = peer.profile(self.home, "ssh-issuer", f"ssh-tier{self.tier}")
                    write(path, json.loads(path.read_bytes()) | {"audit": profile})
                if args[0] == "complete" and not kwargs:
                    # The automatic enrollment in Elevation.setUp needs this
                    # process's observer, just like direct issuance below.
                    result = ssh.AuditedSSH.complete(self, args)
                    return json.dumps(result).encode()
                return super().cli(*args, **kwargs)

        class Paired(Profile, elevation.Elevation):
            def save(self):
                self.grant["root_shell"] = True  # Explicitly exercise the assessment-only path.
                self.policy["audit"] = peer.profile(self.rp, "admin-broker", "approval-registry")
                write(self.host / "audit.json", peer.profile(self.host, "target", "target-registry"))
                super().save()

        class Direct(Profile, ssh.AuditedSSH):
            tier = 2

        case = Direct() if direct else Paired()
        self.addCleanup(case.doCleanups)
        case.setUp()
        return case

    def test_direct_issuer_holds_enrollment_and_never_redelivers_a_certificate(self):
        case = self.issuer(direct=True)
        self.peer.mode("lost")
        with self.assertRaises(audit.Pending) as enrollment:
            case.complete(case.proof("enroll"))
        operation = enrollment.exception.identities["operationIdentity"]
        original = self.peer.original(self.records[operation][-1])
        case.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)
        self.peer.mode("degraded")
        self.assertEqual(case.action("reconcile", operation_id=operation)["receiptIdentity"], original)
        self.peer.mode("minority")
        proof = case.proof("issue")
        with self.assertRaises(audit.Pending) as pending:
            case.complete(proof)
        self.peer.mode("healthy")
        result = case.action("reconcile", operation_id=pending.exception.identities["operationIdentity"])
        self.assertEqual(result["status"], "reconciled")
        self.assertNotIn("certificates", result)
        case.cli(*proof, refused=True)
        issued = case.complete(case.proof("issue"))
        self.assertEqual(set(issued["certificates"]), {"beta"})
        self.assert_recovered()

    def test_paired_issuance_through_approval_command_and_active_withdrawal(self):
        case = self.issuer()
        with closing(sqlite3.connect(case.home / "registry.db")) as db:
            [(raw,)] = db.execute("SELECT state FROM audit_outbox WHERE kind='ssh-issuer.issue'").fetchall()
        issued = json.loads(raw)
        self.assertEqual(issued["target_serial"], case.entry["serial"])
        self.assertEqual(len(issued["events"]), 2)
        self.peer.mode("minority")
        attempt = case.begin()
        with self.assertRaises(audit.Pending) as pending:
            case.complete(*attempt)
        self.peer.mode("degraded")
        report = broker.reconcile(case.rp, pending.exception.identities["operationIdentity"])
        self.assertNotIn("signature", report)
        with self.assertRaises(ValueError):
            case.complete(*attempt)
        with self.assertRaises(ValueError):
            case.consume("switch")
        approval = case.complete(*case.begin(count=2))
        target.accept(case.host, case.session, approval)
        self.exercise_dispatch(case)
        before = self.peer.count()
        assessment = case.complete(*case.begin("rootShell", count=3))
        self.assertEqual(target.accept(case.host, case.session, assessment),
                         {"status": "assessed-only", "execution": "disabled"})
        with self.assertRaises(ValueError):
            case.consume("rootShell")
        # The broker can assess eligibility, but the target must never authorize a shell.
        self.assertEqual(self.peer.count(), before + 1)
        self.withdraw(case)
        self.assert_recovered()
        self.assertEqual({row[0] for row in self.records.values()},
                         {op["kind"] for op in self.peer.selected.values()
                          if op["producer"] in {"ssh-issuer", "admin-broker", "target"}})

    def exercise_dispatch(self, case):
        pair = ("samplea", case.session, "switch", "samplea_adm", 1201, 2100)
        with patch.object(gate, "HOME", case.host), patch.object(gate, "identities", return_value=pair) as ids, \
                patch.object(gate.subprocess, "run") as dispatch:
            self.assertEqual(gate.authorize(["switch"], {}, target.consume, target.COMMANDS), 0)
            ids.return_value = (*pair[:2], "sudo", *pair[3:])
            target.request(case.host, case.session, "sudo", "showEffectiveUid")
            self.peer.mode("lost")
            with self.assertRaises(audit.Pending) as pending:
                gate.authorize([], {}, target.consume, target.COMMANDS)
            operation = pending.exception.identities["operationIdentity"]
            original = self.peer.original(self.records[operation][-1])
            self.peer.mode("degraded")
            self.assertEqual(target_receipt.reconcile(case.host, operation)["receiptIdentity"], original)
            with self.assertRaises(ValueError):
                gate.authorize([], {}, target.consume, target.COMMANDS)
            dispatch.assert_not_called()
            target.request(case.host, case.session, "sudo", "showEffectiveUid")
            dispatch.return_value.returncode = 0
            self.assertEqual(gate.authorize([], {}, target.consume, target.COMMANDS), 0)
            dispatch.assert_called_once()
            self.assertEqual(dispatch.call_args.args[0], target.COMMANDS["showEffectiveUid"])

    def withdraw(self, case):
        approval = case.begin("rootShell", count=4)
        before = self.peer.count()
        self.peer.mode("minority")
        with self.assertRaises(broker.RetirementPending):
            broker.retire(case.rp, **case.retirement())
        with self.assertRaises(ValueError):
            case.complete(*approval)
        with self.assertRaises(audit.Pending) as withdrawal:
            case.action("withdraw", uid=case.entry["login"], key_id=case.entry["key_id"])
        case.cli("challenge", "--purpose", "issue", "--uid", "samplea", "--target", "beta", refused=True)
        self.terminate(case, before)
        self.assertEqual(broker.retire(case.rp, **case.retirement())["status"], "retired")
        case.action("reconcile", operation_id=withdrawal.exception.identities["operationIdentity"])
        self.assertEqual(self.peer.count(), before + 3)
        with self.assertRaises(ValueError):
            target.request(case.host, case.session, "switch")

    def terminate(self, case, before):
        # Adapt the existing synthetic procfs and logind observations to this
        # admission. Freeze and verify the actual target DB used for the switch.
        with ExitStack() as cleanup:
            obs = sessions.SessionFixture()
            cleanup.callback(obs.doCleanups)
            obs.setUp()
            now = int(time.time())
            obs.clock = now * sessions.tool.SECOND
            sessions.tool.state.boot_id.return_value = case.entry["boot"]
            intent = dict(obs.intent, target=case.entry["target"], session=case.session, boot=case.entry["boot"],
                          issued=now, expires=now + 180, deadline=now + 120)
            write(case.host / f"termination-{case.session}.json", intent)
            obs.properties = obs.properties.replace("Audit=41", f"Audit={case.session}")
            (obs.proc / "832/sessionid").write_text(case.session)

            def frozen():
                with target.transaction(case.host) as db:
                    self.assertEqual(db.execute("SELECT * FROM closed").fetchall(),
                                     [(case.entry["boot"], case.session)])
                    self.assertFalse(db.execute("SELECT 1 FROM switched UNION ALL SELECT 1 FROM pending").fetchall())

            obs.assert_frozen = frozen
            review = sessions.tool.operate(case.host, case.session)
            pending = sessions.tool.operate(case.host, case.session, review["approval"])
            self.assertEqual(pending["status"], "unconfirmed")
            self.assertFalse(obs.live)
            self.assertEqual(self.peer.count(), before)
            self.assertEqual(len(self.records), before + 3)
            self.peer.mode("degraded")
            # Confirmation arrives later than the SLA. Preserve the observed
            # containment time and prove that the follow-up checked absence again.
            obs.clock += 130 * sessions.tool.SECOND
            result = sessions.tool.operate(case.host, case.session, check_closed=True)
            self.assertEqual(result["operationIdentity"], pending["operationIdentity"])
            self.assertEqual((result["status"], result["receipt_status"]), ("closed", "verified"))
            self.assertEqual((result["observed"], result["checked"], result["timing"]), (now, now + 130, "on-time"))
            self.assertEqual(obs.commands.count(["terminate-session", intent["logind"]]), 1)
