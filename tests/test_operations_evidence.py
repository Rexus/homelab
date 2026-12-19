"""Private exercise reconciliation using synthetic records, never live endpoints."""

import argparse
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_operations as gate


class OperationsEvidence(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.plan = self.root / "plan.json"
        self.observation = self.root / "observation.json"
        self.files = {}
        self.now = datetime.now(timezone.utc)
        self.p = dict(attempt="exercise-1", owner="operator", source="ca-1-os", approved=True,
                      startedAt=self.ago(180), maxAgeSeconds=120)
        self.o = dict(source=self.p["source"], observedAt=self.ago(1), evidenceSHA256="e" * 64)

    def ago(self, seconds):
        return (self.now - timedelta(seconds=seconds)).isoformat()

    def evaluate(self, plan=None, observation=None):
        self.plan.write_text(json.dumps({**self.p, **(plan or {})}))
        self.observation.write_text(json.dumps({**self.o, "planSHA256": gate.fingerprint(self.plan.read_bytes()),
                                                **(observation or {})}))
        return gate.evaluate(self.plan, self.observation, self.files)

    def producer(self):
        self.files = {k: self.root / k for k in ("workflow", "markers", "received", "restored")}
        receipt = json.dumps(dict(workflow_id=42, request_sha256="a" * 64)).encode()
        self.files["workflow"].write_bytes(receipt)
        batch, _ = runpy.run_path(str(gate.SHARED / "log-evidence.py"))["generate"](
            argparse.Namespace(source=self.p["source"], count=2, output=self.files["markers"]))
        markers = self.files["markers"].read_bytes()
        self.files["received"].write_bytes(markers * 2)
        self.files["restored"].write_bytes(markers)
        self.p.update(kind="logging", markerRun=batch["run_id"], markersSHA256=batch["sha256"],
                      generation="g2", requestSHA256="a" * 64, prior=None, requester="producer",
                      receiver="log-1", auditRequired=False)
        self.o.update(generation="g2", workflowSHA256=gate.fingerprint(receipt),
                      review=dict(workflowId="42", approver="reviewer", approved=True, authorityVerified=True),
                      state="SUCCESS", issuedLeafSHA256="b" * 64, installedLeafSHA256="b" * 64,
                      observedLeafSHA256="b" * 64, authenticatedStream=self.p["source"], receiver="log-1",
                      durableIssuerState=True, earlyEvidenceRetained=True, installationPermitted=True,
                      peerAndScopeVerified=True, originalRetained=True, isolatedRestore=True,
                      receivedSHA256=gate.fingerprint(markers * 2), restoredSHA256=gate.fingerprint(markers))

    def test_initial_and_renewed_producer(self):
        self.producer()
        result = self.evaluate()
        self.assertEqual(result["findings"]["received"], {"unique": 2, "duplicates": 2})
        self.assertEqual(result["controlWriteAcceptance"], "unassessed")
        self.p["prior"] = dict(generation="g1", workflowId=41)
        self.assertEqual(self.evaluate()["status"], "matched")
        for prior in (dict(generation="g2", workflowId=41), dict(generation="g1", workflowId="42")):
            with self.assertRaises(gate.Rejected):
                self.evaluate(plan=dict(prior=prior))

    def test_no_marker_substitute_for_approval_issuance_or_receipt(self):
        self.producer()
        with self.assertRaisesRegex(gate.Rejected, "independent-control-receipt-required"):
            self.evaluate(plan=dict(auditRequired=True))
        for change in (dict(review={**self.o["review"], "approver": "producer"}),
                       dict(review={**self.o["review"], "workflowId": 15}),
                       dict(state="PENDING"), dict(earlyEvidenceRetained=False),
                       dict(installedLeafSHA256="c" * 64), dict(authenticatedStream="other")):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)

    def test_changed_marker_and_reused_original(self):
        self.producer()
        altered = self.files["restored"].read_bytes().replace(b"synthetic", b"modified")
        self.files["restored"].write_bytes(altered)
        with self.assertRaisesRegex(gate.Rejected, "restored-mismatch"):
            self.evaluate(observation=dict(restoredSHA256=gate.fingerprint(altered)))
        self.files["restored"] = self.files["received"]
        with self.assertRaisesRegex(gate.Rejected, "restore-reuses-original"):
            self.evaluate()

    def test_receipt_replaced_during_reconciliation(self):
        self.producer()
        original = gate.reconcile_markers

        def replace_receipt(*args):
            self.files["workflow"].write_text("{}")
            return original(*args)

        with patch.object(gate, "reconcile_markers", replace_receipt), self.assertRaisesRegex(
                gate.Rejected, "changed-input"):
            self.evaluate()

    def independent(self):
        self.p.update(kind="independent", detector="watch", fault="source", detectorWindowSeconds=20,
                      sourceWindowSeconds=30, recipient="duty", incident="i1", deadlineSeconds=50)
        self.o.update(sourceLastAt=self.ago(91), detectorLastAt=self.ago(80), detectedAt=self.ago(60),
                      notice="source", detector="watch", tierOneUnavailable=True, ssoUnavailable=True,
                      independentRoute=True, clocksVerified=True, workingTargetCheck=True, recipient="duty",
                      incident="i1", priorMiss=False, deliveredAt=self.ago(50), acknowledgedAt=self.ago(45),
                      recoveredAt=self.ago(10), progressResumedAt=self.ago(11))

    def test_detector_silence_takes_priority_and_equal_window_is_fresh(self):
        self.independent()
        self.assertEqual(self.evaluate()["findings"]["notice"], "source")
        with self.assertRaises(gate.Rejected):
            self.evaluate(observation=dict(sourceLastAt=self.ago(90)))
        self.o["detectorLastAt"] = self.ago(81)
        with self.assertRaises(gate.Rejected):
            self.evaluate()
        self.assertEqual(self.evaluate(dict(fault="detector"), dict(notice="detector"))["status"], "matched")
        del self.o["sourceLastAt"]
        self.assertEqual(self.evaluate(dict(fault="detector"), dict(notice="detector"))["status"], "matched")

    def test_response_requires_fresh_independent_evidence_and_timely_recovery(self):
        self.independent()
        for change in (dict(recipient="other"), dict(incident="i0"), dict(independentRoute=False),
                       dict(ssoUnavailable=False), dict(progressResumedAt=self.ago(61)), dict(priorMiss=True),
                       dict(acknowledgedAt=self.ago(51)), dict(recoveredAt=self.ago(9))):
            with self.subTest(change=change), self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)

    def test_workload_does_not_infer_delivery(self):
        self.independent()
        self.p.update(kind="workload", signal="demo", scope="lab", notify=False)
        self.o.update(signal="demo", scope="lab", scopedQuery=True, crossScopeDenied=True, replayVerified=True)
        self.assertEqual(self.evaluate()["findings"]["notification"], "unassessed")
        self.assertEqual(self.evaluate(dict(notify=True))["findings"]["notification"], "checked")
        for change in (dict(scope="control"), dict(replayVerified=False), dict(crossScopeDenied=False),
                       dict(observedAt=self.ago(125)), dict(observedAt=self.ago(-30)), dict(source="other")):
            with self.assertRaises(gate.Rejected):
                self.evaluate(observation=change)
        with self.assertRaises(gate.Rejected):
            self.evaluate(dict(notify=True), dict(priorMiss=True))

    def test_cli_withholds_changed_private_plan(self):
        self.independent()
        self.evaluate()
        self.plan.write_text(self.plan.read_text() + "\n")
        cmd = [sys.executable, gate.__file__, "--plan", str(self.plan), "--observation", str(self.observation)]
        result = subprocess.run(cmd, capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(json.loads(result.stdout), {"status": "withheld", "reason": "unbound-observation"})
        self.assertNotIn(str(self.root), result.stdout)


if __name__ == "__main__":
    unittest.main()
