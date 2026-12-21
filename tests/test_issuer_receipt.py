"""Check the real database privileges and issuer-local socket boundary without a running CA."""
import secrets
import shutil
import socket
import subprocess
import sys
import unittest
from unittest.mock import patch

import test_openxpki_receipt_database as fixture

with patch.object(sys, "path", [str(fixture.FILES), str(fixture.ROLES / "audit_receipt/files"), *sys.path]):
    import issuer_receipt as worker
    import install_receipt as installer


class GuardedInstall(fixture.IssuerTransactions):
    def initialize(self):
        for name in ("openxpki", "openxpki_session"):
            self.rows(f"CREATE USER '{name}'@'localhost' IDENTIFIED VIA unix_socket")
        self.rows("GRANT SELECT,INSERT,UPDATE,DELETE ON openxpki.frontend_session TO 'openxpki_session'@'localhost'")
        policy = dict(realm="infrastructure", profile=dict(
            classification="audit-required", producer="ca-1", scope="control-audit", stateStore="issuer",
            qualificationKeySHA256="1"*64, authorityCAsha256="2"*64,
            endpoints=["https://a.example.test:8443", "https://b.example.test:8443"]))
        installer.install(self.writer, policy, initialize=True)
        return policy

    def test_exact_grants_survive_recheck_and_refuse_drift(self):
        policy = self.initialize()
        installer.install(self.writer, policy)
        with self.assertRaises(ValueError):
            installer.install(self.writer, policy, initialize=True)
        with self.assertRaises(fixture.pymysql.MySQLError):
            self.rows("INSERT INTO certificate(identifier,issuer_identifier,cert_key,data,status) "
                      "VALUES('inactive','inactive',1,'unavailable','ISSUED')")
        # Disposable public CA material exercises native PEM normalization and independent pins.
        import datetime
        from cryptography import x509
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
        from cryptography.hazmat.primitives.serialization import Encoding
        now = datetime.datetime.now(datetime.timezone.utc)
        root_key = Ed25519PrivateKey.generate()
        root_name = x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, "root")])
        for serial, name in enumerate(("root", "issuer"), 1):
            public = (root_key if serial == 1 else Ed25519PrivateKey.generate()).public_key()
            cert = (x509.CertificateBuilder().issuer_name(root_name)
                    .subject_name(x509.Name([x509.NameAttribute(x509.NameOID.COMMON_NAME, name)]))
                    .serial_number(serial).public_key(public).not_valid_before(now)
                    .not_valid_after(now + datetime.timedelta(hours=1))
                    .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
                    .sign(root_key, None))
            (self.work / f"{name}.pem").write_bytes(cert.public_bytes(Encoding.PEM))
        with self.assertRaises(ValueError):
            installer.install(self.writer, policy, directory=self.work)
        self.assertTrue(installer.install(self.writer, policy, directory=self.work, bind=True))
        issuer, root, issuer_pin, root_pin = installer.identifiers(self.work)
        for serial, (name, identifier) in enumerate((("root", root), ("issuer", issuer)), 1):
            data = (self.work / f"{name}.pem").read_text().rstrip("\n")
            self.rows("INSERT INTO certificate(identifier,issuer_identifier,cert_key,data,status) "
                      "VALUES(%s,%s,%s,%s,'ISSUED')", (identifier, root, serial, data))
        self.assertFalse(installer.install(self.writer, policy, directory=self.work, bind=True))
        self.assertFalse(installer.install(self.writer, policy, directory=self.work))
        changed = (issuer, root, root_pin, issuer_pin)
        with patch.object(installer, "identifiers", return_value=changed), self.assertRaises(ValueError):
            installer.install(self.writer, policy, directory=self.work, bind=True)
        with self.assertRaises(ValueError):
            installer.install(self.writer, dict(policy, realm="other"))
        self.rows("GRANT SELECT ON openxpki.homelab_escrow TO 'openxpki'@'localhost'")
        with self.assertRaises(ValueError):
            installer.install(self.writer, policy)
        self.rows("REVOKE SELECT ON openxpki.homelab_escrow FROM 'openxpki'@'localhost'")
        installer.install(self.writer, policy)
        self.rows("DROP TRIGGER hl_leaf")
        with self.assertRaises(ValueError):
            installer.install(self.writer, policy)

    def pending(self):
        policy = self.initialize()
        with patch.object(installer, "identifiers", return_value=tuple(self.generation.values())):
            installer.install(self.writer, policy, directory=self.work, bind=True)
        self.issue()
        self.bind(501)
        return policy, self.persist(501)

    def test_sql_grants_allow_worker_release_and_keep_issuer_out_of_escrow(self):
        policy, request = self.pending()
        self.worker, self.home, self.policy = worker, self.work, {**policy, **self.generation}

        def client(name):
            # The disposable server has no system users for either role. Exercise its
            # actual grants under temporary socket-only logins after verifying the plugin.
            password = secrets.token_hex(24)
            self.rows(f"ALTER USER '{name}'@'localhost' IDENTIFIED BY %s", (password,))
            db = fixture.pymysql.connect(unix_socket=self.socket, user=name, password=password,
                                         database=self.database, local_infile=False, autocommit=False,
                                         cursorclass=fixture.pymysql.cursors.DictCursor)
            self.addCleanup(db.close)
            return db

        app, receiver = client(installer.APP), client(installer.WORKER)
        with app.cursor() as cur:
            for attempt in ("SELECT pem FROM homelab_escrow", "UPDATE homelab_outbox SET confirmed=1",
                            "DELETE FROM certificate"):
                with self.assertRaises(fixture.pymysql.MySQLError) as denied:
                    cur.execute(attempt)
                self.assertIn(denied.exception.args[0], (1142, 1143))
        app.rollback()
        with patch.object(worker.audit, "confirm", side_effect=self.confirm):
            self.assertTrue(worker.process(receiver, self.home, self.policy, request))
        with app.cursor() as cur:
            cur.execute("SELECT data FROM certificate")
            self.assertEqual(cur.fetchone(), {"data": self.pem})

    @unittest.skipUnless(shutil.which("mariadb-dump"), "Requires the MariaDB logical backup client")
    def test_recovery_keeps_pending_event_and_sealed_leaf_on_a_clean_database(self):
        policy, request = self.pending()
        generation = self.generation
        query = "SELECT operation_id,event_id,original,workflow_id,confirmed FROM homelab_outbox"
        pending = self.rows(query)
        self.assertEqual(pending[0][-2:], (501, 0))
        backup = subprocess.check_output(
            ["mariadb-dump", "--no-defaults", "--protocol=socket", "--socket=" + self.socket,
             "--user=" + self.user, "--single-transaction", "--hex-blob", self.database],
            cwd=self.work, env=self.env, timeout=30)
        target = GuardedInstall()
        self.addCleanup(target.doCleanups)
        target.setUp()
        target.initialize()
        self.assertNotEqual(self.socket, target.socket)
        target.load(backup)
        with patch.object(installer, "identifiers", return_value=tuple(generation.values())):
            self.assertFalse(installer.install(target.writer, policy, directory=target.work))
        self.assertEqual(target.rows(query), pending)
        self.assertEqual(target.rows("SELECT data FROM certificate"), ((None,),))
        self.assertEqual(target.rows("SELECT pem FROM homelab_escrow"), ((self.pem,),))
        with target.connect(target.database, worker=True) as db:
            original = worker.process(db, target.work, {**policy, **generation}, request, mode="describe")
        self.assertEqual(original["operationIdentity"], pending[0][0])
        self.assertEqual(original["eventIdentity"], pending[0][1])
        target.rows("DELETE FROM homelab_policy")
        with self.assertRaises(ValueError):
            installer.install(target.writer, policy)


