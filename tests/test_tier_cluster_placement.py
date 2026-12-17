"""Cluster placement contracts without contacting Proxmox."""

import json
import os
import shutil
import subprocess
import unittest

import yaml

from tier_repo_test_support import TierRepositoryTestCase, template_guest_roots


class ClusterPlacement(TierRepositoryTestCase):
    def test_every_generated_root_forwards_template_source_node(self):
        self.generate()
        checked = set()
        for tier in range(3):
            repo = self.root / f"verify-tier-{tier}"
            for setup in (repo / ".deployment-setups").read_text().splitlines():
                root = repo / "terraform/deployments" / setup
                main = (root / "main.tf").read_text()
                variables = (root / "variables.tf").read_text()
                if (tier, setup) == (0, "ceremony"):
                    self.assertRegex(main, r'boot_order\s*=\s*\["ide2"\]')
                    self.assertIn('proxmox_virtual_environment_file.image[each.value.node_name].id', main)
                    self.assertNotIn('module "vms"', main)
                    self.assertNotRegex(main, r'\bclone\s*\{')
                    continue
                self.assertRegex(main, r"template_node_name\s*=\s*each.value.template_node_name")
                self.assertIn('variable "proxmox_template_catalog"', variables)
                self.assertRegex(main, r"proxmox_template_catalog\s*=\s*var.proxmox_template_catalog")
                if 'module "lxcs"' in main:
                    self.assertRegex(main.split('module "lxcs"')[1], r"vlan_id\s*=\s*each.value.vlan_id")
                else:
                    self.assertEqual(setup, 'cluster-endpoint')
                checked.add((tier, setup))
        self.assertSetEqual(checked, template_guest_roots())
        for tier in ("tier-0", "tier-1", "tier-2"):
            vm = (self.root / f"verify-{tier}/terraform/modules/vm/main.tf").read_text()
            self.assertIn("node_name, clone, description, operating_system, serial_device,", vm)
            self.assertIn("bios, machine, scsi_hardware, efi_disk, boot_order,", vm)
            self.assertIn("node_name = var.template_node_name", vm)
            lxc = (self.root / f"verify-{tier}/terraform/modules/lxc/main.tf").read_text()
            self.assertNotIn("ignore_changes", lxc)

    @unittest.skipUnless(os.name != "nt" and shutil.which("terraform"), "Requires Terraform on Linux/WSL")
    def test_template_source_resolution_is_independent_of_target_and_output_tags(self):
        self.generate()
        fixture = self.root / "placement-inputs"
        fixture.mkdir()
        inventory = fixture / "hosts.yml"
        group_vars = fixture / "all.yml"
        inventory.write_text(yaml.safe_dump({"all": {"children": {"guests": {"hosts": {"vm-1": {}}}}}}))
        group_vars.write_text(yaml.safe_dump({"platform_host_ips": {"vm-1": "dhcp"}}))
        module = {
            "source": str(self.root / "verify-tier-0/terraform/modules/environment_guests"),
            "ansible_inventory_path": str(inventory),
            "ansible_group_vars_paths": [str(group_vars)],
            "default_platform_node_name": "pve02",
            "default_vm_template_id": 110,
            "network_zones": {"application": {"bridge": "services", "cidr_ipv4": "192.0.2.0/24"}},
            "proxmox_template_catalog": {
                "110": {"title": "Linux source", "family": "alma", "node_name": "pve01", "tags": ["source"]},
                "120": {"title": "Alternate Linux", "family": "rocky", "node_name": "pve03", "tags": ["alternate"]},
                "130": {"title": "Local Linux", "family": "alma", "tags": ["local"]},
                "9103": {"title": "Debian issuer", "family": "debian", "node_name": "pve01"},
                "9100": {"title": "Builder output", "family": "alma", "node_name": "output-node", "tags": ["output"]},
                "9102": {"title": "Talos candidate", "family": "talos"},
                "9130": {"title": "Windows candidate", "family": "windows"},
                "9140": {"title": "Other OS candidate", "family": "other"},
                "9141": {"title": "Unselected incomplete profile", "family": "linux", "bios": "ovmf"},
            },
        }
        source_firmware = {"bios": "ovmf", "machine": "q35", "scsi_hardware": "virtio-scsi-single",
                           "efi_pre_enrolled_keys": False}
        alternate_firmware = {"bios": "seabios", "machine": "pc", "scsi_hardware": "lsi",
                              "efi_pre_enrolled_keys": False}
        module["proxmox_template_catalog"]["110"].update(source_firmware)
        module["proxmox_template_catalog"]["120"].update(alternate_firmware)
        module["proxmox_template_catalog"]["9100"].update(alternate_firmware)
        # Builder tags describe the future image, never the source clone's node.
        cases = (
            ({}, "pve01", "pve02", ["source"]),
            ({"template_catalog_id": 9100}, "pve01", "pve02", ["output"]),
            ({"template_vm_id": 120, "proxmox_node_name": "pve04"}, "pve03", "pve04", ["alternate"]),
            ({"template_vm_id": 130}, None, "pve02", ["local"]),
            ({"template_vm_id": 140}, None, "pve02", []),
            ({"firmware": alternate_firmware}, "pve01", "pve02", ["source"]),
            ({"template_vm_id": 9103, "extra_disks": [
                {"interface": "scsi1", "size_gb": 40, "storage_class": "local"},
            ]}, "pve01", "pve02", []),
        )
        for index, (overrides, source, target, tags) in enumerate(cases):
            with self.subTest(overrides=overrides):
                module["vm_instances"] = {"vm-1": {"disk_size_gb": 32, **overrides}}
                config = {"module": {"inventory": module},
                          "output": {"resolved": {"value": "${module.inventory.vm_instances}"}}}
                (fixture / "main.tf.json").write_text(json.dumps(config))
                if index == 0:
                    self.run_terraform(fixture, "init", "-backend=false", "-input=false")
                self.run_terraform(fixture, "apply", "-auto-approve", "-input=false")
                output = self.run_terraform(fixture, "output", "-json", "resolved")
                resolved = json.loads(output)["vm-1"]
                self.assertEqual(resolved["template_node_name"], source)
                self.assertEqual(resolved["node_name"], target)
                self.assertEqual(resolved["tags"], tags)
                disks = resolved["extra_disks"]
                self.assertEqual(len(disks), len(overrides.get("extra_disks", [])))
                if disks:
                    self.assertEqual(disks[0]["interface"], "scsi1")
                    self.assertEqual(disks[0]["size_gb"], 40)
                template_id = str(overrides.get("template_vm_id", 110))
                title = module["proxmox_template_catalog"].get(template_id, {}).get("title")
                self.assertEqual(resolved["template_title"], title)
                expected_firmware = overrides.get("firmware", {
                    "110": source_firmware, "120": alternate_firmware,
                }.get(template_id))
                self.assertEqual(resolved["firmware"], expected_firmware)

        module["vm_instances"] = {"vm-1": {"disk_size_gb": 32}}
        module["linux_vm_template_catalog"] = {"110": {"node_name": "legacy-node", "tags": ["legacy"]}}
        (fixture / "main.tf.json").write_text(json.dumps(config))
        self.run_terraform(fixture, "apply", "-auto-approve", "-input=false")
        resolved = json.loads(self.run_terraform(fixture, "output", "-json", "resolved"))["vm-1"]
        self.assertEqual(resolved["template_node_name"], "legacy-node")
        self.assertEqual(resolved["tags"], ["legacy"])
        self.assertEqual(resolved["firmware"], source_firmware)

        for incomplete in ({"bios": "ovmf"}, {"scsi_hardware": "virtio-scsi-single"},
                           {"bios": "ovmf", "scsi_hardware": "virtio-scsi-single"}):
            with self.subTest(incomplete=incomplete):
                entry = module["proxmox_template_catalog"]["110"]
                complete = dict(entry)
                for field in source_firmware:
                    entry.pop(field, None)
                entry.update(incomplete)
                (fixture / "main.tf.json").write_text(json.dumps(config))
                result = subprocess.run(["terraform", f"-chdir={fixture}", "plan", "-input=false", "-no-color"],
                                        capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("Selected template firmware metadata is incomplete", result.stdout + result.stderr)
                module["vm_instances"]["vm-1"]["firmware"] = source_firmware
                (fixture / "main.tf.json").write_text(json.dumps(config))
                self.run_terraform(fixture, "plan", "-input=false")
                module["vm_instances"]["vm-1"].pop("firmware")
                entry.clear()
                entry.update(complete)

        for template_id, message in ((None, "Select an approved Linux template ID"),
                                     (9102, "Select a Linux cloud-init image"),
                                     (9130, "Select a Linux cloud-init image"),
                                     (9140, "Select a Linux cloud-init image")):
            module["default_vm_template_id"] = template_id
            (fixture / "main.tf.json").write_text(json.dumps(config))
            result = subprocess.run(["terraform", f"-chdir={fixture}", "plan", "-input=false", "-no-color"],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn(message, result.stdout + result.stderr)

    def run_terraform(self, fixture, *args):
        result = subprocess.run(["terraform", f"-chdir={fixture}", *args],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout


if __name__ == "__main__":
    unittest.main()
