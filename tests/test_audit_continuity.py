"""Synthetic operator records for the offline comparison, never evidence of deployed behavior."""
import contextlib
import copy
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_sensitive_operations as normal
import check_audit_continuity as audit


def exercise(selection):
    selected, revision, group = selection
    authority, observations = normal.exercise(selected, revision)
    paths = observations["paths"]
    accepted = [row for row in paths if row["result"] == "acknowledged"]
    positives = {row["kind"]: row for row in accepted}
    retained = [row["receipt"] for row in accepted]
    withdrawal = {entry["kind"] for entry in selected.values() if entry["withdrawal"]}
    voters = group["voters"]

    def trial(original, scenario, t):
        row = copy.deepcopy(original)
        seed = f"{scenario}/{t}/{row['kind']}"
        op, event = normal.fingerprint(seed), normal.fingerprint(seed + "/event")
        row["terminal"].update(operationIdentity=op, eventIdentity=event,
                               outcomeIdentity=normal.fingerprint(seed + "/outcome"))
        receipt = row["receipt"]
        receipt.update(operationIdentity=op, eventIdentity=event, contentIdentity=audit.fingerprint(row["terminal"]),
                       receiptIdentity=normal.fingerprint(seed + "/receipt"))
        retained.append(receipt)
        row.update(observedAt=t + 4, evidenceSHA256=normal.fingerprint(seed + "/review"))
        if scenario == "writes":
            return row
        return dict(kind=row["kind"], path=row["path"], terminal=row["terminal"], receipt=receipt,
                    observedAt=row["observedAt"], evidenceSHA256=row["evidenceSHA256"],
                    order=audit.RECOVERY[scenario] + ["quorumRestored", "receiptVerified", "evidenceOnly"],
                    mutations=1, releases=0, successWhilePending=False, effectVerified=True,
                    witnessVerified=True, liveResponseVerified=True,
                    denialMaintained=True if row["kind"] in withdrawal else None,
                    priorReceiptIdentity=receipt["receiptIdentity"] if scenario == "lost" else None)

    def phase(t, excluded=None):
        data = dict(startedAt=t, serviceAt=t + 3, protectedAt=t + 8, observedAt=t + 9,
                    serviceBudgetSeconds=5, protectionBudgetSeconds=9,
                    owner="reviewer", planSHA256=normal.fingerprint("plan"),
                    evidenceSHA256=normal.fingerprint(str(t)), restored=list(voters))
        if excluded:
            data.update(excluded=excluded, available=[v for v in voters if v != excluded],
                        writes=[trial(r, "writes", t) for r in positives.values()])
        else:
            data.update(available=voters[:1], returned=voters[:group["quorum"]])
            for scenario in ("lost", "held"):
                data[scenario] = [trial(r, scenario, t) for r in positives.values()]
        data["history"] = []
        for receipt in retained:
            index = receipt["contentIdentity"] + ":" + receipt["receiptIdentity"]
            data["history"].append(dict(receipt, operationIndex=index, eventIndex=index))
        return data

    bypass = [dict(kind=r["kind"], path=r["path"], attempt=a, observedAt=100,
                   evidenceSHA256=normal.fingerprint(r["kind"] + "/" + r["path"] + "/" + a),
                   decision="refused", mutations=0, acceptances=0, releases=0)
              for r in paths for a in sorted(audit.ATTEMPTS)]
    singles = [phase(101 + i * 10, voter) for i, voter in enumerate(voters)]
    return authority, observations, dict(selectionSHA256=revision, authoritySHA256=audit.fingerprint(authority),
                                         observationsSHA256=audit.fingerprint(observations), bypass=bypass,
                                         singleLoss=singles, quorumLoss=phase(101 + 10 * len(voters)))


