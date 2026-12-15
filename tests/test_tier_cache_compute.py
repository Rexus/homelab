"""Exercise cache inputs offline and verify creation-only cloning with mock providers."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1] / "tier-2/terraform/deployments/cache"


def cache_examples():
    source = (ROOT / "terraform.tfvars.example").read_text()
    start = source.index('  # "cache-3"')
    return source, source[:start] + re.sub(r"(?m)^  # ", "  ", source[start:])


@unittest.skipUnless(os.name != "nt" and shutil.which("terraform"), "Requires Terraform on Linux")
class CacheDefaults(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.fixture = Path(work.name) / "tier-2/terraform/deployments/cache"
        self.fixture.mkdir(parents=True)
        self.env = {"PATH": os.environ["PATH"], "HOME": work.name, "CHECKPOINT_DISABLE": "1"}
        locals_block, boundary, _ = (ROOT / "main.tf").read_text().partition('module "environment"')
        self.assertTrue(boundary)
        shutil.copyfile(ROOT / "variables.tf", self.fixture / "variables.tf")
        (self.fixture / "main.tf").write_text(locals_block)

    def terraform(self, *args, expression=None):
        result = subprocess.run(["terraform", *args], input=expression, text=True, capture_output=True,
                                cwd=self.fixture, env=self.env, timeout=60)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout

    def resolve(self, inputs):
        (self.fixture / "terraform.tfvars").write_text(inputs)
        output = self.terraform("console", "-var=proxmox_storage_classes={}",
                                expression="jsonencode(local.cache_vm_instances)\n")
        return json.loads(json.loads(output))

    def test_require_full_clones_for_every_cache_member(self):
        (self.fixture / "cloning.tftest.hcl").write_text("""
variables {
  proxmox_storage_classes = {}
}
run "omit_or_request_full_copy" {
  command = plan
  variables {
    cache_vm_defaults = { full_clone = true }
    vm_instances = {
      "cache-1" = { disk_size_gb = 30 }
      "cache-2" = { disk_size_gb = 30, full_clone = true }
      "cache-3" = { disk_size_gb = 30, full_clone = null }
    }
  }
  assert {
    condition     = alltrue([for vm in local.cache_vm_instances : vm.full_clone])
    error_message = "All new cache guests need independent disks."
  }
}
run "reject_one_linked_member" {
  command = plan
  variables {
    vm_instances = {
      "cache-1" = { disk_size_gb = 30 }
      "cache-2" = { disk_size_gb = 30, full_clone = false }
    }
  }
  expect_failures = [var.vm_instances]
}
run "reject_a_linked_default" {
  command = plan
  variables {
    cache_vm_defaults = { full_clone = false }
  }
  expect_failures = [var.cache_vm_defaults]
}
""")
        self.assertIn("3 passed, 0 failed", self.terraform("test", "-no-color"))

    @unittest.skipUnless(os.environ.get("HOMELAB_TF_MIRROR"), "Requires a local mirror of the locked providers")
    def test_new_template_does_not_replace_existing_cache_clones(self):
        # Use the actual root and child modules without site files or provider credentials.
        for name in ("main.tf", "versions.tf", ".terraform.lock.hcl"):
            shutil.copyfile(ROOT / name, self.fixture / name)
        for name in ("environment_guests", "vm", "lxc"):
            module = self.fixture.parents[1] / "modules" / name
            module.mkdir(parents=True)
            for path in (ROOT.parents[1] / "modules" / name).glob("*.tf"):
                shutil.copyfile(path, module / path.name)
        sizes = Path("shared/config/guest-sizes.json")
        (self.fixture.parents[3] / sizes.parent).mkdir(parents=True)
        shutil.copyfile(ROOT.parents[3] / sizes, self.fixture.parents[3] / sizes)

        _, expanded = cache_examples()
        members = expanded[expanded.index("vm_instances = "):expanded.index("lxc_instances = ")]
        for count in (2, 3):
            hosts = {f"cache-{i}": f"192.0.2.{10+i}" for i in range(1, count+1)}
            (self.fixture / f"inventory{count}.json").write_text(json.dumps({
                "all": {"children": {"cache": {"hosts": dict.fromkeys(hosts, {})}}}}))
            (self.fixture / f"addresses{count}.json").write_text(json.dumps({"platform_host_ips": hosts}))
        (self.fixture / "terraform.tfvars.json").write_text(json.dumps({
            "default_linux_vm_template_id": 9101,
            "proxmox_template_catalog": {
                "9101": {"title": "linux", "family": "el", "tpm_state_present": False, "node_name": "source"}
            },
            "default_platform_node_name": "target",
            "proxmox_storage_classes": {"local": {"vm_disk": "fixture-local"}},
            "network_zones": {"external_edge": {"bridge": "vmbr9", "cidr_ipv4": "192.0.2.0/24",
                                                 "gateway_ipv4": "192.0.2.1"}},
            "ansible_inventory_path": "inventory2.json",
            "ansible_group_vars_paths": ["addresses2.json"],
        }))
        (self.fixture / "copies.tftest.hcl").write_text("""
