"""Synthetic complete Terraform plans for the two supported BPG VM roots."""

from copy import deepcopy
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from capacity_fixture import plan_for
from test_control_plan import plan_for_test

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from proxmox_capacity import Rejected
from workload_plan import planned_workloads


def _change(row, action):
    values = row["values"]
    change = {"actions": [action], "after": deepcopy(values), "after_unknown": {
        "network_device": [{"mac_address": True} for _ in values["network_device"]]}}
    if action != "create":
        change["before"] = deepcopy(values)
    return {k: v for k, v in row.items() if k != "values"} | {"change": change}


def linux_plan(*, local_store="local"):
    plan = plan_for({"setup": "example", "members": {"app-1": 301, "app-2": 302},
                     "hosts": [{"nodeName": "pve01"}, {"nodeName": "pve02"}]})
    root = plan["planned_values"]["root_module"]
    plan["variables"]["proxmox_storage_classes"]["value"]["local"]["vm_disk"] = local_store
    for i, request in enumerate(plan["variables"]["vm_instances"]["value"].values()):
        module = root["child_modules"][i]
        request.update(size="medium", initialization_datastore_id="init")
        request["extra_disks"][0]["datastore_id"] = "site-bulk"
        request["extra_disks"].append({"interface": "scsi2", "size_gb": 20, "datastore_id": "site-bulk"})
        row = module["resources"][0]
        vm = row["values"]
        vm.update(cpu=[{"cores": 2, "sockets": 2}], memory=[{"dedicated": 4096, "floating": 0}])
        vm["disk"][0]["datastore_id"] = local_store
        vm["disk"][1]["datastore_id"] = "site-bulk"
        vm["disk"].append({"interface": "scsi2", "size": 20, "datastore_id": "site-bulk"})
        vm["initialization"][0].update(datastore_id="init", user_account=[{"password": "unrelated-secret"}])
        vm["tpm_state"][0]["datastore_id"] = "tpm"
        vm["efi_disk"][0]["datastore_id"] = "efi"
        vm["network_device"].append({"bridge": "admin", "model": "virtio", "vlan_id": 0, "firewall": True})
        plan["resource_changes"][i] = _change(row, "create" if i else "no-op")
    root["resources"] = [{"mode": "data", "type": "external"},
                         {"mode": "managed", "type": "terraform_data", "name": "gateway_contract",
                          "address": "terraform_data.gateway_contract"}]
    return plan


def talos_plan(datastore="ceph"):
    plan = plan_for_test(workers=True)
    plan["resource_changes"] = []
    for row in plan["planned_values"]["root_module"]["resources"]:
        if row["type"] != "proxmox_virtual_environment_vm":
            continue
        plan["variables"]["nodes"]["value"][row["index"]].update(size="large", datastore_id=datastore)
        row["provider_name"] = "registry.terraform.io/bpg/proxmox"
        row["values"].update(template=False, started=True, cpu=[{"cores": 4}], memory=[{"dedicated": 8192}],
                             disk=[{"interface": "scsi0", "size": 40, "datastore_id": datastore}],
                             network_device=[{"bridge": "ctrl", "vlan_id": None, "model": "virtio",
                                              "firewall": True}])
        plan["resource_changes"].append(_change(row, "update"))
    return plan


