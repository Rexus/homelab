import importlib.util
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts/skyview/check_edge_disk_binding.py"
SPEC = importlib.util.spec_from_file_location("guest_iac_binding", SCRIPT)
BINDING = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(BINDING)


class GuestIacBindingTests(unittest.TestCase):
    def network_fixture(self, body):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        path = Path(directory.name) / "network.tfvars"
        path.write_text(f"network_zones = {{ management = {{ {body} }} }}\n", encoding="utf-8")
        return path

    def test_checked_in_starters_select_valid_disks_and_a_tagged_runner_bridge(self):
        BINDING.check("edge")
        BINDING.check("infrastructure-runner")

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


if __name__ == "__main__":
    unittest.main()
