"""Keycloak 26.8.1 table projections on disposable local PostgreSQL, without Keycloak."""
import importlib.util
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import time
import unittest


SQL = Path(__file__).resolve().parents[1] / "tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.sql"
AVAILABLE = (all(shutil.which(exe) for exe in ("initdb", "pg_ctl", "psql"))
             and importlib.util.find_spec("psycopg") is not None)


@unittest.skipUnless(AVAILABLE, "PostgreSQL server, psql and psycopg 3 required")
class RealmDatabase(unittest.TestCase):
    """Each test gets its own empty, Unix-socket-only cluster and synthetic local roles."""

    def setUp(self):
        import psycopg

        self.pg = psycopg
        directory = tempfile.TemporaryDirectory(prefix="withdrawal-")
        self.addCleanup(directory.cleanup)
        self.socket = directory.name
        data = Path(self.socket) / "data"
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("PG")}
        self.command("initdb", "-D", data, "-U", "postgres", "--no-locale", "-E", "UTF8", "--no-sync",
                     "--auth-local=trust", "--auth-host=reject")
        self.command("pg_ctl", "-D", data, "-w", "-l", Path(self.socket) / "server.log", "-o",
                     f"-c listen_addresses= -k {shlex.quote(self.socket)} -c unix_socket_permissions=0700", "start")
        self.addCleanup(self.command, "pg_ctl", "-D", data, "-w", "-m", "fast", "stop")
        self.command("psql", "-X", "-U", "postgres", "-h", self.socket, "-d", "postgres",
                     "-c", "CREATE DATABASE keycloak")
        with self.db() as db:
            db.execute("""
                CREATE ROLE keycloak LOGIN;
                CREATE ROLE reviewer LOGIN;
                CREATE TABLE public.realm (id varchar(36) PRIMARY KEY, name text UNIQUE, enabled boolean);
                CREATE TABLE public.user_entity (
                    id varchar(36) PRIMARY KEY, realm_id varchar(36), username text,
                    federation_link text, enabled boolean);
                CREATE TABLE public.credential (
                    id varchar(36) PRIMARY KEY, user_id varchar(36), type text);
                CREATE TABLE public.offline_user_session (
                    user_session_id varchar(36), user_id varchar(36), realm_id varchar(36),
                    created_on integer, offline_flag varchar(4), PRIMARY KEY(user_session_id, offline_flag));
                GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO keycloak;
                INSERT INTO public.realm VALUES ('realm-id','infrastructure',true);
            """)

    def command(self, *args):
        result = subprocess.run(args, cwd=self.socket, env=self.env, capture_output=True, text=True, timeout=40)
        self.assertEqual(result.returncode, 0, result.stderr)

    def db(self, role="postgres"):
        return self.pg.connect(host=self.socket, port=5432, user=role, dbname="keycloak",
                               connect_timeout=3, autocommit=True)

    def install(self, profile_hash="a" * 64):
        self.command("psql", "-X", "-U", "postgres", "-h", self.socket, "-d", "keycloak",
                     "-v", "ON_ERROR_STOP=1", "-v", "realm_id=realm-id", "-v", "realm_name=infrastructure",
                     "-v", "federation_id=federation-id", "-v", f"profile_hash={profile_hash}",
                     "-v", "app_role=keycloak", "-f", SQL)
        with self.db() as db:
            db.execute("GRANT homelab_receipt TO reviewer")

    def seed(self):
        with self.db("keycloak") as db:
            db.execute("""
                INSERT INTO public.user_entity VALUES ('person-1','realm-id','samplea','federation-id',true);
                INSERT INTO public.credential VALUES ('cred-1','person-1','webauthn-passwordless'),
                                                     ('cred-2','person-1','webauthn-passwordless');
                INSERT INTO public.offline_user_session VALUES ('session-1','person-1','realm-id',1700000000,'0');
            """)


