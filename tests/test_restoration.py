"""Synthetic cases for HL-VC-FAILURE-RESTORATION. Never read a site plan."""

from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import check_restoration as gate


class Restoration(unittest.TestCase):
    def setUp(self):
        # Match the example limits and shared origin in RestorationMilestoneProbe.sysml.
        self.plan = {
            "approvedPlanAndSla": True, "scenario": "synthetic host loss", "affectedService": "example service",
            "responsibleOwner": "test owner", "procedure": "test recovery",
            "serviceProbe": "test transaction", "protectionProbe": "test membership",
            "sla": {"revision": "test only", "startEvent": "synthetic fault",
                    "serviceDeadlineSeconds": 30, "protectionDeadlineSeconds": 300},
        }
        scope = {"startEventIdentity": "event-A", "affectedService": "example service"}
        common = dict(scope, slaRevision="test only", verified=True, stillOutstanding=False, priorMiss=False)
        self.service = dict(common, probe="test transaction", evidenceRef="readback-A",
                            verifiedAt="2026-01-01T01:00:30+01:00")
        self.protection = dict(common, probe="test membership", evidenceRef="readback-B",
                               verifiedAt="2026-01-01T00:05:00Z")
        self.incident = dict(scope, scenario="synthetic host loss", startEvent="synthetic fault",
                             startedAt="2026-01-01T00:00:00Z", observedAt="2026-01-01T00:05:10Z",
                             service=self.service, protection=self.protection)
        self.now = datetime(2026, 1, 1, 0, 5, 10, tzinfo=timezone.utc)

    def expect(self, service, protection, verdict, *, service_ok=True, protection_ok=True):
        result = gate.assess_restoration(self.plan, self.incident, service_qualified=service_ok,
                                         protection_qualified=protection_ok, now=self.now)
        self.assertEqual(result, {"serviceVerdict": service, "protectionVerdict": protection,
                                  "verdict": verdict})

    def test_both_deadlines_inclusive_and_offsets_normalized(self):
        self.assertTrue(gate.plan_ready(self.plan))
        self.expect("met", "met", "met")
        self.service["verifiedAt"] = "2026-01-01T00:00:30.000001Z"
        self.expect("missed", "met", "missed")

    def test_either_qualification_must_come_from_the_caller(self):
        self.incident.update(serviceQualified=True, protectionQualified=True)
        self.expect("open", "met", "open", service_ok=False)
        self.expect("met", "open", "open", protection_ok=1)
        self.assertEqual(gate.assess_restoration(self.plan, self.incident, now=self.now)["verdict"], "open")

    def test_no_inferred_plan_or_default_targets(self):
        for field in ("responsibleOwner", "procedure", "affectedService", "scenario", "approvedPlanAndSla"):
            with self.subTest(field=field):
                original = self.plan.pop(field)
                self.assertFalse(gate.plan_ready(self.plan))
                self.expect("open", "open", "open")
                self.plan[field] = original
        self.plan["approvedPlanAndSla"] = 1
        self.expect("open", "open", "open")
        self.plan["approvedPlanAndSla"] = True
        for bad in (-1, True, 30.0, "30", None):
            with self.subTest(deadline=bad):
                self.plan["sla"]["serviceDeadlineSeconds"] = bad
                self.assertFalse(gate.plan_ready(self.plan))
                self.expect("open", "met", "open")
        self.plan["sla"] = None
        self.expect("open", "open", "open")

    def test_probe_evidence_scope(self):
        for field, value in (("affectedService", "other"), ("probe", self.plan["serviceProbe"]),
                             ("slaRevision", "other revision"), ("startEventIdentity", "event-B"),
                             ("evidenceRef", " "), ("verified", 1), ("priorMiss", None)):
            with self.subTest(field=field):
                self.incident["protection"] = {**self.protection, field: value}
                self.expect("met", "open", "open")
        self.incident["protection"] = self.protection
        for field in ("affectedService", "scenario", "startEvent", "startEventIdentity"):
            with self.subTest(scope=field):
                value = self.incident.pop(field)
                self.expect("open", "open", "open")
                self.incident[field] = value

    def test_unavailable_or_inconsistent_clock(self):
        for value in ("2025-12-31T23:59:59Z", "2026-01-01T00:05:11Z", "2026-01-01T00:00:24",
                      "2026-01-01T00:00:00+00:60", "2026-01-01T00:00:30.0000001Z", {}, None):
            with self.subTest(value=value):
                self.service["verifiedAt"] = value
                self.expect("open", "met", "open")
        self.incident["observedAt"] = "2026-01-01T00:05:11Z"
        self.expect("open", "open", "open")
        self.incident["observedAt"] = "2025-12-31T23:59:00Z"
        self.expect("open", "open", "open")

    def test_late_protection_despite_verified_continuity(self):
        self.plan["sla"]["serviceDeadlineSeconds"] = 0
        self.service["verifiedAt"] = self.incident["startedAt"]
        self.expect("open", "met", "open")
        self.service["continuous"] = True
        self.expect("met", "met", "met")
        self.protection["verifiedAt"] = self.incident["observedAt"]
        self.incident["protectionDeadlineSeconds"] = 9999
        self.expect("met", "missed", "missed")

    def test_only_confirmed_outstanding_fails_after_deadline(self):
        self.incident.pop("protection")
        self.service.update(verified=False, stillOutstanding=False)
        self.service.pop("verifiedAt")
        self.expect("open", "open", "open")
        self.service["stillOutstanding"] = True
        self.incident["observedAt"] = "2026-01-01T00:00:30Z"
        self.expect("open", "open", "open")
        self.incident["observedAt"] = "2026-01-01T00:00:31Z"
        self.expect("missed", "open", "missed", service_ok=False)
        self.service["verified"] = True
        self.expect("open", "open", "open")
        self.service.update(verified=False, evidenceRef=None)
        self.expect("open", "open", "open")

    def test_historical_miss_survives_repair_and_missing_peer(self):
        self.protection["priorMiss"] = True
        self.expect("met", "missed", "missed")
        self.plan.pop("serviceProbe")
        self.assertFalse(gate.plan_ready(self.plan))
        self.expect("open", "missed", "missed", protection_ok=False)
        self.protection["evidenceRef"] = None
        self.expect("open", "open", "open")

    def test_cli_no_positive_claim_from_a_self_report(self):
        with tempfile.TemporaryDirectory() as directory:
            plan = Path(directory) / "plan.json"
            incident = Path(directory) / "incident.json"
            plan.write_text(json.dumps(self.plan))
            incident.write_text(json.dumps(self.incident))

            def run(*extra):
                return subprocess.run([sys.executable, gate.__file__, "--plan", str(plan), *extra],
                                      text=True, capture_output=True, check=False)

            result = run()
            self.assertEqual(result.returncode, 0)
            self.assertEqual(json.loads(result.stdout), {"planReady": True})
            result = run("--incident", str(incident))
            self.assertEqual(result.returncode, 1)
            self.assertEqual(json.loads(result.stdout)["verdict"], "open")
            self.service["priorMiss"] = True
            incident.write_text(json.dumps(self.incident))
            result = run("--incident", str(incident))
            self.assertEqual(json.loads(result.stdout)["verdict"], "missed")
            self.assertNotIn("readback-A", result.stdout + result.stderr)
            for value in ('{"x":{"approved":false,"approved":true}}', '{"x":NaN}', '{"x":1e9999}', '{'):
                plan.write_text(value)
                result = run()
                self.assertEqual(result.returncode, 1)
                self.assertIn("reason", json.loads(result.stdout))


if __name__ == "__main__":
    unittest.main()
