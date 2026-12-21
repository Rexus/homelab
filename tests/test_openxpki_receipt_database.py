"""Disposable MariaDB, pinned OpenXPKI schemas and synthetic owner transactions."""

from contextlib import closing
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import yaml

try:
    import pymysql
except ImportError:
    pymysql = None


ROOT = Path(__file__).resolve().parents[1]
ROLES = ROOT / "tier-0/ansible/roles"
FILES = ROLES / "openxpki/files"
CACHE = Path(os.environ.get("OPENXPKI_CONFIG_CACHE") or os.environ.get("PKI_CONFIG_REPOSITORY")
             or ROOT / ".tmp/openxpki-config-upstream")
TOOLS = ("mariadb-install-db", "mariadbd", "mariadb", "git")


class FixtureReceipt(dict):
    """Only transport and the external witness are simulated."""

    def check_current(self):
        pass


@unittest.skipUnless(sys.platform == "linux" and os.geteuid() and pymysql and CACHE.is_dir()
                     and all(shutil.which(name) for name in TOOLS),
                     "Requires unprivileged Linux, MariaDB, PyMySQL and the local pinned OpenXPKI config checkout")
class MariaDBFixture(unittest.TestCase):
    pem = "-----BEGIN CERTIFICATE-----\nZml4dHVyZQ==\n-----END CERTIFICATE-----\n"

    @classmethod
    def setUpClass(cls):
        # Use the exact native schema blobs, independent of worktree line endings.
        revision = yaml.safe_load((ROLES / "openxpki_bundle/defaults/main.yml").read_text())["openxpki_bundle_revision"]
        schemas = [subprocess.check_output(
            ["git", "-C", str(CACHE), "show", f"{revision}:contrib/sql/mariadb-{name}-schema.sql"], timeout=15)
            for name in ("backend", "frontend")]
        cls.native = b"\n".join(schemas)

    def setUp(self):
        import pwd

        private = tempfile.TemporaryDirectory(prefix="issuer-db-", dir="/tmp")
        self.addCleanup(private.cleanup)
        self.work = Path(private.name)
        self.socket = str(self.work / "private.sock")
        self.user = pwd.getpwuid(os.geteuid()).pw_name
        prefix = Path(shutil.which("mariadb-install-db")).resolve().parent.parent
        self.env = dict(PATH=os.environ["PATH"], HOME=str(self.work), TMPDIR=str(self.work),
                       LD_LIBRARY_PATH=os.environ.get("LD_LIBRARY_PATH", ""))
        options = ["--no-defaults", f"--basedir={prefix}", f"--datadir={self.work / 'data'}",
                   "--skip-networking", "--local-infile=0", "--innodb-buffer-pool-size=32M"]
        subprocess.run(["mariadb-install-db", *options, "--skip-test-db", "--auth-root-authentication-method=socket",
                        "--auth-root-socket-user=" + self.user], cwd=self.work, env=self.env,
                       check=True, stdout=subprocess.DEVNULL, timeout=60)
        process = subprocess.Popen(
            ["mariadbd", *options, "--socket=" + self.socket, f"--pid-file={self.work / 'private.pid'}",
             f"--tmpdir={self.work}", f"--log-error={self.work / 'server.log'}",
             "--skip-log-bin", "--skip-name-resolve"],
            cwd=self.work, env=self.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)

        def stop():
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=20)

        self.addCleanup(stop)
        for _ in range(300):
            if process.poll() is not None:
                raise RuntimeError("The disposable MariaDB process stopped during startup")
            try:
                with closing(self.connect()) as db, db.cursor() as cursor:
                    cursor.execute("SELECT @@skip_networking, @@local_infile, @@socket")
                    if cursor.fetchone() != (1, 0, self.socket):
                        raise RuntimeError("Unexpected database boundary")
                break
            except pymysql.OperationalError:
                time.sleep(0.1)
        else:
            raise RuntimeError("The disposable MariaDB socket was not ready")
        self.database = "openxpki"
        with closing(self.connect()) as db, db.cursor() as cursor:
            cursor.execute(f"CREATE DATABASE {self.database} CHARACTER SET utf8mb4")
        self.load(self.native)
        self.writer = self.connect(self.database)
        self.addCleanup(self.writer.close)
        self.reader = self.connect(self.database)
        self.addCleanup(self.reader.close)

    def connect(self, database=None, *, worker=False):
        return pymysql.connect(unix_socket=self.socket, user=self.user, database=database, autocommit=not worker,
                               cursorclass=pymysql.cursors.DictCursor if worker else pymysql.cursors.Cursor,
                               connect_timeout=3, read_timeout=8, write_timeout=8, local_infile=False,
                               init_command="SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED")

    def load(self, sql):
        subprocess.run(["mariadb", "--no-defaults", "--protocol=socket", "--socket=" + self.socket,
                        "--user=" + self.user, "--local-infile=0", self.database], cwd=self.work, env=self.env,
                       input=sql, check=True, timeout=30)

    def rows(self, sql, args=(), *, reader=False):
        with (self.reader if reader else self.writer).cursor() as cursor:
            cursor.execute(sql, args)
            return cursor.fetchall()