class WithdrawalCapture(RealmDatabase):
    remove = "DELETE FROM public.credential WHERE id='cred-1'"
    disable = "UPDATE public.user_entity SET enabled=false WHERE id='person-1'"
    logout = "DELETE FROM public.offline_user_session WHERE user_session_id='session-1' AND offline_flag='0'"

    def reserve(self, db, digit="1", effect="credential", target="cred-1", start=None, expiry=None, uid="samplea"):
        db.execute("INSERT INTO homelab.intent VALUES (%s,%s,'person-1',%s,%s,%s,%s,%s)",
                   (digit * 64, digit * 64, uid, effect, target, start, expiry or int(time.time()) + 300))

    @staticmethod
    def records(db):
        return db.execute("SELECT operation_id, event_id, homelab.effect_current(operation_id), receipt_id "
                          "FROM homelab.outbox ORDER BY operation_id").fetchall()

    @staticmethod
    def confirm(db, op, event):
        fields = dict(operationIdentity=op, eventIdentity=event, receiptIdentity="e" * 64,
                      contentIdentity="f" * 64, authenticatedProducerIdentity="realm", receiverScopeIdentity="control")
        db.execute("UPDATE homelab.outbox SET receipt_id=%s,receipt=%s WHERE operation_id=%s",
                   (fields["receiptIdentity"], json.dumps(fields, sort_keys=True, separators=(",", ":")), op))

    def test_owner_atomic_commit_readback_and_immutable_confirmation(self):
        self.install()
        self.seed()
        with self.db("keycloak") as app, self.db("reviewer") as worker:
            self.reserve(worker)
            self.reserve(worker, "2", "disable", "person-1")
            self.reserve(worker, "3", "session", "session-1", 1700000000)
            with app.transaction(force_rollback=True):
                app.execute(self.remove)
                self.assertEqual(self.records(worker), [])
            self.assertEqual(self.records(worker), [])
            with app.transaction():
                app.execute(self.disable)
                app.execute(self.remove)
                app.execute(self.logout)
            rows = self.records(worker)
            self.assertEqual([op for op, *_ in rows], [digit * 64 for digit in "123"])
            self.assertEqual(len({event for _, event, *_ in rows}), 3)
            for _, event, current, acknowledgment in rows:
                self.assertRegex(event, "^[0-9a-f]{64}$")
                self.assertTrue(current)
                self.assertIsNone(acknowledgment)
            self.assertEqual(app.execute("SELECT id FROM public.credential").fetchall(), [("cred-2",)])
        with self.db("reviewer") as worker:
            self.assertEqual(self.records(worker), rows)
            op, event, *_ = rows[0]
            with self.assertRaises(self.pg.Error):
                self.confirm(worker, op, rows[1][1])
            self.confirm(worker, op, event)
            self.assertEqual(self.records(worker)[0], (op, event, True, "e" * 64))
            with self.assertRaises(self.pg.Error):
                self.confirm(worker, op, event)

    def test_reject_stale_conflicting_wrong_and_unselected_approvals(self):
        self.install()
        self.seed()
        with self.db("keycloak") as app, self.db("reviewer") as worker:
            for invalid in [dict(expiry=int(time.time()) - 1), dict(uid="other"), dict(target="absent"),
                            dict(effect="disable", target="cred-1"),
                            dict(effect="session", target="session-1", start=1700000001)]:
                with self.subTest(invalid=invalid), self.assertRaises(self.pg.Error):
                    self.reserve(worker, **invalid)
            for statement in [self.remove, self.disable, "DELETE FROM public.user_entity",
                              "UPDATE public.user_entity SET federation_link=NULL",
                              "UPDATE public.credential SET type='password'"]:
                with self.subTest(statement=statement), self.assertRaises(self.pg.Error):
                    app.execute(statement)
            expiry = int(time.time()) + 2
            self.reserve(worker, expiry=expiry)
            self.reserve(worker, "3", "session", "session-1", 1700000000, expiry=expiry)
            with self.assertRaises(self.pg.Error):
                self.reserve(worker, "2")
            time.sleep(max(0, expiry - time.time() + .05))
            app.execute(self.logout)
            self.assertEqual(self.records(worker), [])
            with self.assertRaises(self.pg.Error):
                app.execute(self.remove)
            self.reserve(worker, "2")
            with self.db() as other, self.assertRaises(self.pg.Error):
                other.execute(self.remove)
            with self.assertRaises(self.pg.Error):
                app.execute("DELETE FROM public.credential")
            self.assertEqual(self.records(worker), [])
            app.execute(self.remove)
            self.assertEqual([row[0] for row in self.records(worker)], ["2" * 64])

    def test_session_expiry_and_restoration_do_not_requalify(self):
        self.install()
        self.seed()
        with self.db("keycloak") as app, self.db("reviewer") as worker:
            app.execute(self.logout)
            self.assertEqual(self.records(worker), [])
            create = ("INSERT INTO public.offline_user_session VALUES "
                      "('session-1','person-1','realm-id',1700000000,%s)")
            app.execute(create, ("0",))
            self.reserve(worker, "3", "session", "session-1", 1700000000)
            app.execute(create, ("1",))
            app.execute("DELETE FROM public.offline_user_session WHERE offline_flag='1'")
            self.assertEqual(self.records(worker), [])
            app.execute(self.logout)
            self.reserve(worker)
            app.execute(self.remove)
            self.reserve(worker, "2", "disable", "person-1")
            app.execute(self.disable)
            rows = self.records(worker)
            self.assertEqual(len(rows), 3)
            app.execute(create, ("0",))
            app.execute(self.logout)
            app.execute("UPDATE public.user_entity SET enabled=true")
            app.execute("INSERT INTO public.credential VALUES ('cred-1','person-1','webauthn-passwordless')")
            self.assertEqual(self.records(worker), [(op, event, False, None) for op, event, *_ in rows])
            for op, event, *_ in rows:
                with self.assertRaises(self.pg.Error):
                    self.confirm(worker, op, event)

    def test_worker_and_application_privilege_boundaries(self):
        with self.db() as owner:
            owner.execute("ALTER TABLE public.offline_user_session RENAME COLUMN created_on TO unsupported_start")
            with self.assertRaisesRegex(AssertionError, "created_on"):
                self.install()
            owner.execute("ALTER TABLE public.offline_user_session RENAME COLUMN unsupported_start TO created_on")
            owner.execute("ALTER DATABASE keycloak OWNER TO keycloak")
            with self.assertRaisesRegex(AssertionError, "restricted DML login"):
                self.install()
            owner.execute("ALTER DATABASE keycloak OWNER TO postgres")
        self.install()
        self.seed()
        with self.db("keycloak") as app, self.db("reviewer") as worker:
            for db, statements in [
                (app, ["SELECT * FROM homelab.policy", "DELETE FROM homelab.outbox",
                       "ALTER TABLE public.credential DISABLE TRIGGER ALL", "TRUNCATE public.user_entity",
                       "SET session_replication_role=replica"]),
                (worker, [self.remove, "UPDATE homelab.intent SET expires=0", "DELETE FROM homelab.intent",
                          "UPDATE homelab.outbox SET event_id='forged'", "INSERT INTO homelab.outbox DEFAULT VALUES",
                          "DELETE FROM homelab.reservation", "DELETE FROM homelab.policy"]),
            ]:
                for sql in statements:
                    with self.subTest(sql=sql), self.assertRaises(self.pg.errors.InsufficientPrivilege):
                        db.execute(sql)
