"""Exercise saved-plan and trusted-CI boundaries with disposable command doubles."""

import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

from capacity_fixture import guest_evidence, plan_for, selection
from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


@unittest.skipIf(os.name == "nt", "Requires native Bash and Linux file permissions")
class CiExecution(TierRepositoryTestCase):
    def executable(self, name, content):
        target = self.commands / name
        target.write_text(content)
        target.chmod(0o755)

    def setUp(self):
        super().setUp()
        self.commands = Path(self.temp.name) / "commands"
        self.commands.mkdir()
        self.log = self.commands / "calls.jsonl"
        self.environment = dict(os.environ, PATH=f"{self.commands}:{os.environ['PATH']}",
                                TEST_CI_LOG=str(self.log))
        for name in ("DEPLOYMENT_REPO_DIR", "SHARED_REPO_DIR", "TF_DATA_DIR",
                     "PROXMOX_VE_INSECURE", "PM_VE_INSECURE"):
            self.environment.pop(name, None)

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def test_interactive_preview_ci_and_cancel_use_one_terraform_operation(self):
        self.generate()
        repo = self.root / "verify-tier-2"
        fake = """#!/usr/bin/env python3
import json, os, sys
tool = os.path.basename(sys.argv[0])
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps({'tool': tool, 'args': sys.argv[1:]}) + '\\n')
if tool == 'terraform' and sys.argv[1] == 'apply' and os.getenv('TEST_CANCEL_APPLY') == 'true':
    sys.exit(1)
"""
        for tool in ("terraform", "ansible-playbook"):
            self.executable(tool, fake)
        initialized = subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", "edge"],
                                     cwd=repo, env=self.environment, capture_output=True, text=True)
        self.assertEqual(initialized.returncode, 0, initialized.stdout + initialized.stderr)
        cases = (
            ([], "apply", False, True),
            (["--plan-only"], "plan", False, False),
            (["--auto-approve"], "apply", True, True),
            (["--destroy"], "destroy", False, False),
            (["--destroy", "--plan-only"], "plan", False, False),
            (["--destroy", "--auto-approve"], "destroy", True, False),
        )
        for flags, operation, unattended, configures in cases:
            with self.subTest(flags=flags):
                self.log.write_text("")
                result = subprocess.run(["bash", "scripts/deploy.sh", "edge", *flags],
                                        cwd=repo, env=self.environment, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                initialization = [call["args"] for call in self.calls()
                                  if call["tool"] == "terraform" and call["args"][0] == "init"]
                self.assertEqual(len(initialization), 1)
                self.assertIn("-input=false", initialization[0])
                operations = [call["args"] for call in self.calls() if call["tool"] == "terraform"
                              and call["args"][0] != "init"]
                self.assertEqual(len(operations), 1, operations)
                self.assertEqual(operations[0][0], operation)
                self.assertEqual("-auto-approve" in operations[0], unattended)
                self.assertEqual("-input=false" in operations[0], unattended)
                self.assertEqual("-destroy" in operations[0], "--destroy" in flags and operation == "plan")
                recipes = [call for call in self.calls() if call["tool"] == "ansible-playbook"
                           and call["args"][-1].endswith("/edge.yml")]
                self.assertEqual(bool(recipes), configures)
        self.log.write_text("")
        result = subprocess.run(["bash", "scripts/deploy.sh", "edge"], cwd=repo,
                                env=dict(self.environment, TEST_CANCEL_APPLY="true"),
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(any(call["tool"] == "ansible-playbook" and call["args"][-1].endswith("/edge.yml")
                             for call in self.calls()))

    def capacity_deployment(self, setup, environment="prod"):
        tier = "tier-2" if setup == "cache" else "tier-1"
        self.generate("--repo", "shared", "--repo", tier)
        self.tier = self.root / ("verify-" + tier)
        flags = [] if environment == "prod" else ["--env", environment]
        self.deploy_args = ["bash", "scripts/deploy.sh", setup, *flags]
        self.selected = selection(setup, environment)
        self.show_json = self.commands / "plan.json"
        plan = plan_for(self.selected)
        self.show_json.write_text(json.dumps(plan))
        addresses = {}
        for key, row in zip(self.selected["members"], plan["resource_changes"]):
            nic = row["change"]["after"]["initialization"][0]["ip_config"][0]
            addresses[key] = nic["ipv4"][0]["address"].split("/")[0]
        group = "cache" if setup == "cache" else "software_intake"
        self.targets = self.commands / "targets.json"
        self.targets.write_text(json.dumps({
            group: {"hosts": list(addresses)},
            "_meta": {"hostvars": {key: {"ansible_host": ip, "platform_host_ips": addresses}
                                   for key, ip in addresses.items()}},
        }))
        self.guest_log = self.commands / "guest-calls.jsonl"
        self.environment = {"PATH": self.environment["PATH"], "HOME": self.temp.name,
                            "TEST_TARGETS": str(self.targets), "TEST_GUEST_LOG": str(self.guest_log),
                            "TEST_CI_LOG": str(self.log), "TEST_SHOW_JSON": str(self.show_json)}
        for tool in ("ansible-playbook", "ansible-inventory"):
            self.executable(tool, """#!/usr/bin/env python3
import fcntl, json, os, pathlib, sys
if any(arg.endswith('/control-node.yml') for arg in sys.argv):
    sys.exit(0)
tool = pathlib.Path(sys.argv[0]).name
with open(os.environ['TEST_GUEST_LOG'], 'a') as output:
    output.write(json.dumps([tool, *sys.argv[1:]]) + '\\n')
if not any('/maintenance/' in arg for arg in sys.argv):
    fd = os.open(os.environ['TEST_LOCK_PATH'], os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        pass
    else:
        sys.exit('Released the protection lock before configuration finished')
if tool == 'ansible-inventory':
    assert '--list' in sys.argv and pathlib.Path.cwd().name == 'ansible'
    print(pathlib.Path(os.environ['TEST_TARGETS']).read_text())
else:
    sys.exit(int(os.environ.get('TEST_CONFIGURATION_EXIT', '0')))
""")
        self.executable("terraform", """#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps(args) + '\\n')
if args[0] == 'plan' and '-destroy' not in args:
    pathlib.Path(next(arg[5:] for arg in args if arg.startswith('-out='))).write_bytes(b'checked plan')
elif args[0] == 'show':
    assert args[1] == '-json' and pathlib.Path(args[2]).is_file()
    print(pathlib.Path(os.environ['TEST_SHOW_JSON']).read_text())
    sys.exit(int(os.environ.get('TEST_SHOW_EXIT', '0')))
elif args[0] == 'apply':
    assert pathlib.Path(args[-1]).is_file()
    sys.exit(int(os.environ.get('TEST_APPLY_EXIT', '0')))
""")
        initialized = subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", setup, *flags],
                                     cwd=self.tier, env=self.environment, capture_output=True, text=True)
        self.assertEqual(initialized.returncode, 0, initialized.stdout + initialized.stderr)
        self.directory = self.tier / ".terraform/protection" / setup / environment
        self.directory.mkdir(mode=0o700, parents=True)
        self.environment["TEST_LOCK_PATH"] = str(self.directory)
        self.binding = self.directory / "selection.json"
        self.binding.write_text(json.dumps(self.selected))
        self.binding.chmod(0o600)
        self.receipt = self.directory / "applied.json"
        self.evidence = self.directory / "guests.json"
        self.handoff = self.directory / "handoff.json"
        self.previous = self.directory / "previous-handoff.json"

    def provide_guest_evidence(self):
        self.evidence.write_text(json.dumps(guest_evidence(json.loads(self.receipt.read_text()))))
        self.evidence.chmod(0o600)

    def capacity_run(self, *args, answer="", expect_success=True, **env):
        self.log.write_text("")
        self.guest_log.write_text("")
        result = subprocess.run([*self.deploy_args, *args], cwd=self.tier, env=dict(self.environment, **env),
                                input=answer, capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode == 0, expect_success, result.stdout + result.stderr)
        self.assertFalse(list(self.directory.glob(".review.*")))
        self.last_run = result
        self.guest_calls = [json.loads(line) for line in self.guest_log.read_text().splitlines()]
        return [call[0] for call in self.calls()]

    def test_capacity_checks_interactive_and_unattended_temporary_plans(self):
        self.capacity_deployment("cache")
        checked = ["init", "plan", "show"]
        self.assertEqual(self.capacity_run("--plan-only"), checked)
        self.assertEqual(self.capacity_run(answer="no\n", expect_success=False), checked)
        self.assertFalse(self.receipt.exists())
        self.assertEqual(self.capacity_run(answer="yes\n", expect_success=False), checked + ["apply"])
        self.assertIn("guests.json", self.last_run.stderr)
        self.assertIn("--ansible-only", self.last_run.stderr)
        self.assertFalse(self.guest_calls)
        calls = self.calls()
        self.assertEqual(calls[-1], ["apply", "-input=false", "-lock-timeout=60s", calls[-2][-1]])
        self.assertFalse(Path(calls[-1][-1]).exists())
        receipt = self.receipt.read_bytes()
        self.assertEqual(self.receipt.stat().st_mode & 0o077, 0)
        self.assertEqual(json.loads(receipt)["planSHA256"], hashlib.sha256(b"checked plan").hexdigest())
        self.assertEqual(self.capacity_run("--auto-approve", expect_success=False, TEST_SHOW_EXIT="1"), checked)
        self.assertEqual(self.receipt.read_bytes(), receipt)
        self.assertEqual(self.capacity_run("--auto-approve", expect_success=False, TEST_APPLY_EXIT="4"),
                         checked + ["apply"])
        self.assertFalse(self.receipt.exists())
        self.assertEqual((self.directory / "previous-applied.json").read_bytes(), receipt)

    def test_capacity_binding_and_bypass_guards_include_standalone_intake(self):
        self.capacity_deployment("intake", "test")
        for key, value in (("TF_CLI_ARGS", "-target=module.vms"), ("TF_CLI_ARGS_plan", "-refresh=false"),
                           ("TF_CLI_ARGS_apply", "-replace=module.vms")):
            with self.subTest(key=key):
                self.assertEqual(self.capacity_run("--auto-approve", expect_success=False, **{key: value}), [])
        override = self.tier / "override.env"
        override.write_text((self.tier / ".env.local").read_text() + "\nTF_CLI_ARGS_plan=-refresh=false\n")
        self.assertEqual(self.capacity_run("--env-file", str(override), "--plan-only", expect_success=False), [])
        self.assertEqual(self.capacity_run("--terraform-only", "--auto-approve"),
                         ["init", "plan", "show", "apply"])
        self.assertEqual(json.loads(self.receipt.read_text())["bindingSHA256"],
                         hashlib.sha256(self.binding.read_bytes()).hexdigest())
        local = self.binding.rename(self.commands / "external-selection.json")
        self.binding.symlink_to(local)
        self.assertEqual(self.capacity_run("--plan-only", expect_success=False), [])
        self.binding.unlink()
        self.assertEqual(self.capacity_run("--plan-only", expect_success=False), [])
        self.assertEqual(self.capacity_run("--auto-approve", expect_success=False), [])
        self.assertEqual(self.capacity_run("--ansible-only", expect_success=False), [])
        self.assertFalse(self.guest_calls)
        self.assertEqual(self.capacity_run("--recipe", "maintenance"), [])
        self.assertTrue(self.guest_calls[-1][-1].endswith("/maintenance/intake.yml"))
        self.assertEqual(self.capacity_run("--destroy", "--plan-only"), ["init", "plan"])
        self.assertTrue(self.receipt.exists())
        self.assertEqual(self.capacity_run("--destroy", "--auto-approve"), ["init", "destroy"])
        self.assertFalse(self.receipt.exists())

    def test_capacity_saved_plan_rechecks_and_retries_only_the_approved_configuration(self):
        self.capacity_deployment("cache")
        plan = self.tier / ".terraform/plans/ci-123-cache.tfplan"
        args = ["--plan-file", str(plan)]
        review = Path(str(plan) + ".capacity.json")
        self.assertEqual(self.capacity_run("--plan-only", *args), ["init", "plan", "show"])
        self.assertFalse(self.receipt.exists())
        self.assertEqual(review.stat().st_mode & 0o077, 0)
        linked_plan = plan.with_name("linked.tfplan")
        linked_plan.symlink_to(plan)
        self.assertEqual(self.capacity_run("--plan-file", str(linked_plan), expect_success=False), [])
        for path in (self.binding, review, plan):
            with self.subTest(changed=path):
                original = path.read_bytes()
                path.write_bytes(original + b"\n")
                self.assertNotIn("apply", self.capacity_run(*args, expect_success=False))
                self.assertFalse(self.receipt.exists())
                path.write_bytes(original)
        self.assertEqual(self.capacity_run(*args, expect_success=False),
                         ["init", "show", "apply"])
        self.assertFalse(plan.exists())
        self.assertIn("--plan-file", self.last_run.stderr)
        self.assertFalse(self.guest_calls)
        self.assertTrue(Path(str(plan) + ".applied.context").is_file())
        self.provide_guest_evidence()
        self.assertEqual(self.capacity_run(*args, expect_success=False, TEST_CONFIGURATION_EXIT="7"), ["init"])
        self.assertEqual(self.last_run.returncode, 7)
        self.assertTrue(self.guest_calls[-1][-1].endswith("/playbooks/cache.yml"))
        released = self.handoff.read_bytes()
        applied = json.loads(self.receipt.read_text())
        self.assertTrue(applied.pop("appliedAt"))
        self.assertEqual(json.loads(review.read_text()), applied)
        original = self.receipt.read_bytes()
        self.receipt.write_text("{}")
        self.assertEqual(self.capacity_run(*args, expect_success=False), ["init"])
        self.assertFalse(self.handoff.exists())
        self.receipt.write_bytes(original)
        self.assertEqual(self.capacity_run(*args, expect_success=False), ["init"])
        self.assertFalse(any(call[0] == "ansible-playbook" for call in self.guest_calls))
        self.assertEqual(self.previous.read_bytes(), released)
        self.provide_guest_evidence()
        self.assertEqual(self.capacity_run(*args), ["init"])
        self.assertTrue(self.handoff.is_file())
        self.assertFalse(Path(str(plan) + ".applied.context").exists())
        self.assertEqual(self.capacity_run("--plan-only", *args), ["init", "plan", "show"])
        invalid = plan_for(self.selected)
        invalid["complete"] = False
        self.show_json.write_text(json.dumps(invalid))
        self.assertEqual(self.capacity_run("--plan-only", *args, expect_success=False), ["init", "plan", "show"])
        for path in (plan, review, Path(str(plan) + ".context")):
            self.assertFalse(path.exists())

    def test_guest_handoff_uses_effective_intake_inventory_and_variables_before_ssh_reset(self):
        self.capacity_deployment("intake", "test")
        known_hosts = Path(self.temp.name) / ".ssh/known_hosts"
        known_hosts.parent.mkdir()
        known_hosts.touch()
        self.executable("ssh-keygen", "#!/bin/sh\nexit 99\n")
        inventory = self.tier / "alternate-hosts.yml"
        shutil.copyfile(self.tier / "ansible/inventory/hosts.yml", inventory)
        override = self.tier / "override.yml"
        override.write_text("{}\n")
        inputs = ["--inventory", inventory.name, "--ansible-vars", override.name]
        self.assertEqual(self.capacity_run(*inputs, "--terraform-only", "--auto-approve"),
                         ["init", "plan", "show", "apply"])
        self.assertFalse(self.guest_calls)
        self.provide_guest_evidence()
        args = [*inputs, "--ansible-only", "--reset-known-hosts"]
        self.assertEqual(self.capacity_run(*args), [])
        inspect, reset, install = self.guest_calls
        self.assertEqual(inspect[0], "ansible-inventory")
        self.assertTrue(reset[-1].endswith("/reset-known-hosts.yml"))
        self.assertEqual(install[-1], str(self.tier / "ansible/playbooks/intake.yml"))
        self.assertEqual(self.handoff.stat().st_mode & 0o077, 0)
        for call in (inspect, install):
            self.assertEqual(call[call.index("-i") + 1], str(inventory))
            self.assertEqual([arg for arg in call if arg.startswith("@")], [
                *["@" + str(self.tier / "ansible/group_vars" / f"{stem}.yml")
                  for stem in ("all", "intake", "all.test", "intake.test")], "@" + str(override)])

        # A previous release cannot authorize a different effective target or linked evidence.
        original = self.targets.read_text()
        self.targets.write_text(original.replace("192.0.2.11", "192.0.2.88"))
        self.provide_guest_evidence()
        self.assertEqual(self.capacity_run(*args, expect_success=False), [])
        self.assertEqual([call[0] for call in self.guest_calls], ["ansible-inventory"])
        self.assertFalse(self.handoff.exists())
        self.targets.write_text(original)
        for path in (self.binding, self.receipt, self.evidence, self.previous):
            with self.subTest(path=path):
                local = path.rename(self.commands / path.name)
                path.symlink_to(local)
                self.assertEqual(self.capacity_run(*args, expect_success=False), [])
                self.assertFalse(self.guest_calls)
                path.unlink()
                local.rename(path)
        self.provide_guest_evidence()
        self.assertEqual(self.capacity_run(*args, "--playbook", "deployment/intake.yml"), [])
        self.assertTrue(self.guest_calls[-1][-1].endswith("/deployment/intake.yml"))
        self.assertEqual(self.capacity_run("--destroy", "--auto-approve"), ["init", "destroy"])
        self.assertFalse(self.handoff.exists())

    def test_only_the_owning_cache_recipe_can_release_a_guest(self):
        import fcntl

        self.capacity_deployment("cache")
        self.assertEqual(self.capacity_run("--auto-approve", expect_success=False),
                         ["init", "plan", "show", "apply"])
        args = ["--ansible-only", "--playbook", "deployment/outbound-cache.yml"]
        self.assertEqual(self.capacity_run(*args, expect_success=False), [])
        self.assertIn("guests.json", self.last_run.stderr)
        self.assertFalse(self.guest_calls)
        self.provide_guest_evidence()
        lock = os.open(self.directory, os.O_RDONLY)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(self.capacity_run(*args, expect_success=False), [])
            self.assertIn("Cannot lock", self.last_run.stderr)
            self.assertFalse(self.guest_calls)
        finally:
            os.close(lock)
        self.assertEqual(self.capacity_run(*args), [])
        self.assertTrue(self.guest_calls[-1][-1].endswith("/deployment/outbound-cache.yml"))
        self.assertEqual(self.capacity_run("--recipe", "maintenance", *args, expect_success=False), [])
        self.assertFalse(self.guest_calls)
        self.assertEqual(self.capacity_run("--ansible-only", "--playbook", "maintenance/cache.yml"), [])
        self.assertEqual([call[0] for call in self.guest_calls], ["ansible-playbook"])
        self.deploy_args[2] = "edge"
        self.assertEqual(self.capacity_run(*args, expect_success=False), [])
        self.assertIn("owning", self.last_run.stderr)
        self.assertFalse(self.guest_calls)

    def test_saved_plan_is_private_context_bound_invalidated_and_consumed(self):
        self.generate()
        repo = self.root / "verify-tier-0"
        for stem in ("inventory/hosts", "group_vars/all", "group_vars/foundation"):
            shutil.copyfile(repo / f"ansible/{stem}.yml.example", repo / f"ansible/{stem}.yml")
        for stem in ("all", "foundation"):
            (repo / f"ansible/group_vars/{stem}.test.yml").write_text("{}\n")
        root = repo / "terraform/deployments/foundation"
        shutil.copyfile(root / "terraform.tfvars.example", root / "terraform.tfvars")
        self.executable("ansible-playbook", "#!/bin/sh\nexit 0\n")
        self.executable("terraform", """#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps(args) + '\\n')
if args[0] == 'plan':
    if os.environ.get('TEST_FAIL_PLAN') == 'true':
        sys.exit(1)
    for arg in args:
        if arg.startswith('-out='):
            pathlib.Path(arg[5:]).write_text('disposable saved plan')
""")
        env = dict(self.environment, PROXMOX_API_URL="https://pve.invalid:8006/",
                   PROXMOX_API_TOKEN_ID="test@pve!fixture", PROXMOX_API_TOKEN_SECRET="fixture-only")

        def run(*args, overrides=None):
            return subprocess.run(["bash", "scripts/deploy.sh", "foundation", "--terraform-only", *args],
                                  cwd=repo, env=dict(env, **(overrides or {})), capture_output=True, text=True)

        plan = repo / ".terraform/plans/review.tfplan"
        context = Path(str(plan) + ".context")
        arguments = ["--plan-file", str(plan)]
        for path in ("outside.tfplan", ".terraform/plans/../outside.tfplan"):
            result = run("--plan-only", "--plan-file", path)
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(self.calls())
        result = run("--plan-only", *arguments)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(context.is_file())
        self.assertEqual(plan.stat().st_mode & 0o077, 0)
        self.assertFalse(any(call[0] == "apply" for call in self.calls()))
        result = run("--env", "test", *arguments)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Saved plan context does not match", result.stderr)
        self.assertTrue(plan.is_file())
        local_vars = repo / "ansible/group_vars/foundation.yml"
        original = local_vars.read_text()
        local_vars.write_text(original + "\n# changed after review\n")
        changed = run(*arguments)
        self.assertNotEqual(changed.returncode, 0)
        self.assertIn("Saved plan context does not match", changed.stderr)
        self.assertFalse(any(call[0] == "apply" for call in self.calls()))
        local_vars.write_text(original)
        result = run(*arguments)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        apply = next(call for call in self.calls() if call[0] == "apply")
        self.assertEqual(apply, ["apply", "-input=false", "-lock-timeout=60s", str(plan)])
        self.assertFalse(plan.exists())
        self.assertFalse(context.exists())
        self.assertNotEqual(run(*arguments).returncode, 0)
        self.assertEqual(run("--plan-only", *arguments).returncode, 0)
        result = run("--plan-only", *arguments, overrides={"TEST_FAIL_PLAN": "true"})
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(plan.exists())
        self.assertFalse(context.exists())

    def test_successful_infrastructure_can_resume_failed_configuration_without_reapply(self):
        self.generate()
        repo = self.root / "verify-tier-0"
        for stem in ("inventory/hosts", "group_vars/all", "group_vars/foundation"):
            shutil.copyfile(repo / f"ansible/{stem}.yml.example", repo / f"ansible/{stem}.yml")
        root = repo / "terraform/deployments/foundation"
        shutil.copyfile(root / "terraform.tfvars.example", root / "terraform.tfvars")
        self.executable("ansible-playbook", """#!/bin/sh
case "$*" in *control-node.yml*) exit 0;; esac
exit "${TEST_CONFIGURATION_EXIT:-0}"
""")
        self.executable("terraform", """#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps(args) + '\\n')
for arg in args:
    if arg.startswith('-out='):
        pathlib.Path(arg[5:]).write_text('saved plan')
""")
        env = dict(self.environment, PROXMOX_API_URL="https://pve.invalid:8006/",
                   PROXMOX_API_TOKEN_ID="test@pve!fixture", PROXMOX_API_TOKEN_SECRET="fixture-only")
        args = ["bash", "scripts/deploy.sh", "foundation", "--plan-file", ".terraform/plans/retry.tfplan"]
        result = subprocess.run(args + ["--plan-only"], cwd=repo, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        result = subprocess.run(args, cwd=repo, env=dict(env, TEST_CONFIGURATION_EXIT="7"),
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 7, result.stdout + result.stderr)
        marker = repo / ".terraform/plans/retry.tfplan.applied.context"
        self.assertTrue(marker.is_file())
        result = subprocess.run(args, cwd=repo, env=env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(sum(call[0] == "apply" for call in self.calls()), 1)
        self.assertFalse(marker.exists())

    def test_trusted_ci_rejects_implicit_trust_dirty_shared_and_cleans_job_secrets(self):
        repo = self.commands / "tier-0"
        shared = self.commands / "shared"
        (repo / "scripts").mkdir(parents=True)
        (shared / "scripts").mkdir(parents=True)
        (repo / ".deployment-setups").write_text("foundation\n")
        (repo / "approved.env").write_text("# Non-secret deployment settings only\n")
        self.executable("git", """#!/usr/bin/env python3
import os, sys
if 'rev-parse' in sys.argv:
    print('a' * 40)
if 'diff' in sys.argv and 'shared' in ' '.join(sys.argv) and os.getenv('TEST_DIRTY_SHARED'):
    sys.exit(1)
""")
        self.executable("vault", """#!/usr/bin/env python3
import json, os, sys
args = sys.argv[1:]
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps(args) + '\\n')
if args[0] == 'write':
    assert sys.stdin.read() == 'fixture-id-token'
    print('fixture-vault-token')
elif args[:2] == ['kv', 'get']:
    print('fixture-secret')
""")
        deploy = shared / "scripts/deploy.sh"
        deploy.write_text("""#!/usr/bin/env python3
import json, os, pathlib, sys
key = pathlib.Path(os.environ['ANSIBLE_PRIVATE_KEY_FILE'])
assert key.read_text().strip() == 'fixture-secret'
assert key.stat().st_mode & 0o077 == 0
assert 'VAULT_ID_TOKEN' not in os.environ
with open(os.environ['TEST_CI_LOG'], 'a') as output:
    output.write(json.dumps(['deploy', sys.argv[1:], str(key)]) + '\\n')
sys.exit(int(os.environ.get('TEST_DEPLOY_EXIT', '0')))
""")
        # The entry point invokes Bash, so use a shell adapter around the test double.
        deploy.rename(shared / "scripts/deploy-fixture.py")
        deploy.write_text('#!/bin/sh\nexec python3 "$IAC_SHARED_DIR/scripts/deploy-fixture.py" "$@"\n')
        env = dict(self.environment, IAC_TRUST_CI_CONTROL_PLANE="true", IAC_REPOSITORY_DIR=str(repo),
                   IAC_SHARED_DIR=str(shared), IAC_SHARED_REVISION="a" * 40, IAC_SETUP="foundation",
                   IAC_ENV_FILE=str(repo / "approved.env"), VAULT_ADDR="https://vault.invalid",
                   VAULT_CACERT=str(repo / "ca.pem"), VAULT_ROLE="tier0", VAULT_SECRET_PATH="kv/ci/tier0",
                   VAULT_ID_TOKEN="fixture-id-token", CI_COMMIT_SHA="a" * 40,
                   CI_PIPELINE_ID="123", CI_COMMIT_REF_PROTECTED="true")

        def run(overrides=None):
            return subprocess.run(["bash", str(UPSTREAM / "shared/scripts/gitlab-iac.sh"), "plan"],
                                  cwd=repo, env=dict(env, **(overrides or {})), capture_output=True, text=True)

        for denied in ({"IAC_TRUST_CI_CONTROL_PLANE": "false"}, {"CI_COMMIT_REF_PROTECTED": "false"},
                       {"CI_DEBUG_TRACE": "true"}, {"VAULT_SKIP_VERIFY": "true"},
                       {"TF_VAR_proxmox_api_token_secret": "old-credential"},
                       {"TEST_DIRTY_SHARED": "true"}):
            self.assertNotEqual(run(denied).returncode, 0)
            self.assertFalse(self.calls())
        for status in (0, 7):
            self.log.unlink(missing_ok=True)
            result = run({"TEST_DEPLOY_EXIT": str(status)})
            self.assertEqual(result.returncode, status, result.stdout + result.stderr)
            call = next(call for call in self.calls() if call[0] == "deploy")
            self.assertIn("--plan-only", call[1])
            self.assertIn(".terraform/plans/ci-123-foundation.tfplan", call[1])
            self.assertFalse(Path(call[2]).exists())
            self.assertIn(["token", "revoke", "-self"], self.calls())
            self.assertNotIn("fixture-secret", result.stdout + result.stderr + self.log.read_text())


if __name__ == "__main__":
    unittest.main()
