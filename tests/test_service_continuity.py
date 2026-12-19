"""Isolated lower-tier review examples with the published model and synthetic probe findings."""
from copy import deepcopy
from datetime import datetime, timedelta, timezone
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
import check_service_continuity as gate


def example(services=("identity", "delivery")):
    """Example input pair. One event can affect more than one commissioned service."""
    now = datetime.now(timezone.utc)
    def stamp(seconds):
        return (now - timedelta(seconds=seconds)).isoformat()

    review = dict(approved=True, approvedAt=stamp(120), maxAgeSeconds=600,
                  manifestSHA256=sha256(gate.MANIFEST.read_bytes().replace(b"\r\n", b"\n")).hexdigest(),
                  attempt="combined-exercise", iacRevision="test-baseline",
                  tiers={"trust": 0}, services={}, paths={})
    data = dict(attempt=review["attempt"], iacRevision=review["iacRevision"], stillCurrent=True,
                observedAt=stamp(0), paths={}, incidents={})

    def path(key, requires):
        spec = dict(probe="inspect-" + key, requires=requires)
        review["paths"][key] = spec
        data["paths"][key] = dict(deepcopy(spec), tier=review["tiers"][key.split("/")[0]],
                                  attempt=review["attempt"], path=key, outcome="passed",
                                  observedAt=stamp(1), evidenceSHA256=sha256(key.encode()).hexdigest())

    path("trust/use", [])
    for service in services:
        review["tiers"][service] = 0 if service == "identity" else 1
        for phase in gate.PHASES:
            path(f"{service}/{phase}", ["trust/use" if service == "identity" else "identity/use"])
        scope = dict(affectedService=service, startEventIdentity="exercise-a", scenario="isolated-loss")
        review["services"][service] = dict(
            scope, approvedPlanAndSla=True, responsibleOwner="test-owner", procedure="restore-from-custody",
            serviceProbe="transaction", protectionProbe="replicas",
            sla=dict(revision="test-1", startEvent="loss", serviceDeadlineSeconds=30, protectionDeadlineSeconds=60))
        incident = dict(scope, startEvent="loss", startedAt=stamp(90), observedAt=stamp(3), findings={})
        for kind, probe, seconds in (("service", "transaction", 60), ("protection", "replicas", 30)):
            ref = sha256((service + kind).encode()).hexdigest()
            row = dict(affectedService=service, probe=probe, startEventIdentity="exercise-a",
                       slaRevision="test-1", verifiedAt=stamp(seconds))
            incident[kind] = dict(row, evidenceRef=ref, priorMiss=False, verified=True, stillOutstanding=False)
            incident["findings"][kind] = dict(row, evidenceSHA256=ref, outcome="passed")
        data["incidents"][service] = incident
    data["reviewSHA256"] = sha256(json.dumps(review).encode()).hexdigest()
    return review, data


