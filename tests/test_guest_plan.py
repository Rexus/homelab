"""Synthetic BPG clone, storage, network and protected-profile cases for both service tiers."""

from copy import deepcopy
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from capacity_fixture import selection, plan_for

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from guest_plan import planned_guest
from proxmox_capacity import Rejected


class GuestPlan(unittest.TestCase):
    def setUp(self):
        self.select("cache")

    def select(self, setup):
        chosen = selection(setup)
        self.key = next(iter(chosen["members"]))
        self.approved = chosen["guestProfiles"][chosen["memberProfiles"][self.key]]
        plan = plan_for(chosen)
        self.variables = plan["variables"]
        self.vm = self.variables["vm_instances"]["value"][self.key]
        self.catalog = self.variables["proxmox_template_catalog"]["value"]["9101"]
        self.zone = self.variables["network_zones"]["value"]["selected"]
        self.delta = plan["resource_changes"][0]["change"]
        self.values = self.delta["after"]

    def project(self, final=None, resources=()):
        return planned_guest(final or deepcopy(self.values), self.delta, self.variables, self.key,
                             self.approved, resources=resources)

    def test_scoped_guest_details_exclude_credentials(self):
        for setup, boot, data in (("cache", 30, 250), ("intake", 40, 200)):
            with self.subTest(setup=setup):
                self.select(setup)
                self.values["initialization"][0]["user_account"] = [{"password": "unrelated-secret"}]
                self.variables["proxmox_api_token_secret"] = {"value": "unrelated-secret"}
                guest = self.project()
                self.assertEqual(guest["disks"], {"scsi0": {"sizeGiB": boot, "datastore": "local"},
                                                  "scsi1": {"sizeGiB": data, "datastore": "local"}})
                self.assertEqual(guest["nic"]["address"], "192.0.2.11/24")
                self.assertIsNone(guest["nic"]["mac"])
                self.assertEqual(guest["firmware"]["tpm"]["version"], "v2.0")
                self.assertNotIn("unrelated-secret", json.dumps(guest))

    def test_profile_identity_is_the_actual_clone_revision(self):
        for obj, change in (
                (self.approved, {"templateVmid": 9102}), (self.approved, {"revision": ""}),
                (self.approved, {"templateNode": "elsewhere"}), (self.approved, {"templateTitle": "other"}),
                (self.catalog, {"tpm_state_present": True}), (self.catalog, {"tpm_state_present": None}),
                (self.catalog, {"family": "talos"}), (self.catalog, {"node_name": "other"}),
                (self.values["clone"][0], {"full": False}), (self.vm, {"template_vm_id": 9102})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(Rejected):
                self.project()
        self.vm["template_vm_id"] = 9101
        self.variables["default_linux_vm_template_id"]["value"] = 9099
        self.assertEqual(self.project()["templateVmid"], 9101)

    def test_retained_guest_keeps_original_identity_and_boot_hardware(self):
        self.delta.update(actions=["update"], before=deepcopy(self.values))
        self.variables["default_linux_vm_template_id"]["value"] = 9102
        self.variables["proxmox_template_catalog"]["value"]["9102"] = dict(self.catalog, title="successor")
        self.assertEqual(self.project()["templateVmid"], 9101)
        self.catalog["title"] = "republished-in-place"
        self.assertEqual(self.project()["templateTitle"], "rocky-template-build-1")
        del self.variables["proxmox_template_catalog"]["value"]["9101"]
        self.assertEqual(self.project()["templateVmid"], 9101)
        for obj, change in (
                (self.delta["before"]["clone"][0], {"vm_id": 9102}),
                (self.delta["before"]["clone"][0], {"node_name": "other"}),
                (self.delta["before"]["clone"][0], {"full": False}),
                (self.delta["before"], {"tpm_state": []}),
                (self.delta["before"]["efi_disk"][0], {"datastore_id": "unexpected"})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(Rejected):
                self.project()

    def test_creation_node_and_source_are_distinct_decisions(self):
        self.vm.update(proxmox_node_name="node-b")
        with self.assertRaises(Rejected):
            self.project()
        self.values.update(node_name="node-b")
        self.variables["linux_vm_template_catalog"] = {"value": {"9101": {"node_name": "node-a"}}}
        self.assertEqual(self.project()["templateNode"], "node-a")
        self.variables["linux_vm_template_catalog"]["value"]["9101"]["node_name"] = None
        with self.assertRaises(Rejected):
            self.project()

    def test_default_shared_boot_and_explicit_local_data_follow_the_class_map(self):
        del self.vm["storage_class"]
        classes = self.variables["proxmox_storage_classes"]["value"]
        with self.assertRaises(Rejected):
            self.project()  # A local class alone cannot satisfy an omitted boot class.
        classes["shared"] = {"vm_disk": "site-rbd"}
        with self.assertRaisesRegex(Rejected, "planned-disk-backing-mismatch"):
            self.project()
        for field in ("disk", "initialization", "efi_disk", "tpm_state"):
            self.values[field][0]["datastore_id"] = "site-rbd"
        guest = self.project()
        self.assertEqual(guest["disks"]["scsi0"]["datastore"], "site-rbd")
        self.assertEqual(guest["disks"]["scsi1"]["datastore"], "local")
        self.assertEqual(guest["initializationDatastore"], "site-rbd")
        del self.vm["extra_disks"][0]["storage_class"]
        self.values["disk"][1]["datastore_id"] = "site-rbd"
        self.assertEqual(self.project()["disks"]["scsi1"]["datastore"], "site-rbd")

    def test_cache_default_precedes_shared_and_member_precedes_cache_default(self):
        self.variables["proxmox_storage_classes"]["value"]["shared"] = {"vm_disk": "site-rbd"}
        defaults = {"storage_class": "shared"}
        self.variables["cache_vm_defaults"] = {"value": defaults}
        self.assertEqual(self.project()["disks"]["scsi0"]["datastore"], "local")
        self.vm["storage_class"] = None
        with self.assertRaisesRegex(Rejected, "planned-disk-backing-mismatch"):
            self.project()
        defaults["storage_class"] = "local"
        self.assertEqual(self.project()["disks"]["scsi0"]["datastore"], "local")

    def test_extra_storage_precedence_and_initialization(self):
        self.variables["proxmox_storage_classes"]["value"].update(
            archive={"vm_disk": "bulk"}, local={"vm_disk": "local", "cloud_init_drive": "cfg"})
        extra = self.vm.pop("extra_disks")[0]
        self.variables["cache_vm_defaults"] = {"value": {"extra_disks": [extra]}}
        extra.update(storage_class="archive")
        self.values["disk"][1]["datastore_id"] = "bulk"
        self.values["initialization"][0]["datastore_id"] = "cfg"
        self.assertEqual(self.project()["disks"]["scsi1"]["datastore"], "bulk")
        extra.update(datastore_id="explicit")
        self.values["disk"][1]["datastore_id"] = "explicit"
        self.assertEqual(self.project()["disks"]["scsi1"]["datastore"], "explicit")
        self.vm.update(extra_disks=[])
        with self.assertRaises(Rejected):
            self.project()
        self.values["disk"].pop()
        self.assertEqual(list(self.project()["disks"]), ["scsi0"])

    def test_missing_and_inconsistent_disks_or_boot_profile_fail(self):
        for obj, change in (
                (self.values["agent"][0], {"enabled": False}), (self.values, {"boot_order": ["scsi1"]}),
                (self.values, {"machine": "pc"}), (self.values, {"bios": "seabios"}),
                (self.values["efi_disk"][0], {"pre_enrolled_keys": False}),
                (self.values["tpm_state"][0], {"version": "v1.2"}),
                (self.values["tpm_state"][0], {"datastore_id": "other"}), (self.values, {"tpm_state": []}),
                (self.values["disk"][1], {"interface": "scsi0"}), (self.values["disk"][0], {"size": 1}),
                (self.values["disk"][1], {"datastore_id": "other"}),
                (self.values["initialization"][0], {"datastore_id": "other"})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(Rejected):
                self.project()

    def test_opt_out_and_firmware_override_are_explicit(self):
        self.approved.update(secureBoot=False, preEnrolledKeys=False, bios="seabios", tpmVersion=None)
        self.vm.update(tpm=None, firmware={"bios": "seabios", "machine": "q35", "scsi_hardware": "virtio-scsi-single"})
        self.values.update(efi_disk=[], tpm_state=[], bios="seabios")
        guest = self.project()
        self.assertIsNone(guest["firmware"]["tpm"])
        self.assertIsNone(guest["firmware"]["efi"])
        self.approved.update(secureBoot=True)
        with self.assertRaises(Rejected):
            self.project()

    def test_unknowns_and_conflicting_representations_block_release(self):
        for unknown in (True, {"clone": [{"node_name": True}]}, {"machine": True}, {"boot_order": [True]},
                        {"efi_disk": True}, {"tpm_state": [{"version": True}]}, {"agent": [{"enabled": True}]},
                        {"disk": [{}, {"size": True}]}, {"initialization": [{"ip_config": True}]},
                        {"network_device": [{"bridge": True}]}):
            with self.subTest(mask=unknown), patch.dict(self.delta, after_unknown=unknown), self.assertRaises(Rejected):
                self.project()
        final = deepcopy(self.values)
        final["initialization"][0]["ip_config"][0]["ipv4"][0]["address"] = "192.0.2.198/24"
        with self.assertRaises(Rejected):
            self.project(final)

    def test_nic_vlan_and_static_subnet_agreement(self):
        nic = self.values["network_device"][0]
        address = self.values["initialization"][0]["ip_config"][0]["ipv4"][0]
        for obj, change in (
                (nic, {"vlan_id": 23}), (nic, {"bridge": "other"}), (nic, {"firewall": False}),
                (nic, {"trunks": "22"}), (nic, {"disconnected": True}), (nic, {"model": "e1000"}),
                (address, {"address": "dhcp"}), (address, {"address": "192.0.2.1/24"}),
                (address, {"address": "192.0.2.255/24"}), (address, {"address": "192.0.2.11/25"}),
                (address, {"gateway": "192.0.2.2"})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(Rejected):
                self.project()
        nic.update(vlan_id=0)
        self.zone.update(vlan_id=None)
        self.assertIsNone(self.project()["nic"]["vlanId"])
        nic.update(mac_address="02:CA:FE:00:00:01")
        with self.assertRaises(Rejected):
            self.project()
        self.delta["after_unknown"] = {}
        self.assertEqual(self.project()["nic"]["mac"], "02:ca:fe:00:00:01")

    def test_prepared_vnet_with_explicit_subnet_needs_no_lookup(self):
        for setup, vnet in (("cache", "edge"), ("intake", "build")):
            with self.subTest(setup=setup):
                self.select(setup)
                self.zone.update(bridge=vnet, vlan_id=None)
                nic = self.values["network_device"][0]
                nic.update(bridge=vnet, vlan_id=0)
                projected = self.project()["nic"]
                self.assertEqual((projected["bridge"], projected["vlanId"]), (vnet, None))
                for change in ({"bridge": "other"}, {"vlan_id": 321}):
                    with patch.dict(nic, change), self.assertRaises(Rejected):
                        self.project()

    def test_sdn_uses_only_the_matching_plan_lookup(self):
        self.zone.update(bridge="edge", vlan_id=None, sdn_lookup=True, cidr_ipv4=None, gateway_ipv4=None)
        self.values["network_device"][0].update(bridge="edge", vlan_id=0)
        self.variables["shared_network_zones"] = self.variables.pop("network_zones")
        with self.assertRaises(Rejected):
            self.project()
        row = {"mode": "data", "type": "external",
               "address": 'module.environment.data.external.sdn_network["selected"]',
               "values": {"query": {"vnet": "edge"},
                          "result": {"cidr_ipv4": "192.0.2.0/24", "gateway_ipv4": "192.0.2.1"}}}
        resources = [("module.environment", row)]
        self.assertEqual(self.project(resources=resources)["nic"]["gateway"], "192.0.2.1")
        for change in ({"vlan_id": 320}, {"cidr_ipv4": "192.0.2.0/24"}, {"gateway_ipv4": "192.0.2.1"},
                       {"bridge": "invalid-vnet"}):
            with (self.subTest(change=change), patch.dict(self.zone, change),
                  self.assertRaisesRegex(Rejected, "invalid-sdn-lookup-input")):
                self.project(resources=resources)
        row["values"]["query"]["vnet"] = "other"
        with self.assertRaises(Rejected):
            self.project(resources=resources)


if __name__ == "__main__":
    unittest.main()
