"""Disposable owner registries and simulated receipts. No system policy or host login changes."""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import tempfile
import time
import unittest
from unittest.mock import patch

import test_elevation as fixture
from test_elevation import audit_receipt as audit, target, write
import linux_elevation as gate
import target_receipt as receipts


PROFILE = fixture.receipt_profile() | dict(producer="target", stateStore="target-registry")


def confirm(home, profile, operation, terminal):
    return fixture.receipt(profile, operation, terminal, audit.digest(operation.encode()))


class IssuedAuthorization(unittest.TestCase):
    def test_audited_issuer_broker_target_and_disabled_root(self):
        # Exercise the existing disposable issuer and real detached-signature verifier.
        enrolled = fixture.Elevation()
        self.addCleanup(enrolled.doCleanups)
        enrolled.setUp()
        enrolled.grant["root_shell"] = True
        enrolled.select_profile()
        previous, enrolled.host = enrolled.host, enrolled.root / "selected-host"
        enrolled.host.mkdir(mode=0o700)
        shutil.copyfile(previous / "broker.pub", enrolled.host / "broker.pub").chmod(0o600)
        write(enrolled.host / "audit.json", PROFILE)
        enrolled.save()
        target.initialize(enrolled.host)
        with patch.object(audit, "confirm", side_effect=confirm) as server:
            approval = enrolled.complete(*enrolled.begin())
            target.accept(enrolled.host, enrolled.session, approval)
            pair = ("samplea", enrolled.session, "switch", "samplea_adm", 1100, 2100)
            with patch.object(gate, "HOME", enrolled.host), patch.object(gate, "identities", return_value=pair) as ids, \
                    patch.object(gate.subprocess, "run") as dispatch:
                self.assertEqual(gate.authorize(["switch"], {}, target.consume, target.COMMANDS), 0)
                dispatch.assert_not_called()
                target.request(enrolled.host, enrolled.session, "sudo", "showEffectiveUid")
                ids.return_value = (*pair[:2], "sudo", *pair[3:])
                dispatch.return_value.returncode = 3
                self.assertEqual(gate.authorize([], {}, target.consume, target.COMMANDS), 3)
                dispatch.assert_called_once()
                self.assertEqual(dispatch.call_args.args[0], ["/usr/bin/id", "-u"])
            assessment = enrolled.complete(*enrolled.begin("rootShell", count=2))
            self.assertEqual(target.accept(enrolled.host, enrolled.session, assessment),
                             {"status": "assessed-only", "execution": "disabled"})
            with self.assertRaises(ValueError):
                enrolled.consume("rootShell")
        self.assertEqual([(call.args[1]["producer"], json.loads(call.args[3])["kind"])
                          for call in server.call_args_list],
                         [("admin-broker", "admin-approval.switch"), ("target", "target.authorize"),
                          ("target", "target.authorize"), ("admin-broker", "admin-approval.root-shell")])