class ServiceContinuity(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.review, self.obs = (Path(temp.name) / p for p in ("review.json", "observations.json"))

    def evaluate(self, plan, data):
        self.review.write_bytes(json.dumps(plan).encode())
        self.obs.write_bytes(json.dumps(data).encode())
        return gate.evaluate(self.review, self.obs)

    def test_control_alone_and_shared_use_of_control(self):
        for population in (("identity",), ("identity", "delivery")):
            plan, data = example(population)
            result = self.evaluate(plan, data)
            self.assertEqual(result["servicesChecked"], len(population))
            self.assertEqual(result["pathsChecked"], 4 * len(population) + 1)
            self.assertEqual((result["siteAcceptance"], result["ownerValidation"]),
                             ("unassessed", "unassessed"))

    def test_indirect_startup_and_recovery_paths_must_be_independent(self):
        for provider in (1, 2):
            plan, data = example()
            plan["tiers"]["source"] = provider
            plan["paths"]["trust/use"]["requires"] = ["source/startup"]
            plan["paths"]["source/startup"] = dict(probe="supply", requires=[])
            with self.assertRaisesRegex(gate.Rejected, "higher-tier"):
                gate.prerequisite_graph(plan)
        plan, _ = example()
        plan["paths"]["trust/use"]["requires"] = ["identity/recovery"]
        with self.assertRaisesRegex(gate.Rejected, "circular"):
            gate.prerequisite_graph(plan)

    def test_same_size_different_service_or_provider(self):
        for field, value in (("requires", ["trust/use"]), ("tier", 0), ("attempt", "older"),
                             ("outcome", "skipped"), ("path", "delivery/use"), ("probe", "wrong"),
                             ("observedAt", "2000-01-01T00:00:00Z")):
            plan, data = example()
            data["paths"]["delivery/recovery"][field] = value
            with self.subTest(field=field), self.assertRaises(gate.Rejected):
                self.evaluate(plan, data)
        plan, data = example()
        data["incidents"]["replacement"] = data["incidents"].pop("delivery")
        with self.assertRaises(gate.Rejected):
            self.evaluate(plan, data)

    def test_missing_phase_unknown_provider_and_wrong_revision(self):
        for key in ("paths", "incidents"):
            plan, data = example()
            data[key].pop(next(iter(data[key])))
            with self.assertRaises(gate.Rejected):
                self.evaluate(plan, data)
        plan, data = example()
        del plan["paths"]["identity/startup"]
        with self.assertRaisesRegex(gate.Rejected, "missing-path"):
            gate.prerequisite_graph(plan)
        plan, data = example()
        data["iacRevision"] = "superseded"
        with self.assertRaises(gate.Rejected):
            self.evaluate(plan, data)

    def test_one_scenario_per_review(self):
        plan, data = example()
        plan["services"]["delivery"]["scenario"] = data["incidents"]["delivery"]["scenario"] = "other-loss"
        data["reviewSHA256"] = sha256(json.dumps(plan).encode()).hexdigest()
        with self.assertRaisesRegex(gate.Rejected, "mixed-scenarios"):
            self.evaluate(plan, data)

    def test_only_distinct_events_can_have_different_clocks(self):
        plan, data = example()
        incident = data["incidents"]["delivery"]
        start = datetime.fromisoformat(incident["startedAt"])
        # Equivalent offsets identify the same instant.
        incident["startedAt"] = start.astimezone(timezone(timedelta(hours=1))).isoformat()
        self.assertEqual(self.evaluate(plan, data)["status"], "matched")
        # Moving the origin would disguise a 39-second return under a 30-second limit.
        incident["startedAt"] = (start + timedelta(seconds=10)).isoformat()
        completion = (start + timedelta(seconds=39)).isoformat()
        incident["service"]["verifiedAt"] = incident["findings"]["service"]["verifiedAt"] = completion
        with self.assertRaisesRegex(gate.Rejected, "conflicting-event-origin"):
            self.evaluate(plan, data)
        for row in (plan["services"]["delivery"], incident, incident["service"], incident["protection"],
                    *incident["findings"].values()):
            row["startEventIdentity"] = "exercise-b"
        data["reviewSHA256"] = sha256(json.dumps(plan).encode()).hexdigest()
        self.assertEqual(self.evaluate(plan, data)["status"], "matched")

    def test_recovery_path_cannot_predate_its_loss(self):
        plan, data = example()
        result = data["paths"]["delivery/recovery"]
        result["observedAt"] = plan["approvedAt"]
        with self.assertRaisesRegex(gate.Rejected, "recovery-before-incident"):
            self.evaluate(plan, data)
        result["observedAt"] = data["incidents"]["delivery"]["startedAt"]
        self.assertEqual(self.evaluate(plan, data)["status"], "matched")

    def test_service_return_does_not_close_protection(self):
        for kind in ("service", "protection"):
            plan, data = example()
            incident = data["incidents"]["identity"]
            incident[kind]["priorMiss"] = True
            with self.assertRaisesRegex(gate.Rejected, "restoration-missed"):
                self.evaluate(plan, data)
            incident[kind]["priorMiss"] = False
            incident["findings"][kind]["affectedService"] = "other"
            with self.assertRaisesRegex(gate.Rejected, "restoration-open"):
                self.evaluate(plan, data)
            incident["findings"][kind]["affectedService"] = "identity"
            incident[kind]["verifiedAt"] = incident["findings"][kind]["verifiedAt"] = incident["observedAt"]
            with self.assertRaisesRegex(gate.Rejected, "restoration-missed"):
                self.evaluate(plan, data)

    def test_duplicate_keys_withheld_without_leaking_paths(self):
        self.evaluate(*example())
        self.obs.write_text('{"paths": {}, "paths": {}}')
        result = subprocess.run([sys.executable, gate.__file__, "--review", self.review, "--observations", self.obs],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(json.loads(result.stdout), {"status": "withheld", "reason": "missing-or-invalid-record"})
        self.assertNotIn(str(self.obs), result.stdout + result.stderr)
