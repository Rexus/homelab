from contextlib import redirect_stdout
import importlib.util
from io import StringIO
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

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

    def test_checked_in_starters_select_valid_disks_and_a_tagged_runner_bridge(self):
        BINDING.check("edge")
        BINDING.check("infrastructure-runner")

    @unittest.skipUnless(all(os.environ.get(key) for key in
                             ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER")),
                         "Requires the pinned native evaluator")
    def test_native_key_rejects_another_network_even_with_valid_guest_inputs(self):
        source = ROOT / "tier-0/terraform/deployments/infrastructure-runner/terraform.tfvars.example"
        starter = self.fixture("wrong.tfvars", source.read_text().replace('"management"', '"application"'))
        network = self.fixture("matching.tfvars", 'network_zones = { application = { bridge = "vmbr0", '
                               'cidr_ipv4 = "192.0.2.0/24", gateway_ipv4 = "192.0.2.1" } }')
        variables = self.runner_vars("192.0.2.50")
        BINDING.check("infrastructure-runner", starter, network, variables)
        evidence = starter.with_suffix(".json")
        with patch.object(sys, "path", [str(SCRIPT.parent), *sys.path]), patch.object(BINDING, "RUNNER_REPORT", evidence):
            with self.assertRaisesRegex(ValueError, "Native runner network check failed for application"):
                BINDING.check("infrastructure-runner", starter, network, variables, native=True)
        report = json.loads(evidence.read_bytes())
        outcomes = report["summary"]["nativeOutcomes"]
        self.assertIs(outcomes["runnerNetworkKey"], False)
        self.assertIs(outcomes["hostManagementKey"], False)

    def test_prepared_vnet_looks_up_addresses_without_a_guest_tag(self):
        network = self.network_fixture('bridge = "testvnet", sdn_lookup = true')
        BINDING.check("infrastructure-runner", network_inputs=network)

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
        ipv4 = resource["initialization"][0]["ip_config"][0]["ipv4"][0]
        for block, field in ((environment, "source"), (guests, "source"), (environment, "ansible_inventory_path"),
                             (environment, "ansible_group_vars_paths"), (environment, "network_zones"),
                             (guests, "ipv4_address"), (guests, "ipv4_gateway"), (ipv4, "address"), (ipv4, "gateway")):
            with self.subTest(field=field), patch.dict(block, {field: None}):
                with self.assertRaisesRegex(ValueError, "runner"):
                    BINDING.check_runner_wiring(environment, guests, resource)


if __name__ == "__main__":
    unittest.main()
