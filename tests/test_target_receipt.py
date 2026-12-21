"""Exercise the actual target outbox and mTLS handler with isolated owner and witness fixtures."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import test_audit_receipt as interop
from test_elevation import audit_receipt as audit, receipt_profile, target, write
import target_receipt as receipts


class TargetReceipt(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.home = Path(private.name)
        self.profile = receipt_profile() | dict(producer="target", stateStore="target-registry")

    def initialize(self):
        write(self.home / "audit.json", self.profile)
        target.initialize(self.home)

    def stage(self, kind):
        ref = target.digest([kind, "example"])
        if kind == receipts.END:
            action = "terminate"
            state = dict(scope=ref, session="32", observed=123, deadline=140)
        else:
            action = "showEffectiveUid"
            state = dict(route="command", session="32", requestHash=ref,
                         argvHash=target.digest(target.COMMANDS[action]), bindingHash="b" * 64,
                         boot="test-boot", expires=200)
        with target.transaction(self.home) as db:
            db.execute("INSERT INTO audit VALUES(?,?,?,?,?)", (123, "32", action, ref, receipts.ALLOWED[kind]))
            return receipts.stage(db, self.home, kind, ref, state)

    def operator(self, command, *args):
        out = io.StringIO()
        with patch.object(sys, "argv", ["target_receipt.py", command, "--home", str(self.home), *args]), \
                patch.object(receipts.os, "getresuid", return_value=(0, 0, 0)), \
                patch.object(receipts.os, "umask"), patch("linux_elevation.protected"), redirect_stdout(out):
            receipts.main()
        return json.loads(out.getvalue())

    def test_selection_cannot_be_removed_replaced_or_retrofitted(self):
        self.initialize()
        with target.transaction(self.home) as db:
            self.assertEqual(receipts.selection(db, self.home), self.profile)
            path = self.home / "audit.json"
            path.unlink()
            with self.assertRaises(ValueError):
                receipts.selection(db, self.home)
            for change in (dict(producer="realm"), dict(scope="different"), dict(stateStore="other")):
                write(path, self.profile | change)
                with self.assertRaises(ValueError):
                    receipts.selection(db, self.home)
        other = self.home / "legacy"
        other.mkdir(mode=0o700)
        target.initialize(other)
        write(other / "audit.json", self.profile)
        with target.transaction(other) as db, self.assertRaises(ValueError):
            receipts.selection(db, other)

    def test_bad_initial_pin_never_leaves_a_working_legacy_registry(self):
        self.profile["producer"] = "realm"
        with self.assertRaises(ValueError):
            self.initialize()
        with target.transaction(self.home) as db:
            self.assertFalse(db.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall())

    def test_corrupted_original_refuses_before_witness_or_transport(self):
        self.initialize()
        operation = self.stage(receipts.PERMIT)
        for change in ("DELETE FROM audit", "UPDATE audit SET at=0", "UPDATE target_outcomes SET released=1",
                       "UPDATE audit_outbox SET state='{}'", "DELETE FROM target_outcomes"):
            with self.subTest(change=change), target.transaction(self.home) as db:
                db.execute("SAVEPOINT edit")
                db.execute(change)
                with self.assertRaises((ValueError, sqlite3.DatabaseError)):
                    receipts.original(db, self.profile, operation)
                db.execute("ROLLBACK TO edit")

    def test_matching_mtls_receipts_lost_reply_and_recovery(self):
        self.peer = interop.Interop()
        self.peer.loopback(self.home, "TestTargetFixture", self.exercise, self.home)

    def exercise(self, home, server):
        url, producer = server.stdout.readline().strip().split(" ", 1)
        wrong = server.stdout.readline().strip()
        private = home / "audit"
        self.profile, key = interop.prepare_profile(private, url, producer, "target", "target-registry")
        self.initialize()
        for kind in (receipts.PERMIT, receipts.END):
            operation = self.stage(kind)
            if kind == receipts.PERMIT:
                with patch.dict(target.COMMANDS, {}, clear=True), target.transaction(home) as db:
                    self.assertEqual(receipts.original(db, self.profile, operation)[0], kind)
            self.assertEqual(self.operator("pending"), [dict(operationIdentity=operation, kind=kind)])
            ids = self.operator("describe", "--operation", operation)
            self.assertEqual(ids["authenticatedProducerIdentity"], "target")
            proof = private / (operation + ".json")
            claim = interop.witness(self.profile, ids, int(time.time()))
            interop.publish(proof, key, claim)
            observed = []

            def recheck(db, actual, state):
                self.assertEqual((actual, state["session"]), (kind, "32"))
                self.assertTrue(db.in_transaction)

            options = {}
            if kind == receipts.END:
                with self.assertRaises(ValueError):
                    self.operator("reconcile", "--operation", operation)
                options = dict(verify=recheck, observe=lambda: observed.append("absent"))
            interop.credentials(private, wrong)
            with self.assertRaises(audit.Pending):
                receipts.reconcile(home, operation, **options)
            interop.credentials(private, producer)
            self.peer.simulate(server, "lost")
            with self.assertRaises(audit.Pending):
                receipts.reconcile(home, operation, **options)
            remote = self.peer.original_receipt(server, ids)
            self.peer.simulate(server, "minority")
            with self.assertRaises(audit.Pending):
                receipts.reconcile(home, operation, **options)
            self.peer.simulate(server, "degraded")
            result = (receipts.reconcile(home, operation, **options) if options
                      else self.operator("reconcile", "--operation", operation))
            self.assertEqual(result["receiptIdentity"], remote)
            self.assertEqual(result["operationIdentity"], operation)
            self.assertEqual(observed, ["absent"] if options else [])
            self.assertEqual(self.operator("pending"), [])
            with self.assertRaises(ValueError):
                receipts.reconcile(home, operation, release=lambda *args: self.fail("permit reused"))
            with target.transaction(home) as db:
                self.assertFalse(db.execute("SELECT * FROM target_outcomes WHERE released=1").fetchall())
            proof.unlink()
            with self.assertRaises(audit.Pending):
                receipts.reconcile(home, operation, **options)