class TargetAuthorization(unittest.TestCase):
    def setUp(self):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.home = Path(root.name)
        self.now = int(time.time())
        self.session = "42"
        grant = dict(subject="person-1", admin="samplea_adm", admin_subject="operator-1",
                     commands=["showEffectiveUid", "checkSshService"],
                     root_shell=False, paired=True, until=self.now + 170)
        route = dict(target="beta", jump="jump1", audience="tier1")
        self.scope = route | dict(grants={"samplea": grant})
        self.admission = route | dict(subject="person-1", login="samplea", verified=True, session=self.session,
                                      boot=target.boot_id(), admitted=self.now, expires=self.now + 200,
                                      serial=1, key_id="1" * 64)
        write(self.home / "policy.json", self.scope)
        write(self.home / "session-42.json", self.admission)
        write(self.home / "broker.pub", "fixture")
        write(self.home / "audit.json", PROFILE)
        target.initialize(self.home)
        self.request = target.request(self.home, self.session, "switch")
        decision = dict(request=target.digest(self.request), until=self.now + 160)
        with patch.object(target, "verify"):
            target.accept(self.home, self.session, dict(decision=decision, signature="fixture"))

    def sql(self, query):
        with target.transaction(self.home) as db:
            return db.execute(query).fetchall()

    def consume(self, action="switch"):
        return target.consume(self.home, "samplea", self.session, action, "samplea_adm")

    def command(self):
        return target.request(self.home, self.session, "sudo", "showEffectiveUid")

    def test_committed_switch_and_command_are_distinct_single_uses(self):
        def verify_commit(home, profile, operation, terminal):
            self.assertEqual((home, profile), (self.home, PROFILE))
            self.assertEqual(self.sql("SELECT * FROM pending"), [])
            [(op, raw, event)] = self.sql("SELECT operation_id,state,terminal FROM audit_outbox "
                                          "WHERE receipt_id IS NULL")
            self.assertEqual((op, event), (operation, terminal))
            state = json.loads(raw)
            self.assertEqual(json.loads(event)["decision"], "authorized")
            self.assertEqual(self.sql("SELECT reference FROM audit WHERE outcome='authorized' "
                                      "ORDER BY rowid DESC LIMIT 1"), [(state["requestHash"],)])
            for value in (b"samplea", b"/usr/bin/id", self.request["nonce"].encode()):
                self.assertNotIn(value, raw + event)
            if state["route"] == "switch":
                self.assertEqual(self.sql("SELECT * FROM switched"), [])
            return confirm(home, profile, operation, terminal)

        def use_once(_):
            try:
                return self.consume("sudo")["argv"]
            except ValueError:
                return None

        with patch.object(audit, "confirm", side_effect=verify_commit) as witness:
            self.consume()
            self.command()
            with ThreadPoolExecutor(max_workers=2) as pool:
                self.assertCountEqual(pool.map(use_once, range(2)), [None, ["/usr/bin/id", "-u"]])
        self.assertEqual(witness.call_count, 2)
        states = self.sql("SELECT state FROM audit_outbox WHERE receipt_id IS NOT NULL ORDER BY rowid")
        self.assertEqual([json.loads(raw)["route"] for raw, in states], ["switch", "command"])

    def test_lost_reply_burns_switch_and_reconciliation_never_releases(self):
        with patch.object(audit, "confirm", side_effect=TimeoutError) as first, self.assertRaises(audit.Pending):
            self.consume()
        [(operation,)] = self.sql("SELECT operation_id FROM audit_outbox")
        with patch.object(audit, "confirm", side_effect=confirm) as recovered:
            for _ in range(2):
                receipts.reconcile(self.home, operation)
                self.assertEqual(recovered.call_args, first.call_args)
            with self.assertRaises(ValueError):
                self.consume()
            with self.assertRaises(ValueError):
                self.command()
        self.assertEqual(self.sql("SELECT * FROM switched"), [])
        self.assertEqual(self.sql("SELECT * FROM audit WHERE outcome='released'"), [])

    def test_lost_command_reply_cannot_run_dispatcher_on_retry(self):
        with patch.object(audit, "confirm", side_effect=confirm):
            self.consume()
        self.command()
        identity = ("samplea", self.session, "sudo", "samplea_adm", 1100, 2100)
        with patch.object(gate, "identities", return_value=identity), patch.object(gate, "HOME", self.home), \
                patch.object(gate.subprocess, "run") as execute:
            with patch.object(audit, "confirm", side_effect=TimeoutError), self.assertRaises(audit.Pending):
                gate.authorize([], {}, target.consume, target.COMMANDS)
            [(operation,)] = self.sql("SELECT operation_id FROM audit_outbox WHERE receipt_id IS NULL")
            with patch.object(audit, "confirm", side_effect=confirm):
                receipts.reconcile(self.home, operation)
                with self.assertRaises(ValueError):
                    gate.authorize([], {}, target.consume, target.COMMANDS)
            execute.assert_not_called()

    def test_failed_outbox_insert_withholds_without_new_authority(self):
        self.sql("CREATE TRIGGER blocked BEFORE INSERT ON audit_outbox BEGIN SELECT RAISE(IGNORE); END")
        with patch.object(audit, "confirm") as server:
            with self.assertRaises(ValueError):
                self.consume()
            self.sql("DROP TRIGGER blocked")
            with self.assertRaises(ValueError):
                self.consume()
            server.assert_not_called()
        self.assertEqual(self.sql("SELECT * FROM pending"), [])
        self.assertEqual(self.sql("SELECT * FROM audit WHERE outcome='authorized'"), [])
        self.assertEqual(self.sql("SELECT * FROM switched"), [])

    def test_new_request_supersedes_even_a_matching_reply(self):
        def replace(*args):
            target.request(self.home, self.session, "switch")
            return confirm(*args)

        with patch.object(audit, "confirm", side_effect=replace), self.assertRaises((ValueError, audit.Pending)):
            self.consume()
        self.assertEqual(self.sql("SELECT * FROM switched"), [])
        self.assertEqual(self.sql("SELECT ready FROM pending"), [(0,)])

    def test_expired_decision_cannot_escape_a_live_receipt(self):
        with patch.object(time, "time", return_value=self.now) as clock:
            def expired(*args):
                clock.return_value = self.request["expires"]
                return confirm(*args)

            with patch.object(audit, "confirm", side_effect=expired), self.assertRaises((ValueError, audit.Pending)):
                self.consume()
        self.assertEqual(self.sql("SELECT * FROM switched"), [])

    def test_intervening_closure_stops_inflight_command(self):
        with patch.object(audit, "confirm", side_effect=confirm):
            self.consume()
        self.command()

        def close(*args):
            target.close(self.home, self.session)
            return confirm(*args)

        with patch.object(audit, "confirm", side_effect=close), self.assertRaises((ValueError, audit.Pending)):
            self.consume("sudo")
        self.assertEqual(self.sql("SELECT operation FROM audit WHERE outcome='released'"), [("switch",)])
        self.assertEqual(self.sql("SELECT * FROM switched"), [])

    def test_expiry_during_final_switch_evidence_check_prevents_dispatch(self):
        with patch.object(audit, "confirm", side_effect=confirm):
            self.consume()
        command = self.command()
        accepted = receipts.accepted_switch

        with patch.object(time, "time", return_value=command["created"]) as clock, \
                patch.object(audit, "confirm", side_effect=confirm) as server:
            def recheck(*args):
                result = accepted(*args)
                if server.called:
                    clock.return_value = command["expires"]
                return result

            with patch.object(receipts, "accepted_switch", side_effect=recheck), \
                    self.assertRaises((ValueError, audit.Pending)):
                self.consume("sudo")
            server.assert_called_once()
        self.assertEqual(self.sql("SELECT operation FROM audit WHERE outcome='released'"), [("switch",)])

    def test_policy_change_while_waiting_prevents_release(self):
        def withdraw(*args):
            write(self.home / "policy.json", self.scope | dict(jump="other"))
            return confirm(*args)

        with patch.object(audit, "confirm", side_effect=withdraw), self.assertRaises((ValueError, audit.Pending)):
            self.consume()
        self.assertEqual(self.sql("SELECT * FROM switched"), [])

    def test_switch_without_corresponding_current_evidence_refuses_command(self):
        with patch.object(audit, "confirm", side_effect=confirm):
            self.consume()
        self.sql("UPDATE switched SET until=until+1")
        with self.assertRaises(ValueError):
            self.command()
        self.sql("UPDATE switched SET until=until-1")
        self.command()
        self.sql("UPDATE audit_outbox SET receipt=NULL,receipt_id=NULL")
        with self.assertRaises(ValueError):
            self.consume("sudo")

    def test_expiry_during_pam_handoff_cancels_the_released_switch(self):
        pair = ("samplea", self.session, "switch", "samplea_adm", 1100, 2100)
        with patch.object(gate, "identities", return_value=pair), patch.object(gate, "HOME", self.home), \
                patch.object(audit, "confirm", side_effect=confirm), patch.object(time, "time", return_value=self.now) as clock:
            def delay(operation, outcome):
                self.assertEqual((operation, outcome), ("switch", "authorized"))
                clock.return_value = self.request["expires"]

            with self.assertRaises(ValueError):
                gate.authorize(["switch"], {}, target.consume, target.COMMANDS, delay)
            self.assertEqual(self.sql("SELECT * FROM switched"), [])
            self.assertEqual(self.sql("SELECT outcome FROM audit ORDER BY rowid DESC LIMIT 1"), [("handoff-failed",)])
            with self.assertRaises(ValueError):
                self.command()

    def test_numeric_identity_change_while_waiting_rolls_back_switch(self):
        pair = ("samplea", self.session, "switch", "samplea_adm", 1100, 2100)

        def recheck(*args):
            identities.return_value = (*pair[:-1], 2300)
            return confirm(*args)

        with patch.object(gate, "identities", return_value=pair) as identities, patch.object(gate, "HOME", self.home), \
                patch.object(audit, "confirm", side_effect=recheck), \
                self.assertRaises((ValueError, audit.Pending)):
            gate.authorize(["switch"], {}, target.consume, target.COMMANDS)
        self.assertEqual(identities.call_count, 3)
        self.assertEqual(self.sql("SELECT * FROM switched"), [])


if __name__ == "__main__":
    unittest.main()
