"""Disposable cache plans and independent Proxmox and guest observations. No provider access."""

from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_cache_readback as gate


def initialized_site(root, keys=None):
    """Keep the real cache root, resolver and VM module contracts with disposable base inputs."""
    for path in ("terraform/deployments/cache/main.tf", "terraform/deployments/cache/variables.tf",
                 "terraform/modules/vm/main.tf", "terraform/deployments/cache/terraform.tfvars.example",
                 "terraform/modules/environment_guests/main.tf", "terraform/modules/environment_guests/outputs.tf",
                 "terraform/modules/environment_guests/template-catalog.tf",
                 "ansible/inventory/hosts.yml.example", "ansible/group_vars/cache.yml.example"):
        destination = root / path.removesuffix(".example")
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(gate.binding.ROOT / "tier-2" / path, destination)
    (root / "terraform/common.tfvars").write_text(
        'network_zones = { external_edge = { bridge = "vmbr9", vlan_id = 320, '
        'cidr_ipv4 = "192.0.2.0/24", gateway_ipv4 = "192.0.2.1" } }\n')
    (root / "ansible/group_vars/all.yml").write_text("platform_hostname_prefix: site\n")
    cache = root / "ansible/group_vars/cache.yml"
    values = yaml.safe_load(cache.read_text())
    values.update(platform_host_ips={"cache-1": "192.0.2.11", "cache-2": "192.0.2.12"},
                  cache_proxy_vip_cidr="192.0.2.20/24")
    if keys is not None:
        inventory = root / "ansible/inventory/hosts.yml"
        tree = yaml.safe_load(inventory.read_text())
        tree["all"]["children"]["cache"]["hosts"] = {key: {} for key in keys}
        inventory.write_text(yaml.safe_dump(tree))
        values["platform_host_ips"] = {key: f"192.0.2.{i + 11}" for i, key in enumerate(keys)}
        members = [f'  "{key}" = {{ vm_id = {2411 + i}, disk_size_gb = 30 }}' for i, key in enumerate(keys)]
        (root / "terraform/deployments/cache/terraform.tfvars").write_text(
            "vm_instances = {\n" + "\n".join(members) + "\n}\nlxc_instances = {}\n")
    cache.write_text(yaml.safe_dump(values))
    platform = root / "shared/config/platform.tfvars"
    platform.parent.mkdir(parents=True)
    shutil.copyfile(gate.binding.ROOT / "shared/config/platform.tfvars", platform)
    catalog = root / "shared/templates/proxmox-catalog.tfvars"
    catalog.parent.mkdir(parents=True)
    catalog.write_text('''default_linux_vm_template_id = 9101
proxmox_template_catalog = {
  "9101" = { title = "Linux", family = "redhat", node_name = "template-host", tpm_state_present = false }
}
''')
    return ["--tier-root", str(root), "--shared-inputs", str(platform)]


