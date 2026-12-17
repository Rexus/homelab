from contextlib import redirect_stdout
import importlib.util
from io import StringIO
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/skyview/check_edge_disk_binding.py"
SPEC = importlib.util.spec_from_file_location("guest_iac_binding", SCRIPT)
BINDING = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BINDING)


class GuestIacBindingTests(unittest.TestCase):
    def fixture(self, name, contents):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / name
        path.write_text(contents, encoding="utf-8")
        return path

    def network_fixture(self, body):
        return self.fixture("network.tfvars", f"network_zones = {{ management = {{ {body} }} }}\n")

    def runner_vars(self, address):
        return self.fixture("runner.yml", f"platform_host_ips:\n  iac-1: {address}\n")

    def test_checked_in_starters_select_valid_disks_and_vnets_with_explicit_addresses(self):
        BINDING.check("edge")
        for profile, vnet in (("infrastructure-runner", "admin"), ("cache", "edge"), ("intake", "build")):
            with self.subTest(profile=profile):
                for guest in BINDING.check(profile).values():
                    self.assertEqual(guest["bridge"], vnet)
                    self.assertIsNone(guest["vlan_id"])
                    self.assertFalse(guest["sdn_lookup"])
                    self.assertIsNotNone(guest["ipv4_gateway"])
                    if profile == "infrastructure-runner":
                        self.assertTrue(guest["ipv4_address"].startswith("10.10.14."))

    def test_shared_tier_and_kubernetes_starters_use_prepared_vnets(self):
        shared = BINDING.read_hcl(ROOT / "shared/config/platform.tfvars")["shared_network_zones"]
        self.assertEqual(BINDING.prepared_vnet(shared["application"]), "app")
        for tier, cluster, other in (
            (0, "control", {"identity": "ident", "cryptography": "crypto"}),
            (1, "app", {"observability": "obs"}),
            (2, "lab", {}),
        ):
            terraform = ROOT / f"tier-{tier}/terraform"
            zones = BINDING.read_hcl(terraform / "common.tfvars.example")["network_zones"]
            for key, vnet in other.items():
                with self.subTest(tier=tier, key=key):
                    self.assertEqual(BINDING.prepared_vnet(zones[key]), vnet)
                    BINDING.network_settings(zones[key])
            nodes = BINDING.read_hcl(terraform / "deployments/kubernetes/terraform.tfvars.example")["nodes"]
            with self.subTest(tier=tier, cluster=cluster):
                self.assertEqual({BINDING.prepared_vnet(node) for node in nodes.values()}, {cluster})

    def test_prepared_vnet_forbids_an_extra_tag_even_without_address_lookup(self):
        with self.assertRaisesRegex(ValueError, "must omit the guest VLAN tag"):
            BINDING.prepared_vnet({"bridge": "admin", "vlan_id": 14, "sdn_lookup": False})

    def test_site_can_explicitly_choose_a_vlan_aware_bridge(self):
        network = self.network_fixture(
            'bridge = "vmbr0", vlan_id = 14, cidr_ipv4 = "192.0.2.0/24", gateway_ipv4 = "192.0.2.1"'
        )
        guests = BINDING.check("infrastructure-runner", network_inputs=network,
                               group_vars=self.runner_vars("192.0.2.100"))
        guest = guests["iac-1"]
        self.assertEqual((guest["bridge"], guest["vlan_id"], guest["sdn_lookup"]), ("vmbr0", 14, False))

    @classmethod
    def generate(cls):
        if not hasattr(cls, "pristine"):
            source = tempfile.TemporaryDirectory()
            cls.addClassCleanup(source.cleanup)
            subprocess.run([sys.executable, str(ROOT / "scripts/tier-repos/generate.py"), "--root", source.name,
                            "--prefix", "verify", "--repo", "shared", "--repo", "tier-0",
                            "--repo", "tier-1", "--repo", "tier-2"], check=True, capture_output=True, text=True)
            cls.pristine = Path(source.name) / "verify-iac"
        work = tempfile.TemporaryDirectory()
        cls.addClassCleanup(work.cleanup)
        return shutil.copytree(cls.pristine, Path(work.name) / "verify-iac")

    def initialize(self, tier, profile):
        environment = os.environ.copy()
        environment.pop("DEPLOYMENT_REPO_DIR", None)
        subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", profile],
                       cwd=tier, env=environment, check=True, capture_output=True, text=True)

    def select_templates(self, shared):
        catalog = shared.parent.parent / "templates/proxmox-catalog.tfvars"
        catalog.write_text('''default_linux_vm_template_id = 9101
proxmox_template_catalog = {
  "9101" = { title = "Linux A", family = "redhat", node_name = "source-a", tpm_state_present = false }
  "9102" = { title = "Linux B", family = "redhat", node_name = "source-b", tpm_state_present = false }
}
''')
        return catalog

    def test_selected_intake_vms_in_generated_examples_and_initialized_base_inputs(self):
        root = self.generate()
        shared = root / "verify-shared/config/platform.tfvars"
        for profile, group in (("cache", {"cache-1", "cache-2"}), ("intake", {"intake-1"})):
            with self.subTest(profile=profile):
                tier = root / f"verify-{BINDING.TIERS[profile]}"
                selected = BINDING.check(profile)
                self.assertEqual(set(selected), group)
                generated = dict(tier_root=tier, shared_inputs=shared)
                self.assertEqual(BINDING.check(profile, **generated), selected)
                with self.assertRaises(FileNotFoundError):
                    BINDING.check(profile, initialized=True, **generated)
                self.initialize(tier, profile)
                if profile == "cache":
                    with self.assertRaisesRegex(ValueError, "Linux template VMID"):
                        BINDING.check(profile, initialized=True, **generated)
                    self.select_templates(shared)
                    for guest in selected.values():
                        self.assertTrue(guest["full_clone"])
                        self.assertIsNone(guest["template_vm_id"])
                        guest.update(template_vm_id=9101, template_node_name="source-a")
                with redirect_stdout(StringIO()) as output:
                    self.assertEqual(BINDING.check(profile, initialized=True, **generated), selected)
                for guest in selected.values():
                    self.assertNotIn(guest["ip"], output.getvalue())
                # Check the generated consumer too, not the upstream VM module.
                vm = tier / "terraform/modules/vm/main.tf"
                vm.write_text(vm.read_text().replace("var.ipv4_gateway", "null"))
                with self.assertRaisesRegex(ValueError, "ipv4_gateway"):
                    BINDING.check(profile, initialized=True, **generated)

    def test_cache_clone_selection_rejects_linked_guests_and_uses_actual_template_metadata(self):
        root = self.generate()
        tier = root / "verify-tier-2"
        shared = root / "verify-shared/config/platform.tfvars"
        catalog = self.select_templates(shared)
        self.initialize(tier, "cache")
        generated = dict(tier_root=tier, shared_inputs=shared, initialized=True)
        starter = tier / "terraform/deployments/cache/terraform.tfvars"
        source = starter.read_text()
        for owner in ('"cache-1" = {', '"cache-2" = {', 'cache_vm_defaults = {'):
            with self.subTest(owner=owner):
                starter.write_text(source.replace(owner, owner + "\n    full_clone = false", 1))
                with self.assertRaisesRegex(ValueError, "clone"):
                    BINDING.check("cache", **generated)
        common = tier / "terraform/common.tfvars"
        common.write_text(common.read_text() + "\ndefault_linux_vm_template_id = 9102\n")
        pin = '  template_vm_id = 9101\n  template_catalog_id = 9102\n  full_clone = null'
        starter.write_text(source.replace('"cache-1" = {', '"cache-1" = {\n' + pin))
        selected = BINDING.check("cache", **generated)
        self.assertEqual([(selected[key]["template_vm_id"], selected[key]["template_node_name"])
                          for key in ("cache-1", "cache-2")], [(9101, "source-a"), (9102, "source-b")])
        self.assertTrue(all(guest["full_clone"] is True for guest in selected.values()))
        entries = catalog.read_text()
        for before, after in (("tpm_state_present = false", "tpm_state_present = true"),
                              ('"redhat"', '"talos"'), ('"9102"', '"9999"')):
            with self.subTest(after=after):
                catalog.write_text(entries.replace(before, after))
                with self.assertRaises(ValueError):
                    BINDING.check("cache", **generated)

    def test_cache_clone_rejects_disconnected_root_resolver_and_provider_fields(self):
        root = self.generate()
        tier = root / "verify-tier-2"
        shared = root / "verify-shared/config/platform.tfvars"
        for filename, original, broken in (
            ("deployments/cache/main.tf", "each.value.full_clone", "true"),
            ("deployments/cache/main.tf", "var.default_linux_vm_template_id", "9101"),
            ("modules/environment_guests/main.tf", "vm.full_clone", "true"),
            ("modules/environment_guests/template-catalog.tf", "vm.template_vm_id", "vm.template_catalog_id"),
            ("modules/vm/main.tf", "var.template_vm_id", "9101"),
            ("modules/vm/main.tf", "var.full_clone", "false"),
        ):
            with self.subTest(filename=filename, original=original):
                path = tier / "terraform" / filename
                contents = path.read_text()
                path.write_text(contents.replace(original, broken))
                try:
                    with self.assertRaises(ValueError):
                        BINDING.check("cache", tier_root=tier, shared_inputs=shared)
                finally:
                    path.write_text(contents)

    @unittest.skipUnless(os.environ.get("HOMELAB_TF_MIRROR") and shutil.which("terraform") and
                         shutil.which("ansible-playbook"), "Needs Terraform, Ansible and an offline provider mirror")
    def test_generated_guest_resolver_and_ansible_targets_with_local_tools(self):
        root = self.generate()
        shared = root / "verify-shared/config/platform.tfvars"
        catalog = self.select_templates(shared)
        for profile in BINDING.GROUPS:
            with self.subTest(profile=profile):
                tier = root / f"verify-{BINDING.TIERS[profile]}"
                self.initialize(tier, profile)
                if profile == "cache":
                    inputs = tier / "terraform/deployments/cache/terraform.tfvars"
                    inputs.write_text(inputs.read_text().replace(
                        '"cache-2" = {', '"cache-2" = {\n    template_vm_id = 9102\n    template_catalog_id = 9101'))
                guests = BINDING.check(profile, tier_root=tier, shared_inputs=shared, initialized=True)
                self.assertFalse(any(g["sdn_lookup"] for g in guests.values()))
                deployment = tier / "terraform/deployments" / profile
                # Use the generated root's own resolver and declarations. Omit all VM/LXC
                # modules and Proxmox configuration. The console computes planned
                # outputs with no managed resources, no SDN lookup and no apply.
                fixture = deployment.with_name("resolver-only")
                fixture.mkdir()
                shutil.copyfile(deployment / "variables.tf", fixture / "variables.tf")
                lock = (deployment / ".terraform.lock.hcl").read_text()
                external, = re.findall(r'(?ms)^provider "registry\.terraform\.io/hashicorp/external" \{.*?^}', lock)
                (fixture / ".terraform.lock.hcl").write_text(external + "\n")
                resolver, boundary, _ = (deployment / "main.tf").read_text().partition('module "vms"')
                self.assertTrue(boundary)
                (fixture / "main.tf").write_text(resolver)
                inventory = tier / "ansible/inventory/hosts.yml"
                paths = [str(tier / "ansible/group_vars" / f"{name}.yml")
                         for name in ("all", profile.replace("-", "_"))]
                args = ["terraform", f"-chdir={fixture}"]
                environment = {"PATH": os.environ["PATH"], "HOME": str(fixture), "CHECKPOINT_DISABLE": "1"}
                result = subprocess.run([*args, "init", "-backend=false", "-input=false", "-lockfile=readonly",
                                         f"-plugin-dir={os.environ['HOMELAB_TF_MIRROR']}"],
                                        env=environment, capture_output=True, text=True, timeout=60)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                result = subprocess.run([
                    *args, "console", "-plan", f"-var-file={shared}", f"-var-file={catalog}",
                    f"-var-file={tier}/terraform/common.tfvars",
                    f"-var-file={deployment}/terraform.tfvars", "-var=default_platform_node_name=test-host",
                    f"-var=ansible_inventory_path={inventory}",
                    f"-var=ansible_group_vars_paths={json.dumps(paths)}",
                ], input="jsonencode(module.environment.vm_instances)\n", env=environment,
                    capture_output=True, text=True, timeout=60)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                resolved = json.loads(json.loads(result.stdout))
                self.assertEqual(set(resolved), set(guests))
                for name, guest in guests.items():
                    for field in ("name", "vm_id", "network_zone_key", "bridge", "vlan_id", "nic_firewall",
                                  "disk_size_gb", "ipv4_address", "ipv4_gateway"):
                        self.assertEqual(resolved[name][field], guest[field], (name, field))
                    if profile == "cache":
                        for field in ("template_vm_id", "template_node_name", "full_clone"):
                            self.assertEqual(resolved[name][field], guest[field], (name, field))
                play = fixture / "verify.yml"
                play.write_text(yaml.safe_dump([{
                    "hosts": list(guests), "gather_facts": False, "vars": {"expected": guests},
                    "tasks": [{"ansible.builtin.assert": {"that": [
                        "ansible_host == expected[inventory_hostname].ip",
                        "platform_hostname == expected[inventory_hostname].name",
                    ]}}],
                }]))
                result = subprocess.run(["ansible-playbook", "-i", str(inventory), str(play),
                                         "-e", "@" + paths[0], "-e", "@" + paths[1]],
                                        env=dict(environment, ANSIBLE_CONFIG=str(tier / "ansible/ansible.cfg")),
                                        capture_output=True, text=True, timeout=60)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                for name in guests:
                    self.assertIn(f"ok: [{name}]", result.stdout)

    def test_tier_replaces_the_whole_shared_zone_and_uses_the_selected_prefix(self):
        shared = self.fixture("platform.tfvars", '''shared_network_zones = {
          delivery_edge = { bridge = "base", vlan_id = 100, cidr_ipv4 = "192.0.2.0/24", gateway_ipv4 = "192.0.2.1" }
        }''')
        setup = self.fixture("intake.yml", """platform_host_ips: {intake-1: 192.0.2.150}
platform_hostname_prefix: dev
platform_hostname_suffix: test
""")
        for contents, bridge, vlan, prefix in (
            ("network_zones = {}", "base", 100, 24),
            ('network_zones = { delivery_edge = { bridge = "tier", cidr_ipv4 = "192.0.2.128/25", '
             'gateway_ipv4 = "192.0.2.129" } }', "tier", None, 25),
        ):
            with self.subTest(bridge=bridge):
                guest = BINDING.check("intake", shared_inputs=shared, group_vars=setup,
                                      network_inputs=self.fixture("tier.tfvars", contents))["intake-1"]
                self.assertEqual(guest["name"], "dev-intake-test-1")
                self.assertEqual((guest["bridge"], guest["vlan_id"]), (bridge, vlan))
                self.assertEqual(guest["ipv4_address"], f"192.0.2.150/{prefix}")

    def test_selected_cache_pair_requires_a_shared_network_and_distinct_addresses(self):
        terraform = ROOT / "tier-2/terraform/deployments/cache/terraform.tfvars.example"
        split = self.fixture("split.tfvars", terraform.read_text().replace(
            '"cache-1" = {', '"cache-1" = {\n    network_zone_key = "application"', 1))
        with self.assertRaisesRegex(ValueError, "same network"):
            BINDING.check("cache", starter=split)
        path = ROOT / "tier-2/ansible/group_vars/cache.yml.example"
        setup = yaml.safe_load(path.read_text())
        ips = setup["platform_host_ips"]
        for changes, error in (
            ({"platform_host_ips": {**ips, "cache-2": ips["cache-1"]}}, "distinct static"),
            ({"cache_proxy_vip_cidr": ips["cache-1"] + "/32"}, "distinct from every"),
            ({"cache_proxy_vip_cidr": "192.0.2.5/24"}, "inside"),
            ({"cache_proxy_vip": ips["cache-1"]}, "differs from"),
            ({"cache_proxy_vip_cidr": ips["cache-1"]}, "explicit IPv4 prefix"),
            ({"cache_keepalived_enabled": False}, "advertise its VIP"),
            ({"cache_keepalived_priority_step": 0}, "distinct priority"),
            ({"cache_keepalived_priority_base": setup["cache_keepalived_priority_step"]}, "distinct priority"),
            ({"cache_keepalived_virtual_router_id": 256}, "virtual router ID"),
            ({"cache_keepalived_vip_cidr": "192.0.2.5/24"}, "differs from"),
            ({"cache_squid_http_port": setup["cache_proxy_port"] + 1}, "differs from"),
        ):
            with self.subTest(changes=changes), self.assertRaisesRegex(ValueError, error):
                BINDING.check("cache", group_vars=self.fixture("cache.yml", yaml.safe_dump({**setup, **changes})))

    def test_cache_selection_is_independent_of_the_deployment(self):
        baseline = BINDING.cache_selection()
        self.assertEqual(baseline.keys, {"cache-1", "cache-2"})
        self.assertTrue(baseline.reference and baseline.redundant)
        self.assertEqual(set(BINDING.cache_checks(baseline)),
                         {"cacheDeploymentAllowed", "cacheReferenceCount", "cacheReferenceRedundancy"})
        for keys, mode in (([], None), (None, "single"), (["cache-1"], None), (["cache-1"], "redundant"),
                           (["cache-1", "cache-1"], None), (["cache-1", "cache-2"], "single")):
            with self.subTest(keys=keys, mode=mode), self.assertRaises(ValueError):
                BINDING.cache_selection(keys, mode)
        for keys, mode in ((["cache-2"], "single"), (["cache-1", "cache-3"], "redundant"),
                           (["cache-1", "cache-2", "cache-4"], None)):
            with self.subTest(keys=keys):
                selection = BINDING.cache_selection(keys, mode)
                self.assertEqual(set(BINDING.cache_checks(selection)), {"cacheDeploymentAllowed"})
                with self.assertRaisesRegex(ValueError, "selected cache VMs"):
                    BINDING.check("cache", cache=selection)
        # Stable reviewed keys need not be sequential or end with a number.
        decoration = {"platform_hostname_prefix": "lab", "platform_hostname_suffix": "west"}
        self.assertEqual(BINDING.vm_name("proxy-a", decoration), "lab-proxy-a")
        self.assertEqual(BINDING.vm_name("cache-7", decoration), "lab-cache-west-7")

    def test_inventory_addresses_and_vm_ids_must_match_the_reviewed_keys(self):
        inventory = ROOT / "tier-2/ansible/inventory/hosts.yml.example"
        renamed = self.fixture("inventory.yml", inventory.read_text().replace("cache-2:", "cache-4:"))
        with self.assertRaisesRegex(ValueError, "inventory group"):
            BINDING.check("cache", inventory=renamed)
        group = ROOT / "tier-2/ansible/group_vars/cache.yml.example"
        renamed = self.fixture("cache.yml", group.read_text().replace("cache-2:", "cache-4:"))
        with self.assertRaisesRegex(ValueError, "setup addresses"):
            BINDING.check("cache", group_vars=renamed)
        starter = ROOT / "tier-2/terraform/deployments/cache/terraform.tfvars.example"
        members = BINDING.read_hcl(starter)["vm_instances"]
        duplicate = starter.read_text().replace(str(members["cache-2"]["vm_id"]), str(members["cache-1"]["vm_id"]))
        with self.assertRaisesRegex(ValueError, "VM IDs must be distinct"):
            BINDING.check("cache", starter=self.fixture("duplicated.tfvars", duplicate))

    @unittest.skipUnless(all(os.environ.get(key) for key in
                             ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER")),
                         "Requires the pinned native evaluator")
    def test_native_key_rejects_another_network_even_with_valid_guest_inputs(self):
        # Each new selector still has a coherent bridge, subnet, gateway and Ansible addresses.
        selections = {}
        for profile, key in (("infrastructure-runner", "management"), ("cache", "external_edge"),
                             ("intake", "delivery_edge")):
            terraform = ROOT / BINDING.TIERS[profile] / "terraform"
            starter = terraform / "deployments" / profile / "terraform.tfvars.example"
            network = terraform / "common.tfvars.example"
            guests = BINDING.check(
                profile, self.fixture("wrong.tfvars", starter.read_text().replace(key, "application")),
                self.fixture("matching.tfvars", network.read_text().replace(key, "application")))
            selections[profile] = next(iter(guests.values()))["network_zone_key"]
            self.assertEqual(selections[profile], "application")
        with tempfile.TemporaryDirectory() as work, patch.object(sys, "path", [str(SCRIPT.parent), *sys.path]), \
                patch.object(BINDING, "REPORTS", Path(work)):
            with self.assertRaisesRegex(ValueError, "Native guest network check failed"):
                BINDING.assess_networks(selections)
            report = json.loads((Path(work) / "guest-networks.json").read_bytes())
        for name in ("runnerNetworkKey", "vmAdministrationBinding", "cacheNetworkKey", "externalEdgeBinding",
                     "intakeNetworkKey", "deliveryEdgeBinding"):
            self.assertIs(report["summary"]["nativeOutcomes"][name], False, name)
        for name in BINDING.cache_checks(BINDING.cache_selection()):
            self.assertIs(report["summary"]["nativeOutcomes"][name], True, name)

    @unittest.skipUnless(all(os.environ.get(key) for key in
                             ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER")),
                         "Requires the pinned native evaluator")
    def test_native_provider_rejects_a_different_vnet_with_the_correct_key(self):
        keys = {"infrastructure-runner": "management", "cache": "external_edge", "intake": "delivery_edge"}
        wrong = {"infrastructure-runner": "control", "cache": "build", "intake": "edge"}
        with tempfile.TemporaryDirectory() as work, patch.object(sys, "path", [str(SCRIPT.parent), *sys.path]), \
                patch.object(BINDING, "REPORTS", Path(work)):
            with self.assertRaisesRegex(ValueError, "Native guest network check failed"):
                BINDING.assess_networks(keys, reference_vnets=wrong)
            report = json.loads((Path(work) / "guest-networks.json").read_bytes())
        outcomes = report["summary"]["nativeOutcomes"]
        self.assertEqual({name for name, result in outcomes.items() if not result},
                         {"vmAdministrationBinding", "externalEdgeBinding", "deliveryEdgeBinding"})

    def test_prepared_vnet_looks_up_addresses_without_a_guest_tag(self):
        network = self.network_fixture('bridge = "testvnet", sdn_lookup = true')
        BINDING.check("infrastructure-runner", network_inputs=network)

    def test_cache_can_inherit_the_root_zone_and_defer_sdn_addresses(self):
        source = ROOT / "tier-2/terraform/deployments/cache/terraform.tfvars.example"
        starter = self.fixture("cache.tfvars", source.read_text().replace(
            'default_vm_network_zone_key = "external_edge"', ""))
        network = self.fixture("tier.tfvars",
                               'network_zones = { external_edge = { bridge = "edge", sdn_lookup = true } }')
        guests = BINDING.check("cache", starter=starter, network_inputs=network)
        for guest in guests.values():
            self.assertTrue(guest["sdn_lookup"])
            self.assertIsNotNone(guest["ip"])
            for field in ("vlan_id", "ipv4_address", "ipv4_gateway"):
                self.assertIsNone(guest[field], field)

    def test_rejects_an_extra_guest_tag_when_using_sdn_lookup(self):
        network = self.network_fixture('bridge = "testvnet", sdn_lookup = true, vlan_id = 200')
        with self.assertRaisesRegex(ValueError, "must omit the guest VLAN tag"):
            BINDING.check("infrastructure-runner", network_inputs=network)

    def test_rejects_gateway_outside_the_configured_ipv4_subnet(self):
        network = self.network_fixture(
            'bridge = "vmbr9", vlan_id = 200, cidr_ipv4 = "192.0.2.0/24", gateway_ipv4 = "198.51.100.1"'
        )
        with self.assertRaisesRegex(ValueError, "gateway must be inside"):
            BINDING.check("infrastructure-runner", network_inputs=network)

    def test_runner_uses_group_address_and_selected_prefix(self):
        network = self.network_fixture(
            'bridge = "vmbr9", cidr_ipv4 = "192.0.2.128/25", gateway_ipv4 = "192.0.2.129"'
        )
        with redirect_stdout(StringIO()) as output:
            BINDING.check("infrastructure-runner", network_inputs=network, group_vars=self.runner_vars("192.0.2.150"))
        self.assertIn("Ansible target 192.0.2.150", output.getvalue())
        self.assertIn("expected guest address 192.0.2.150/25", output.getvalue())
        for invalid in ("192.0.2.50", "192.0.2.129", "192.0.2.128", "192.0.2.255"):
            with self.subTest(address=invalid), self.assertRaisesRegex(ValueError, "iac-1 address"):
                BINDING.check("infrastructure-runner", network_inputs=network, group_vars=self.runner_vars(invalid))

    def test_rejects_inventory_override_pointing_to_a_different_host(self):
        inventory = self.fixture("hosts.yml", """all:
  vars:
    ansible_host: "{{ platform_host_ips[inventory_hostname] }}"
  children:
    infrastructure_runner:
      hosts:
        iac-1: {ansible_host: 192.0.2.51}
""")
        with self.assertRaisesRegex(ValueError, "Ansible target differs"):
            BINDING.check("infrastructure-runner", inventory=inventory, group_vars=self.runner_vars("192.0.2.50"))

    def test_dhcp_does_not_invent_static_routing(self):
        network = self.network_fixture('bridge = "vmbr9", cidr_ipv4 = "192.0.2.0/24"')
        with self.assertRaisesRegex(ValueError, "needs a management gateway"):
            BINDING.check("infrastructure-runner", network_inputs=network, group_vars=self.runner_vars("192.0.2.50"))
        with redirect_stdout(StringIO()) as output:
            BINDING.check("infrastructure-runner", network_inputs=network, group_vars=self.runner_vars("dhcp"))
        self.assertIn("DHCP lease and routing deferred", output.getvalue())

    def test_rejects_explicit_subnet_or_gateway_during_sdn_lookup(self):
        for extra in ('cidr_ipv4 = "192.0.2.0/24"', 'gateway_ipv4 = "192.0.2.1"'):
            network = self.network_fixture(f'bridge = "testvnet", sdn_lookup = true, {extra}')
            with self.subTest(extra=extra), self.assertRaisesRegex(ValueError, "omit the explicit"):
                BINDING.check("infrastructure-runner", network_inputs=network)

    def test_rejects_broken_runner_address_handoffs(self):
        terraform = ROOT / "tier-0/terraform"
        main = BINDING.read_hcl(terraform / "deployments/infrastructure-runner/main.tf")
        environment = BINDING.hcl_block(main, "module", "environment")
        guests = BINDING.hcl_block(main, "module", "vms")
        vm = BINDING.read_hcl(terraform / "modules/vm/main.tf")
        resource = BINDING.hcl_block(vm, "resource", "proxmox_virtual_environment_vm", "this")
        nic, = resource["network_device"]
        ipv4 = resource["initialization"][0]["ip_config"][0]["ipv4"][0]
        for block, field in ((environment, "source"), (guests, "source"), (environment, "ansible_inventory_path"),
                             (environment, "ansible_group_vars_paths"), (environment, "network_zones"),
                             (environment, "default_vm_network_zone_key"), (guests, "bridge"), (guests, "vlan_id"),
                             (nic, "bridge"), (nic, "vlan_id"), (nic, "firewall"), (nic, "model"),
                             (guests, "ipv4_address"), (guests, "ipv4_gateway"), (ipv4, "address"), (ipv4, "gateway")):
            with self.subTest(field=field), patch.dict(block, {field: None}):
                with self.assertRaisesRegex(ValueError, "runner"):
                    BINDING.check_wiring(environment, guests, resource, "infrastructure-runner")


if __name__ == "__main__":
    unittest.main()
