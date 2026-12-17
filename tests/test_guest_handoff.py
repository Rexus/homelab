"""Configuration release for the cache members and publisher, without a provider or a guest."""

from argparse import Namespace
from hashlib import sha256
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import selection, plan_for, guest_evidence, seconds_ago

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import check_capacity as capacity
import check_guest_handoff as handoff


class GuestHandoff(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.baseline = capacity.model()

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        self.prepare("cache")

    def prepare(self, setup):
        self.selected = selection(setup)
        self.args = Namespace(setup=setup, environment="prod", previous=None, vars=[],
                              inventory=self.root / "inventory", selection=self.root / "selection",
                              receipt=self.root / "applied", evidence=self.root / "observations",
                              output=self.root / "handoff")
        self.args.selection.write_text(json.dumps(self.selected))
        plan = plan_for(self.selected)
        self.report = capacity.receipt(
            self.selected, capacity.guest_plan(plan, self.selected), plan["timestamp"], "a" * 64,
            sha256(self.args.selection.read_bytes()).hexdigest())
        self.report["appliedAt"] = seconds_ago(240)
        capacity.write_private(self.args.receipt, self.report)
        self.sample = guest_evidence(self.report)

    def verify(self):
        return handoff.compare(self.selected, self.report, self.sample)

    def release(self, verify=None):
        self.args.evidence.write_text(json.dumps(self.sample))
        with patch.object(handoff, "model", return_value=self.baseline), \
                patch.object(handoff, "check_targets", side_effect=verify) as targets:
            count = handoff.release(self.args)
        self.assertEqual(count, len(self.selected["members"]))
        addresses, vip = self.verify()
        targets.assert_called_once_with(self.args.setup, self.args.inventory, [], addresses, vip=vip)
        return json.loads(self.args.output.read_text())

    def test_release_two_guests_with_one_profile_and_one_separate_publication_request(self):
        for setup, count in (("cache", 2), ("intake", 1)):
            with self.subTest(setup=setup):
                self.prepare(setup)
                self.assertEqual(len(self.selected["guestProfiles"]), 1)
                self.assertEqual(len(self.verify()[0]), count)
                self.sample["proxmox"].reverse()
                result = self.release()
                self.assertEqual(result["releasedMembers"], self.selected["members"])
                self.assertEqual(result["evidenceSHA256"], sha256(self.args.evidence.read_bytes()).hexdigest())
                self.assertNotIn("proxmox_ha_protection", result)
                self.assertNotIn("guests", result)
                self.args.output.unlink()

    def test_unapproved_or_ambiguous_request_refused_before_apply(self):
        changes = ({"ownerTier": 1}, {"changeId": ""}, {"providersReady": False}, {"permitted": 1},
                   {"profileAccepted": False}, {"maxObservationAgeSeconds": 0})
        for change in changes:
            with self.subTest(change=change), patch.dict(self.selected["guestRequest"], change), \
                    self.assertRaises(capacity.Rejected):
                capacity.check_selection(self.selected, self.baseline)
        with patch.dict(self.selected, memberProfiles={"cache-1": "linux"}), self.assertRaises(capacity.Rejected):
            capacity.check_selection(self.selected, self.baseline)

    def test_different_operation_mixup_or_stale_sample_blocks_entire_release(self):
        vm, guest = self.sample["proxmox"][0], self.sample["guests"][1]
        for source, change in (
                (self.sample, {"changeId": "old"}), (self.sample, {"ownerTier": 1}),
                (self.sample, {"planSHA256": "b" * 64}), (self.sample, {"bindingSHA256": "b" * 64}),
                (self.sample, {"guests": [guest]}), (self.sample, {"proxmox": [vm, vm]}),
                (vm, {"observedAt": seconds_ago(130)}), (guest, {"observedAt": seconds_ago(-60)}),
                (guest, {"observedAt": self.report["appliedAt"]}), (guest, {"changeId": "another"}),
                (vm, {"vmid": 2412}), (guest, {"inventoryName": "cache-1"}), (guest, {"vmid": 2411}),
                (guest, {"hostname": "site-cache-1"}), (vm, {"node": "node-c", "physicalHostId": "asset-c"}),
                (vm, {"physicalHostId": "asset-b"}), (vm, {"template": True}), (vm, {"status": "stopped"})):
            with self.subTest(change=change), patch.dict(source, change), self.assertRaises(capacity.Rejected):
                self.verify()

    def test_network_identity_and_actual_guest_route(self):
        vm, guest = self.sample["proxmox"][1], self.sample["guests"][1]
        for source, change in (
                (vm, {"ipconfig0": "ip=192.0.2.11/24,gw=192.0.2.1"}),
                (vm, {"network": {"net0": vm["network"]["net0"].replace("tag=22", "tag=33")}}),
                (vm, {"network": {"net0": vm["network"]["net0"] + ",link_down=1"}}),
                (guest, {"mac": "02:00:00:00:00:01"}), (guest, {"ipv4": ["192.0.2.99/24"]}),
                (guest, {"device": "another"}), (guest["defaultRoutes"][0], {"gateway": "192.0.2.9"})):
            with self.subTest(change=change), patch.dict(source, change), self.assertRaises(capacity.Rejected):
                self.verify()
        vm["network"] = self.sample["proxmox"][0]["network"]
        guest["mac"] = self.sample["guests"][0]["mac"]
        with self.assertRaises(capacity.Rejected):
            self.verify()

    def test_cache_retry_may_retain_one_verified_vip_only(self):
        self.sample["guests"][0]["ipv4"].append("192.0.2.22/24")
        self.assertEqual(self.verify()[1], "192.0.2.22/24")
        self.sample["guests"][1]["ipv4"].append("192.0.2.22/24")
        with self.assertRaises(capacity.Rejected):
            self.verify()
        self.prepare("intake")
        self.sample["guests"][0]["ipv4"].append("192.0.2.22/24")
        with self.assertRaises(capacity.Rejected):
            self.verify()

    def test_independent_disks_template_and_hardware_must_match(self):
        vm, guest = self.sample["proxmox"][1], self.sample["guests"][1]
        for source, change in (
                (vm["clone"], {"templateVmid": 9102}), (vm["clone"], {"revision": "new-default"}),
                (vm["clone"], {"full": False}), (vm["disks"]["scsi0"], {"backingVolumeId": "linked"}),
                (vm["disks"]["scsi1"], {"datastore": "elsewhere"}),
                (vm["disks"]["scsi0"], {"volumeId": "vm-9101-disk-0"}),
                (vm["disks"]["scsi1"], {"volumeId": "vm-2411-disk-1"}),
                (vm, {"initializationDatastore": "unexpected"}), (guest, {"bootDisk": "scsi1"}),
                (guest["diskSizesGiB"], {"scsi0": 20}), (guest, {"secureBoot": 1}),
                (vm["firmware"]["efi"], {"preEnrolledKeys": False}), (vm["firmware"], {"machine": "other"}),
                (vm, {"tpmCreatedForVmid": 2411}), (vm, {"tpmStateId": "vm-2411-tpm"}),
                (guest, {"tpmVersion": None}), (vm, {"agentEnabled": False}), (guest, {"agentRunning": False})):
            with self.subTest(change=change), patch.dict(source, change), self.assertRaises(capacity.Rejected):
                self.verify()

    def test_standalone_and_expanded_cache_use_the_same_profile_and_release(self):
        for count in (1, 3):
            selected = selection()
            if count == 1:
                selected["members"].pop("cache-2")
                selected["memberProfiles"].pop("cache-2")
                selected.pop("rule")
                selected["claim"] = "standalone"
            else:
                selected["members"]["cache-3"] = 2413
                selected["memberProfiles"]["cache-3"] = "linux"
            capacity.check_selection(selected, self.baseline)
            plan = plan_for(selected)
            report = capacity.receipt(selected, capacity.guest_plan(plan, selected), plan["timestamp"],
                                      "a" * 64, "b" * 64)
            report["appliedAt"] = seconds_ago(5)
            addresses, vip = handoff.compare(selected, report, guest_evidence(report))
            self.assertEqual(addresses.keys(), selected["members"].keys())
            self.assertIsNone(vip)

    def test_tpm_opt_out_does_not_authorize_an_unexpected_device(self):
        self.prepare("intake")
        profile = self.selected["guestProfiles"]["linux"]
        profile["tpmVersion"] = None
        plan = plan_for(self.selected)
        plan["variables"]["vm_instances"]["value"]["intake-1"]["tpm"] = None
        plan["planned_values"]["root_module"]["child_modules"][0]["resources"][0]["values"]["tpm_state"] = []
        plan["resource_changes"][0]["change"]["after"]["tpm_state"] = []
        self.report["members"] = capacity.guest_plan(plan, self.selected)
        with self.assertRaises(capacity.Rejected):
            self.verify()
        vm = self.sample["proxmox"][0]
        vm["firmware"]["tpm"] = None
        vm.update(tpmStateId=None, tpmCreatedForVmid=None)
        self.sample["guests"][0]["tpmVersion"] = None
        self.assertEqual(self.verify()[0], {"intake-1": "192.0.2.11"})

    def test_publisher_requires_workspace_attachment_before_format_or_mount(self):
        self.prepare("intake")
        del self.sample["proxmox"][0]["disks"]["scsi1"]
        with self.assertRaises(capacity.Rejected):
            self.release()
        self.assertFalse(self.args.output.exists())
        plan = plan_for(self.selected)
        plan["variables"]["vm_instances"]["value"]["intake-1"]["extra_disks"] = []
        plan["planned_values"]["root_module"]["child_modules"][0]["resources"][0]["values"]["disk"].pop()
        plan["resource_changes"][0]["change"]["after"]["disk"].pop()
        with self.assertRaisesRegex(capacity.Rejected, "workspace"):
            capacity.guest_plan(plan, self.selected)

    def test_retry_needs_new_samples_and_the_same_operation(self):
        prior = self.release()
        self.args.previous = self.root / "previous"
        self.args.output.rename(self.args.previous)
        with self.assertRaises(capacity.Rejected):
            self.release()
        self.assertFalse(self.args.output.exists())
        self.sample = guest_evidence(self.report)
        self.sample["guests"][0]["observedAt"] = prior["releasedAt"]
        with self.assertRaises(capacity.Rejected):
            self.release()
        self.sample = guest_evidence(self.report)
        self.assertEqual(self.release()["changeId"], prior["changeId"])

    def test_no_release_on_tamper_or_inventory_mismatch(self):
        original = self.args.receipt.read_bytes()
        self.args.receipt.write_bytes(original + b" ")
        with self.assertRaises(capacity.Rejected):
            self.release()
        self.args.receipt.write_bytes(original)
        with self.assertRaises(capacity.Rejected):
            self.release(verify=capacity.Rejected("wrong-target"))
        with self.assertRaises(capacity.Rejected):
            self.release(verify=lambda *args, **kw: self.args.selection.write_text("{}"))
        self.assertFalse(self.args.output.exists())
        self.assertEqual(self.args.receipt.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