class IssuerTransactions(MariaDBFixture):
    issuer = "issuer-id-00000000000000000000"
    root_id = "root-id-00000000000000000000"
    generation = dict(issuer=issuer, root_id=root_id,
                      issuer_pem_sha256=hashlib.sha256(b"issuer PEM").hexdigest(),
                      root_pem_sha256=hashlib.sha256(b"root PEM").hexdigest())

    def install(self, profile_hash="a" * 64):
        self.load((FILES / "issuer_receipt.sql").read_bytes())
        self.configure(profile_hash)

    def configure(self, profile_hash):
        self.rows("INSERT INTO homelab_policy(singleton,realm,issuer,root_id,issuer_pem_sha256,"
                  "root_pem_sha256,profile_hash) VALUES(1,'infrastructure',%s,%s,%s,%s,%s)",
                  (*self.generation.values(), profile_hash))

    def install_worker(self, *, profile_factory=None):
        with patch.object(sys, "path", [str(FILES), str(ROLES / "audit_receipt/files"), *sys.path]):
            import issuer_receipt
        self.worker = issuer_receipt
        self.home = self.work / "agent"
        self.home.mkdir(mode=0o700)
        if profile_factory:
            profile = profile_factory(self.home, "ca-1", "issuer-registry")
        else:
            profile = dict(classification="audit-required", producer="ca-1", scope="control-audit",
                           endpoints=["https://receipt-1.example.test:8443", "https://receipt-2.example.test:8443"],
                           stateStore="issuer-registry", qualificationKeySHA256="1" * 64, authorityCAsha256="2" * 64)
        path = self.home / "policy.json"
        policy = dict(realm="infrastructure", profile=profile)
        path.write_text(json.dumps(policy))
        path.chmod(0o600)
        selected = dict(policy, **self.generation)
        self.install(issuer_receipt.audit.digest(issuer_receipt.audit.canonical(selected)))
        with closing(self.connect(self.database, worker=True)) as db:
            self.policy = self.worker.read_policy(self.home, db)
            self.assertEqual(self.policy, selected)

    def persist(self, number, *, revoke=False, success=False, reject=False):
        # OpenXPKI v3.34.0 Workflow/Persister/DBI.pm uses MariaDB2.merge_query.
        # Type and realm are set only on insert, the mutable fields are bound again.
        kind = "certificate_revocation_request_v2" if revoke else "certificate_signing_request_v2"
        state = ("SUCCESS", "finished") if success else ("CHECK_RECEIPT", "running")
        query = ("INSERT INTO workflow(workflow_id,pki_realm,workflow_type,workflow_state,"
                 "workflow_proc_state,workflow_last_update,workflow_reap_at) "
                 "VALUES(%s,'infrastructure',%s,%s,%s,CURRENT_TIMESTAMP,UNIX_TIMESTAMP()+120) "
                 "ON DUPLICATE KEY UPDATE workflow_state=%s,workflow_proc_state=%s,"
                 "workflow_last_update=CURRENT_TIMESTAMP,workflow_reap_at=UNIX_TIMESTAMP()+120")
        execute = self.reject if reject else self.rows
        execute(query, (number, kind, *state, *state))
        return dict(kind="issuer.revoke" if revoke else "issuer.issue", identifier="leaf-a",
                    realm="infrastructure", workflow=str(number))

    def process(self, request, mode="serve"):
        with closing(self.connect(self.database, worker=True)) as db:
            return self.worker.process(db, self.home, self.policy, request, mode=mode)

    def confirm(self, home, profile, operation, terminal):
        self.assertEqual((home, profile), (self.home, self.policy["profile"]))
        self.assertEqual(json.loads(terminal)["operationIdentity"], operation)
        self.assertNotIn(b"leaf-a", terminal)
        self.assertNotIn(b"BEGIN CERTIFICATE", terminal)
        self.assertNotIn(b"issuer-id", terminal)
        audit = self.worker.audit
        return FixtureReceipt(operationIdentity=operation, eventIdentity=json.loads(terminal)["eventIdentity"],
                              contentIdentity=audit.digest(terminal), authenticatedProducerIdentity=profile["producer"],
                              receiverScopeIdentity=profile["scope"], receiptIdentity=audit.digest(operation.encode()))

    def issue(self, identifier="leaf-a", serial=731, request=44):
        now = int(time.time())
        self.rows("INSERT INTO certificate(pki_realm,issuer_identifier,cert_key,identifier,req_key,status,"
                  "notbefore,notafter,data) VALUES('infrastructure',%s,%s,%s,%s,'ISSUED',%s,%s,%s)",
                  (self.issuer, serial, identifier, request, now - 60, now + 3600, self.pem))

    def bind(self, workflow, attribute="system_workflow_csr", identifier="leaf-a"):
        self.rows("INSERT INTO certificate_attributes(attribute_key,identifier,attribute_contentkey,attribute_value) "
                  "VALUES(NEXT VALUE FOR seq_certificate_attributes,%s,%s,%s)", (identifier, attribute, str(workflow)))

    def revoke(self, workflow):
        self.rows("UPDATE certificate SET status='CRL_ISSUANCE_PENDING',reason_code='keyCompromise',"
                  "revocation_time=UNIX_TIMESTAMP(),revocation_id=1 WHERE identifier='leaf-a'")
        self.bind(workflow, "system_workflow_crr")

    def reject(self, sql, args=()):
        with self.assertRaises(pymysql.MySQLError) as refused:
            self.rows(sql, args)
        self.assertIn(refused.exception.args[0], (1062, 1644))