def fixture(count=2):
    now = datetime.now(timezone.utc)
    expected, inputs, modules, changes = {}, {}, [], []
    observation = {"observedAt": (now - timedelta(seconds=1)).isoformat(), "planSHA256": "plan",
                   "bindingSHA256": "binding", "proxmox": [], "guests": []}
    for i in range(1, count + 1):
        key, vmid, name = f"cache-{i}", 2410 + i, f"site-cache-{i}"
        ip, vip, gateway = f"192.0.2.{i + 10}", "192.0.2.20/24", "192.0.2.1"
        mac, cidr, node = f"02:00:00:00:00:0{i}", ip + "/24", f"node-{i}"
        inputs[key] = {"vm_id": vmid, "network_zone_key": "external_edge"}
        expected[key] = {**inputs[key], "name": name, "bridge": "vmbr9", "vlan_id": 320, "nic_firewall": True,
                         "template_vm_id": 9101, "template_node_name": "template-host", "full_clone": True,
                         "ip": ip, "ipv4_address": cidr, "ipv4_gateway": gateway, "sdn_lookup": False,
                         "cache_proxy_vip_cidr": vip, "cache_proxy_port": 3128, "cache_keepalived_enabled": True}
        module = f'module.vms["{key}"]'
        resource = {"address": module + ".proxmox_virtual_environment_vm.this", "name": "this",
                    "type": gate.VM, "provider_name": gate.PROVIDER, "mode": "managed"}
        values = {"vm_id": vmid, "name": name, "node_name": node, "started": True, "template": False,
                  "clone": [{"vm_id": 9101, "node_name": "template-host", "full": True}],
                  "network_device": [{"bridge": "vmbr9", "vlan_id": 320, "firewall": True, "model": "virtio"}],
                  "initialization": [{"ip_config": [{"ipv4": [{"address": cidr, "gateway": gateway}]}]}]}
        modules.append({"address": module, "resources": [{**resource, "values": values}]})
        changes.append({**resource, "change": {"actions": ["create"], "after": deepcopy(values),
                                                "after_unknown": {"network_device": [{"mac_address": True}]}}})
        observation["proxmox"].append({"vmid": vmid, "name": name, "node": node, "template": False,
                                       "type": "qemu", "status": "running", "ipconfig0": f"ip={cidr},gw={gateway}",
                                       "network": {"net0": f"virtio={mac},bridge=vmbr9,firewall=1,tag=320"}})
        observation["guests"].append({"inventoryName": key, "device": "ens18", "mac": mac,
                                      "ipv4": [cidr, vip] if i == 1 else [cidr],
                                      "defaultRoutes": [{"dev": "ens18", "gateway": gateway}],
                                      "squid": "active", "keepalived": "active", "squidPort": 3128})
    if count > 1:
        observation["hosts"] = [{"nodeName": f"node-{i}", "physicalHostId": f"asset-{i}"}
                                for i in range(1, count + 1)]
        enrollment = [{"sid": f"vm:{2410 + i}", "node": f"node-{i}", "state": "started", "status": "started"}
                      for i in range(1, count + 1)]
        observation["ha"] = {
            "observedAt": observation["observedAt"], "quorate": True, "crm": "active", "fencing": "armed",
            "resources": enrollment,
            "rules": [{"rule": "cache-separate", "type": "resource-affinity", "affinity": "negative",
                       "disable": False, "effective": True, "resources": [row["sid"] for row in enrollment]}],
        }
    plan = {"format_version": "1.2", "complete": True, "errored": False,
            "timestamp": (now - timedelta(minutes=5)).isoformat(), "resource_changes": changes,
            "planned_values": {"root_module": {"child_modules": modules}},
            "variables": {"vm_instances": {"value": inputs}, "lxc_instances": {"value": {}},
                          "default_linux_vm_template_id": {"value": 9101}}}
    return expected, plan, observation


