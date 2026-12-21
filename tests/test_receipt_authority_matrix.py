"""Published terminal contracts against one real mTLS authority and three simulated storage peers."""
from contextlib import closing, contextmanager
from dataclasses import dataclass
import json
from pathlib import Path
import sqlite3
import tempfile
import time
import unittest

import test_audit_receipt as interop
from test_audit_receipt import client
from test_sensitive_operations import coverage


class Receiver:
    """Disposable credentials and independent test observations for one authority."""

    def __init__(self, process, selected):
        self.process = process
        self.selected = selected
        self.keys = {}
        self.peer = interop.Interop()
        self.rights = {}
        for item in selected.values():
            kinds = self.rights.setdefault(item["producer"], {})
            kinds[item["kind"]] = [item["decision"]]
        grants = [dict(identity=producer, kinds=kinds) for producer, kinds in self.rights.items()]
        print(json.dumps(grants), file=process.stdin, flush=True)
        self.url, primary = process.stdout.readline().strip().split(" ", 1)
        self.root = Path(primary)
        directories = [self.root] + [Path(process.stdout.readline().strip()) for _ in grants[1:]]
        self.credentials = dict(zip(self.rights, directories, strict=True))

    def profile(self, home, producer, state_store):
        private = Path(home) / "audit"
        profile, key = interop.prepare_profile(private, self.url, self.root, producer, state_store)
        interop.credentials(private, self.credentials[producer])
        self.keys[profile["qualificationKeySHA256"]] = key
        return profile

    def attest(self, home, profile, operation, event, evidence_sha256=None):
        # A test attestation exercises the verifier. It cannot establish physical durability.
        ids = dict(operationIdentity=operation, eventIdentity=json.loads(event)["eventIdentity"],
                   contentIdentity=client.digest(event), authenticatedProducerIdentity=profile["producer"],
                   receiverScopeIdentity=profile["scope"])
        claim = interop.witness(profile, ids, int(time.time()))
        if evidence_sha256 is not None:
            claim["evidenceSHA256"] = evidence_sha256
        interop.publish(Path(home) / "audit" / (operation + ".json"),
                        self.keys[profile["qualificationKeySHA256"]], claim)
        return ids

    def mode(self, name):
        self.peer.simulate(self.process, name)

    def original(self, ids):
        return self.peer.original_receipt(self.process, ids)

    def count(self, counter="count"):
        print(counter, file=self.process.stdin, flush=True)
        return int(self.process.stdout.readline().strip())


@contextmanager
def authority(testcase):
    selected, _ = coverage.selection()
    testcase.assertEqual(len(selected), 12)
    with tempfile.TemporaryDirectory(prefix="homelab-receipt-matrix-") as directory, \
            interop.Interop().server(Path(directory), "TestMatrixFixture", timeout=300) as server:
        receiver = Receiver(server, selected)
        testcase.assertEqual(len(receiver.rights), 6)
        testcase.assertEqual(receiver.count(), 0)
        yield receiver


@dataclass(frozen=True)
class Original:
    """A synthetic owner effect and immutable terminal for the shared client exercise."""
    home: Path
    profile: dict
    kind: str
    decision: str
    operation: str
    event: bytes
    state: dict

    @property
    def allowed(self):
        return {self.kind: self.decision}

    def reopen(self):
        return closing(sqlite3.connect(self.home / "owner.db", isolation_level=None))

    def submission(self, receiver):
        return receiver.attest(self.home, self.profile, self.operation, self.event)


