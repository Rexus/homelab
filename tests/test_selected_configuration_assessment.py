"""Actual native selected-value and placement controls; no mocked verdicts or copied predicates."""
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
from selected_configurations import assess_selected
from workflow import PART_OWNERS, VIEW_INPUTS, assess_containment

NATIVE = sys.platform == "linux" and all(os.environ.get(key) for key in
                                       ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER"))


@unittest.skipUnless(NATIVE, "Requires the pinned Linux native evaluator/toolchain/adapter")
class SelectedConfigurationAssessment(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix="homelab-selected-assessment-tests-")
        cls.work = Path(cls.temporary.name)
        cls.sources = {p.relative_to(ROOT / "architecture/models"): p.read_bytes()
                       for p in (ROOT / "architecture/models").rglob("*") if p.suffix in (".sysml", ".kerml")}
        cls.evidence = ROOT / ".tmp/skyview/selected-assessment-tests" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
        cls.evidence.mkdir(parents=True)
        (cls.evidence / "source-hashes.json").write_text(json.dumps({p.as_posix(): hashlib.sha256(b).hexdigest()
                                                                  for p, b in cls.sources.items()}, indent=2))

    @classmethod
    def tearDownClass(cls):
        unchanged = all((ROOT / "architecture/models" / p).read_bytes() == data for p, data in cls.sources.items())
        (cls.evidence / "repository-preservation.json").write_text(json.dumps({"allOriginalModelBytesUnchanged": unchanged}))
        cls.temporary.cleanup()
        if not unchanged:
            raise RuntimeError("Repository sources changed while native integration controls ran")

    def project(self, name):
        models = self.work / name / "architecture/models"
        for path, data in self.sources.items():
            target = models / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        return models

    def assess(self, models, name, *, part_owners=(), **options):
        args = SimpleNamespace(skyview=os.environ["SKYVIEW_BIN"], toolchain=os.environ["SKYVIEW_SYSML_HOME"],
                               adapter=os.environ["SKYVIEW_NATIVE_ADAPTER"], models=models,
                               report=self.evidence / (name + ".json"), **options)
        return assess_selected(args, part_owners=part_owners)

    def replace_one(self, path, before, after):
        text = path.read_text()
        self.assertEqual(text.count(before), 1)
        path.write_text(text.replace(before, after, 1))

    def test_00_actual_three_host_selection_and_allocations(self):
        summary = self.assess(self.project("accepted"), "accepted")
        self.assertEqual(summary["status"], "passed")
        self.assertTrue(all(summary["nativeOutcomes"].values()))
        self.assertEqual(summary["unselectedFields"], ["ceph.osdCountsByHost", "control.workerCount", "lab.workerCount", "services.workerCount"])
        self.assertEqual(summary["placementConsistency"]["collectionSizes"]["physical"], 3)
        self.assertEqual(summary["placementConsistency"]["observedVoterVectors"]["lab"], [1, 1, 1])
        self.assertEqual(summary["selectedParameters"]["postgresMemberCount"], [3])
        for database in ("identityDatabase", "inventoryDatabase"):
            for subject in (database, database + "Logical"):
                self.assertEqual(summary["selectedParameters"][subject + ".memberCount"], [3])
                self.assertEqual(summary["placementConsistency"]["collectionSizes"][subject], 3)

    def test_01_native_twenty_host_profile_and_declared_multiplicity_bindings(self):
        models = self.project("twenty")
        fixture = models / "ConfigurationAssessmentVariants.sysml"
        fixture.write_bytes((ROOT / "tests/fixtures/configuration/ConfigurationAssessmentVariants.sysml").read_bytes())
        checked = subprocess.run([os.environ["SKYVIEW_BIN"], "lint", "-project-dir", str(models),
                                  "-toolchain", os.environ["SKYVIEW_SYSML_HOME"], "-timeout", "5m", "-report",
                                  str(self.evidence / "variant-native-validation.json")], capture_output=True, text=True, timeout=360)
        (self.evidence / "variant-native-validation.log").write_text(checked.stdout + checked.stderr)
        self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)
        base = "ConfigurationAssessmentVariants::"
        multiplicities = {"hosts": {"owner": base + "executionPopulation", "feature": "hosts"},
                          "labMembers": {"owner": base + "labPopulation", "feature": "controlPlaneMembers"},
                          "storageHosts": {"owner": base + "storagePopulation", "feature": "storageHosts"}}
        summary = self.assess(models, "twenty", configuration=base + "eligibleTwentyHosts", predicates_only=True,
                              native_checks={"declaredPopulationBindings": base + "DeclaredPopulationBindings()"},
                              multiplicity_queries=multiplicities)
        self.assertEqual(summary["status"], "passed")
        self.assertTrue(all(summary["nativeOutcomes"].values()))
        self.assertEqual(summary["selectedParameters"]["hostCount"], [20])
        self.assertEqual(summary["selectedParameters"]["lab.controlPlaneMemberCount"], [5])
        self.assertEqual(summary["selectedParameters"]["ceph.osdCountsByHost"], [2, 4, 1])
        for record in summary["declaredMultiplicityBindings"].values():
            self.assertTrue(record["upperBoundReferences"])
        self.assertEqual(summary["placementConsistency"]["status"], "not assessed")

    def test_02_invalid_two_host_native_selection_is_rejected(self):
        models = self.project("two")
        (models / "ConfigurationAssessmentVariants.sysml").write_bytes(
            (ROOT / "tests/fixtures/configuration/ConfigurationAssessmentVariants.sysml").read_bytes())
        summary = self.assess(models, "two", configuration="ConfigurationAssessmentVariants::invalidTwoHosts", predicates_only=True)
        self.assertEqual(summary["status"], "failed")
        self.assertFalse(summary["nativeOutcomes"]["labQuorumPlacement"])
        self.assertFalse(summary["nativeOutcomes"]["cephReplicaPlacement"])

    def test_03_actual_allocation_mismatch_is_rejected_with_valid_parameter_predicates(self):
        models = self.project("wrong-allocation")
        self.replace_one(models / "platform/PlatformProductArchitecture.sysml",
                         "'Lab KaaS'.memberB to virtualization.hostB;",
                         "'Lab KaaS'.memberB to virtualization.hostA;")
        summary = self.assess(models, "wrong-allocation")
        self.assertEqual(summary["status"], "failed")
        self.assertTrue(all(summary["nativeOutcomes"].values()))
        report = json.loads((self.evidence / "wrong-allocation.json").read_bytes())
        self.assertIn("vector disagrees", report["error"])

    def test_04_native_collection_membership_mismatch_is_rejected(self):
        models = self.project("wrong-membership")
        self.replace_one(models / "configurations/ThreeHostBaseline.sysml",
                         "part :>> controlPlaneMembers = (memberA, memberB, memberC);",
                         "part :>> controlPlaneMembers = (memberA, memberB);")
        summary = self.assess(models, "wrong-membership")
        self.assertEqual(summary["status"], "failed")
        report = json.loads((self.evidence / "wrong-membership.json").read_bytes())
        self.assertIn("membership/count mismatch", report["error"])

    def test_05_publication_refuses_actual_invalid_selected_values_without_writing_outputs(self):
        models = self.project("publication-negative")
        repository = models.parents[1]
        baseline = models / "configurations/ThreeHostBaseline.sysml"
        before = "part :>> lab {\n            attribute :>> controlPlaneMemberCount = 3;\n            attribute :>> quorum = 2;\n            attribute :>> controlPlaneMembersByHost = (1, 1, 1);"
        self.replace_one(baseline, before, before.replace("(1, 1, 1)", "(3, 0, 0)"))
        for relative in ("scripts/skyview", "third-party/sysmod", "architecture/generated"):
            shutil.copytree(ROOT / relative, repository / relative, ignore=shutil.ignore_patterns("__pycache__"))
        bundle = repository / ".tmp/skyview/Homelab.skyview.zip"
        bundle.parent.mkdir(parents=True)
        bundle.write_bytes(b"preserved prior publication sentinel")
        generated = repository / "architecture/generated"
        original = {p.relative_to(generated): p.read_bytes() for p in generated.rglob("*") if p.is_file()}
        result = subprocess.run([sys.executable, "scripts/skyview/workflow.py", "publish"], cwd=repository,
                                capture_output=True, text=True, timeout=600)
        (self.evidence / "publication-negative.log").write_text(result.stdout + result.stderr)
        for filename in ("native-validation.json", "selected-configuration.json"):
            shutil.copy2(repository / ".tmp/skyview" / filename, self.evidence / ("publication-negative-" + filename))
        self.assertNotEqual(result.returncode, 0)
        native = json.loads((repository / ".tmp/skyview/native-validation.json").read_bytes())
        selected = json.loads((repository / ".tmp/skyview/selected-configuration.json").read_bytes())
        self.assertEqual(native["status"], "passed")
        self.assertFalse(selected["summary"]["nativeOutcomes"]["labQuorumPlacement"])
        self.assertEqual({p.relative_to(generated): p.read_bytes() for p in generated.rglob("*") if p.is_file()}, original)
        self.assertEqual(bundle.read_bytes(), b"preserved prior publication sentinel")

    def test_06_unordered_native_storage_slots_are_rejected(self):
        models = self.project("unordered-storage")
        self.replace_one(models / "platform/PlatformProductArchitecture.sysml",
                         "part storageHosts : CephHostServices[storageHostCount] ordered;",
                         "part storageHosts : CephHostServices[storageHostCount];")
        summary = self.assess(models, "unordered-storage")
        self.assertEqual(summary["status"], "failed")
        self.assertTrue(all(summary["nativeOutcomes"].values()))
        report = json.loads((self.evidence / "unordered-storage.json").read_bytes())
        self.assertIn("Storage host slots must have native ordered semantics", report["error"])

    def test_07_same_typed_member_in_another_context_cannot_satisfy_selected_allocation(self):
        models = self.project("wrong-context")
        self.replace_one(models / "HomelabLogicalArchitecture.sysml",
                         "part <'HL-SYSTEM'> homelab : ThreeHostBaseline::System;",
                         "part <'HL-SYSTEM'> homelab : ThreeHostBaseline::System;\n        part alternate : ThreeHostBaseline::System;")
        self.replace_one(models / "configurations/ThreeHostBaseline.sysml",
                         "to HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberA;",
                         "to HomelabLogicalArchitecture::context.alternate.'Control KaaS'.memberA;")
        summary = self.assess(models, "wrong-context")
        self.assertEqual(summary["status"], "failed")
        self.assertTrue(all(summary["nativeOutcomes"].values()))
        report = json.loads((self.evidence / "wrong-context.json").read_bytes())
        self.assertIn("Stateful allocation does not target selected Control membership", report["error"])

    def test_08_postgres_count_cannot_diverge_from_actual_membership(self):
        models = self.project("wrong-postgres-count")
        self.replace_one(models / "configurations/ThreeHostBaseline.sysml",
                         "attribute postgresMemberCount : ScalarValues::Integer = 3;",
                         "attribute postgresMemberCount : ScalarValues::Integer = 5;")
        summary = self.assess(models, "wrong-postgres-count")
        self.assertEqual(summary["status"], "failed")
        self.assertEqual(summary["selectedParameters"]["identityDatabase.memberCount"], [5])
        report = json.loads((self.evidence / "wrong-postgres-count.json").read_bytes())
        self.assertIn("Database membership/count mismatch", report["error"])

    def test_09_native_ownership_and_selection_are_independent(self):
        layouts = {VIEW_INPUTS[name][1] for name in ("controlled-proxy-pair", "platform-reference-network-plan",
                                                     "guest-attachment-variants")}
        models = self.project("containment")
        summary = self.assess(models, "containment", part_owners=PART_OWNERS)
        self.assertEqual(summary["status"], "passed")
        parts = summary["ownedParts"]
        views = [view for path in layouts for view in json.loads(path.read_bytes())["views"]]
        observed = assess_containment(parts, views)
        self.assertEqual(observed["status"], "passed")
        self.assertEqual((observed["networks"], observed["vnets"]), (17, 10))
        for name, child, replacement in (("controlled-proxy-pair", "HL-PRODUCT-SQUID-1", "cache-services"),
                                         ("cache-guest-realization", "HL-CACHE-1-NIC", "HL-CACHE-1-OS"),
                                         ("guest-attachment-variants", "HL-SDN-EDGE-VNET", "HL-PROXMOX-REFERENCE-SDN-CONTROL"),
                                         ("platform-reference-attachments", "HL-NET-EXTERNAL-EDGE", "tier2")):
            with self.subTest(view=name):
                view = next(v for v in views if v["id"] == name)
                node = next(n for n in view["nodes"] if n["element"] == child)
                node["parent"] = replacement
                with self.assertRaisesRegex(RuntimeError, "inside its native owner"):
                    assess_containment(parts, views)
                node["parent"] = parts[child]["owner"]

        # Keep the original selectors, names and nesting. Only the native ownership changes.
        original = "part <'HL-PRODUCT-SQUID-1'> Squid"
        self.replace_one(models / "software-intake/solution/SoftwareIntakeProductArchitecture.sysml",
                         original, "ref " + original)
        changed = self.assess(models, "containment-reference", part_owners=PART_OWNERS)
        self.assertEqual(changed["status"], "passed")
        with self.assertRaisesRegex(RuntimeError, "Expected native composite part HL-PRODUCT-SQUID-1"):
            assess_containment(changed["ownedParts"], views)


if __name__ == "__main__":
    unittest.main()
