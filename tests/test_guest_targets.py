"""The effective Ansible play must target exactly the guests approved for configuration."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "shared/scripts"))
import guest_targets as gate


class TargetChecks(unittest.TestCase):
    def setUp(self):
        environment = patch.dict(os.environ, {}, clear=True)
        environment.start()
        self.addCleanup(environment.stop)
        self.targets = {"cache-1": "192.0.2.21", "cache-2": "192.0.2.22"}
        self.hosts = {key: {"ansible_host": ip, "platform_host_ips": self.targets.copy()}
                      for key, ip in self.targets.items()}
        self.document = {"_meta": {"hostvars": self.hosts}, "cache": {"hosts": list(self.targets)}}

    def review(self):
        with patch.object(gate, "_inventory", return_value=self.document):
            gate.check_targets("cache", Path("inventory.yml"), [], self.targets)

    def test_existing_vip_must_match_both_effective_cache_inputs(self):
        vip = "192.0.2.44/24"
        for host in self.hosts.values():
            host.update(cache_proxy_vip_cidr=vip, cache_keepalived_vip_cidr="{{ cache_proxy_vip_cidr }}")
        with patch.object(gate, "_inventory", return_value=self.document):
            gate.check_targets("cache", Path("inventory.yml"), [], self.targets, vip=vip)
            for field in ("cache_proxy_vip_cidr", "cache_keepalived_vip_cidr"):
                with patch.dict(self.hosts["cache-2"], {field: "192.0.2.19/24"}), self.assertRaises(gate.Rejected):
                    gate.check_targets("cache", Path("inventory.yml"), [], self.targets, vip=vip)

    def test_group_children_are_in_scope(self):
        self.document.update(cache={"children": ["peers"]}, peers={"hosts": list(self.targets)})
        self.review()
        self.document["peers"]["hosts"].append("other")
        with self.assertRaisesRegex(gate.Rejected, "membership"):
            self.review()
        self.document["peers"]["hosts"] = ["cache-1"]
        with self.assertRaisesRegex(gate.Rejected, "membership"):
            self.review()

    def test_no_alias_transport_or_peer_redirect(self):
        self.document["subset"] = {"hosts": ["cache-2"]}
        for change in (
                {"ansible_host": self.targets["cache-2"]}, {"ansible_host": "{{ other_host }}"},
                {"ansible_ssh_host": "localhost"}, {"ansible_connection": "local"},
                {"platform_host_ips": {"cache-1": "dhcp"}}, {"inventory_hostname": "cache-2"},
                {"ansible_ssh_common_args": "-o HostName=other"}, {"cache_keepalived_group": "subset"}):
            with self.subTest(change=change), patch.dict(self.hosts["cache-1"], change), self.assertRaises(gate.Rejected):
                self.review()
        with patch.dict(os.environ, ANSIBLE_TRANSPORT="local"), self.assertRaises(gate.Rejected):
            self.review()

    def test_inventory_errors_do_not_echo_secret_values(self):
        error = subprocess.CalledProcessError(1, ["ansible-inventory"], stderr=b"private token")
        with patch.object(subprocess, "run", side_effect=error), self.assertRaises(gate.Rejected) as refused:
            gate.check_targets("cache", Path("inventory.yml"), [], self.targets)
        self.assertEqual(str(refused.exception), "ansible-inventory-unavailable-or-invalid")


@unittest.skipUnless(os.name != "nt" and shutil.which("ansible-inventory"), "Requires Linux Ansible")
class NativeTargets(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(self.root)
        (self.root / "playbooks/deployment").mkdir(parents=True)
        self.inventory = self.root / "inventory/hosts.yml"
        self.inventory.parent.mkdir()
        environment = patch.dict(os.environ, {"PATH": os.environ["PATH"], "HOME": str(self.root),
                                 "ANSIBLE_CONFIG": str(self.root / "ansible.cfg")}, clear=True)
        environment.start()
        self.addCleanup(environment.stop)

    def install(self, tier, setup):
        ansible = ROOT / tier / "ansible"
        shutil.copyfile(ansible / "ansible.cfg", self.root / "ansible.cfg")
        shutil.copyfile(ansible / "inventory/hosts.yml.example", self.inventory)
        variables = []
        for stem in ("all", setup):
            target = self.root / (stem + ".yml")
            shutil.copyfile(ansible / f"group_vars/{stem}.yml.example", target)
            variables.append(target)
        return variables

    def test_reference_pair_and_environment_overlay_use_deployment_precedence(self):
        variables = self.install("tier-2", "cache")
        original = {"cache-1": "10.30.30.20", "cache-2": "10.30.30.21"}
        gate.check_targets("cache", self.inventory, variables, original)
        changed = {"cache-1": "192.0.2.10", "cache-2": "192.0.2.11"}
        overlay = self.root / "cache.test.yml"
        overlay.write_text(json.dumps({"platform_host_ips": changed}))
        gate.check_targets("cache", self.inventory, [*variables, overlay], changed)
        with self.assertRaisesRegex(gate.Rejected, "address"):
            gate.check_targets("cache", self.inventory, [overlay, *variables], changed)

    def test_publisher_host_vars_can_redirect_the_real_play(self):
        variables = self.install("tier-1", "intake")
        expected = {"intake-1": "10.30.31.40"}
        gate.check_targets("intake", self.inventory, variables, expected)
        override = self.inventory.parent / "host_vars/intake-1.yml"
        override.parent.mkdir()
        override.write_text("ansible_host: 192.0.2.20\n")
        with self.assertRaisesRegex(gate.Rejected, "address"):
            gate.check_targets("intake", self.inventory, variables, expected)

    @unittest.skipUnless(shutil.which("ansible-vault"), "Requires native Ansible Vault")
    def test_vault_files_keep_the_same_precedence_and_require_decryption(self):
        variables = self.install("tier-1", "intake")
        expected = {"intake-1": "10.30.31.40"}
        dummy = self.root / "test-only"
        dummy.write_text("fixture only\n")
        extra = self.root / "private.yml"
        extra.write_text("fixture: unused\n")
        variables.append(extra)
        with patch.dict(os.environ, ANSIBLE_VAULT_PASSWORD_FILE=str(dummy)):
            subprocess.run(["ansible-vault", "encrypt", str(extra)], check=True, capture_output=True)
            gate.check_targets("intake", self.inventory, variables, expected)
        with self.assertRaisesRegex(gate.Rejected, "unavailable-or-invalid"):
            gate.check_targets("intake", self.inventory, variables, expected)


if __name__ == "__main__":
    unittest.main()