mock_provider "proxmox" {}
mock_provider "external" {}
run "initial_copies" {
  command = apply
}
run "select_new_template" {
  command = plan
  variables {
    default_linux_vm_template_id = 9102
    proxmox_template_catalog = {
      "9102" = {title = "linux", family = "el", tpm_state_present = false, node_name = "successor"}
    }
    ansible_inventory_path   = "inventory3.json"
    ansible_group_vars_paths = ["addresses3.json"]
    """ + members + """
  }
  assert {
    condition     = alltrue([for vm in module.environment.vm_instances : vm.template_vm_id == 9102])
    error_message = "New guests must use the newly selected source."
  }
}
""")
        self.terraform("init", "-backend=false", "-input=false", "-lockfile=readonly",
                       f"-plugin-dir={os.environ['HOMELAB_TF_MIRROR']}")
        output = self.terraform("test", "-json", "-verbose", f"-var-file={ROOT}/terraform.tfvars.example")
        events = [json.loads(line) for line in output.splitlines()]
        initial, = [e["test_state"] for e in events if e["type"] == "test_state"]
        subsequent, = [e["test_plan"] for e in events if e["type"] == "test_plan"]
        def address(slot):
            return f'module.vms["cache-{slot}"].proxmox_virtual_environment_vm.this'

        addresses = {address(1), address(2)}
        vms = {row["address"]: row["values"] for child in initial["root_module"]["child_modules"]
               for row in child.get("resources", []) if row["mode"] == "managed"}
        self.assertEqual(set(vms), addresses)
        for vm in vms.values():
            clone, = vm["clone"]
            self.assertIs(clone["full"], True)
            self.assertEqual((clone["vm_id"], clone["node_name"]), (9101, "source"))
        changes = {row["address"]: row["change"] for row in subsequent["resource_changes"]
                   if row["mode"] == "managed"}
        self.assertEqual({key: change["actions"] for key, change in changes.items()},
                         {address(1): ["no-op"], address(2): ["no-op"], address(3): ["create"]})
        clone, = changes[address(3)]["after"]["clone"]
        self.assertIs(clone["full"], True)
        self.assertEqual((clone["vm_id"], clone["node_name"]), (9102, "successor"))

    def test_reference_pair_and_optional_third_inherit_independent_data_disks(self):
        source, expanded = cache_examples()
        for inputs, count in ((source, 2), (expanded, 3)):
            guests = self.resolve(inputs)
            self.assertEqual({key: vm["vm_id"] for key, vm in guests.items()},
                             {f"cache-{i}": 2410 + i for i in range(1, count + 1)})
            for vm in guests.values():
                self.assertEqual((vm["size"], vm["storage_class"], vm["disk_size_gb"]), ("small-mem", "local", 30))
                self.assertEqual(vm["tpm"]["version"], "v2.0")
                self.assertEqual(vm["tags"], ["squid", "keepalived", "restricted", "always-on", "egress"])
                disk, = vm["extra_disks"]
                self.assertEqual((disk["interface"], disk["size_gb"], disk["storage_class"]), ("scsi1", 250, "local"))

    def test_existing_site_without_defaults_preserves_omissions_and_specific_settings(self):
        guests = self.resolve("""
vm_instances = {
  "cache-1" = { vm_id = 701, disk_size_gb = 42 }
  "cache-2" = {
    vm_id = 702, disk_size_gb = 64, size = "large", storage_class = "fast",
    tags = ["site"], extra_disks = [{ interface = "scsi2", size_gb = 500, datastore_id = "specific" }]
  }
}
""")
        for key in ("size", "storage_class", "tags", "extra_disks", "tpm"):
            self.assertIsNone(guests["cache-1"][key])
        custom = guests["cache-2"]
        self.assertEqual((custom["size"], custom["storage_class"], custom["tags"]), ("large", "fast", ["site"]))
        self.assertEqual(custom["extra_disks"][0]["datastore_id"], "specific")

    def test_member_overrides_replace_lists_and_omit_only_unset_fields(self):
        guests = self.resolve("""
cache_vm_defaults = {
  size = "small-mem", tags = ["cache"], extra_disks = [{ interface = "scsi1", size_gb = 250 }]
}
vm_instances = {
  "cache-1" = { vm_id = 701, disk_size_gb = 30, tags = [], extra_disks = [], size = "large" }
  "cache-2" = { vm_id = 702, disk_size_gb = 30, tags = null, extra_disks = null }
}
""")
        one, two = guests["cache-1"], guests["cache-2"]
        self.assertEqual((one["size"], one["tags"], one["extra_disks"]), ("large", [], []))
        self.assertEqual((two["size"], two["tags"], two["extra_disks"][0]["size_gb"]), ("small-mem", ["cache"], 250))


if __name__ == "__main__":
    unittest.main()
