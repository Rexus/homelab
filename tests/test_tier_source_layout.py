"""Source ownership must remain visible and match the generated repositories."""

import configparser
import contextlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM
from generated_files import RepositoryWriter
from payload import TIERS, copy_payload, validate_layout
from capacity_projection import published_model


class SourceLayout(TierRepositoryTestCase):
    def test_source_documentation_references_resolve(self):
        for name in ("shared", *TIERS):
            for path in (UPSTREAM / name).rglob("*"):
                if not path.is_file() or any(part.startswith(".") for part in path.relative_to(UPSTREAM).parts):
                    continue
                if path.suffix not in (".tf", ".sh", ".hcl", ".j2", ".example", ".tfvars", ".yml"):
                    continue
                if path.suffix == ".tfvars" and name != "shared":
                    continue
                if path.suffix == ".yml" and ("inventory" in path.parts or "group_vars" in path.parts):
                    continue
                for line in path.read_text(encoding="utf-8").splitlines():
                    for target in re.findall(r"docs/[\w/.-]+\.md", line):
                        self.assertTrue((UPSTREAM / target).is_file(), (path, target))

    def test_source_payloads_match_generated_paths_and_inputs(self):
        validate_layout(UPSTREAM)
        self.generate()
        for name in ("shared", *TIERS):
            source = UPSTREAM / name
            generated = self.root / f"verify-{name}"
            manifest = json.loads((generated / ".generated-files.json").read_text())
            if name == "shared":
                self.assertIn("scripts/capacity-model.json", manifest["files"])
            for relative in set(manifest["files"]) | set(manifest["owned"]):
                if name == "shared" and relative == "scripts/capacity-model.json":
                    self.assertEqual(json.loads((generated / relative).read_text()), published_model(UPSTREAM))
                    continue
                if relative in ("README.md", "docs/README.md", "docs/architecture/README.md",
                                "docs/deployment/README.md", "docs/development/README.md",
                                "docs/administration/README.md", "docs/administration/logging-evidence.md",
                                ".gitignore", ".gitattributes", "UPSTREAM-NOTICE", "LICENSE"):
                    continue
                expected = (source / relative).read_text(encoding="utf-8")
                expected = re.sub(r"(?<=\.\./)shared(?=[/\"'\s]|$)", "verify-shared", expected)
                expected = expected.replace("check out shared beside", "check out verify-shared beside")
                expected = re.sub(r"<prefix>-(?=tier-[012]\b|shared\b|architecture\b|iac\b)",
                                  "verify-", expected)
                expected = re.sub(
                    r"(?m)^[ \t]*#[^\n]*",
                    lambda comment: re.sub(r"(?<![\w/.-])docs/(?=(?:conventions|deployment|development|"
                                           r"operations|paths|decisions|reference|engineering)/)",
                                           "../verify-architecture/docs/auto-docs/", comment[0]),
                    expected,
                )
                self.assertEqual((generated / relative).read_text(encoding="utf-8"), expected, relative)
            for path in source.rglob("*.tf"):
                for module in re.findall(r'source\s*=\s*"(\.\./[^"]+)"', path.read_text()):
                    self.assertTrue((path.parent / module).is_dir(), (path, module))
            if name == "shared":
                self.assertFalse((source / "ansible/inventory").exists())
                continue
            config = configparser.ConfigParser()
            config.read(source / "ansible/ansible.cfg")
            role_paths = config["defaults"]["roles_path"].split(":")
            self.assertEqual(role_paths, ["roles", "../../shared/ansible/roles"])
            self.assertTrue((source / "ansible" / role_paths[1]).is_dir())
            relative = "ansible/inventory/hosts.yml.example"
            self.assertEqual(yaml.safe_load((source / relative).read_text()),
                             yaml.safe_load((generated / relative).read_text()))
        for old in ("ansible/inventory/hosts.yml.example", "terraform/common.tfvars.example",
                    "scripts/deploy.sh", "scripts/init-local-files.sh"):
            self.assertFalse((UPSTREAM / old).exists(), old)

    def test_payload_copy_excludes_live_files_state_overrides_and_test_fixtures(self):
        upstream = Path(self.temp.name) / "source"
        root = upstream / "tier-2"
        files = {
            ".deployment-setups": "lab\n",
            "env.local.example": "# example\n",
            "terraform/deployments/lab/main.tf": "# source\n",
            "terraform/deployments/lab/.terraform.lock.hcl": "# lock\n",
            "terraform/deployments/lab/terraform.tfvars.example": "# example\n",
            "ansible/inventory/hosts.yml.example": "all: {}\n",
            "ansible/playbooks/lab.yml": "- hosts: lab\n",
            "ansible/roles/local/tasks/main.yml": "[]\n",
            "packer/templates/proxmox/example.pkr.hcl": "# source\n",
            "ansible/inventory/hosts.yml": "SECRET\n",
            "ansible/group_vars/all.yml": "SECRET\n",
            "ansible/host_vars/host.yml": "SECRET\n",
            "terraform/common.tfvars": "SECRET\n",
            "terraform/deployments/lab/override.tf": "SECRET\n",
            "terraform/deployments/lab/local_override.tf": "SECRET\n",
            "terraform/deployments/lab/terraform.tfstate": "SECRET\n",
            "terraform/deployments/lab/.terraform/main.tf": "SECRET\n",
            "terraform/modules/sample/tests/main.tf": "SECRET\n",
            "templates/proxmox.yml": "SECRET\n",
            "templates/artifacts/image.qcow2": "SECRET\n",
            ".env.local": "SECRET\n",
        }
        for relative, content in files.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        with contextlib.redirect_stdout(io.StringIO()):
            writer = RepositoryWriter(self.root)
            copy_payload(writer, upstream, "tier-2", "verify")
            writer.finish()
        for relative, content in files.items():
            self.assertEqual((self.root / relative).exists(), content != "SECRET\n", relative)

    def test_validation_rejects_missing_unregistered_and_cross_tier_inputs(self):
        self.generate()
        for name in TIERS:
            (self.root / f"verify-{name}").rename(self.root / name)
        validate_layout(self.root)
        setup_list = self.root / "tier-2/.deployment-setups"
        original_setups = setup_list.read_text()
        setup_list.write_text("missing\n")
        with self.assertRaisesRegex(ValueError, "Missing setup source"):
            validate_layout(self.root)
        setup_list.write_text(original_setups)
        extra = self.root / "tier-2/terraform/deployments/unregistered/main.tf"
        extra.parent.mkdir()
        extra.write_text("# unregistered\n")
        with self.assertRaisesRegex(ValueError, "Terraform roots disagree"):
            validate_layout(self.root)
        extra.unlink()
        ips = self.root / "tier-2/ansible/group_vars/lab.yml.example"
        ips.write_text("platform_host_ips: {idm-1: 192.0.2.1}\n")
        with self.assertRaisesRegex(ValueError, "Host IPs outside"):
            validate_layout(self.root)

    def test_shared_cannot_own_inventory_or_terraform(self):
        self.generate()
        for name in ("shared", *TIERS):
            (self.root / f"verify-{name}").rename(self.root / name)
        for relative in ("ansible/inventory/hosts.yml.example", "ansible/group_vars/all.yml",
                         "ansible/host_vars/host.yml", "terraform/main.tf"):
            path = self.root / "shared" / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("# Forbidden shared ownership\n")
            with self.assertRaisesRegex(ValueError, "Shared must not own"):
                validate_layout(self.root)
            path.unlink()

    @unittest.skipIf(os.name == "nt", "Source Bash commands run under Linux/WSL")
    def test_source_shortcuts_initialize_only_the_owning_tier(self):
        self.generate()
        for name in ("shared", *TIERS):
            for path in (UPSTREAM / name / "scripts").glob("*.sh"):
                self.assertNotIn(b"\r\n", path.read_bytes(), str(path))
        for name in ("shared", *TIERS):
            (self.root / f"verify-{name}").rename(self.root / name)
        env = dict(os.environ)
        env.pop("DEPLOYMENT_REPO_DIR", None)
        for tier in TIERS:
            root = self.root / tier
            for path in (UPSTREAM / tier / "scripts").glob("*.sh"):
                shutil.copyfile(path, root / "scripts" / path.name)
            result = subprocess.run(["bash", "scripts/init-local-files.sh", "--env", "test"],
                                    cwd=root, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            setups = (root / ".deployment-setups").read_text().splitlines()
            local = list((root / "terraform/deployments").glob("*/terraform.tfvars"))
            self.assertEqual({path.parent.name for path in local}, set(setups))
            self.assertTrue((root / "ansible/inventory/hosts.yml").is_file())
            self.assertTrue((root / "ansible/group_vars/all.test.yml").is_file())
            invalid = subprocess.run(["bash", "scripts/deploy.sh", "not-owned", "--plan-only"],
                                     cwd=root, env=env, capture_output=True, text=True)
            self.assertNotEqual(invalid.returncode, 0)
        script = self.root / "shared/scripts/init-local-files.sh"
        for cwd in (self.root, self.root / "shared"):
            result = subprocess.run(["bash", str(script)], cwd=cwd, env=env,
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("tier repository root", result.stderr)


if __name__ == "__main__":
    unittest.main()