class Continuity(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.selection = normal.coverage.baseline()
        cls.inputs = exercise(cls.selection)

    def check_open(self, change):
        authority, observations, record = copy.deepcopy(self.inputs)
        change(record)
        with self.assertRaises(ValueError):
            audit.assess(self.selection, authority, observations, record, 180, 120)

    def test_selected_and_larger_group(self):
        for size in (3, 5):
            selection = self.selection
            if size == 5:
                selection = (*selection[:2], dict(voters=list("abcde"), quorum=3))
            report = audit.assess(selection, *exercise(selection), 180, 120)
            self.assertEqual(report, dict(selectionSHA256=selection[1], continuityComparison="matched",
                                          operations=12, paths=20, bypassAttempts=80, singleLosses=size,
                                          recovered=24, retainedReceipts=19 + 12 * size + 24,
                                          runtimeQualification="unassessed", ownerAcceptance="unassessed"))

    def test_exact_inputs_freshness_and_mandatory_routes(self):
        for key in ("authoritySHA256", "observationsSHA256", "selectionSHA256"):
            self.check_open(lambda r: r.update({key: "0" * 64}))
        with self.assertRaises(ValueError):
            audit.assess(self.selection, *self.inputs, 221, 120)
        authority, obs, record = copy.deepcopy(self.inputs)
        row = next(r for r in obs["paths"] if r["path"] == "command")
        row["result"] = "blocked"
        for key in set(row) - {"kind", "path", "observedAt", "evidenceSHA256", "bypassDenied", "result"}:
            del row[key]
        record["observationsSHA256"] = audit.fingerprint(obs)
        with self.assertRaises(ValueError):
            audit.assess(self.selection, authority, obs, record, 180, 120)

    def test_every_bypass_requires_independent_refusal(self):
        for key, value in (("decision", "accepted"), ("mutations", 1), ("acceptances", 1), ("releases", 1),
                           ("releases", False), ("observedAt", 181), ("evidenceSHA256", "missing")):
            self.check_open(lambda r: r["bypass"][0].update({key: value}))
        for attempt in audit.ATTEMPTS:
            self.check_open(lambda r: r["bypass"].remove(next(x for x in r["bypass"] if x["attempt"] == attempt)))

    def test_loss_matrix_and_requalification(self):
        self.check_open(lambda r: r["singleLoss"].pop())
        self.check_open(lambda r: r["singleLoss"].reverse())
        self.check_open(lambda r: r["singleLoss"][0]["available"].pop())
        self.check_open(lambda r: r["singleLoss"][0]["writes"].pop())
        self.check_open(lambda r: r["singleLoss"][0]["writes"][0].update(observedAt=102))
        self.check_open(lambda r: r["singleLoss"][0]["writes"][0].update(observedAt=110))
        self.check_open(lambda r: r["singleLoss"][0]["writes"][0].update(self.inputs[1]["paths"][0], observedAt=105))
        for key, value in (("serviceBudgetSeconds", 2), ("protectionBudgetSeconds", 7), ("owner", " "),
                           ("planSHA256", ""), ("protectedAt", 101), ("observedAt", 181)):
            self.check_open(lambda r: r["singleLoss"][0].update({key: value}))
        self.check_open(lambda r: r["quorumLoss"]["restored"].pop())
        self.check_open(lambda r: r["quorumLoss"]["returned"].pop())
        self.check_open(lambda r: r["quorumLoss"].update(available=r["quorumLoss"]["returned"]))

    def test_immutable_receipts_and_indexes(self):
        self.check_open(lambda r: r["quorumLoss"]["history"].pop(0))
        for key in ("operationIndex", "eventIndex", "receiptIdentity", "contentIdentity", "receiverScopeIdentity"):
            self.check_open(lambda r: r["singleLoss"][-1]["history"][0].update({key: "a" * 64}))

    def test_no_second_effect_release_or_denial_gap(self):
        for scenario in ("lost", "held"):
            for i in range(12):
                self.check_open(lambda r: r["quorumLoss"][scenario].pop(i))
            for key, value in (("mutations", 2), ("releases", 1), ("successWhilePending", True),
                               ("effectVerified", False), ("witnessVerified", False), ("liveResponseVerified", False),
                               ("priorReceiptIdentity", "0" * 64), ("observedAt", 100)):
                self.check_open(lambda r: r["quorumLoss"][scenario][0].update({key: value}))
            self.check_open(lambda r: r["quorumLoss"][scenario][0]["order"].reverse())
            self.check_open(lambda r: next(x for x in r["quorumLoss"][scenario]
                                           if x["denialMaintained"]).update(denialMaintained=False))
            self.check_open(lambda r: r["quorumLoss"][scenario][0]["terminal"].update(decision="forged"))

    def test_cli_fails_closed_without_echoing_input(self):
        with tempfile.TemporaryDirectory() as folder:
            args = ["check_audit_continuity.py", "--max-age-seconds", "120"]
            for name, obj in zip(("authority", "observations", "exercise"), self.inputs):
                path = Path(folder) / name
                path.write_bytes(audit.contract.canonical(obj))
                args.extend(["--" + name, str(path)])
            for expected in (0, 1):
                output = io.StringIO()
                with patch("sys.argv", args), patch.object(audit.time, "time", return_value=180), \
                        contextlib.redirect_stdout(output):
                    self.assertEqual(audit.main(), expected)
                self.assertEqual(json.loads(output.getvalue())["continuityComparison"], "open" if expected else "matched")
                self.assertNotIn("private-input", output.getvalue())
                path.write_text('{"private-input":1,"private-input":2}', encoding="ascii")
