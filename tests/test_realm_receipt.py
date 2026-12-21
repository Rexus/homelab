"""Private PostgreSQL writer and the operator path with synthetic Admin API and witnesses."""
from hashlib import sha256
import json
from pathlib import Path
import sys
import time
import unittest
from unittest.mock import patch

import test_realm_receipt_database as pg

with patch.object(sys, "path", [str(pg.SQL.parent), *sys.path]):
    import keycloak_withdrawal as cli
    import realm_receipt as realm


class Witness(dict):
    def check_current(self):
        pass


class RealmEffects(pg.RealmDatabase):
    def setUp(self, *, profile_factory=None):
        super().setUp()
        self.home = Path(self.socket)
        self.root = self.home / "audit"
        if profile_factory:
            profile = profile_factory(self.home, "realm", "realm-db")
        else:
            self.root.mkdir(mode=0o700)
            profile = dict(classification="audit-required", producer="realm", scope="control-audit",
                           endpoints=["https://first.example.test:8443", "https://second.example.test:8443"],
                           stateStore="realm-db", qualificationKeySHA256="1"*64, authorityCAsha256="2"*64)
        self.issuer = "https://example.test/realms/infrastructure"
        self.authority = dict(issuer=self.issuer, keycloak_passwordless_federation_id="federation-id",
                              keycloak_passwordless_users=[dict(uid="samplea", id="person-1",
                                                                primary="cred-1", spare="cred-2")],
                              audit=dict(profile=profile, app_role="keycloak", realm_id="realm-id",
                                         database=dict(host="keycloak-db-rw", user="reviewer", ca_sha256="3"*64)))
        self.request = dict(case_id="lost", issuer=self.issuer, uid="samplea", subject="person-1",
                            credential_id="cred-1", session_ids=["session-1"], departure=True,
                            disable_user=True, expires=int(time.time()) + 600)
        for name, value in (("authority.json", self.authority), ("withdrawal.json", self.request),
                            ("ca.pem", "test")):
            self.write(self.home / name, value)
        if profile_factory:
            # Keep TLS checks enabled for the separate receipt connection.
            (self.home / "ca.pem").write_bytes((self.root / "authority-ca.pem").read_bytes())
        else:
            fake_ca = patch.object(cli.ssl.SSLContext, "load_verify_locations")
            fake_ca.start()
            self.addCleanup(fake_ca.stop)
        self.install(realm.selection(self.authority))
        self.seed()
        self.changes = []
        self.evidence = {}
        self.writer = self.db("keycloak")
        self.addCleanup(self.writer.close)
        for wrapper in (patch.object(realm, "connect", side_effect=lambda *args: self.db("reviewer")),
                        patch.object(cli.Keycloak, "call", side_effect=self.api)):
            wrapper.start()
            self.addCleanup(wrapper.stop)

    def write(self, path, value):
        path.write_bytes(realm.canonical(value))
        path.chmod(0o600)

    def api(self, method, path, **kwargs):
        sql = self.writer.execute
        if method == "GET":
            if path.endswith("openid-configuration"):
                return dict(issuer=self.issuer)
            if path.endswith("/credentials"):
                return [dict(id=i, type=k) for i, k in sql("SELECT id,type FROM credential")]
            if path.endswith("/sessions"):
                return [dict(id=i, userId="person-1", username="samplea", start=t*1000)
                        for i, t in sql("SELECT user_session_id,created_on FROM offline_user_session WHERE offline_flag='0'")]
            self.assertTrue(path.endswith("/users/person-1"))
            return dict(id="person-1", username="samplea", federationLink="federation-id",
                        enabled=sql("SELECT enabled FROM user_entity").fetchone()[0])
        self.changes.append(method)
        if method == "DELETE" and path.endswith("/credentials/cred-1"):
            sql("DELETE FROM credential WHERE id='cred-1'")
        elif method == "DELETE" and path == "/admin/realms/infrastructure/sessions/session-1?isOffline=false":
            sql("DELETE FROM offline_user_session WHERE user_session_id='session-1' AND offline_flag='0'")
        elif method == "POST" and path.endswith("/users/person-1/logout"):
            sql("DELETE FROM offline_user_session WHERE offline_flag='0'")
        elif method == "PUT" and path.endswith("/users/person-1"):
            sql("UPDATE user_entity SET enabled=false WHERE id='person-1'")
        else:
            self.fail("Unexpected write")

    def attribute(self, op, body):
        self.assertEqual(self.changes, ["DELETE", "POST", "PUT"] if self.request["departure"] else ["DELETE"])
        event = json.loads(body)
        self.assertEqual((event["kind"], event["decision"]), ("keycloak.withdraw", "withdrawn"))
        for secret in (b"samplea", b"person-1", b"cred-1", b"session-1"):
            self.assertNotIn(secret, body)
        fields = dict(authenticatedProducerIdentity="realm", receiverScopeIdentity="control-audit",
                      operationIdentity=op, eventIdentity=event["eventIdentity"], contentIdentity=realm.digest(body))
        with self.db("reviewer") as db:
            effect, = db.execute("SELECT effect FROM homelab.intent WHERE operation_id=%s", (op,)).fetchone()
        proof = dict(fields, route=realm.ROUTES[effect], actorApproved=True, effectAttributed=True, denialVerified=True,
                     unrelatedPreserved=True, adminEventSHA256="4"*64, ownerEvidenceSHA256="5"*64)
        data = realm.canonical(proof)
        self.write(self.root / f"{op}.evidence.json", proof)
        return fields, realm.digest(data)

    def confirm(self, home, profile, op, body, evidence_digest):
        fields, digest = self.attribute(op, body)
        self.assertEqual(evidence_digest(), digest)
        reply = Witness(fields, receiptIdentity=sha256(op.encode()).hexdigest())
        reply.evidence_sha256 = digest
        self.evidence[op] = reply
        return reply

    def execute_case(self, mode="apply"):
        return cli.run(self.home, self.digest, "synthetic", mode)

    def test_scoped_logout_preserves_other_sessions_account_and_both_credentials(self):
        sql = self.writer.execute
        sql("""INSERT INTO offline_user_session VALUES
            ('session-2','person-1','realm-id',1700000001,'0'),
            ('offline-1','person-1','realm-id',1700000002,'1')""")
        self.request.update(credential_id=None, departure=False)
        self.write(self.home / "withdrawal.json", self.request)
        with self.assertRaises(ValueError):
            cli.run(self.home, None, "synthetic")
        self.request.update(disable_user=False)
        self.write(self.home / "withdrawal.json", self.request)
        self.digest = cli.run(self.home, None, "synthetic")["review_sha256"]
        with patch.object(realm.audit, "confirm", side_effect=self.confirm):
            result = self.execute_case()
            self.assertEqual(result["status"], "verified")
            self.assertEqual([row["route"] for row in result["effects"]], ["logout"])
            self.assertEqual(self.execute_case("reconcile")["effects"], result["effects"])
        self.assertEqual(self.changes, ["DELETE"])
        self.assertEqual(sql("SELECT user_session_id FROM offline_user_session ORDER BY 1").fetchall(),
                         [("offline-1",), ("session-2",)])
        self.assertEqual(sql("SELECT id FROM credential ORDER BY 1").fetchall(), [("cred-1",), ("cred-2",)])
        self.assertTrue(sql("SELECT enabled FROM user_entity").fetchone()[0])

    def test_denial_survives_lost_reply_and_recovery_only_recovers_the_same_three_effects(self):
        self.digest = cli.run(self.home, None, "synthetic")["review_sha256"]

        def lost(*args):
            self.confirm(*args)
            raise TimeoutError

        with patch.object(realm.audit, "confirm", side_effect=lost):
            self.assertEqual(self.execute_case()["status"], "pending")
        self.assertEqual(len(self.evidence), 3)
        self.assertEqual(self.writer.execute("SELECT id FROM credential").fetchall(), [("cred-2",)])
        self.assertFalse(self.writer.execute("SELECT enabled FROM user_entity").fetchone()[0])
        self.assertEqual(self.writer.execute("SELECT * FROM offline_user_session").fetchall(), [])
        with self.assertRaises(ValueError):
            self.execute_case()
        original = self.execute_case("describe")
        self.assertEqual(original["status"], "described")
        self.assertEqual({row["operationIdentity"] for row in original["effects"]}, set(self.evidence))
        with patch.object(realm.audit, "confirm", side_effect=self.confirm):
            result = self.execute_case("reconcile")
            self.assertEqual(result["status"], "reconciled")
            self.assertEqual(result, self.execute_case("reconcile"))
        self.assertEqual(self.changes, ["DELETE", "POST", "PUT"])
        with self.db("reviewer") as db:
            self.assertEqual(db.execute("SELECT count(DISTINCT receipt_id) FROM homelab.outbox").fetchone(), (3,))

    def test_missing_attribution_and_reactivation_cannot_close_a_case(self):
        self.digest = cli.run(self.home, None, "synthetic")["review_sha256"]

        def changed(*args):
            receipt = self.confirm(*args)
            receipt.evidence_sha256 = "0"*64
            return receipt

        with patch.object(realm.audit, "confirm", side_effect=changed):
            self.assertEqual(self.execute_case()["status"], "pending")
        with self.db("reviewer") as db:
            self.assertEqual(db.execute("SELECT count(receipt_id) FROM homelab.outbox").fetchone(), (0,))
        self.writer.execute("UPDATE user_entity SET enabled=true WHERE id='person-1'")
        self.assertEqual(self.execute_case("describe")["status"], "pending")

    def test_final_readback_rechecks_earlier_witness_after_later_network_wait(self):
        self.digest = cli.run(self.home, None, "synthetic")["review_sha256"]

        def expire(*args):
            receipt = self.confirm(*args)
            if len(self.evidence) == 3:
                first = next(iter(self.evidence.values()))
                first.check_current = lambda: realm.require(False)
            return receipt

        with patch.object(realm.audit, "confirm", side_effect=expire), self.assertRaises(ValueError):
            self.execute_case()
        with patch.object(realm.audit, "confirm", side_effect=self.confirm):
            self.assertEqual(self.execute_case("reconcile")["status"], "reconciled")
        self.assertEqual(self.changes, ["DELETE", "POST", "PUT"])

    def test_approval_scope_exact_live_receipts_and_no_alternate_identity(self):
        self.digest = cli.run(self.home, None, "synthetic")["review_sha256"]
        self.authority["audit"]["profile"]["producer"] = "workstation"
        self.write(self.home / "authority.json", self.authority)
        with self.assertRaises(ValueError):
            self.execute_case()
        self.assertEqual(self.changes, [])
        self.authority["audit"]["profile"]["producer"] = "realm"
        self.write(self.home / "authority.json", self.authority)
        with patch.object(realm.audit, "confirm", side_effect=self.confirm):
            self.assertEqual(self.execute_case()["status"], "verified")
        self.assertEqual(self.changes, ["DELETE", "POST", "PUT"])


class DisableRequest(unittest.TestCase):
    def test_only_enabled_false_reaches_the_user_endpoint(self):
        with patch.object(cli.ssl.SSLContext, "load_verify_locations"), patch.object(cli.http.client, "HTTPSConnection") as factory:
            kc = cli.Keycloak(dict(issuer="https://example.test/realms/r", keycloak_passwordless_federation_id="f"),
                              {"subject": "person-1"}, b"fixture", "temporary")
            factory.return_value.getresponse.return_value.status = 204
            kc.call("PUT", kc.user)
            self.assertEqual(factory.return_value.request.call_args.kwargs["body"], b'{"enabled":false}')
            with self.assertRaises(ValueError):
                kc.call("PUT", kc.user + "/other")