class CacheReadback(unittest.TestCase):
    def setUp(self):
        self.expected, self.plan, self.receipt = fixture()
        self.modules = self.plan["planned_values"]["root_module"]["child_modules"]
        self.first = self.modules[0]["resources"][0]["values"]
        self.change = self.plan["resource_changes"][0]["change"]
        self.vm = self.receipt["proxmox"][0]
        self.guest = self.receipt["guests"][0]

    def check(self):
        return gate.check_plan(self.plan, self.expected)

    def capture(self):
        program = gate.binding.ROOT / "scripts/skyview/cache_plan.jq"
        return subprocess.run(["jq", "-e", "-f", str(program)], input=json.dumps(self.plan),
                              text=True, capture_output=True, check=True).stdout

    def observe(self):
        guests, _ = self.check()
        return gate.check_observation(self.receipt, guests, "plan", "binding",
                                      gate.timestamp(self.plan["timestamp"]), 120)

    def test_tier_zero_rule_in_guide_covers_the_tier_two_starter(self):
        root = gate.binding.ROOT
        guide = (root / "docs/deployment/stage-01-software-intake/README.md").read_text()
        block, = re.findall(r"^```yaml\n(proxmox_ha_resources:.*?)^```", guide, re.M | re.S)
        desired = yaml.safe_load(block)
        guests = gate.binding.read_hcl(root / "tier-2/terraform/deployments/cache/terraform.tfvars.example")
        resources = desired["proxmox_ha_resources"]
        self.assertEqual({key: entry["vmid"] for key, entry in resources.items()},
                         {key: vm["vm_id"] for key, vm in guests["vm_instances"].items()})
        self.assertTrue(all(entry["hastate"] == "started" for entry in resources.values()))
        rule, = desired["proxmox_ha_rules"].values()
        self.assertEqual(rule["type"], "resource-affinity")
        self.assertEqual(rule["affinity"], "negative")
        self.assertIs(rule["disable"], False)
        self.assertCountEqual(rule["resources"], resources.keys())

    def test_explicit_single_and_three_member_selections_through_plan_and_observation(self):
        for count, mode in ((1, "single"), (3, "redundant")):
            with (self.subTest(count=count), tempfile.TemporaryDirectory() as work,
                  patch.object(gate, "current_model_sources", return_value={"example.sysml": "fixture"}),
                  patch.object(gate.binding, "assess_networks") as native):
                root = Path(work)
                keys = [f"cache-{i + 1}" for i in range(count)]
                _, self.plan, observed = fixture(count)
                plan = root / "plan.json"
                plan.write_text(self.capture())
                args = initialized_site(root, keys) + ["--terraform-plan", str(plan)]
                # Even a self-consistent alternative is outside the default reference.
                with redirect_stdout(io.StringIO()):
                    self.assertEqual(gate.main(args), 1)
                wrong = "redundant" if mode == "single" else "single"
                with redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(gate.main([*args, "--cache-keys", *keys, "--cache-mode", wrong]), 1)
                self.assertEqual(json.loads(output.getvalue())["binding"]["reason"], "invalid-cache-selection")
                native.assert_not_called()
                args.extend(["--cache-keys", *keys, "--cache-mode", mode])
                with redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(gate.main(args), 0, output.getvalue())
                report = json.loads(output.getvalue())
                self.assertEqual(report["binding"]["memberCount"], count)
                self.assertEqual(report["binding"]["requireVmRedundancy"], count > 1)
                self.assertFalse(report["binding"]["referenceExample"])
                self.assertEqual(report["plan"]["creations"], count)
                native.assert_called_once_with({"cache": "external_edge"}, gate.binding.cache_selection(keys, mode),
                                               reference_vnets=None)
                observed.update(planSHA256=report["plan"]["planSHA256"],
                                bindingSHA256=report["binding"]["bindingSHA256"])
                readback = root / "observed.json"
                args.extend(["--observation", str(readback), "--max-observation-age", "120"])
                readback.write_text(json.dumps(observed))
                with redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(gate.main(args), 0, output.getvalue())
                summary = json.loads(output.getvalue())["observation"]
                self.assertEqual((summary["runningGuests"], summary["vipOwners"]), (count, 1))
                self.assertEqual(summary["separation"], "observed" if count > 1 else "not-applicable")
                observed["guests"].pop()
                readback.write_text(json.dumps(observed))
                with redirect_stdout(io.StringIO()) as output:
                    self.assertEqual(gate.main(args), 1)
                self.assertEqual(json.loads(output.getvalue())["observation"]["reason"],
                                 "observation-population-mismatch")

    def test_plan_rejects_wrong_keys_duplicate_identities_and_inconsistent_listeners(self):
        expected, plan, _ = fixture(3)
        reviewed = gate.binding.cache_selection(["cache-1", "cache-2", "cache-3"])
        for wrong in (None, gate.binding.cache_selection(["cache-1", "cache-2", "cache-5"])):
            with self.assertRaisesRegex(gate.Rejected, "unexpected-cache-population"):
                gate.check_plan(plan, expected, wrong)
        for field in ("name", "vm_id", "ip"):
            with patch.dict(expected["cache-3"], {field: expected["cache-1"][field]}), \
                    self.assertRaisesRegex(gate.Rejected, "duplicate-cache-identity"):
                gate.check_plan(plan, expected, reviewed)
        with patch.dict(expected["cache-3"], cache_proxy_vip_cidr="192.0.2.50/32"), \
                self.assertRaisesRegex(gate.Rejected, "inconsistent-cache-listener"):
            gate.check_plan(plan, expected, reviewed)

    def test_create_update_and_noop_consider_all_resources(self):
        for action, count in (("create", "creations"), ("update", "updates"), ("no-op", "unchanged")):
            self.change["actions"] = [action]
            guests, actions = self.check()
            self.assertEqual(len(guests), 2)
            self.assertEqual(actions[count], 2 if action == "create" else 1)
        self.assertEqual(self.observe(), {"runningGuests": 2, "vipOwners": 1, "differentNodeFromPlan": 0,
                                          "separation": "observed"})

    def test_every_member_requires_a_known_full_clone_of_the_selected_template(self):
        for count in (1, 2, 3):
            expected, self.plan, _ = fixture(count)
            keys = [f"cache-{i + 1}" for i in range(count)]
            selection = gate.binding.cache_selection(keys, "single" if count == 1 else "redundant")
            vm = self.plan["variables"]["vm_instances"]["value"][keys[-1]]
            change = self.plan["resource_changes"][-1]["change"]
            module = self.plan["planned_values"]["root_module"]["child_modules"][-1]
            final = module["resources"][0]["values"]
            # A tag alias has no effect on the clone source.
            vm.update(template_vm_id=9102, template_catalog_id=9999, full_clone=True)
            expected[keys[-1]]["template_vm_id"] = 9102
            for block in (final, change["after"]):
                block["clone"][0]["vm_id"] = 9102
            gate.check_plan(json.loads(self.capture()), expected, selection)
            for block, edit in (
                (vm, {"full_clone": False}), (vm, {"template_vm_id": 9101}),
                (final, {"clone": []}), (final["clone"][0], {"full": False}),
                (final["clone"][0], {"vm_id": 9101}), (final["clone"][0], {"node_name": "other"}),
                (change["after"]["clone"][0], {"full": None}), (change["after"]["clone"][0], {"vm_id": 9101}),
                (change, {"after_unknown": {"clone": True}}),
                (change, {"after_unknown": {"clone": [{"full": True}]}}),
                (change, {"after_unknown": {"clone": [{"vm_id": True}]}}),
                (change, {"after_unknown": {"clone": [{"node_name": True}]}}),
            ):
                with self.subTest(count=count, edit=edit), patch.dict(block, edit), self.assertRaises(gate.Rejected):
                    gate.check_plan(json.loads(self.capture()), expected, selection)

    def test_rotation_retains_old_full_clones_but_creation_uses_current_source(self):
        expected, self.plan, _ = fixture(3)
        selection = gate.binding.cache_selection(list(expected))
        modules = self.plan["planned_values"]["root_module"]["child_modules"]
        changes = self.plan["resource_changes"]
        for i, action in enumerate(("no-op", "update")):
            change = changes[i]["change"]
            values = modules[i]["resources"][0]["values"]
            change.update(actions=[action], after_unknown={}, before=deepcopy(values))
            for block in (values, change["before"], change["after"]):
                block["clone"][0].update(vm_id=9000 + i, node_name="previous-host")
            change["before"]["clone"][0]["description"] = "SENTINEL"
            change["before"]["initialization"] = [{"user_account": [{"password": "SENTINEL"}]}]
        capture = self.capture()
        self.assertNotIn("SENTINEL", capture)
        _, counts = gate.check_plan(json.loads(capture), expected, selection)
        self.assertEqual(counts, {"creations": 1, "updates": 1, "unchanged": 1, "priorSourceMembers": 2})
        # A spurious prior record cannot authorize this new VM to use an old source.
        third = changes[2]["change"]
        for block in (third["after"], modules[2]["resources"][0]["values"]):
            block["clone"][0].update(vm_id=9000, node_name="previous-host")
        third["before"] = deepcopy(third["after"])
        with self.assertRaises(gate.Rejected):
            gate.check_plan(json.loads(self.capture()), expected, selection)

    def test_rotation_needs_matching_prior_identity_and_complete_known_clone(self):
        self.change.update(actions=["no-op"], after_unknown={})
        for block in (self.first, self.change["after"]):
            block["clone"][0].update(vm_id=9000, node_name="previous-host")
        with self.assertRaises(gate.Rejected):
            self.check()
        before = self.change["before"] = deepcopy(self.first)
        clone = before["clone"][0]
        self.assertEqual(self.check()[1]["priorSourceMembers"], 1)
        for block, edit in (
            (before, {"vm_id": 2412}), (before, {"name": "other"}), (before, {"template": True}),
            (before, {"clone": []}), (clone, {"vm_id": 9101}), (clone, {"node_name": "other"}),
            (clone, {"full": False}), (self.first["clone"][0], {"vm_id": 9101}),
            (self.change["after"]["clone"][0], {"node_name": "other"}),
            (self.change, {"after_unknown": {"clone": [{"vm_id": True}]}}),
            (self.change, {"actions": ["delete", "create"]}), (self.change, {"importing": {"id": "SENTINEL"}}),
        ):
            with self.subTest(edit=edit), patch.dict(block, edit), self.assertRaises(gate.Rejected):
                gate.check_plan(json.loads(self.capture()), self.expected)
        for edit in ({"node_name": None}, {"node_name": ""}, {"vm_id": 2412}, {"vm_id": 0},
                     {"vm_id": 9101}, {"full": False}):
            with (self.subTest(edit=edit), patch.dict(clone, edit), patch.dict(self.first["clone"][0], edit),
                  patch.dict(self.change["after"]["clone"][0], edit), self.assertRaises(gate.Rejected)):
                self.check()

    def test_the_plan_cannot_substitute_linked_defaults_or_another_source(self):
        variables = self.plan["variables"]
        for change in ({"default_linux_vm_template_id": {"value": 9102}},
                       {"default_linux_vm_template_id": {"value": None}},
                       {"cache_vm_defaults": {"value": {"full_clone": False}}}):
            with patch.dict(variables, change), self.assertRaises(gate.Rejected):
                gate.check_plan(json.loads(self.capture()), self.expected)

    def test_plan_rejects_colocation_across_the_whole_selection(self):
        for count in (2, 3):
            expected, plan, _ = fixture(count)
            selection = gate.binding.cache_selection(list(expected))
            last = plan["planned_values"]["root_module"]["child_modules"][-1]["resources"][0]["values"]
            change = plan["resource_changes"][-1]["change"]
            last["node_name"] = change["after"]["node_name"] = "NODE-1"
            for action in ("create", "update", "no-op"):
                change["actions"] = [action]
                with self.subTest(count=count, action=action), self.assertRaisesRegex(gate.Rejected, "planned-cache"):
                    gate.check_plan(plan, expected, selection)

    def test_host_map_requires_distinct_physical_identities_and_current_nodes(self):
        hosts = self.receipt["hosts"]
        for bad in (None, hosts[:1], hosts + [hosts[0]], [hosts[0], hosts[0]]):
            with patch.dict(self.receipt, hosts=bad), self.assertRaises(gate.Rejected):
                self.observe()
        for edit in ({"nodeName": "NODE-2"}, {"physicalHostId": "ASSET-2"},
                     {"nodeName": "elsewhere"}, {"physicalHostId": ""}):
            with self.subTest(edit=edit), patch.dict(hosts[0], edit), self.assertRaises(gate.Rejected):
                self.observe()
        self.vm["node"] = self.receipt["ha"]["resources"][0]["node"] = "node-2"
        with self.assertRaisesRegex(gate.Rejected, "observed-cache-hosts"):
            self.observe()

    def test_ha_controller_and_enrollment_must_be_current_and_active(self):
        ha = self.receipt["ha"]
        resources = ha["resources"]
        stale = (datetime.now(timezone.utc) - timedelta(minutes=3)).isoformat()
        future = (datetime.now(timezone.utc) + timedelta(minutes=1)).isoformat()
        for field, value in (("quorate", 1), ("crm", "standby"), ("fencing", "disarmed"),
                             ("observedAt", stale), ("observedAt", future), ("observedAt", None),
                             ("resources", resources[:1]), ("resources", resources + [resources[0]])):
            with self.subTest(field=field), patch.dict(ha, {field: value}), self.assertRaises(gate.Rejected):
                self.observe()
        for edit in ({"sid": "ct:2411"}, {"sid": "vm:2412"}, {"state": "ignored"},
                     {"status": "migrate"}, {"node": "elsewhere"}):
            with self.subTest(edit=edit), patch.dict(resources[0], edit), self.assertRaises(gate.Rejected):
                self.observe()

    def test_exact_effective_negative_rule_is_required(self):
        ha = self.receipt["ha"]
        rule, = ha["rules"]
        for bad in ([], [rule, rule], [rule, dict(rule, affinity="positive")]):
            with patch.dict(ha, rules=bad), self.assertRaisesRegex(gate.Rejected, "one-cache-affinity"):
                self.observe()
        for edit in ({"rule": ""}, {"type": "node-affinity"}, {"disable": True}, {"disable": 0},
                     {"effective": False}, {"affinity": "positive"}, {"resources": ["vm:2411"]},
                     {"resources": ["vm:2411", "vm:2411"]}, {"resources": ["vm:2411", "vm:9999"]},
                     {"resources": ["vm:2411", "vm:2412", "vm:2411"]}):
            with self.subTest(edit=edit), patch.dict(rule, edit), self.assertRaises(gate.Rejected):
                self.observe()

    def test_migration_reports_change_and_ownership_can_transfer(self):
        self.vm["node"] = "elsewhere"
        self.receipt["hosts"][0] = {"nodeName": "elsewhere", "physicalHostId": "asset-3"}
        self.receipt["ha"]["resources"][0]["node"] = "elsewhere"
        self.receipt["ha"]["resources"].reverse()
        self.receipt["ha"]["rules"][0]["resources"].reverse()
        self.receipt["guests"][1]["ipv4"].append(self.guest["ipv4"].pop())
        self.receipt["proxmox"].reverse()
        self.assertEqual(self.observe()["differentNodeFromPlan"], 1)

    def test_vip_prefix_is_selected_by_keepalived(self):
        for guest in self.expected.values():
            guest["cache_proxy_vip_cidr"] = "192.0.2.20/32"
        with self.assertRaisesRegex(gate.Rejected, "guest-address-mismatch"):
            self.observe()
        self.guest["ipv4"][1] = "192.0.2.20/32"
        self.assertEqual(self.observe()["vipOwners"], 1)

    def test_known_planned_mac_must_reach_provider(self):
        self.change["after_unknown"] = {}
        self.first["network_device"][0]["mac_address"] = self.guest["mac"]
        with self.assertRaisesRegex(gate.Rejected, "inconsistent-planned"):
            self.check()
        self.change["after"]["network_device"][0]["mac_address"] = self.guest["mac"]
        self.plan = json.loads(self.capture())
        self.assertEqual(self.observe()["runningGuests"], 2)
        self.vm["network"]["net0"] = self.vm["network"]["net0"].replace(self.guest["mac"], "02:00:00:00:00:09")
        self.guest["mac"] = "02:00:00:00:00:09"
        with self.assertRaisesRegex(gate.Rejected, "provider-planned-mac"):
            self.observe()

    def select_prepared_vnet(self):
        for guest in self.expected.values():
            guest.update(bridge="edge", vlan_id=None)
        for module, row, vm in zip(self.modules, self.plan["resource_changes"], self.receipt["proxmox"]):
            for values in (module["resources"][0]["values"], row["change"]["after"]):
                values["network_device"][0].update(bridge="edge", vlan_id=0)
            vm["network"]["net0"] = vm["network"]["net0"].replace("vmbr9", "edge").replace(",tag=320", "")

    def test_prepared_vnet_with_explicit_addresses_needs_no_lookup_or_guest_tag(self):
        self.select_prepared_vnet()
        with patch.object(self, "plan", json.loads(self.capture())):
            self.assertEqual(self.observe()["vipOwners"], 1)
        nic = self.vm["network"]["net0"]
        for invalid in (nic + ",tag=320", nic.replace("bridge=edge", "bridge=build")):
            with self.subTest(nic=invalid), patch.dict(self.vm["network"], net0=invalid), self.assertRaises(gate.Rejected):
                self.observe()
        for row in (self.first, self.change["after"]):
            row["network_device"][0]["vlan_id"] = 320
        with self.assertRaises(gate.Rejected):
            self.check()

    def test_sdn_lookup_must_resolve_the_same_vnet_and_static_subnet(self):
        self.select_prepared_vnet()
        for guest in self.expected.values():
            guest.update(sdn_lookup=True, ipv4_address=None, ipv4_gateway=None)
        with self.assertRaisesRegex(gate.Rejected, "missing-sdn-lookup"):
            self.check()
        lookup = {"query": {"vnet": "edge"}, "result": {"cidr_ipv4": "192.0.2.0/24", "gateway_ipv4": "192.0.2.1"}}
        self.modules.append({"address": "module.environment", "resources": [
            {"mode": "data", "type": "external", "name": "sdn_network", "values": lookup,
             "address": 'module.environment.data.external.sdn_network["external_edge"]'}]})
        with patch.object(self, "plan", json.loads(self.capture())):
            self.assertEqual(self.observe()["vipOwners"], 1)
        lookup["result"]["cidr_ipv4"] = "198.51.100.0/24"
        with self.assertRaisesRegex(gate.Rejected, "invalid-member"):
            self.check()

    def test_incomplete_plan_and_unresolved_values(self):
        for field, value in (("complete", False), ("errored", True), ("deferred_changes", [{}])):
            with self.subTest(field=field), patch.dict(self.plan, {field: value}), self.assertRaises(gate.Rejected):
                self.check()
        for mask in (True, {"name": True}, {"network_device": [{"vlan_id": True}]},
                     {"initialization": [{"ip_config": [{"ipv4": [{"gateway": True}]}]}]}):
            self.change["after_unknown"] = mask
            with self.assertRaisesRegex(gate.Rejected, "unknown-planned"):
                self.check()

    def test_missing_extra_and_destructive_resources(self):
        for actions in (["delete"], ["delete", "create"], ["create", "delete"]):
            self.change["actions"] = actions
            with self.assertRaisesRegex(gate.Rejected, "needs-review"):
                self.check()
        self.change["actions"] = ["no-op"]
        second = self.modules.pop()
        with self.assertRaisesRegex(gate.Rejected, "missing-or-extra"):
            self.check()
        self.modules.extend([second, second])
        with self.assertRaisesRegex(gate.Rejected, "missing-or-extra"):
            self.check()

    def test_bpg_untagged_and_nullable_disconnect_are_shared_with_handoff(self):
        self.expected["cache-1"]["vlan_id"] = None
        for row in (self.first, self.change["after"]):
            row["network_device"][0].update(vlan_id=0, disconnected=None)
        self.check()
        for change in ({"vlan_id": False}, {"vlan_id": 321}, {"disconnected": True}):
            with patch.dict(self.first["network_device"][0], change), self.assertRaises(gate.Rejected):
                self.check()

    def test_provider_plan_and_effective_inputs_must_match(self):
        inputs = self.plan["variables"]["vm_instances"]["value"]["cache-1"]
        for row, edit in ((inputs, {"network_zone_key": "other"}), (self.first, {"vm_id": 2412}),
                          (self.first, {"name": "cache-1"}), (self.first["network_device"][0], {"firewall": False}),
                          (self.change["after"]["network_device"][0], {"bridge": "other"}),
                          (self.first["initialization"][0]["ip_config"][0]["ipv4"][0], {"address": "192.0.2.11/25"}),
                          (self.expected["cache-1"], {"ip": None}), (self.first, {"template": True})):
            with self.subTest(edit=edit), patch.dict(row, edit), self.assertRaises(gate.Rejected):
                self.check()

    def test_observation_must_be_current_and_bound(self):
        now = datetime.now(timezone.utc)
        for value in (now + timedelta(seconds=60), now - timedelta(seconds=125), now.replace(tzinfo=None)):
            with patch.dict(self.receipt, observedAt=value.isoformat()), self.assertRaises(gate.Rejected):
                self.observe()
        for field in ("planSHA256", "bindingSHA256"):
            with patch.dict(self.receipt, {field: "different"}), self.assertRaisesRegex(gate.Rejected, "mismatch"):
                self.observe()
        self.plan["timestamp"] = now.isoformat()
        with self.assertRaisesRegex(gate.Rejected, "window"):
            self.observe()

    def test_proxmox_identity_and_nic_drift(self):
        for edit in ({"node": ""}, {"vmid": 2412}, {"name": "other"}, {"template": True}, {"status": "stopped"},
                     {"ipconfig0": "ip=192.0.2.11/24,gw=192.0.2.2"}):
            with self.subTest(edit=edit), patch.dict(self.vm, edit), self.assertRaises(gate.Rejected):
                self.observe()
        original = self.vm["network"]["net0"]
        for actual in (original + ",link_down=1", original + ",tag=320", original.replace("320", "321"),
                       original.replace("vmbr9", "vmbr8"), original.replace("firewall=1", "firewall=0")):
            with patch.dict(self.vm["network"], net0=actual), self.assertRaises(gate.Rejected):
                self.observe()

    def test_guest_route_services_and_one_vip_owner(self):
        for edit in ({"mac": "02:00:00:00:00:02"}, {"device": "ens19"}, {"squid": "inactive"},
                     {"keepalived": "failed"}, {"squidPort": 80}, {"ipv4": ["192.0.2.11/24"]},
                     {"ipv4": ["192.0.2.11/25", "192.0.2.20/24"]},
                     {"defaultRoutes": [{"dev": "ens18", "gateway": "192.0.2.2"}]}):
            with self.subTest(edit=edit), patch.dict(self.guest, edit), self.assertRaises(gate.Rejected):
                self.observe()
        self.receipt["guests"][1]["ipv4"].append("192.0.2.20/24")
        with self.assertRaisesRegex(gate.Rejected, "one-vip"):
            self.observe()

    def test_cli_separates_verdicts_and_redacts_parse_errors(self):
        with (tempfile.TemporaryDirectory() as work, patch.object(gate.binding, "check", return_value=self.expected),
              patch.object(gate, "current_model_sources", return_value={"example.sysml": "fixture"})):
            plan, readback = Path(work) / "plan.json", Path(work) / "observation.json"
            args = ["--tier-root", work, "--shared-inputs", work, "--terraform-plan", str(plan)]

            def run(code):
                output = io.StringIO()
                with redirect_stdout(output), redirect_stderr(output):
                    self.assertEqual(gate.main(args), code)
                for private in ("192.0.2.", "site-cache", "SENTINEL", "vmbr9", "asset-1", "cache-separate"):
                    self.assertNotIn(private, output.getvalue())
                return json.loads(output.getvalue())

            self.plan["variables"]["password"] = {"value": "SENTINEL"}
            plan.write_text(json.dumps(self.plan))
            result = run(0)
            self.assertEqual(result["observation"]["status"], "not-checked")
            self.assertEqual(result["plan"]["priorSourceMembers"], 0)
            self.receipt.update(planSHA256=result["plan"]["planSHA256"],
                                bindingSHA256=result["binding"]["bindingSHA256"])
            readback.write_text(json.dumps(self.receipt))
            args += ["--observation", str(readback)]
            self.assertEqual(run(1)["observation"]["status"], "failed")
            args += ["--max-observation-age", "120"]
            self.assertEqual(run(0)["observation"]["status"], "passed")
            for key in ("ha", "hosts"):
                readback.write_text(json.dumps({k: v for k, v in self.receipt.items() if k != key}))
                self.assertEqual(run(1)["observation"]["status"], "failed")
            readback.write_text('{"SENTINEL": 1, "SENTINEL": 2}')
            self.assertEqual(run(1)["observation"]["reason"], "duplicate-field")
            plan.write_text("SENTINEL")
            self.assertEqual(run(1)["plan"]["status"], "failed")

    def test_initialized_inputs_and_capture_filter_reach_the_same_network(self):
        self.plan["variables"]["password"] = {"value": "SENTINEL"}
        self.plan["variables"]["proxmox_template_catalog"] = {"value": {"9101": {"title": "SENTINEL"}}}
        self.plan["variables"]["cache_vm_defaults"] = {"value": {"tags": ["SENTINEL"]}}
        self.first["clone"][0]["description"] = "SENTINEL"
        self.first["initialization"][0]["user_account"] = [{"password": "SENTINEL"}]
        self.change["before"] = {"description": "SENTINEL"}
        self.change["after"]["initialization"][0]["user_account"] = [{"keys": ["SENTINEL"]}]
        with tempfile.TemporaryDirectory() as work, patch.object(gate.binding, "assess_networks") as native:
            path = Path(work) / "sanitized.json"
            args = initialized_site(Path(work)) + ["--terraform-plan", str(path)]
            path.write_text(self.capture())
            self.assertNotIn("SENTINEL", path.read_text())
            output = io.StringIO()
            with redirect_stdout(output):
                self.assertEqual(gate.main(args), 0, output.getvalue())
            native.assert_called_once_with({"cache": "external_edge"}, gate.binding.cache_selection(),
                                           reference_vnets=None)
            self.change["after_unknown"] = {"initialization": [{"ip_config": [{"ipv4": [{"address": True}]}]}]}
            with self.assertRaisesRegex(gate.Rejected, "unknown-planned"):
                gate.check_plan(json.loads(self.capture()), self.expected)


if __name__ == "__main__":
    unittest.main()
