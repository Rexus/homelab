"""Real broker and mTLS receipt handler, synthetic witnesses and etcd protocol peers."""
import base64
from contextlib import closing, contextmanager
import http.client
from io import BytesIO
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import MagicMock, Mock, patch

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

import test_elevation as elevation
from test_elevation import audit_receipt as client, broker


def credentials(root, source):
    for suffix in ("pem", "key"):
        shutil.copy(Path(source) / ("producer." + suffix), root / ("client." + suffix))


def prepare_profile(root, url, directory, producer, state_store):
    root.mkdir(mode=0o700)
    shutil.copy(Path(directory) / "root.pem", root / "authority-ca.pem")
    credentials(root, directory)
    key = Ed25519PrivateKey.generate()
    public = key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
    (root / "qualification.pem").write_bytes(public)
    (root / "qualification.pem").chmod(0o600)
    # Second peer deliberately fails SAN verification. Both names resolve to loopback.
    profile = dict(classification="audit-required", producer=producer, scope="control-audit",
                   endpoints=[url, url.replace("127.0.0.1", "localhost")], stateStore=state_store,
                   qualificationKeySHA256=client.digest(public),
                   authorityCAsha256=client.digest((root / "authority-ca.pem").read_bytes()))
    return profile, key


def witness(profile, ids, now):
    return dict(ids, authenticatedProducerIdentity=profile["producer"], receiverScopeIdentity=profile["scope"],
                profileSHA256=client.digest(client.canonical(profile)), stateStore=profile["stateStore"],
                operationDurable=True, outboxDurable=True, writerFenced=True, oneHostLossQualified=True,
                degradedWritesQualified=True, independentIntakeQualified=True, noBypassVerified=True,
                evidenceSHA256="d" * 64, issuedAt=now-10, expiresAt=now+120)


def publish(path, key, claim):
    signature = key.sign(b"homelab-control-qualification-v1\n" + client.canonical(claim))
    elevation.write(path, dict(claim=claim, signature=base64.b64encode(signature).decode()))


