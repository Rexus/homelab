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
from selected_configurations import MODEL_ROOT, assess_selected
from workflow import INTAKE_SOURCE, PART_OWNERS, VIEW_INPUTS, assess_containment

INTAKE_PRODUCT = INTAKE_SOURCE.relative_to(MODEL_ROOT)
BOOTSTRAP_PRODUCT = VIEW_INPUTS["foundation-bootstrap-guest-realization"][0].relative_to(MODEL_ROOT)

NATIVE = sys.platform == "linux" and all(os.environ.get(key) for key in
                                       ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER"))


@unittest.skipUnless(NATIVE, "Requires the pinned Linux native evaluator/toolchain/adapter")
class SelectedConfigurationAssessment(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix="homelab-selected-assessment-tests-")
        cls.work = Path(cls.temporary.name)
        cls.sources = {p.relative_to(MODEL_ROOT): p.read_bytes()
                       for p in MODEL_ROOT.rglob("*") if p.suffix in (".sysml", ".kerml")}
        cls.evidence = ROOT / ".tmp/skyview/selected-assessment-tests" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")
        cls.evidence.mkdir(parents=True)
        (cls.evidence / "source-hashes.json").write_text(json.dumps({p.as_posix(): hashlib.sha256(b).hexdigest()
                                                                  for p, b in cls.sources.items()}, indent=2))

    @classmethod
    def tearDownClass(cls):
        unchanged = all((MODEL_ROOT / p).read_bytes() == data for p, data in cls.sources.items())
        (cls.evidence / "repository-preservation.json").write_text(json.dumps({"allOriginalModelBytesUnchanged": unchanged}))
        cls.temporary.cleanup()
        if not unchanged:
            raise RuntimeError("Repository sources changed while native integration controls ran")

    def project(self, name):
        models = self.work / name / MODEL_ROOT.relative_to(ROOT)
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
        self.assertTrue(summary["nativeOutcomes"]["hostHaPopulation"])
        self.assertTrue(summary["nativeOutcomes"]["maintenanceHostPopulation"])
        self.assertEqual(summary["selectedParameters"]["maintenance.hostCount"], [4])
        self.assertEqual(summary["placementConsistency"]["maintenanceRuntimePhysicalHosts"], {
            f"FourHostMaintenance::runtimes::pve{i:02}": f"FourHostMaintenance::servers::server{i:02}"
            for i in range(1, 5)})
        self.assertEqual(summary["placementConsistency"]["maintenanceAdmission"], "not assessed")
        self.assertEqual(summary["placementConsistency"]["vmDiskBacking"],
                         {"className": "shared", "datastoreId": "vm-data", "localDatastoreId": "local-zfs",
                          "importDatastoreId": "cephfs"})
        self.assertEqual(summary["selectedParameters"]["hostCount"], [3])
        self.assertTrue(summary["nativeOutcomes"]["cacheHostSeparation"])
        cache_count = "SoftwareIntakeProductArchitecture::CacheService::memberCount"
        placement = summary["placementConsistency"]
        for collection, count in (("physical", "PlatformLogicalArchitecture::ServerEquipmentGroup::hostCount"),
                                  ("runtime", "PlatformProductArchitecture::ProxmoxVirtualization::hostCount")):
            self.assertEqual(placement["collectionSizes"][collection], 3)
            self.assertEqual(placement["nativeMultiplicityUpperBoundReferences"][collection], [count])
        self.assertEqual(placement["cacheCountRefinement"],
                         [cache_count, "HomelabRecoveryRequirements::VmBackedService::memberCount"])
        self.assertEqual(placement["nativeMultiplicityUpperBoundReferences"]["cache"], [cache_count])
        for role in ("lab", "services", "control"):
            self.assertTrue(summary["nativeOutcomes"][role + "VoterSeparation"])
            self.assertTrue(summary["nativeOutcomes"][role + "HostSeparation"])
        self.assertIn("HL-IDM-HA-RULE", summary["placementConsistency"]["platformGroupReferences"])
        self.assertEqual(list(summary["declaredMultiplicityBindings"]["haResources"]),
                         ["feature", "upperBoundReferences"])
        self.assertEqual(summary["placementConsistency"]["cacheInitialPhysicalHosts"], {
            "HL-PRODUCT-CACHE-1": "ThreeHostBaseline::PhysicalTopology::hostA",
            "HL-PRODUCT-CACHE-2": "ThreeHostBaseline::PhysicalTopology::hostB",
        })
        self.assertEqual(summary["placementConsistency"]["observedVoterVectors"]["lab"], [1, 1, 1])
        consumers = summary["placementConsistency"]["managedLinuxReuse"]
        manual = summary["placementConsistency"]["manualLinuxClone"]
        self.assertEqual(manual["guest"]["id"], "HL-BOOT1-VM")
        self.assertEqual(manual["target"]["id"], "HL-BOOT1-TEMPLATE")
        self.assertEqual(manual["sourceDisk"]["id"], "HL-BOOT1-TEMPLATE-SCSI0")
        self.assertEqual(manual["cloneMode"]["name"], "PlatformProductArchitecture::TemplateDerivedLinuxGuest::fullClone")
        self.assertEqual(set(consumers), {"cache", "publication"})
        for selected in consumers.values():
            self.assertEqual(list(selected), sorted(selected), "Stable managed profile order in the manifest")
            self.assertEqual(selected["target"]["id"], "HL-PLATFORM-MANAGED-LINUX")
            self.assertEqual(selected["agent"]["id"], "HL-MANAGED-LINUX-AGENT")
            self.assertEqual(selected["cloneMode"], manual["cloneMode"])
            self.assertEqual(selected["sourceDisk"]["id"], "HL-MANAGED-LINUX-SOURCE-DISK")
        self.assertNotEqual(consumers["cache"]["os"], consumers["publication"]["os"])
        examples = placement["serviceCloneExamples"]
        for member in ("PRIMARY", "REPLICA"):
            directory = examples["HL-IDENTITY-REFERENCE-" + member]
            self.assertEqual(directory["target"]["id"], "HL-IDM-EL-TEMPLATE")
        for guest, expected in (("HL-ISSUER-PRODUCT-VM", "HL-ISSUER-PRODUCT-TEMPLATE"),
                                ("HL-OPS-LOG-VM", "HL-OPS-LOG-TEMPLATE"),
                                ("HL-OPS-MONITOR-VM", "HL-OPS-MONITOR-TEMPLATE")):
            self.assertEqual(examples[guest]["target"]["id"], expected)
        self.assertTrue(all(item["cloneMode"] == manual["cloneMode"] for item in examples.values()))
        self.assertEqual(summary["selectedParameters"]["postgresMemberCount"], [3])
        for database in ("identityDatabase", "inventoryDatabase"):
            for subject in (database, database + "Logical"):
                self.assertEqual(summary["selectedParameters"][subject + ".memberCount"], [3])
                self.assertEqual(summary["placementConsistency"]["collectionSizes"][subject], 3)

    def test_01_native_twenty_host_profile_and_declared_multiplicity_bindings(self):
        models = self.project("twenty")
        fixture = models / "ConfigurationAssessmentVariants.sysml"
        fixture.write_bytes((ROOT / "tests/fixtures/configuration/ConfigurationAssessmentVariants.sysml").read_bytes())
        # This validates the entire project plus the fixture. Allow the same time
        # as workflow.validate for the complete model, including report writing.
        checked = subprocess.run([os.environ["SKYVIEW_BIN"], "lint", "-project-dir", str(models),
                                  "-toolchain", os.environ["SKYVIEW_SYSML_HOME"], "-timeout", "10m", "-report",
                                  str(self.evidence / "variant-native-validation.json")], capture_output=True, text=True, timeout=660)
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

    def test_maintenance_vote_margin_is_separate_from_host_count(self):
        # Equal independent votes with the original majority threshold. Three votes
        # suffice during a four-voter drain, but cannot tolerate another lost vote.
        loss = "HomelabRecoveryRequirements::CanLoseOneUnit"
        count = "FourHostMaintenance::configuration.hostCount"
        checks = {
            "fourVotesFirstAbsence": f"{loss}({count}, 3, true)",
            "fourVotesNoRemainingMargin": f"not {loss}({count} - 1, 3, true)",
            "fiveVotesRemainingMargin": f"{loss}(5 - 1, 3, true)",
            "unqualifiedPathRefused": f"not {loss}(5 - 1, 3, false)",
        }
        summary = self.assess(self.project("maintenance-votes"), "maintenance-votes", native_checks=checks)
        self.assertEqual(summary["status"], "passed")
        for key in checks:
            self.assertTrue(summary["nativeOutcomes"][key])

    def test_maintenance_rejects_ordinary_ha_population(self):
        models = self.project("maintenance-three")
        self.replace_one(models / "configurations/FourHostMaintenance.sysml", "hostCount = 4;", "hostCount = 3;")
        summary = self.assess(models, "maintenance-three")
        self.assertEqual(summary["status"], "failed")
        self.assertTrue(summary["nativeOutcomes"]["hostHaPopulation"])
        self.assertFalse(summary["nativeOutcomes"]["maintenanceHostPopulation"])

    def test_maintenance_rejects_colocated_runtimes(self):
        models = self.project("maintenance-shared")
        self.replace_one(models / "configurations/FourHostMaintenance.sysml",
                         "pve04 to servers.server04;", "pve04 to servers.server03;")
        summary = self.assess(models, "maintenance-shared")
        self.assertEqual(summary["status"], "failed")
        self.assertTrue(summary["nativeOutcomes"]["maintenanceHostPopulation"])
        report = json.loads((self.evidence / "maintenance-shared.json").read_bytes())
        self.assertIn("distinct physical hosts", report["error"])

    def test_03_actual_allocation_mismatch_is_rejected_with_valid_parameter_predicates(self):
        models = self.project("wrong-allocation")
        self.replace_one(models / "cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml",
                         "'Lab KaaS'.memberB to virtualization.pve02;",
                         "'Lab KaaS'.memberB to virtualization.pve01;")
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
        for relative in ("scripts/skyview", "third-party/sysmod", "architecture/generated", "tests/fixtures"):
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
        self.replace_one(models / "cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml",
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

    def test_import_store_cannot_replace_the_vm_disk_datastore(self):
        models = self.project("misdirected-storage")
        self.replace_one(models / "configurations/FourHostMaintenance.sysml",
                         'attribute :>> datastoreId = "vm-data";',
                         'attribute :>> datastoreId = "cephfs";')
        summary = self.assess(models, "misdirected-storage")
        self.assertEqual(summary["status"], "failed")
        report = json.loads((self.evidence / "misdirected-storage.json").read_bytes())
        self.assertIn("datastores must be distinct", report["error"])

    def test_ceph_membership_cannot_point_to_another_runtimes_owned_role(self):
        models = self.project("ceph-owner")
        self.replace_one(models / "configurations/FourHostMaintenance.sysml",
                         "bind storage.host02 = runtimes.pve02.ceph;",
                         "bind storage.host02 = runtimes.pve01.ceph;")
        summary = self.assess(models, "ceph-owner")
        self.assertEqual(summary["status"], "failed")
        report = json.loads((self.evidence / "ceph-owner.json").read_bytes())
        self.assertIn("Ceph storage role has the wrong physical host", report["error"])

    def test_09_native_ownership_and_selection_are_independent(self):
        layouts = {layout for _, layout in VIEW_INPUTS.values()}
        models = self.project("containment")
        summary = self.assess(models, "containment", part_owners=PART_OWNERS)
        self.assertEqual(summary["status"], "passed")
        parts = summary["ownedParts"]
        views = [view for path in layouts for view in json.loads(path.read_bytes())["views"]]
        placement = summary["placementConsistency"]
        observed = assess_containment(parts, views, placement)
        with self.assertRaisesRegex(RuntimeError, "selected VM disk backing"):
            assess_containment(parts, views, {**placement, "vmDiskBacking": {
                **placement["vmDiskBacking"], "datastoreId": "wrong-store"}})
        self.assertEqual(observed["status"], "passed")
        self.assertEqual((observed["networks"], observed["vnets"]), (18, 10))
        product = placement["productCephHosts"]
        self.assertEqual(list(product), ["pve01", "pve02", "pve03", "pve04"])
        self.assertEqual([x["managerEnabled"] for x in product.values()], [True, True, False, False])
        self.assertEqual([(x["monitors"], x["osds"]) for x in product.values()], [(1, 2)] * 4)
        deployment = next(v for v in views if v["id"] == "ceph-host-deployment")
        deployment["nodes"].append({"element": "occurrence:VIEW-CEPH-C#ceph/managers",
                                    "parent": "occurrence:VIEW-CEPH-C#ceph"})
        with self.assertRaisesRegex(RuntimeError, "manager selection"):
            assess_containment(parts, views, placement)
        deployment["nodes"].pop()
        # Keep every selected member present and correctly nested, but transpose two endpoints.
        for key, prefix in (("shared-platform-solution", "HL-MAINT-PLACE-"),
                            ("host-maintenance-window", "HL-MAINT-PLACE-")):
            solution = next(v for v in views if v["id"] == key)
            first, second = [edge for edge in solution["edges"] if edge["element"].startswith(prefix)][:2]
            first["to"], second["to"] = second["to"], first["to"]
            with self.assertRaisesRegex(RuntimeError, "runtime-to-server allocations"):
                assess_containment(parts, views, placement)
            first["to"], second["to"] = second["to"], first["to"]
        for name, child, replacement in (("controlled-proxy-pair",
                                          "occurrence:HL-PRODUCT-CACHE-1#Linux%20guest%20OS/Squid", "tier-2-cache"),
                                         ("controlled-proxy-pair", "HL-PRODUCT-CACHE-LISTENER", "tier-2-cache"),
                                         ("controlled-proxy-pair", "occurrence:HL-PRODUCT-CACHE-2#VirtIO%20NIC",
                                          "HL-PRODUCT-CACHE-1"),
                                         ("cache-full-clones", "occurrence:HL-PRODUCT-CACHE-2#scsi1", "HL-CACHE-TEMPLATE"),
                                         ("managed-linux-template", "HL-MANAGED-LINUX-AGENT", "HL-MANAGED-LINUX-VM"),
                                         ("cache-full-clones", "occurrence:HL-CACHE-TEMPLATE#Template%20scsi0",
                                          "HL-PRODUCT-CACHE-1"),
                                         ("verified-publication-guest-realization",
                                          "occurrence:HL-VERIFIED-PUBLICATION-LINUX#QEMU%20guest%20agent",
                                          "HL-VERIFIED-PUBLICATION-GUEST"),
                                         ("cache-guest-realization", "HL-CACHE-NIC", "HL-CACHE-OS"),
                                         ("host-maintenance-window", "HL-MAINT-RUNTIME-04", "HL-MAINT-SERVERS"),
                                         ("shared-platform-solution", "HL-MAINT-RUNTIME-01", "HL-MAINT-SERVERS"),
                                         ("ceph-host-deployment", "occurrence:VIEW-CEPH-A#ceph", "VIEW-CEPH-B"),
                                         ("ceph-host-deployment", "occurrence:VIEW-CEPH-A#ceph/managers",
                                          "occurrence:VIEW-CEPH-C#ceph"),
                                         ("shared-platform-solution", "occurrence:HL-SYSTEM#Hardware/Storage%20devices",
                                          "HL-PRODUCT-PROXMOX"),
                                         ("guest-attachment-variants", "HL-SDN-EDGE-VNET", "HL-PROXMOX-REFERENCE-SDN-CONTROL"),
                                         ("platform-reference-attachments", "HL-NET-EXTERNAL-EDGE", "tier2")):
            with self.subTest(view=name):
                view = next(v for v in views if v["id"] == name)
                node = next(n for n in view["nodes"] if n["element"] == child)
                original_parent = node["parent"]
                node["parent"] = replacement
                with self.assertRaisesRegex(RuntimeError, "inside its native owner"):
                    assess_containment(parts, views, placement)
                node["parent"] = original_parent

        for role in ("HL-CACHE-EXTERNAL-EDGE", "HL-CACHE-SHARED-VIP", "HL-CACHE-VNET"):
            with self.subTest(copied=role):
                copied = {**parts, role: {**parts[role], "composite": True}}
                with self.assertRaisesRegex(RuntimeError, "Expected native reference " + role):
                    assess_containment(copied, views, placement)

        # Keep the original selectors, names and nesting. Only the native ownership changes.
        original = "part <'HL-CACHE-SQUID'> Squid"
        self.replace_one(models / INTAKE_PRODUCT,
                         original, "ref " + original)
        changed = self.assess(models, "containment-reference", part_owners=PART_OWNERS)
        self.assertEqual(changed["status"], "passed")
        with self.assertRaisesRegex(RuntimeError, "Expected native composite part HL-CACHE-SQUID"):
            assess_containment(changed["ownedParts"], views, changed["placementConsistency"])

    def test_host_vlan_name_follows_the_bound_segment_and_parent(self):
        models = self.project("host-vlan")
        plan = models / "cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml"
        host = models / VIEW_INPUTS["proxmox-dual-network-underlay"][0].relative_to(MODEL_ROOT)
        self.replace_one(plan, "referenceVlan = 21;", "referenceVlan = 24;")
        stale = self.assess(models, "stale-vlan", part_owners=PART_OWNERS)
        self.assertEqual(stale["status"], "failed")
        report = json.loads((self.evidence / "stale-vlan.json").read_bytes())
        self.assertIn("HL-UNDERLAY-CEPH-PUBLIC-VLAN must be named vmbr1.24", report["error"])

        # Rename the usage and its binding in the isolated model, leaving the other bridge untouched.
        host.write_text(host.read_text().replace("'vmbr1.21'", "'vmbr1.24'"))
        changed = self.assess(models, "aligned-vlan", part_owners=PART_OWNERS)
        self.assertEqual(changed["status"], "passed")
        names = {row["name"] for row in changed["switchedHostVlans"].values()}
        self.assertEqual(names, {"vmbr0.10", "vmbr0.20", "vmbr1.23", "vmbr1.24", "vmbr1.22"})

    def test_corosync_rejects_an_optional_link_or_shared_bond(self):
        source = VIEW_INPUTS["proxmox-dual-network-underlay"][0].relative_to(MODEL_ROOT)
        for case, before, after, reason in (
            ("optional-link", "'vmbr1.23'[1]", "'vmbr1.23'[0..1]", "must be required [1]"),
            ("same-bond", "bridgePort = bond1;", "bridgePort = bond0;", "distinct bridges"),
        ):
            with self.subTest(case=case):
                models = self.project(case)
                self.replace_one(models / source, before, after)
                result = self.assess(models, case, part_owners=PART_OWNERS)
                self.assertEqual(result["status"], "failed")
                report = json.loads((self.evidence / (case + ".json")).read_bytes())
                self.assertIn(reason, report["error"])

    def test_switched_interfaces_resolve_shared_features(self):
        package = "ProxmoxHostNetworkRealization::"
        scope = package + "SwitchedDualHostPaths::"
        queries, expected = {}, {}

        def shared(owner, field, definition):
            key = owner + "::" + field
            queries[key] = {"owner": scope + owner, "feature": field}
            expected[key] = package + definition + "::" + field

        for i, members in enumerate(("Fabric interfaces", "Storage interfaces")):
            bond, bridge = f"bond{i}", f"vmbr{i}"
            queries[bond] = {"owner": scope + bond, "feature": members}
            shared(f"{bond}::'{members}'", "nic", "BondMember")
            shared(f"{bond}::'{members}'", "settings", "LinuxBond::members")
            shared(bond + "::bridgeSide", "configuration", "LinuxBond::bridgeSide")
            shared(bridge + "::uplink", "configuration", "VlanAwareBridge::uplink")
        for vlan in ("vmbr0.10", "vmbr0.20", "vmbr1.21", "vmbr1.22", "vmbr1.23"):
            owner = f"{vlan.split('.')[0]}::'{vlan}'"
            shared(owner, "tag", "HostVlan")
            shared(owner, "network", "HostVlan")
            # Only Corosync 2 overrides the storage bridge MTU.
            settings = "SwitchedDualHostPaths::" + owner if vlan == "vmbr1.23" else "VlanAwareBridge::hostVlans"
            shared(owner, "settings", settings)
        shared("vmbr0::'vmbr0.10'", "defaultGateway", "ManagementVlan")
        summary = self.assess(self.project("host-links"), "host-links", multiplicity_queries=queries)
        self.assertEqual(summary["status"], "passed")
        resolved = summary["declaredMultiplicityBindings"]
        for key, name in expected.items():
            self.assertEqual(resolved[key]["feature"]["name"], name, key)
        for bond in ("bond0", "bond1"):
            self.assertEqual(resolved[bond]["upperBoundReferences"], [package + "LinuxBond::memberCount"])

    def test_10_shared_guest_change_reaches_both_keys_and_refuses_local_copies(self):
        models = self.project("shared-cache-guest")
        source = models / INTAKE_PRODUCT
        nic = "part <'HL-CACHE-NIC'> 'VirtIO NIC'"
        self.replace_one(source, nic, "part sharedTestDisk : VirtualGuestDisk;\n        " + nic)
        changed = self.assess(models, "shared-feature")
        self.assertEqual(changed["status"], "passed")
        inherited = changed["placementConsistency"]["cacheSharedFeatures"]
        self.assertEqual(set(inherited), {"HL-PRODUCT-CACHE-1", "HL-PRODUCT-CACHE-2"})
        for fields in inherited.values():
            self.assertIn("sharedTestDisk", fields)
            self.assertIn("Linux guest OS", fields)
            self.assertIn("Cache I/O", fields)

        guest = "'cache-2' : VirtualCacheGuest subsets members"
        self.replace_one(source, guest + ";", guest + " { part extraDisk : VirtualGuestDisk; }")
        self.assertEqual(self.assess(models, "local-feature")["status"], "failed")
        report = json.loads((self.evidence / "local-feature.json").read_bytes())
        self.assertIn("Unexpected local feature", report["error"])

    def test_cache_placement_rejects_colocation_and_incomplete_rule(self):
        for scenario, before, after, reason in (
            ("shared-host", "'cache-2' to PlatformProductArchitecture::virtualization.pve02;",
             "'cache-2' to PlatformProductArchitecture::virtualization.pve01;", "share a physical host"),
            ("unbound-rule", "bind 'Keep Separate'.resources = members;", "", "entire service collection"),
            ("copied-rule", "ref part <'HL-CACHE-HA-RULE'>", "part <'HL-CACHE-HA-RULE'>",
             "must reference a Platform-owned rule"),
            ("detached-rule", "subsets PlatformProductArchitecture::virtualization.protectedGroups;", ";",
             "must reference a Platform-owned rule"),
        ):
            with self.subTest(scenario=scenario):
                models = self.project(scenario)
                self.replace_one(models / INTAKE_PRODUCT, before, after)
                self.assertEqual(self.assess(models, scenario)["status"], "failed")
                report = json.loads((self.evidence / (scenario + ".json")).read_bytes())
                self.assertIn(reason, report["error"])

    def test_cache_members_cannot_share_a_nic_connection(self):
        models = self.project("copied-cache-attachment")
        self.replace_one(models / INTAKE_PRODUCT,
                         "bind 'cache-2 NIC' = 'cache-2'.'Via edge';",
                         "bind 'cache-2 NIC' = 'cache-1'.'Via edge';")
        result = self.assess(models, "copied-cache-attachment")
        self.assertEqual(result["status"], "failed")
        report = json.loads((self.evidence / "copied-cache-attachment.json").read_bytes())
        self.assertIn("wrong cache SDN attachment", report["error"])

    def test_cache_members_cannot_share_a_static_address_assignment(self):
        models = self.project("copied-cache-address")
        self.replace_one(models / INTAKE_PRODUCT,
                         "'Static IPv4' = 'External edge'.'cache-2 address';",
                         "'Static IPv4' = 'External edge'.'cache-1 address';")
        result = self.assess(models, "copied-cache-address")
        self.assertEqual(result["status"], "failed")
        report = json.loads((self.evidence / "copied-cache-address.json").read_bytes())
        self.assertIn("wrong cache network binding", report["error"])

    def test_11_linked_clone_selection_is_rejected(self):
        models = self.project("linked-guest")
        self.replace_one(models / "cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml",
                         "attribute :>> fullClone = true;", "attribute :>> fullClone = false;")
        self.assertEqual(self.assess(models, "linked-guest")["status"], "failed")
        report = json.loads((self.evidence / "linked-guest.json").read_bytes())
        self.assertIn("Every selected template-derived Linux guest must inherit the full-clone selection", report["error"])

    def test_bootstrap_cannot_depend_on_later_catalog_publication(self):
        models = self.project("bootstrap-catalog")
        self.replace_one(models / BOOTSTRAP_PRODUCT,
                         "ref item :>> sourceTemplate = 'Bootstrap execution host realization'.'Approved manual Linux template';",
                         "ref item :>> sourceTemplate = PlatformGuestTemplates::'Approved managed Linux template';")
        self.assertEqual(self.assess(models, "bootstrap-catalog")["status"], "failed")
        report = json.loads((self.evidence / "bootstrap-catalog.json").read_bytes())
        self.assertIn("Incorrect clone source", report["error"])

    def test_bootstrap_cannot_override_the_shared_clone_mode(self):
        models = self.project("bootstrap-linked")
        source = "ref item :>> sourceTemplate = "
        self.replace_one(models / BOOTSTRAP_PRODUCT,
                         source, "attribute :>> fullClone = false;\n            " + source)
        self.assertEqual(self.assess(models, "bootstrap-linked")["status"], "failed")
        report = json.loads((self.evidence / "bootstrap-linked.json").read_bytes())
        self.assertIn("Expected inherited platform clone mode", report["error"])

    def test_12_same_type_different_template_is_rejected(self):
        models = self.project("alternate-template")
        source = models / INTAKE_PRODUCT
        original = "ref item <'HL-CACHE-TEMPLATE'> 'Approved Linux clone source' : ManagedLinuxTemplate"
        self.replace_one(source, original + " =\n            PlatformGuestTemplates::'Approved managed Linux template';",
                         "item alternate : ManagedLinuxTemplate;\n        " + original + " = alternate;")
        self.assertEqual(self.assess(models, "alternate-template")["status"], "failed")
        report = json.loads((self.evidence / "alternate-template.json").read_bytes())
        self.assertIn("Expected shared platform template reference on cache", report["error"])

    def test_service_cannot_substitute_another_approved_image(self):
        models = self.project("issuer-source")
        self.replace_one(models / "platform-services/trust/HomelabIssuerProductArchitecture.sysml",
                         "sourceTemplate = 'Infrastructure issuer reference'.'Approved Debian 12 amd64 clone source';",
                         "sourceTemplate = IdentityProductArchitecture::'Identity deployment reference'.'Approved Enterprise Linux clone source';")
        self.assertEqual(self.assess(models, "issuer-source")["status"], "failed")
        report = json.loads((self.evidence / "issuer-source.json").read_bytes())
        self.assertIn("Incorrect clone source", report["error"])

    def test_13_copied_guest_agent_is_rejected(self):
        models = self.project("copied-agent")
        source = models / INTAKE_PRODUCT
        original = "part <'HL-VERIFIED-PUBLICATION-JOB'> 'intake.service'"
        self.replace_one(source, original,
                         "part 'QEMU guest agent'[1] : PlatformProductArchitecture::QemuGuestAgent "
                         ":>> PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem::'QEMU guest agent';\n"
                         "                " + original)
        self.assertEqual(self.assess(models, "copied-agent")["status"], "failed")
        report = json.loads((self.evidence / "copied-agent.json").read_bytes())
        self.assertIn("Expected inherited platform guest agent on publication", report["error"])


if __name__ == "__main__":
    unittest.main()
