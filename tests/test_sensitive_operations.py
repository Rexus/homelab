"""Synthetic review observations and the published SysML selection, never an authorization."""
import copy
from pathlib import Path
import sys
import unittest

import test_elevation as elevation

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
import check_sensitive_operations as coverage

contract = coverage.contract


def fingerprint(value):
    return contract.digest(value.encode())


def exercise(operations, revision):
    grants, rows = {}, []
    scope = "control-audit"
    for entry in operations.values():
        producer, kind, decision = entry["producer"], entry["kind"], entry["decision"]
        grant = grants.setdefault(fingerprint(producer), dict(identity=producer, kinds={}))
        grant["kinds"][kind] = [decision]
        for path in entry["ingressPaths"]:
            key = kind + "/" + path
            if path in entry["requiredBlockedPaths"]:
                rows.append(dict(kind=kind, path=path, result="blocked", observedAt=100,
                                 evidenceSHA256=fingerprint(key + "-review"), bypassDenied=True))
                continue
            op, event = fingerprint(key), fingerprint(key + "-event")
            body = contract.terminal(op, event, kind, decision, fingerprint(key + "-outcome"))
            receipt = dict(operationIdentity=op, eventIdentity=event, contentIdentity=contract.digest(body),
                           authenticatedProducerIdentity=producer, receiverScopeIdentity=scope,
                           receiptIdentity=fingerprint(key + "-receipt"))
            rows.append(dict(kind=kind, path=path, result="acknowledged", observedAt=100,
                             evidenceSHA256=fingerprint(key + "-review"), bypassDenied=True,
                             terminal=coverage.parse_json(body), receipt=receipt, witnessVerified=True,
                             effectVerified=True, liveResponseVerified=True, recoveryVerified=True,
                             replayChecked=True, releaseChecked=True,
                             order=["ownerCommit", "independentCommit", "receiptVerified", "reportedSuccess"]))
    return dict(scope=scope, producers=grants), dict(selectionSHA256=revision, scope=scope, paths=rows)


class Coverage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.selected, cls.revision = coverage.selection()

    def setUp(self):
        self.authority, self.evidence = exercise(self.selected, self.revision)

    def report(self):
        return coverage.assess(self.selected, self.revision, self.authority, self.evidence, 105, 10)

    def test_native_selection_and_actual_adapters(self):
        self.assertEqual(len(self.selected), 12)
        expected = {op["kind"]: op["decision"] for op in self.selected.values()
                    if op["producer"] in ("admin-broker", "ssh-issuer")}
        supported = {**elevation.broker.ssh.ALLOWED, **elevation.broker.APPROVED,
                     "admin-approval.retire": "retired"}
        self.assertEqual(expected, supported)
        self.evidence["paths"].reverse()
        self.assertEqual(self.report()["scopeComparison"], "matched")
        self.assertEqual(self.report()["runtimeQualification"], "unassessed")

    def test_any_unobserved_route_or_operation_remains_open(self):
        for i in range(len(self.evidence["paths"])):
            row = self.evidence["paths"].pop(i)
            with self.subTest(kind=row["kind"], path=row["path"]):
                self.assertEqual(self.report()["scopeComparison"], "open")
            self.evidence["paths"].insert(i, row)
        self.evidence["paths"].append(self.evidence["paths"][0])
        with self.assertRaises(ValueError):
            self.report()

    def test_root_approval_cannot_qualify_a_target_root_shell(self):
        approval = next(r for r in self.evidence["paths"] if r["kind"] == "admin-approval.root-shell")
        self.assertEqual(approval["result"], "acknowledged")
        row = next(r for r in self.evidence["paths"] if r["kind"] == "target.authorize" and r["path"] == "root-shell")
        self.assertEqual(row["result"], "blocked")
        command = next(r for r in self.evidence["paths"] if r["kind"] == "target.authorize" and r["path"] == "command")
        row.update(command, path="root-shell")
        self.evidence["paths"].remove(command)
        with self.assertRaises(ValueError):
            self.report()

    def test_denied_route_never_substitutes_for_positive_completion(self):
        row = next(row for row in self.evidence["paths"] if row["kind"] == "admin-approval.retire")
        row_copy = {key: row[key] for key in ("kind", "path", "observedAt", "evidenceSHA256", "bypassDenied")}
        row.clear()
        row.update(**row_copy, result="blocked")
        self.assertEqual(self.report()["missingOrUnexercised"], ["HL-OP-RETIRE"])

    def test_extra_authorization_or_changed_producer_scope(self):
        self.authority["producers"][fingerprint("ssh-issuer")]["kinds"]["admin-approval.switch"] = ["approved"]
        self.assertFalse(self.report()["grantsMatched"])
        self.assertEqual(self.report()["scopeComparison"], "open")
        self.evidence["scope"] = "unrelated"
        with self.assertRaises(ValueError):
            self.report()

    def test_stale_mismatched_forged_and_repeated_observations(self):
        rows = self.evidence["paths"]
        original = copy.deepcopy(rows[0])
        changes = [dict(observedAt=94), dict(observedAt=106), dict(bypassDenied=False),
                   dict(liveResponseVerified=False), dict(witnessVerified=1), dict(extra="secret"),
                   dict(order=list(reversed(original["order"]))), dict(path="uncovered-direct-write"),
                   dict(receipt=rows[1]["receipt"]), dict(result="pending"), dict(replayChecked=False),
                   dict(terminal={**original["terminal"], "decision": "refused"}),
                   dict(receipt={**original["receipt"], "receiptIdentity": rows[1]["receipt"]["receiptIdentity"]})]
        changes.extend({"receipt": {**original["receipt"], key: "f"*64}}
                       for key in original["receipt"] if key != "receiptIdentity")
        for change in changes:
            rows[0] = {**original, **change}
            with self.subTest(field=next(iter(change))), self.assertRaises(ValueError):
                self.report()
        rows[0] = original
        self.evidence["selectionSHA256"] = "a"*64
        with self.assertRaises(ValueError):
            self.report()