class Interop(unittest.TestCase):
    def test_only_absent_witness_can_wait_for_publication(self):
        root = MagicMock(spec=Path)
        path = root.__truediv__.return_value
        expected = {"operationIdentity": "a" * 64}
        profile = {"witnessWaitSeconds": 1}
        with patch.object(client.time, "sleep") as pause, patch.object(client, "qualification") as verify:
            path.lstat.side_effect = [FileNotFoundError(), None]
            self.assertIs(client.await_witness(root, profile, expected), verify.return_value)
            pause.assert_called_once()
            verify.assert_called_once_with(root, profile, expected)
            path.lstat.side_effect = None
            verify.side_effect = ValueError()
            with self.assertRaises(ValueError):
                client.await_witness(root, profile, expected)
            pause.assert_called_once()
            path.lstat.side_effect = FileNotFoundError()
            with patch.object(client.time, "monotonic", side_effect=[100, 101]), self.assertRaises(FileNotFoundError):
                client.await_witness(root, profile, expected)
            pause.assert_called_once()

    def test_strict_response_framing(self):
        for headers, body in [(b"Content-Length: 3", b"{}"), (b"Content-Length: 4097", b"{}"),
                              (b"Content-Length: 2\r\nContent-Length: 2", b"{}"),
                              (b"Transfer-Encoding: chunked", b"2\r\n{}\r\n0\r\n\r\n"),
                              (b"Content-Length: 13", b'{"a":1,"a":2}')]:
            with self.subTest(headers=headers):
                sock = Mock()
                sock.makefile.return_value = BytesIO(b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n"
                                                     + headers + b"\r\n\r\n" + body)
                reply = http.client.HTTPResponse(sock)
                reply.begin()
                with self.assertRaises(ValueError):
                    client.read_reply(reply)
                reply.close()

    def test_recover_original_after_lost_reply(self):
        case = elevation.ReceiptRetirement()
        self.addCleanup(case.doCleanups)
        case.setUp()
        self.loopback(case.root, "TestBrokerFixture", self.exercise, case)

    def test_issuer_database_after_lost_reply(self):
        import test_openxpki_receipt_database as database

        case = database.IssuerDatabase()
        if getattr(case, "__unittest_skip__", False):
            self.skipTest(case.__unittest_skip_why__)
        self.addCleanup(case.doCleanups)
        case.setUpClass()
        case.setUp()
        with patch.object(sys, "path", [str(database.FILES), *sys.path]):
            import issuer_receipt
        case.worker = issuer_receipt
        self.loopback(case.work, "TestIssuerFixture", self.exercise_issuer, case)

    def test_withdrawal_producers_after_lost_reply(self):
        with tempfile.TemporaryDirectory(prefix="withdrawal-interop-") as directory:
            root = Path(directory)
            self.loopback(root, "TestWithdrawalFixture", self.exercise_withdrawals, root)

    def loopback(self, root, fixture, exercise, case):
        with self.server(root, fixture) as process:
            exercise(case, process)

    @contextmanager
    def server(self, root, fixture, timeout=45):
        build = root / "build"
        shutil.copytree(Path(client.__file__).parent / "authority", build,
                        ignore=shutil.ignore_patterns(".*", "*.json", "*.key", "*.pem"))
        shutil.copy(Path(__file__).parent / "fixtures/receipt_interop_test.go", build)
        env = dict(os.environ, GOTOOLCHAIN="local", GOWORK="off", GOPROXY="off", GOSUMDB="off")
        subprocess.run(["go", "test", "-c", "-o", "loopback.test", "."], cwd=build, env=env,
                       check=True, timeout=180)
        with subprocess.Popen(["./loopback.test", f"-test.run=^{fixture}$", f"-test.timeout={timeout}s"],
                              cwd=build, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as server:
            try:
                yield server
                print("stop", file=server.stdin, flush=True)
                self.assertEqual(server.wait(timeout=10), 0, server.stdout.read())
            finally:
                if server.poll() is None:
                    server.stdin.close()

    def simulate(self, server, mode):
        print(mode, file=server.stdin, flush=True)
        self.assertEqual(server.stdout.readline().strip(), "ready")

    def original_receipt(self, server, ids):
        print("receipt " + ids["contentIdentity"], file=server.stdin, flush=True)
        original = server.stdout.readline().strip()
        self.assertTrue(client.identity(original))
        return original

    def exercise_withdrawals(self, root, server):
        url, directory = server.stdout.readline().strip().split(" ", 1)
        realm, workstation = Path(directory), Path(server.stdout.readline().strip())
        receipts = set()
        for producer, source, wrong, kind, other_kind in (
            ("realm", realm, workstation, "keycloak.withdraw", "workstation.withdraw"),
            ("workstation", workstation, realm, "workstation.withdraw", "keycloak.withdraw"),
        ):
            home = root / producer
            home.mkdir(mode=0o700)
            private = home / "audit"
            profile, key = prepare_profile(private, url, realm, producer, producer + "-registry")
            allowed = {kind: "withdrawn"}
            # The owner change is represented only by immutable synthetic evidence.
            # No access token, authenticator mapping or local account is involved.
            committed = client.canonical(dict(uid="private-fixture-user", review="private-fixture-review",
                                              effectDigest=client.digest(kind.encode())))
            with closing(sqlite3.connect(home / "registry.db", isolation_level=None)) as db:
                with db:
                    db.execute("BEGIN IMMEDIATE")
                    client.install(db, home, profile)
                    op = client.stage(db, profile, kind, "withdrawn", json.loads(committed))
                ids = client.describe(db, profile, op, allowed)
                self.assertEqual(ids["authenticatedProducerIdentity"], producer)
                [(body,)] = db.execute("SELECT terminal FROM audit_outbox WHERE operation_id=?", (op,)).fetchall()
                self.assertNotIn(b"private-fixture", body)
                claim = witness(profile, ids, int(time.time()))
                path = private / (op + ".json")
                publish(path, key, claim)
                credentials(private, wrong)
                self.assert_denied(lambda: client.confirm(home, profile, op, body))
                credentials(private, source)
                # Bind each negative witness to the exact changed message. The
                # authority must independently enforce both kind and decision.
                for bad_kind, decision in ((other_kind, "withdrawn"), (kind, "pending")):
                    invalid = client.terminal(op, ids["eventIdentity"], bad_kind, decision,
                                              json.loads(body)["outcomeIdentity"])
                    publish(path, key, dict(claim, contentIdentity=client.digest(invalid)))
                    self.assert_denied(lambda: client.confirm(home, profile, op, invalid))
                publish(path, key, claim)
                if producer == "realm":
                    with patch.object(client.http.client, "HTTPSConnection") as transport:
                        with self.assertRaises(ValueError):
                            client.confirm(home, profile, op, body, lambda: "0" * 64)
                        transport.assert_not_called()
                self.simulate(server, "lost")
                with self.assertRaises(client.Pending) as lost:
                    client.obtain(db, home, profile, op, allowed)
                self.assertEqual(lost.exception.identities, {"operationIdentity": op})
                self.assertIsInstance(lost.exception.__cause__, TimeoutError)
                original = self.original_receipt(server, ids)
                self.simulate(server, "minority")
                with self.assertRaises(client.Pending):
                    client.obtain(db, home, profile, op, allowed)
                self.assertEqual(client.describe(db, profile, op, allowed), ids)
                self.simulate(server, "degraded")
                restored = self.check_outbox(db, home, profile, op, allowed, kind, "review", json.loads(committed), ids)
                self.assertEqual(restored, original)
                self.assertEqual(db.execute("SELECT state,terminal FROM audit_outbox").fetchall(), [(committed, body)])
                receipts.add(original)
        self.assertEqual(len(receipts), 2)

    def exercise_issuer(self, case, server):
        url, directory = server.stdout.readline().strip().split(" ", 1)
        other = Path(server.stdout.readline().strip())
        case.home = case.work / "agent"
        case.home.mkdir(mode=0o700)
        root = case.home / "audit"
        profile, key = prepare_profile(root, url, directory, "ca-1", "issuer-registry")
        policy = dict(realm="infrastructure", profile=profile)
        elevation.write(case.home / "policy.json", policy)
        selected = dict(policy, **case.generation)
        case.install(client.digest(client.canonical(selected)))
        with closing(case.connect(case.database, worker=True)) as db:
            case.policy = case.worker.read_policy(case.home, db)
            self.assertEqual(case.policy, selected)

        for number, revoke in ((501, False), (502, True)):
            request = case.persist(number, revoke=revoke)
            case.writer.begin()
            if revoke:
                case.revoke(number)
            else:
                case.issue()
                case.bind(number)
            case.writer.commit()
            if revoke:
                case.rows("UPDATE certificate SET status='REVOKED' WHERE identifier='leaf-a'")

            ids = case.process(request, "describe")
            operation = ids["operationIdentity"]
            path = root / (operation + ".json")
            claim = witness(profile, ids, int(time.time()))
            publish(path, key, claim)
            # A trusted client from the SSH issuer cannot claim this CA's identity.
            credentials(root, other)
            self.assert_denied(lambda: case.process(request))
            credentials(root, directory)
            # Even a qualified terminal with the real TLS producer must use its
            # kind's authorized decision. Sign the changed digest for this negative case.
            wrong = client.terminal(operation, ids["eventIdentity"], request["kind"],
                                    "issued" if revoke else "revoked", "f" * 64)
            publish(path, key, dict(claim, contentIdentity=client.digest(wrong)))
            self.assert_denied(lambda: client.confirm(case.home, profile, operation, wrong))
            publish(path, key, claim)

            self.simulate(server, "lost")
            with self.assertRaises(TimeoutError):
                case.process(request)
            self.assertEqual(case.process(request, "describe"), ids)
            original = self.original_receipt(server, ids)
            self.assertEqual(case.rows("SELECT receipt_id,confirmed FROM homelab_outbox WHERE workflow_id=%s",
                                       (number,), reader=True), ((None, 0),))
            self.simulate(server, "degraded")
            result = case.process(request, "reconcile")
            self.assertEqual(result, dict(ids, status="reconciled", receiptIdentity=original))
            case.persist(number, revoke=revoke, success=True, reject=True)
            if revoke:
                self.assertEqual(case.rows("SELECT status FROM certificate"), (("REVOKED",),))
            else:
                self.assertEqual(case.rows("SELECT data FROM certificate"), ((None,),))
            self.assertIs(case.process(request), True)
            case.persist(number, revoke=revoke, success=True)
            self.assertEqual(case.process(request, "reconcile"), result)
            [(stored,)] = case.rows("SELECT receipt FROM homelab_outbox WHERE workflow_id=%s AND confirmed=1",
                                    (number,), reader=True)
            self.assertEqual(json.loads(stored), dict(ids, receiptIdentity=original))
            self.assertEqual(case.rows("SELECT data FROM certificate"), ((case.pem,),))

    def assert_denied(self, attempt, status=403):
        # Observe the real handler's response, keeping all validation in the client.
        statuses = []
        read = client.read_reply

        def capture(reply):
            statuses.append(reply.status)
            return read(reply)

        with patch.object(client, "read_reply", side_effect=capture), self.assertRaises(ValueError):
            attempt()
        self.assertEqual(statuses, [status])

    def exercise(self, case, server):
        url, directory = server.stdout.readline().strip().split(" ", 1)
        issuer_directory = Path(server.stdout.readline().strip())
        home = case.root / "secured"
        home.mkdir(mode=0o700)
        shutil.copy(case.home / "approval.pub", home)
        case.home = home
        audit = home / "audit"
        profile, key = prepare_profile(audit, url, directory, "admin-broker", "broker-registry")
        elevation.write(home / "policy.json", {**case.policy, "retirement": profile})
        broker.initialize(home)

        def pending():
            with self.assertRaises(broker.RetirementPending) as missing:
                broker.retire(home, **case.request)
            return missing.exception.identities

        ids = pending()
        path = audit / (ids["operationIdentity"] + ".json")
        now = int(time.time())
        claim = witness(profile, ids, now)

        def attest(destination=path, **changes):
            publish(destination, key, {**claim, **changes})

        for field, value in claim.items():
            replacement = (False if value is True else now+60 if field == "issuedAt" else
                           now-1 if field == "expiresAt" else "" if field == "evidenceSHA256" else "f"*64)
            with self.subTest(field=field):
                attest(**{field: replacement})
                self.assertEqual(pending(), ids)
        attest()
        altered = json.loads(path.read_bytes())
        altered["claim"]["evidenceSHA256"] = "e" * 64
        elevation.write(path, altered)
        self.assertEqual(pending(), ids)

        attest()
        self.simulate(server, "lost")
        self.assertEqual(pending(), ids)
        self.simulate(server, "minority")
        self.assertEqual(pending(), ids)
        self.simulate(server, "degraded")
        verify = client.qualification
        calls = []

        def withdraw(*args):
            calls.append(1)
            if len(calls) == 3:
                path.unlink()
            return verify(*args)

        with patch.object(client, "qualification", side_effect=withdraw):
            self.assertEqual(pending(), ids)
        self.assertEqual(len(calls), 3)
        [(operation, event, terminal, original, saved, receipt)] = case.stored()
        self.assertEqual((saved, receipt), (None, None))
        attest()
        for _ in range(2):
            self.assertEqual(broker.retire(home, **case.request), json.loads(original))
        [(op, ev, body, result, saved, receipt)] = case.stored()
        self.assertEqual((op, ev, body, result), (operation, event, terminal, original))
        self.assertTrue(client.identity(saved))
        self.assertEqual(json.loads(receipt), dict(**ids, receiptIdentity=saved,
                         authenticatedProducerIdentity=profile["producer"], receiverScopeIdentity=profile["scope"]))
        path.unlink()
        self.assertEqual(pending(), ids)
        self.simulate(server, "retirement")

        # Exercise the shared outbox protocol with distinct authenticated producers.
        # The owner tests separately cover actual signing, release and refusal.
        for producer, source, wrong, kind, allowed, field, state in (
            ("admin-broker", Path(directory), issuer_directory, "admin-approval.switch", broker.APPROVED,
             "nonce", dict(nonce="a" * 64, slot="primary", signatureHash=client.digest(b"fixture-signature"))),
            ("ssh-issuer", issuer_directory, Path(directory), "ssh-issuer.issue", broker.ssh.ALLOWED,
             "target_serial", dict(uid="private-fixture-user", target_serial=42,
                                   certificate_hashes={"jump": "b" * 64, "target": "c" * 64})),
        ):
            with self.subTest(producer=producer):
                selected = dict(profile, producer=producer, stateStore=producer + "-registry")
                owner = case.root / producer
                owner.mkdir(mode=0o700)
                private = owner / "audit"
                private.mkdir(mode=0o700)
                for name in ("authority-ca.pem", "qualification.pem"):
                    shutil.copy(audit / name, private / name)
                with closing(sqlite3.connect(owner / "registry.db", isolation_level=None)) as db:
                    with db:
                        db.execute("BEGIN IMMEDIATE")
                        client.install(db, owner, selected)
                        operation = client.stage(db, selected, kind, allowed[kind], state)
                    description = client.describe(db, selected, operation, allowed)
                    attest(private / (operation + ".json"), **description, stateStore=selected["stateStore"],
                           profileSHA256=client.digest(client.canonical(selected)))
                    for peer in (wrong, source):
                        credentials(private, peer)
                        if peer == wrong:
                            # The other TLS client is trusted but cannot assume this identity.
                            with self.assertRaises(client.Pending) as denied:
                                client.obtain(db, owner, selected, operation, allowed)
                            self.assertIsInstance(denied.exception.__cause__, ValueError)
                    self.check_outbox(db, owner, selected, operation, allowed, kind, field, state, description)

    def check_outbox(self, db, home, profile, operation, allowed, kind, field, state, description):
        def accepted():
            return client.accepted(db, profile, kind, allowed[kind], field, state[field])

        def verify(actual_kind, stored):
            self.assertEqual((actual_kind, stored), (kind, state))

        self.assertFalse(accepted())
        first = client.obtain(db, home, profile, operation, allowed)
        # The authority has committed. A failed owner check must roll back the
        # tentative local receipt. A retry retrieves that same remote acceptance.
        with self.assertRaises(ValueError), db:
            db.execute("BEGIN IMMEDIATE")
            client.finish(db, home, profile, operation, allowed, first, lambda *_: False)
        self.assertFalse(accepted())
        for _ in range(2):
            live = client.obtain(db, home, profile, operation, allowed)
            self.assertEqual(live, first)
            with db:
                db.execute("BEGIN IMMEDIATE")
                result = client.finish(db, home, profile, operation, allowed, live, verify)
            self.assertEqual(result, dict(status="reconciled", operationIdentity=operation,
                             eventIdentity=description["eventIdentity"], contentIdentity=description["contentIdentity"],
                             receiptIdentity=first["receiptIdentity"]))
            self.assertTrue(accepted())
        [(body, saved)] = db.execute("SELECT terminal,receipt FROM audit_outbox").fetchall()
        self.assertEqual(client.digest(body), description["contentIdentity"])
        self.assertEqual(json.loads(saved), dict(description, receiptIdentity=first["receiptIdentity"]))
        self.assertEqual(set(json.loads(body)), {"version", "kind", "status", "decision", "operationIdentity",
                                                 "eventIdentity", "outcomeIdentity"})
        for marker in (b"private-fixture", b"fixture-signature", *[name.encode() for name in state]):
            self.assertNotIn(marker, body + saved + client.canonical(result))
        return first["receiptIdentity"]