class IssuerDatabase(IssuerTransactions):
    def test_native_transaction_boundary(self):
        self.assertEqual(self.rows("SELECT datapool_value FROM datapool WHERE pki_realm='' AND namespace='config' "
                                   "AND datapool_key='dbschema'"), (("5",),))
        self.assertEqual(self.rows("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() "
                                   "AND table_name IN ('certificate','certificate_attributes','frontend_session') "
                                   "AND engine='InnoDB'"), ((3,),))

    def test_issue_escrow_and_workflow_commit_or_rollback_together(self):
        self.install()
        self.writer.begin()
        self.issue()
        self.assertEqual(self.rows("SELECT data FROM certificate"), ((None,),))
        self.assertEqual(self.rows("SELECT workflow_id FROM homelab_outbox"), ((None,),))
        self.bind(501)
        for table in ("certificate", "certificate_attributes", "homelab_outbox", "homelab_escrow"):
            self.assertEqual(self.rows(f"SELECT COUNT(*) FROM {table}"), ((1,),))
            self.assertEqual(self.rows(f"SELECT COUNT(*) FROM {table}", reader=True), ((0,),))
        self.writer.rollback()
        for table in ("certificate", "certificate_attributes", "homelab_outbox", "homelab_escrow"):
            self.assertEqual(self.rows(f"SELECT COUNT(*) FROM {table}"), ((0,),))

        self.writer.begin()
        self.issue()
        self.bind(501)
        self.writer.commit()
        [(kind, identifier, workflow, operation, event, original, receipt_id, receipt)] = self.rows(
            "SELECT kind,identifier,workflow_id,operation_id,event_id,original,receipt_id,receipt "
            "FROM homelab_outbox", reader=True)
        self.assertEqual((kind, identifier, workflow, receipt_id, receipt), ("issuer.issue", "leaf-a", 501, None, None))
        self.assertNotEqual(operation, event)
        for value in (operation, event):
            self.assertRegex(value, "^[0-9a-f]{64}$")
        self.assertNotIn("BEGIN CERTIFICATE", str(original))
        self.assertEqual(self.rows("SELECT data FROM certificate", reader=True), ((None,),))
        self.assertEqual(self.rows("SELECT pem FROM homelab_escrow", reader=True), ((self.pem,),))

    def test_only_selected_public_authorities_are_importable_without_a_request(self):
        self.load((FILES / "issuer_receipt.sql").read_bytes())
        sql = ("INSERT INTO certificate(issuer_identifier,cert_key,identifier,status,data) "
               "VALUES(%s,%s,%s,'ISSUED',%s)")
        self.reject(sql, (self.root_id, 1, self.root_id, self.pem))
        self.configure("a" * 64)
        self.reject(sql, (self.root_id, 1, self.root_id, "issuer PEM"))
        self.reject(sql, (self.root_id, 2, self.issuer, self.pem))
        self.reject(sql, (self.root_id, 1, self.root_id.upper(), "root PEM"))
        with self.assertRaises(pymysql.MySQLError):
            self.issue(identifier=self.issuer.upper())
        self.rows(sql, (self.root_id, 1, self.root_id, "root PEM"))
        self.rows(sql, (self.root_id, 2, self.issuer, "issuer PEM"))
        self.reject(sql, (self.root_id, 3, "other-id", self.pem))
        self.assertEqual(self.rows("SELECT COUNT(*) FROM certificate WHERE data IS NOT NULL"), ((2,),))
        self.assertEqual(self.rows("SELECT COUNT(*) FROM homelab_outbox"), ((0,),))
        # Native serial numbers are DECIMAL(49,0), beyond 64-bit integer storage.
        serial = 10**48 + 31
        self.issue(serial=serial)
        [(original,)] = self.rows("SELECT original FROM homelab_outbox")
        self.assertEqual(json.loads(original)["serial"], str(serial))

    def test_revocation_can_proceed_while_issuance_confirmation_is_unavailable(self):
        self.install()
        self.issue()
        self.bind(501)
        self.reject("UPDATE certificate SET status='REVOKED' WHERE identifier='leaf-a'")
        self.revoke(502)
        self.reject("UPDATE certificate SET revocation_id=2 WHERE identifier='leaf-a'")
        self.reject("UPDATE certificate SET reason_code='removeFromCRL' WHERE identifier='leaf-a'")
        self.rows("UPDATE certificate SET status='REVOKED' WHERE identifier='leaf-a'")
        self.reject("UPDATE certificate SET status='ISSUED' WHERE identifier='leaf-a'")
        self.assertEqual(self.rows("SELECT status,data FROM certificate"), (("REVOKED", None),))
        self.assertEqual(self.rows("SELECT kind,workflow_id,confirmed FROM homelab_outbox ORDER BY workflow_id"),
                         (("issuer.issue", 501, 0), ("issuer.revoke", 502, 0)))

    def test_pending_issue_cannot_publish_or_change_identity(self):
        self.install()
        self.issue()
        self.bind(501)
        self.reject("UPDATE certificate SET data=%s WHERE identifier='leaf-a'", (self.pem,))
        self.reject("UPDATE certificate SET cert_key=732 WHERE identifier='leaf-a'")
        self.reject("UPDATE certificate SET issuer_identifier='other' WHERE identifier='leaf-a'")
        self.reject("UPDATE certificate SET identifier='different' WHERE identifier='leaf-a'")
        self.assertEqual(self.rows("SELECT identifier,cert_key,data FROM certificate"), (("leaf-a", 731, None),))

    def test_native_terminal_workflow_cannot_be_inserted_or_advanced_without_confirmation(self):
        self.install()
        for number, revoke in ((501, False), (502, True)):
            self.persist(number, revoke=revoke, success=True, reject=True)
            self.persist(number, revoke=revoke)
            self.persist(number, revoke=revoke, success=True, reject=True)

    def test_original_workflow_cannot_be_substituted_or_reused(self):
        self.install()
        self.issue()
        self.bind(501)
        self.issue("leaf-b", 732, 45)
        for identifier, workflow in (("leaf-a", 502), ("leaf-b", 501)):
            self.reject("INSERT INTO certificate_attributes"
                        "(attribute_key,identifier,attribute_contentkey,attribute_value) "
                        "VALUES(NEXT VALUE FOR seq_certificate_attributes,%s,'system_workflow_csr',%s)",
                        (identifier, str(workflow)))
        self.assertEqual(self.rows("SELECT identifier,workflow_id FROM homelab_outbox ORDER BY identifier"),
                         (("leaf-a", 501), ("leaf-b", None)))

    def test_paused_or_expired_workflow_cannot_release_even_with_a_current_receipt(self):
        self.install_worker()
        self.issue()
        self.bind(501)
        for change in ("workflow_proc_state='pause'", "workflow_reap_at=UNIX_TIMESTAMP()-1"):
            request = self.persist(501)

            def pause_during_lookup(*args):
                self.rows(f"UPDATE workflow SET {change} WHERE workflow_id=501")
                return self.confirm(*args)

            with patch.object(self.worker.audit, "confirm", side_effect=pause_during_lookup) as lookup:
                with self.assertRaises(ValueError):
                    self.process(request)
                with self.assertRaises(ValueError):
                    self.process(request)
                lookup.assert_called_once()
            self.assertEqual(self.rows("SELECT data FROM certificate"), ((None,),))
            self.assertEqual(self.rows("SELECT confirmed FROM homelab_outbox"), ((0,),))
            self.process(request, "describe")

    def test_worker_confirms_original_issue_before_first_release_and_rechecks_retries(self):
        self.install_worker()
        self.issue()
        self.bind(501)
        request = self.persist(501)
        description = self.process(request, "describe")
        for changes in ({"realm": "other"}, {"identifier": "another"}, {"workflow": "502"},
                        {"kind": "issuer.revoke"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.process(request | changes, "describe")
        with patch.object(self.worker.audit, "confirm", side_effect=TimeoutError), self.assertRaises(TimeoutError):
            self.process(request)
        with patch.object(self.worker.audit, "confirm", side_effect=self.confirm), \
                patch.object(FixtureReceipt, "check_current", side_effect=[None, ValueError("expired")]), \
                self.assertRaises(ValueError):
            self.process(request)
        self.assertEqual(self.rows("SELECT data FROM certificate", reader=True), ((None,),))
        self.assertEqual(self.rows("SELECT receipt_id,receipt FROM homelab_outbox"), ((None, None),))
        self.persist(501, success=True, reject=True)
        self.assertEqual(self.process(request, "describe"), description)
        with patch.object(self.worker.audit, "confirm", side_effect=self.confirm) as confirm:
            evidence = self.process(request, "reconcile")
            self.assertEqual(evidence["status"], "reconciled")
            self.assertEqual(self.rows("SELECT confirmed FROM homelab_outbox"), ((0,),))
            self.assertEqual(self.rows("SELECT data FROM certificate", reader=True), ((None,),))
            self.persist(501, success=True, reject=True)
            self.assertIs(self.process(request), True)
            self.assertEqual(self.rows("SELECT data FROM certificate", reader=True), ((self.pem,),))
            self.process(request, "reconcile")
            self.assertEqual(confirm.call_args_list[0], confirm.call_args_list[1])
        [(op, receipt)] = self.rows("SELECT operation_id,receipt_id FROM homelab_outbox")
        self.assertEqual(op, description["operationIdentity"])
        self.assertEqual(receipt, self.worker.audit.digest(op.encode()))
        with patch.object(self.worker.audit, "confirm", side_effect=TimeoutError), self.assertRaises(TimeoutError):
            self.process(request)
        self.persist(501, success=True)
        self.assertEqual(self.rows("SELECT workflow_state FROM workflow WHERE workflow_id=501"), (("SUCCESS",),))

    def test_revocation_remains_effective_before_receipt_and_cannot_reenable_the_leaf(self):
        self.install_worker()
        self.issue()
        self.bind(501)
        with patch.object(self.worker.audit, "confirm", side_effect=self.confirm):
            self.assertIs(self.process(self.persist(501)), True)
        request = self.persist(502, revoke=True)
        self.writer.begin()
        self.revoke(502)
        self.assertEqual(self.rows("SELECT status FROM certificate", reader=True), (("ISSUED",),))
        self.writer.rollback()
        self.assertEqual(self.rows("SELECT COUNT(*) FROM homelab_outbox"), ((1,),))
        self.revoke(502)
        pending = self.rows("SELECT operation_id,event_id,original FROM homelab_outbox WHERE kind='issuer.revoke'")
        self.assertEqual(len(pending), 1)
        with patch.object(self.worker.audit, "confirm") as confirm:
            for mode in ("describe", "serve"):
                with self.assertRaises(ValueError):
                    self.process(request, mode)
            confirm.assert_not_called()
        self.reject("UPDATE certificate SET status='ISSUED' WHERE identifier='leaf-a'")
        self.rows("UPDATE certificate SET status='REVOKED' WHERE identifier='leaf-a'")
        self.assertEqual(self.rows("SELECT operation_id,event_id,original FROM homelab_outbox "
                                   "WHERE kind='issuer.revoke'"), pending)
        with patch.object(self.worker.audit, "confirm", side_effect=TimeoutError), self.assertRaises(TimeoutError):
            self.process(request)
        self.assertEqual(self.rows("SELECT status FROM certificate", reader=True), (("REVOKED",),))
        self.assertEqual(self.rows("SELECT receipt_id FROM homelab_outbox WHERE kind='issuer.revoke'"), ((None,),))
        self.reject("UPDATE certificate SET status='ISSUED' WHERE identifier='leaf-a'")
        self.persist(502, revoke=True, success=True, reject=True)
        with patch.object(self.worker.audit, "confirm", side_effect=self.confirm):
            self.assertIs(self.process(request), True)
        self.assertEqual(self.rows("SELECT COUNT(DISTINCT receipt_id) FROM homelab_outbox"), ((2,),))
        self.persist(502, revoke=True, success=True)
        self.assertEqual(self.rows("SELECT workflow_state FROM workflow WHERE workflow_id=502"), (("SUCCESS",),))