class AuthorityMatrix(unittest.TestCase):
    """Terminal-level coverage. Each owner's route and effect still need their own checks."""

    def setUp(self):
        # The gateway fixture emulates three independent endpoints backed by
        # one memory image. Reject a selection with different quorum semantics.
        group = coverage.baseline()[2]
        self.voters = group["voters"]
        self.assertEqual((group["voterCount"], group["quorum"]), (3, 2))
        self.assertEqual(len(self.voters), group["voterCount"])
        self.assertEqual(len(set(self.voters)), group["voterCount"])
        self.receiver = self.enterContext(authority(self))
        root = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="homelab-owners-")))
        self.owners = {}
        self.remote = {}
        for producer in self.receiver.rights:
            home = root / producer
            home.mkdir(mode=0o700)
            profile = self.receiver.profile(home, producer, producer + "-registry")
            self.owners[producer] = home, profile
            with closing(sqlite3.connect(home / "owner.db")) as db, db:
                db.execute("BEGIN IMMEDIATE")
                db.execute("CREATE TABLE effects(operation TEXT PRIMARY KEY, effect BLOB UNIQUE NOT NULL)")
                client.install(db, home, profile)

    def stage(self, phase):
        originals = []
        for name, item in self.receiver.selected.items():
            home, profile = self.owners[item["producer"]]
            state = dict(phase=phase, selection=name)
            with closing(sqlite3.connect(home / "owner.db")) as db, db:
                db.execute("BEGIN IMMEDIATE")
                operation = client.stage(db, profile, item["kind"], item["decision"], state)
                db.execute("INSERT INTO effects VALUES (?,?)", (operation, client.canonical(state)))
                event, = db.execute("SELECT terminal FROM audit_outbox WHERE operation_id=?", (operation,)).fetchone()
            originals.append(Original(home, profile, item["kind"], item["decision"], operation, event, state))
        return originals

    def pending(self, originals, reason=TimeoutError):
        for entry in originals:
            with entry.reopen() as db:
                previous = db.execute("SELECT receipt FROM audit_outbox WHERE operation_id=?",
                                      (entry.operation,)).fetchone()
                with self.assertRaises(client.Pending) as pending:
                    client.obtain(db, entry.home, entry.profile, entry.operation, entry.allowed)
                self.assertIsInstance(pending.exception.__cause__, reason)
                self.assertEqual(pending.exception.identities, {"operationIdentity": entry.operation})
                self.assertEqual(db.execute("SELECT receipt FROM audit_outbox WHERE operation_id=?",
                                            (entry.operation,)).fetchone(), previous)

    def reconcile(self, originals):
        for entry in originals:
            ids = entry.submission(self.receiver)
            with entry.reopen() as db:
                self.assertEqual(client.describe(db, entry.profile, entry.operation, entry.allowed), ids)
                live = client.obtain(db, entry.home, entry.profile, entry.operation, entry.allowed)
                observed = self.receiver.original(ids)
                original = self.remote.setdefault(entry.operation, observed)
                self.assertEqual(observed, original)
                self.assertEqual(live, dict(ids, receiptIdentity=original))

                def verify(kind, state):
                    self.assertEqual((kind, state), (entry.kind, entry.state))
                    self.assertEqual(db.execute("SELECT effect FROM effects WHERE operation=?",
                                                (entry.operation,)).fetchall(), [(client.canonical(state),)])

                with db:
                    db.execute("BEGIN IMMEDIATE")
                    result = client.finish(db, entry.home, entry.profile, entry.operation, entry.allowed, live, verify)
                self.assertEqual(result["receiptIdentity"], original)
                self.assertEqual(db.execute("SELECT terminal,receipt FROM audit_outbox WHERE operation_id=?",
                                            (entry.operation,)).fetchall(), [(entry.event, client.canonical(live))])
        self.assertEqual(self.receiver.count(), len(self.remote))
        self.assertEqual(len(set(self.remote.values())), len(self.remote))

    def check_refusals(self, originals):
        for entry in originals:
            profile, home, op = entry.profile, entry.home, entry.operation
            ids = entry.submission(self.receiver)
            # Use another real client trusted by this same authority. Pinning
            # must prevent it from claiming this producer's original.
            credentials = self.receiver.credentials
            wrong = next(k for k in credentials if k != profile["producer"])
            interop.credentials(home / "audit", credentials[wrong])
            self.receiver.peer.assert_denied(lambda: client.confirm(home, profile, op, entry.event))
            interop.credentials(home / "audit", credentials[profile["producer"]])
            # Even identifying itself correctly, the other producer cannot
            # exercise an operation outside the grant on its certificate.
            other, identity = self.owners[wrong]
            self.receiver.attest(other, identity, op, entry.event)
            self.receiver.peer.assert_denied(lambda: client.confirm(other, identity, op, entry.event))
            different = dict(profile, scope="other-audit")
            self.receiver.attest(home, different, op, entry.event)
            self.receiver.peer.assert_denied(lambda: client.confirm(home, different, op, entry.event))
            # Signed test witnesses for changed content let these requests
            # reach actual receiver policy and conflict checks.
            for decision, status in (("other", 403), (entry.decision, 409)):
                altered = client.terminal(op, ids["eventIdentity"], entry.kind, decision, client.digest(entry.event))
                self.receiver.attest(home, profile, op, altered)
                self.receiver.peer.assert_denied(lambda: client.confirm(home, profile, op, altered), status)
            entry.submission(self.receiver)
            self.assertEqual(self.receiver.original(ids), self.remote[op])
        self.assertEqual(self.receiver.count(), len(self.remote))

    def test_selected_terminals_during_authority_loss_recovery_and_bypass_attempts(self):
        normal = self.stage("normal")
        self.pending(normal, FileNotFoundError)
        self.assertEqual(self.receiver.count(), 0)
        self.reconcile(normal)
        self.check_refusals(normal)

        # A dropped transaction reply leaves the original in storage. Inspect
        # it independently before the recovered client is allowed to retry.
        lost = self.stage("lost")
        for entry in lost:
            entry.submission(self.receiver)
        self.receiver.mode("lost")
        self.pending(lost)
        for entry in lost:
            self.remote[entry.operation] = self.receiver.original(entry.submission(self.receiver))
        self.assertEqual(self.receiver.count(), len(normal + lost))

        # Without a majority neither an old receipt nor new work may be acknowledged.
        self.receiver.mode("minority")
        held = self.stage("minority")
        for entry in held:
            entry.submission(self.receiver)
        originals = normal + lost + held
        self.pending(originals)
        self.assertGreater(self.receiver.count("unavailable"), 0)
        self.assertEqual(self.receiver.count(), len(normal + lost))

        for index, voter in enumerate(self.voters):
            with self.subTest(unavailable=voter):
                self.receiver.mode(f"offline-{index}")
                self.reconcile(originals)
                fresh = self.stage("offline-" + voter)
                self.reconcile(fresh)
                self.assertGreater(self.receiver.count("unavailable"), 0)
                originals.extend(fresh)
                self.receiver.mode("healthy")
                self.reconcile(originals)
        self.assertEqual(self.receiver.count(), (3 + len(self.voters)) * len(self.receiver.selected))
