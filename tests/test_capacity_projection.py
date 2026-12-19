"""Verify the shared capacity projection against an isolated copy of the publication."""

import json
from pathlib import Path
import shutil
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
from capacity_projection import published_model


class CapacityProjection(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.kit = Path(temp.name)
        cls.manifest = cls.kit / "architecture/generated/manifest.json"
        cls.manifest.parent.mkdir(parents=True)
        cls.original = (ROOT / "architecture/generated/manifest.json").read_bytes()
        for path in ("architecture/model", "tests/fixtures", "scripts/skyview"):
            shutil.copytree(ROOT / path, cls.kit / path, ignore=shutil.ignore_patterns("__pycache__", "*.views.json"))

    def setUp(self):
        self.receipt = json.loads(self.original)
        self.assessment = self.receipt["configurationAssessment"]
        self.manifest.write_bytes(self.original)

    def reject(self):
        self.manifest.write_text(json.dumps(self.receipt))
        with self.assertRaises(ValueError):
            published_model(self.kit)

    def test_published_selection_projects_only_the_checked_scalars_and_digest(self):
        self.assertEqual(published_model(self.kit), {
            "modelSourcesSHA256": self.assessment["modelSourcesSHA256"],
            "cephGuestDatastore": {"datastoreId": "vm-data"},
            "hostCount": 3, "oneHostFailureBudget": 1, "topologyMinimums": {"ha": 3, "maintenance": 4},
        })

    def test_wrong_id_cannot_replace_the_native_vm_datastore_backing(self):
        self.assessment["placementConsistency"]["vmDiskBacking"]["datastoreId"] = "other"
        self.reject()

    def test_actual_native_inputs_and_pins_must_match(self):
        for name in ("architecture/model/configurations/ThreeHostBaseline.sysml",
                     "architecture/model/configurations/FourHostMaintenance.sysml",
                     "tests/fixtures/HostMaintenanceProbe.sysml", "tests/fixtures/CombinedCapacityProbe.sysml",
                     "tests/fixtures/HardwareSizingProbe.sysml", "tests/fixtures/HardwareInventoryProbe.sysml",
                     "tests/fixtures/StorageQualificationProbe.sysml",
                     "scripts/skyview/toolchain.lock.json", "scripts/skyview/InspectConfiguration.java",
                     "tests/fixtures/ProtectedCapacityProbe.sysml", "tests/fixtures/RestorationMilestoneProbe.sysml"):
            with self.subTest(path=name):
                path = self.kit / name
                original = path.read_bytes()
                try:
                    path.write_bytes(original + b"\n")
                    self.reject()
                finally:
                    path.write_bytes(original)

    def test_stale_or_partial_publication_refused(self):
        for field in ("platformLifecycleAssessment", "nativeValidation", "configurationAssessment", "proxmoxHaAssessment",
                      "hostMaintenanceAssessment", "combinedCapacityAssessment", "hardwareSizingAssessment",
                      "hardwareInventoryAssessment", "storageQualificationAssessment",
                      "availabilityAssessment", "vmPairSpreadAssessment", "protectedCapacityAssessment", "restorationMilestoneAssessment"):
            with self.subTest(field=field):
                result = self.receipt[field]
                result["status"] = "failed"
                self.reject()
                result["status"] = "passed"
        self.receipt["restorationMilestoneAssessment"]["casesChecked"] -= 1
        self.reject()
        self.receipt["restorationMilestoneAssessment"]["casesChecked"] += 1
        del self.receipt["protectedCapacityAssessment"]
        self.reject()

    def test_incomplete_or_contradictory_evidence_refused(self):
        selection = self.assessment
        for record, field, invalid in (
            (self.receipt, "sources", {}),
            (self.receipt["platformGuestHandoffAssessment"], "status", "skipped"),
            (self.receipt["skyview"], "revision", "unknown"),
            (self.receipt["nativeValidation"], "lockSHA256", "stale"),
            (selection, "allMaterialToolInputsUnchanged", False),
            (selection, "modelSourcesSHA256", "other"),
            (selection, "driverSHA256", "other"),
            (selection["nativeOutcomes"], "hostHaPopulation", 1),
            (selection["nativeOutcomes"], "maintenanceHostPopulation", False),
            (selection["nativeOutcomes"], "cacheHostSeparation", False),
            (selection["declaredHostCountBindings"], "status", "skipped"),
            (selection["placementConsistency"]["collectionSizes"], "runtime", 2),
            (selection["selectedParameters"], "hostCount", [4]),
            (selection["selectedParameters"], "maintenance.hostCount", [3]),
            (selection["placementConsistency"], "maintenanceRuntimePhysicalHosts", {}),
            (selection["placementConsistency"], "runtimePhysicalHosts", {"a": "x", "b": "x", "c": "y"}),
            (selection["selectedParameters"], "oneHostFailureBudget", [True]),
            (selection["selectedParameters"], "oneHostFailureBudget", [2]),
        ):
            with self.subTest(field=field, value=invalid):
                original = record[field]
                record[field] = invalid
                self.reject()
                record[field] = original

    def test_missing_consumer_result_cannot_pass_as_a_smaller_selection(self):
        del self.assessment["nativeOutcomes"]["cacheHostSeparation"]
        self.reject()

    def test_missing_or_ambiguous_receipt_refused(self):
        self.manifest.unlink()
        with self.assertRaises(ValueError):
            published_model(self.kit)
        self.manifest.write_bytes(self.original.replace(b"{", b'{"configurationAssessment": {},', 1))
        with self.assertRaises(ValueError):
            published_model(self.kit)


if __name__ == "__main__":
    unittest.main()
