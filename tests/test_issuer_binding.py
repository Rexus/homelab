"""Exercise the public issuer starter and isolated changes to its actual input files."""

from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
import check_issuer as issuer


STARTER = "tier-0/terraform/deployments/foundation/terraform.tfvars.example"
VM = "tier-0/terraform/modules/vm/main.tf"


class IssuerBinding(unittest.TestCase):
    def changed(self, relative, before, after):
        source = issuer.ROOT / relative
        text = source.read_text(encoding="utf-8-sig")
        self.assertIn(before, text)
        reader = "example" if ".yml" in relative else "read_hcl"
        original = getattr(issuer, reader)
        with tempfile.TemporaryDirectory() as work:
            fixture = Path(work) / source.name
            fixture.write_text(text.replace(before, after, 1), encoding="utf-8")
            with patch.object(issuer, reader, lambda path: original(fixture if path == source else path)):
                return issuer.check()

    def test_selected_reference(self):
        guest = issuer.check()
        self.assertEqual((guest["vmId"], guest["cloneSource"]), (311, 9103))
        self.assertEqual((guest["profile"], guest["vCPU"], guest["memoryMiB"]), ("small", 2, 2048))
        self.assertEqual((guest["network"], guest["vnet"]), ("cryptography", "crypto"))
        self.assertEqual(guest["disks"], {"scsi0": {"datastore": "local-zfs", "sizeGiB": 30},
                                          "scsi1": {"datastore": "local-zfs", "sizeGiB": 40}})

    def test_disk_capacity_is_an_input(self):
        guest = self.changed(STARTER, "size_gb = 40", "size_gb = 65")
        self.assertEqual(guest["disks"]["scsi1"]["sizeGiB"], 65)

    def test_wrong_clone_or_missing_guest_tpm(self):
        for field, replacement, reason in (
            ("9103", "9100", "Debian"),
            ("9103", "9103\n    full_clone = false", "full clone"),
            ("tpm               = {}", "tpm = null", "TPM"),
        ):
            with self.subTest(field=replacement), self.assertRaisesRegex(ValueError, reason):
                self.changed(STARTER, field, replacement)
        with self.assertRaisesRegex(ValueError, "TPM-free"):
            self.changed("shared/templates/proxmox-catalog.tfvars", "proxmox_template_catalog = {",
                         'proxmox_template_catalog = {\n "9103" = { family = "debian", tpm_state_present = true }')

    def test_profile_and_disk_drift(self):
        for before, after, reason in (
            ('"small"', '"small"\n    cores = 4', "profile"),
            ('"local"', '"shared"', "local scsi0"),
            ('"scsi1"', '"scsi2"', "scsi1"),
            ('"scsi1"', '"scsi1", datastore_id = "vm-data"', "scsi1"),
            ('"scsi1"', '"scsi1", datastore_id = "local-zfs"', "scsi1"),
            ('tpm               = {}', 'tpm = { datastore_id = "vm-data" }', "TPM state"),
            ('"small"', '"small"\n    initialization_datastore_id = "vm-data"', "cloud-init"),
        ):
            with self.subTest(field=after), self.assertRaisesRegex(ValueError, reason):
                self.changed(STARTER, before, after)
        with self.assertRaisesRegex(ValueError, "scsi1"):
            self.changed("tier-0/ansible/group_vars/issuer.yml.example", "drive-scsi1", "drive-scsi0")

    def test_refuse_disconnected_or_misdirected_resource_arguments(self):
        for before, after, reason in (
            ("full      = var.full_clone", "full = false", "full_clone"),
            ("local.selected_storage.vm_disk", '"vm-data"', "boot or data disk"),
            ("disk.storage_class].vm_disk", "disk.storage_class].cloud_init_drive", "data disk"),
            ("datastore_id = local.resolved_initialization_datastore_id", 'datastore_id = "vm-data"', "cloud-init"),
            ("version      = tpm_state.value.version", 'version = "v1.2"', "TPM"),
            ("dedicated = local.resolved_memory", "dedicated = 512", "profile"),
            ("size         = disk.value.size_gb", "size = 1", "data disk"),
            ("bridge   = var.bridge", 'bridge = "admin"', "bridge"),
        ):
            with self.subTest(field=after), self.assertRaisesRegex(ValueError, reason):
                self.changed(VM, before, after)

    def test_only_the_online_issuer_uses_the_prepared_guest_network(self):
        with self.assertRaisesRegex(ValueError, "root custody"):
            self.changed("tier-0/ansible/inventory/hosts.yml.example",
                         "root_ca:\n      hosts: {}", "root_ca:\n      hosts: {ca-1: {}}")
        with self.assertRaisesRegex(ValueError, "distinct from its gateway"):
            self.changed("tier-0/ansible/group_vars/foundation.yml.example", "10.20.21.10", "10.20.21.1")
        with self.assertRaisesRegex(ValueError, "omit the guest VLAN tag"):
            self.changed("tier-0/terraform/common.tfvars.example", 'bridge       = "crypto"\n    vlan_id      = null',
                         'bridge = "crypto"\n    vlan_id = 220')