class LocalPeer(unittest.TestCase):
    def test_exactly_one_canonical_request_from_the_selected_uid(self):
        import os
        from types import SimpleNamespace
        request = dict(realm="infrastructure", kind="issuer.issue", identifier="leaf", workflow="15")
        message = worker.audit.canonical(request) + b"\n"

        def send(uid, data):
            with patch.object(worker.pwd, "getpwnam", return_value=SimpleNamespace(pw_uid=uid)):
                left, right = socket.socketpair()
                with left, right:
                    left.sendall(data)
                    left.shutdown(socket.SHUT_WR)
                    return worker.receive(right)

        self.assertEqual(send(os.getuid(), message), request)
        with self.assertRaises(ValueError):
            send(os.getuid()+1, message)
        for bad in (message * 2, b"{} " + message, message.rstrip(), b'{"a":1,"a":2}\n', b"x"*1025):
            with self.assertRaises(ValueError):
                send(os.getuid(), bad)

    def test_generated_and_native_operation_kinds_agree(self):
        import json
        manifest = json.loads((fixture.ROOT / "architecture/generated/manifest.json").read_bytes())
        selected = {v["kind"]: v["decision"] for v in manifest["sensitiveOperations"].values()
                    if v["owner"] == "HL-OP-ISSUER"}
        self.assertEqual({kind: claim[1] for kind, claim in worker.OPERATIONS.items()}, selected)
