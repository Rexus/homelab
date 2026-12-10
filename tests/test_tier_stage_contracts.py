"""Stage entry points distinguish supplied automation from intended end states."""

import os
import re
import shutil
import stat
import subprocess
import unittest

import yaml

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


class StageContracts(TierRepositoryTestCase):
    def test_readiness_capabilities_match_numbered_stage_index(self):
        self.generate()
        for docs in (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs"):
            deployment = docs / "03-deployment"
            index = (deployment / "README.md").read_text(encoding="utf-8")
            stages = re.findall(r"(?m)^\| (\d+): ([^|]+) \|", index)
            self.assertEqual([int(number) for number, _ in stages], list(range(1, 11)))
            readiness = (deployment / "readiness.md").read_text(encoding="utf-8")
            table = readiness.split("## Capability evidence", 1)[1].split("## Project records", 1)[0]
            rows = re.findall(r"(?m)^\| ([^|]+) \| ([^|]+) \|", table)[2:]
            self.assertEqual([name.strip() for name, _ in rows],
                             ["Foundation", *(name.strip() for _, name in stages)])
            for (number, _), (_, integration) in zip(stages, rows[1:]):
                self.assertRegex(integration.strip(), rf"^Stage {number}\b")

    def test_os_baseline_does_not_advertise_unimplemented_security_controls(self):
        self.generate()
        unused = {"baseline_manage_packages", "baseline_manage_ssh", "baseline_disable_password_auth",
                  "baseline_permit_root_login", "baseline_manage_firewall", "baseline_ntp_enabled"}
        for collection, prefix in ((UPSTREAM, ""), (self.root, "verify-")):
            defaults = collection / f"{prefix}shared/ansible/roles/baseline/defaults/main.yml"
            self.assertFalse(unused.intersection(yaml.safe_load(defaults.read_text())))
            for tier in range(3):
                path = collection / f"{prefix}tier-{tier}/ansible/group_vars/all.yml.example"
                self.assertFalse(unused.intersection(yaml.safe_load(path.read_text())))
        for docs in (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs"):
            boundary = (docs / "08-reference/platform-inputs.md").read_text()
            self.assertIn("## OS baseline boundary", boundary)
            self.assertIn("not a full security", boundary)
            cluster = (docs / "03-deployment/stage-04-kubernetes/procedures/kubernetes.md").read_text()
            self.assertIn("7. Security events", cluster)
            self.assertIn("security-logging.md", cluster)
            self.assertIn("unique node certificates", cluster)

    @unittest.skipUnless(os.name != "nt" and shutil.which("bash"), "Requires Linux file permissions and Bash")
    def test_new_local_inputs_and_overwrite_backups_are_private(self):
        self.generate()
        tier = self.root / "verify-tier-0"
        command = ["bash", "-c", "umask 022\nexec bash scripts/init-local-files.sh --setup syslog \"$@\"", "init"]
        for arguments in ([], ["--overwrite"]):
            result = subprocess.run([*command, *arguments], cwd=tier, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for relative in (".env.local", "terraform/common.tfvars", "ansible/inventory/hosts.yml",
                         "ansible/group_vars/syslog.yml", "terraform/deployments/syslog/terraform.tfvars"):
            path = tier / relative
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600, relative)
            backups = list(path.parent.glob(path.name + ".bak.*"))
            self.assertEqual(len(backups), 1, relative)
            self.assertEqual(stat.S_IMODE(backups[0].stat().st_mode), 0o600, relative)
        for relative in ("shared/scripts/deploy.sh", "tier-0/scripts/proxmox-templates.sh",
                         "shared/scripts/kubernetes-cluster.sh"):
            self.assertIn("umask 077", (UPSTREAM / relative).read_text())

    def test_all_stages_disclose_automation_before_the_numbered_path(self):
        self.generate()
        for docs in (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs"):
            stages = sorted((docs / "03-deployment").glob("stage-*/README.md"))
            self.assertEqual(len(stages), 10)
            for stage in stages:
                content = stage.read_text()
                opening = re.split(r"(?m)^## Step \d+:", content, maxsplit=1)[0]
                if stage.parent.name == 'stage-03-logging':
                    opening = ' '.join(opening.split())
                    self.assertIn('**IaC / Integration:**', opening, str(stage))
                    self.assertIn('normal path requires no guest SSH session or manual certificate handoff',
                                  opening, str(stage))
                    self.assertIn('separate from local intake', opening, str(stage))
                    self.assertIn('Complete the selected retention recipe separately', content, str(stage))
                else:
                    self.assertIn("**Automation:**", opening, str(stage))
                    self.assertIn("implementation-support.md#stage-coverage", opening, str(stage))
            support = (docs / "08-reference/implementation-support.md").read_text()
            summary = support.split("## Stage coverage", 1)[1].split("## Detailed coverage", 1)[0]
            self.assertIn("not a zero-touch appliance", summary)
            self.assertIn("Independent private API endpoint", summary)
            self.assertNotIn("first missing main-path", summary)
            for stage in stages:
                self.assertIn(f"03-deployment/{stage.parent.name}/README.md", summary)
            self.assertIn("empty manifests do not meet a stage gate", " ".join(summary.split()))

    def test_software_issuer_path_hands_off_later_work_without_backwards_dependencies(self):
        self.generate()
        for docs in (UPSTREAM / "docs", self.root / "verify-architecture/docs/auto-docs"):
            software = (docs / "03-deployment/stage-02-trust/procedures/software-pki.md").read_text()
            self.assertIn('id="complete-identity-and-acceptance"', software)
            self.assertIn("(../README.md)", software)
            issuer = (docs / "03-deployment/stage-02-trust/README.md").read_text()
            self.assertIn("## Step 14: Accept issuance and recovery", issuer)
            self.assertIn("sibling FreeIPA CA ceremony in Stage 5", issuer)
            prerequisites = issuer.split("**Prerequisites:**", 1)[1].split("**Working repository:**", 1)[0]
            self.assertNotIn("stage-05-identity", prerequisites)
            self.assertNotIn('stage-03-logging', prerequisites)
            self.assertIn('persistent local journal/audit records', prerequisites)
            self.assertIn("../stage-03-logging/README.md", issuer)
            migration = docs / "05-operations/03-cryptography/hardware-migration.md"
            self.assertTrue(migration.is_file())
            self.assertFalse((docs / "08-reference/capabilities/cryptography/hardware-migration.md").exists())
            self.assertIn('id="qualify-and-roll-over"', migration.read_text())
            alternative = (docs / "03-deployment/stage-08-observability/step-1b-dedicated-vms.md").read_text()
            self.assertIn("README.md#step-13-extend-infrastructure-collection", alternative)
            self.assertIn("Skip the main guide's Kubernetes Actions 2-12", alternative)
            self.assertIn("tasks/netdata.yml", alternative)
            self.assertRegex(alternative, r"(?m)^\| Diagnostic parents \| `otel-1`, `otel-2` \|")
            self.assertRegex(alternative, r"(?m)^\| Diagnostic children \| `metric-1/2`, `search-1/2/3` \|")
            self.assertIn("observability_vm_netdata_admin_allow_from", alternative)
            self.assertNotIn("do not allocate or install a separate diagnostics runtime", alternative)
