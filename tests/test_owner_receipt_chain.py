"""Join native owner records to one mTLS receiver under a shared authority outage.

The MariaDB and PostgreSQL transactions and workstation file swaps are real.
The issuing workflow, Admin API, local users, witnesses and storage peers are fixtures.
"""
from contextlib import closing
import json
import unittest

import test_openxpki_receipt_database as ca
import test_realm_receipt as kc
import test_workstation_receipt as pam
from test_receipt_authority_matrix import authority


class OwnerReceiptChain(unittest.TestCase):
    def setUp(self):
        for owner in (ca.IssuerTransactions, kc.RealmEffects, pam.MappingReceipt):
            if getattr(owner, "__unittest_skip__", False):
                self.skipTest(owner.__unittest_skip_why__)
        self.peer = self.enterContext(authority(self))
        self.issuer = ca.IssuerTransactions()
        self.addCleanup(self.issuer.doCleanups)
        self.issuer.setUpClass()
        self.issuer.setUp()
        self.issuer.install_worker(profile_factory=self.peer.profile)
        self.realm = kc.RealmEffects()
        self.addCleanup(self.realm.doCleanups)
        self.realm.setUp(profile_factory=self.peer.profile)
        self.station = pam.MappingReceipt()
        self.addCleanup(self.station.doCleanups)
        self.station.setUp(profile_factory=self.peer.profile)
        self.events = {}

    def witness(self, name, home, profile, ids, body, evidence=None):
        self.assertNotIn(name, self.events)
        event = json.loads(body)
        kind = "keycloak.withdraw" if evidence is not None else name
        self.assertEqual(event["kind"], kind)
        self.assertEqual(self.peer.rights[profile["producer"]][kind], [event["decision"]])
        self.assertEqual(self.peer.attest(home, profile, ids["operationIdentity"], body, evidence), ids)
        self.events[name] = ids

    def escrow_and_revoke(self):
        owner = self.issuer
        self.requests = {}
        for number, revoke in ((501, False), (502, True)):
            request = owner.persist(number, revoke=revoke)
            self.requests[request["kind"]] = request
            owner.writer.begin()
            if revoke:
                owner.revoke(number)
            else:
                owner.issue()
                owner.bind(number)
            owner.writer.commit()
            if revoke:
                owner.rows("UPDATE certificate SET status='REVOKED' WHERE identifier='leaf-a'")
            with closing(owner.connect(owner.database, worker=True)) as db, db.cursor() as cursor:
                ids, body, rid, held = owner.worker.original(cursor, owner.policy, request, "describe")
            self.assertIsNone(rid)
            self.assertTrue(held)
            self.witness(request["kind"], owner.home, owner.policy["profile"], ids, body)
            with self.assertRaises(TimeoutError):
                owner.process(request)
            owner.persist(number, revoke=revoke, success=True, reject=True)
            self.assertEqual(owner.rows("SELECT data FROM certificate", reader=True), ((None,),))
        owner.reject("UPDATE certificate SET status='ISSUED' WHERE identifier='leaf-a'")

    def withdraw(self):
        realm = self.realm
        realm.digest = kc.cli.run(realm.home, None, "synthetic")["review_sha256"]
        self.assertEqual(realm.execute_case()["status"], "pending")
        with self.assertRaises(ValueError):
            realm.execute_case()
        case = kc.realm.case_id(kc.cli.private_inputs(realm.home), realm.digest)
        self.routes = []
        with realm.db("reviewer") as db:
            for effect, target in kc.realm.effects(realm.request):
                ids, body, rid = kc.realm.original(db, realm.authority, realm.request, case, effect, target)
                self.assertIsNone(rid)
                fields, digest = realm.attribute(ids["operationIdentity"], body)
                self.assertEqual(fields, ids)
                route = kc.realm.ROUTES[effect]
                self.routes.append(route)
                self.witness(route, realm.home, realm.authority["audit"]["profile"], ids, body, digest)

        station = self.station
        removal = station.approval(["sampleb", "samplec"], realm.request["uid"])
        # The mapping must change before the observer can qualify the committed generation.
        with self.assertRaises(FileNotFoundError):
            station.execute("activate", removal)
        with self.assertRaises(ValueError):
            station.execute("activate", removal)
        with station.worker.locked():
            profile, body, ids = station.worker.evidence()
        self.witness("workstation.withdraw", station.root, profile, ids, body)
        self.generation = station.selector.readlink()

    def assert_denial(self):
        self.assertEqual(self.issuer.rows("SELECT status,data FROM certificate"), (("REVOKED", None),))
        with self.assertRaises(ValueError):
            self.issuer.process(self.requests["issuer.issue"])
        self.issuer.persist(501, success=True, reject=True)
        self.assertEqual(self.realm.changes, ["DELETE", "POST", "PUT"])
        sql = self.realm.writer.execute
        self.assertEqual(sql("SELECT id FROM credential").fetchall(), [("cred-2",)])
        self.assertEqual(sql("SELECT * FROM offline_user_session").fetchall(), [])
        self.assertFalse(sql("SELECT enabled FROM user_entity").fetchone()[0])
        self.assertEqual(self.station.selector.readlink(), self.generation)
        self.assertEqual(self.station.active.read_bytes(), self.station.rows["sampleb"] + self.station.rows["samplec"])

    def assert_recorded(self):
        # Independently compare all three owners' durable copies to the accepted originals.
        rows = self.issuer.rows("SELECT receipt_id,receipt FROM homelab_outbox", reader=True)
        with self.realm.db("reviewer") as db:
            rows += tuple(db.execute("SELECT receipt_id,receipt FROM homelab.outbox").fetchall())
        self.assertEqual(len(rows), 5)
        for rid, body in rows:
            self.assertEqual(json.loads(body)["receiptIdentity"], rid)
        recorded = [json.loads(body) for _, body in rows]
        recorded.extend(json.loads(path.read_bytes()) for path in (self.station.root / "receipts").iterdir())
        self.assertCountEqual(recorded, self.originals.values())

    def reconcile(self, available):
        for name, request in self.requests.items():
            if available:
                self.assertEqual(self.issuer.process(request, "reconcile"),
                                 dict(self.originals[name], status="reconciled"))
            else:
                with self.assertRaises(TimeoutError):
                    self.issuer.process(request, "reconcile")
        result = self.realm.execute_case("reconcile")
        operation = self.events["workstation.withdraw"]["operationIdentity"]
        if available:
            self.assertEqual(result["status"], "reconciled")
            self.assertEqual(result["effects"], [dict(self.originals[r], route=r) for r in self.routes])
            self.assertEqual(self.station.worker.execute("reconcile", operation),
                             dict(self.originals["workstation.withdraw"], status="reconciled"))
        else:
            self.assertEqual(result["status"], "pending")
            self.assertEqual(result["effects"], [dict(route=r, status="pending") for r in self.routes])
            with self.assertRaises(TimeoutError):
                self.station.worker.execute("reconcile", operation)
        self.assert_denial()

    def test_outage_and_recovery_cannot_release_a_revoked_leaf_or_replay_withdrawals(self):
        self.peer.mode("minority")
        self.escrow_and_revoke()
        self.withdraw()
        self.assertEqual(len(self.events), 6)
        for mode, committed in (("minority", 0), ("lost", 6)):
            self.peer.mode(mode)
            self.reconcile(available=False)
            self.assertEqual(self.peer.count(), committed)
            self.assertEqual(self.issuer.rows("SELECT count(receipt_id) FROM homelab_outbox"), ((0,),))
            with self.realm.db("reviewer") as db:
                self.assertEqual(db.execute("SELECT count(receipt_id) FROM homelab.outbox").fetchone(), (0,))
            self.assertEqual(list((self.station.root / "receipts").iterdir()), [])

        self.originals = {name: dict(ids, receiptIdentity=self.peer.original(ids)) for name, ids in self.events.items()}
        self.assertEqual(len({result["receiptIdentity"] for result in self.originals.values()}), 6)
        # Local copies from recovery must never stand in for a live authority on the next outage.
        for mode in ("degraded", "minority", "healthy"):
            self.peer.mode(mode)
            self.reconcile(available=mode != "minority")
            self.assert_recorded()
            self.assertEqual(self.peer.count(), 6)
        self.assertIs(self.issuer.process(self.requests["issuer.revoke"]), True)
        self.issuer.persist(502, revoke=True, success=True)
        self.assert_denial()
        self.assertEqual(self.peer.count(), 6)