class WorkloadPlan(unittest.TestCase):
    def setUp(self):
        self.plan = linux_plan()
        self.root = self.plan["planned_values"]["root_module"]
        self.vm = self.root["child_modules"][0]["resources"][0]
        self.change = self.plan["resource_changes"][0]
        self.delta = self.change["change"]

    def reject(self, plan=None):
        with self.assertRaises(Rejected) as caught:
            planned_workloads(self.plan if plan is None else plan)
        self.assertNotIn("unrelated-secret", str(caught.exception))

    def test_nested_managed_guests_include_unchanged_members_and_no_secrets(self):
        self.root["child_modules"].reverse()
        before = deepcopy(self.plan)
        rows = planned_workloads(self.plan)
        self.assertEqual(self.plan, before)
        self.assertEqual([row["vmid"] for row in rows], [301, 302])
        self.assertEqual(rows[0], {
            "address": 'module.vms["app-1"].proxmox_virtual_environment_vm.this',
            "vmid": 301, "name": "site-app-1", "node": "pve01", "cores": 4, "memoryMiB": 4096,
            "sizing": {"size": "medium", "source": "member", "overrides": {}, "sockets": 2,
                       "bootGiB": 30, "dataGiB": {"scsi1": 250, "scsi2": 20}},
            "diskGiB": 300, "diskGiBByStorage": {"local": 30, "site-bulk": 270},
            "storage": ["efi", "init", "local", "site-bulk", "tpm"], "networks": ["admin", "vmbr0:22"]})
        self.assertNotIn("unrelated-secret", json.dumps(rows))

    def test_datastore_drift_is_rejected_even_when_disk_sizes_match(self):
        request = self.plan["variables"]["vm_instances"]["value"]["app-1"]
        self.plan["variables"]["proxmox_storage_classes"]["value"]["shared"] = {"vm_disk": "site-rbd"}
        with patch.dict(request, storage_class=None):
            self.reject()
        with patch.dict(request["extra_disks"][0], datastore_id=None):
            self.reject()
        with patch.dict(request, initialization_datastore_id="different"):
            self.reject()
        plan = talos_plan()
        plan["variables"]["nodes"]["value"]["k8node-1"]["datastore_id"] = "other"
        self.reject(plan)

    def test_talos_voters_and_worker_do_not_depend_on_node_count(self):
        plan = talos_plan()
        rows = planned_workloads(plan)
        self.assertEqual([r["voter"] for r in rows], [True, True, True, False])
        self.assertEqual(rows[-1], {"address": 'proxmox_virtual_environment_vm.node["k8node-1"]',
                                    "name": "k8node-1", "vmid": 201, "node": "pve01", "voter": False,
                                    "cores": 4, "memoryMiB": 8192, "diskGiB": 40,
                                    "sizing": {"size": "large", "source": "member", "overrides": {},
                                               "sockets": 1, "bootGiB": 40, "dataGiB": {}},
                                    "diskGiBByStorage": {"ceph": 40}, "storage": ["ceph"], "networks": ["ctrl"]})
        output = plan["planned_values"].pop("outputs")["nodes"]["value"]
        plan["output_changes"] = {"nodes": {"after": output, "after_unknown": {}}}
        self.assertEqual(planned_workloads(plan), rows)

    def test_cache_size_and_data_disks_inherit_independently_per_member(self):
        requests = self.plan["variables"]["vm_instances"]["value"]
        first = requests["app-1"]
        defaults = {"size": "small-mem", "extra_disks": first.pop("extra_disks")}
        self.plan["variables"]["cache_vm_defaults"] = {"value": defaults}
        first.update(size=None, memory=4096)
        one, two = planned_workloads(self.plan)
        self.assertEqual(one["sizing"], dict(size="small-mem", source="cache-default",
                                             overrides={"memoryMiB": 4096}, sockets=2,
                                             bootGiB=30, dataGiB={"scsi1": 250, "scsi2": 20}))
        self.assertEqual(two["sizing"]["size"], "medium")
        first["extra_disks"] = []
        self.reject()
        for values in (self.vm["values"], self.delta["before"], self.delta["after"]):
            values["disk"] = values["disk"][:1]
        self.assertEqual(planned_workloads(self.plan)[0]["sizing"]["dataGiB"], {})

    def test_manual_linux_overrides_preserve_default_key_and_resolved_demand(self):
        request = self.plan["variables"]["vm_instances"]["value"]["app-1"]
        del request["size"]
        request.update(cores=2, memory=4096)
        row = planned_workloads(self.plan)[0]
        self.assertEqual(row["sizing"]["source"], "module-default")
        self.assertEqual(row["sizing"]["size"], "small")
        self.assertEqual(row["sizing"]["overrides"], {"cores": 2, "memoryMiB": 4096})
        self.assertEqual(row["cores"], 4)
        request["size"] = "unknown"
        self.reject()

    def test_reject_profile_and_disk_drift_even_with_identical_totals(self):
        request = self.plan["variables"]["vm_instances"]["value"]["app-1"]
        for update in ({"size": "tiny"}, {"cores": 4}, {"memory": 1024}, {"template": True},
                       {"disk_size_gb": 40}, {"extra_disks": [{"interface": "scsi1", "size_gb": 20},
                                                             {"interface": "scsi2", "size_gb": 250}]}):
            with self.subTest(update=update), patch.dict(request, update):
                self.reject()

    def test_talos_supports_explicit_dimensions_without_a_named_size(self):
        plan = talos_plan()
        node = plan["variables"]["nodes"]["value"]["k8node-1"]
        node.update(size="custom", cores=4, memory=8192)
        row = planned_workloads(plan)[-1]
        self.assertIsNone(row["sizing"]["size"])
        self.assertEqual(row["sizing"]["source"], "explicit")
        self.assertEqual(row["sizing"]["overrides"], {"cores": 4, "memoryMiB": 8192})
        del node["memory"]
        self.reject(plan)
        node.update(size=None, memory=8192)
        row = planned_workloads(plan)[-1]
        self.assertEqual(row["sizing"]["size"], "medium")
        node["disk_size_gb"] = 60
        self.reject(plan)

    def test_talos_install_media_adds_reachability_but_no_disk_size(self):
        plan = talos_plan()
        root = plan["planned_values"]["root_module"]
        iso = {"address": 'proxmox_virtual_environment_file.secure_boot_iso["pve01"]',
               "type": "proxmox_virtual_environment_file", "name": "secure_boot_iso", "mode": "managed"}
        root["resources"].append(iso)
        plan["resource_changes"].append({**iso, "change": {"actions": ["no-op"]}})
        change = plan["resource_changes"][0]["change"]
        for values in (root["resources"][0]["values"], change["after"]):
            values["cdrom"] = [{"file_id": "images:iso/talos.iso"}]
        row = planned_workloads(plan)[0]
        self.assertEqual(row["storage"], ["ceph", "images"])
        self.assertEqual(row["diskGiBByStorage"], {"ceph": 40})
        change["after_unknown"]["cdrom"] = [{"file_id": True}]
        self.reject(plan)

    def test_updates_project_final_demand_and_all_managed_vms_must_be_accounted_for(self):
        self.delta["actions"] = ["update"]
        self.delta["before"]["memory"][0]["dedicated"] = 1024
        self.assertEqual(planned_workloads(self.plan)[0]["memoryMiB"], 4096)
        other = self.root["child_modules"][1]["resources"][0]["values"]
        after = self.plan["resource_changes"][1]["change"]["after"]
        for duplicate in ({"vm_id": 301}, {"name": "SITE-APP-1"}):
            with patch.dict(other, duplicate), patch.dict(after, duplicate), \
                    patch.dict(self.plan["variables"]["vm_instances"]["value"]["app-2"], duplicate):
                self.reject()
        self.root["child_modules"].append({"address": "module.extra", "child_modules": [
            {"address": "module.extra.module.hidden", "resources": [dict(self.vm, address="extra")] }]})
        self.reject()

    def test_unknown_demand_at_any_level_refuses_the_whole_plan(self):
        for mask in (True, {"name": True}, {"node_name": True}, {"vm_id": True}, {"template": True},
                     {"cpu": True}, {"cpu": [{"cores": True}]}, {"cpu": [{"sockets": True}]},
                     {"memory": [{"dedicated": True}]}, {"disk": [{}, {}, {"size": True}]},
                     {"disk": [{"interface": True}, {}, {}]}, {"disk": [{}, {"datastore_id": True}, {}]},
                     {"disk": [{}, {}]}, {"network_device": [{}, {"vlan_id": True}]},
                     {"network_device": [{"bridge": True}, {}]}, {"initialization": [{"datastore_id": True}]},
                     {"tpm_state": True}, {"efi_disk": [True]}, {"cdrom": True}):
            with self.subTest(mask=mask), patch.dict(self.delta, after_unknown=mask):
                self.reject()

    def test_reject_invalid_values_even_when_both_projections_agree(self):
        for update in ({"cpu": [{"cores": True, "sockets": 1}]}, {"cpu": [{"cores": 2}]},
                       {"cpu": [{"cores": 2, "sockets": 0}]}, {"memory": [{"dedicated": 0}]},
                       {"memory": [{"dedicated": 512, "floating": 512}]}, {"disk": []},
                       {"disk": [{"interface": "scsi0", "datastore_id": "local", "size": 1.5}]},
                       {"disk": self.vm["values"]["disk"][:1] * 2}, {"network_device": []},
                       {"network_device": [dict(self.vm["values"]["network_device"][0], vlan_id=4095)]},
                       {"efi_disk": [{"datastore_id": None}]}, {"vm_id": False}, {"node_name": None},
                       {"name": ""}, {"template": True}):
            with self.subTest(fields=list(update)), patch.dict(self.vm["values"], update), \
                    patch.dict(self.delta["after"], update):
                self.reject()

    def test_resource_and_change_sets_must_cover_the_exact_root(self):
        inputs = self.plan["variables"]["vm_instances"]["value"]
        for obj, change in (
                (self.plan, {"errored": True}), (self.plan, {"complete": False}),
                (self.plan, {"deferred_changes": [{}]}), (self.plan, {"resource_changes": [self.change]}),
                (self.plan["variables"]["lxc_instances"], {"value": {"container": {}}}),
                (self.plan, {"resource_changes": self.plan["resource_changes"] + [self.change]}),
                (self.plan["variables"], {"nodes": {"value": {}}}), (inputs, {"other": {"vm_id": 500}}),
                (inputs["app-1"], {"vm_id": 302}), (self.vm, {"provider_name": "other"}),
                (self.root, {"child_modules": self.root["child_modules"] * 2}),
                (self.root["child_modules"][0], {"address": "module.other"}),
                (self.change, {"address": "unrelated-secret"}), (self.change, {"previous_address": "old"}),
                (self.change, {"deposed": "object"}), (self.delta, {"importing": {"id": "301"}}),
                (self.delta, {"actions": ["delete", "create"]}), (self.delta, {"actions": ["delete"]}),
                (self.delta["before"], {"name": "changed"}), (self.delta["after"], {"node_name": "different"}),
                (self.delta["after"], {"cpu": [{"cores": 4, "sockets": 1}]})):
            with self.subTest(fields=list(change)), patch.dict(obj, change):
                self.reject()
        self.root["resources"].append({"address": "unexpected", "mode": "managed",
                                       "type": "proxmox_virtual_environment_container", "name": "other"})
        self.reject()

    def test_conflicting_talos_role_membership_or_output(self):
        plan = talos_plan()
        outputs = plan["planned_values"]["outputs"]["nodes"]["value"]
        vm = plan["planned_values"]["root_module"]["resources"][0]
        delta = plan["resource_changes"][0]["change"]
        key = vm["index"]
        for obj, change in ((vm, {"index": "unexpected"}), (outputs[key], {"role": "worker"}),
                            (outputs[key], {"vm_id": 699}), (outputs[key], {"node_name": "other"}),
                            (outputs, {"extra": outputs[key]}), (delta, {"after_unknown": {"tags": True}}),
                            (plan["variables"]["nodes"]["value"][key], {"node_name": "other"}),
                            (delta, {"after_unknown": {"tags": [False, False, False, True]}}),
                            (plan, {"output_changes": {"nodes": {"after": outputs,
                                                                 "after_unknown": {key: {"role": True}}}}}),
                            (plan, {"output_changes": {"nodes": {"after": {}}}})):
            with self.subTest(fields=list(change)), patch.dict(obj, change):
                self.reject(plan)
        for tags in (["tier-1", "talos", "controlplane"], ["tier-0", "talos", "worker", "controlplane"]):
            with patch.dict(vm["values"], tags=tags), patch.dict(delta["after"], tags=tags):
                self.reject(plan)
