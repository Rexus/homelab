"""Verify binary plan and pool review handoff without Terraform, Ansible or a site."""

from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1] / "shared/scripts"
TERRAFORM = r'''#!/usr/bin/env python3
import json, os, pathlib, sys
args = sys.argv[1:]
if args[0].startswith("-chdir="):
    assert args.pop(0).endswith("/terraform/deployments/kubernetes")
with open(os.environ["CALLS"], "a") as log:
    print(json.dumps(args), file=log)
if args[0] == "plan":
    for arg in args:
        if arg.startswith("-out="):
            pathlib.Path(arg[5:]).write_text("binary plan")
elif args[0] == "show":
    assert args[1] == "-json" and pathlib.Path(args[2]).is_file()
    print(pathlib.Path(os.environ["PLAN_JSON"]).read_text() if os.environ.get("PLAN_JSON")
          else '{"synthetic": true}')
    sys.exit(int(os.environ.get("FAIL_SHOW", "0")))
elif args[0] == "apply":
    if os.environ.get("REPLACE_REVIEW"):
        pathlib.Path(args[-1] + ".pool.json").write_text("different")
    sys.exit(int(os.environ.get("FAIL_APPLY", "0")))
'''
CHECKER = r'''
import argparse, json, os, pathlib, sys
parser = argparse.ArgumentParser()
parser.add_argument("mode", choices=["plan", "verify"])
for option in ("root", "environment", "plan-file", "pool", "output", "selection"):
    parser.add_argument("--" + option, required=option != "selection")
a = parser.parse_args()
assert json.load(sys.stdin) == {"synthetic": True}
assert pathlib.Path(a.plan_file).is_file()
assert pathlib.Path(a.pool).is_file() and a.output == a.plan_file + ".pool.json"
with open(os.environ["CALLS"], "a") as log:
    print(json.dumps(["review", a.mode, a.root, a.environment, a.plan_file, a.pool, a.selection]), file=log)
receipt = pathlib.Path(a.output)
if a.mode == "plan":
    receipt.write_text("reviewed")
else:
    assert receipt.read_text() == "reviewed" and pathlib.Path(a.plan_file).read_text() == "binary plan"
if os.environ.get("REFUSE") == a.mode:
    sys.exit(1)
'''


@unittest.skipIf(os.name == "nt", "Requires Bash and native Linux file permissions")
class WorkloadWrappers(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = Path(temp.name) / "workspace with spaces"
        self.tier = base / "verify-tier-2"
        self.scripts = base / "verify-shared/scripts"
        self.log = base / "calls.jsonl"
        shutil.copytree(SCRIPTS / "lib", self.scripts / "lib")
        for script in ("deploy.sh", "kubernetes-cluster.sh", "saved-plan-context.py"):
            shutil.copyfile(SCRIPTS / script, self.scripts / script)
        (self.scripts / "check_workload.py").write_text(CHECKER)
        (self.scripts / "talos-boot-security.py").write_text("import sys\nsys.stdin.read()\n")
        (self.scripts / "check_capacity.py").write_text(
            "import pathlib, sys\nsys.stdin.read()\n"
            "pathlib.Path(sys.argv[sys.argv.index('--output') + 1]).write_text('checked')\n")
        for name, body in (("terraform", TERRAFORM), ("ansible-playbook", "#!/bin/sh\nexit 0\n")):
            tool = base / name
            tool.write_text(body)
            tool.chmod(0o755)
        self.env = dict(PATH=f"{base}:{os.environ['PATH']}", HOME=str(base), CALLS=str(self.log),
                        PROXMOX_API_URL="https://pve.example.invalid", PROXMOX_API_TOKEN_ID="synthetic",
                        PROXMOX_API_TOKEN_SECRET="synthetic")
        for path in ("scripts/check-shared.sh", "ansible/playbooks/control-node.yml",
                     "ansible/inventory/hosts.yml", "ansible/group_vars/all.yml", "ansible/group_vars/talos.yml",
                     "terraform/deployments/kubernetes/terraform.tfvars", "../verify-shared/config/guest-sizes.json",
                     "../verify-shared/templates/proxmox-catalog.tfvars"):
            target = self.tier / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.touch()
        (self.tier / ".deployment-setups").write_text("edge\ncache\n")
        for setup in ("cache", "edge"):
            (self.tier / f"ansible/playbooks/{setup}.yml").touch()
            (self.tier / f"ansible/group_vars/{setup}.yml").touch()
            root = self.tier / "terraform/deployments" / setup
            root.mkdir()
            (root / "terraform.tfvars").touch()

    def invoke(self, *args, ok=True, **env):
        self.log.write_text("")
        script = "kubernetes-cluster.sh" if args[0] in ("plan", "apply") else "deploy.sh"
        result = subprocess.run(["bash", self.scripts / script, *args], cwd=self.tier,
                                env=dict(self.env, **env), input="", text=True, capture_output=True)
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        self.assertEqual(result.returncode == 0, ok, (result.stdout, result.stderr, calls))
        if env.get("FAIL_APPLY") or env.get("REPLACE_REVIEW"):
            self.assertEqual([row[0] for row in calls].count("apply"), 1)
        elif not ok:
            self.assertNotIn("apply", [row[0] for row in calls])
        return calls

    def enroll(self, setup, environment="prod"):
        pool = self.tier / ".terraform/protection" / setup / environment / "pool.json"
        pool.parent.mkdir(parents=True)
        pool.write_text("{}")
        return pool

    def test_unenrolled_default_and_checked_temporary_plan(self):
        args = ("edge", "--terraform-only", "--auto-approve")
        self.assertEqual([c[0] for c in self.invoke(*args)], ["init", "apply"])
        pool = self.enroll("edge")
        calls = self.invoke(*args)
        self.assertEqual([c[0] for c in calls], ["init", "plan", "show", "review", "show", "review", "apply"])
        plan = calls[-1][-1]
        self.assertEqual(calls[3], ["review", "plan", "tier-2/edge", "prod", plan, str(pool), None])
        self.assertEqual(calls[5], ["review", "verify", *calls[3][2:]])
        self.assertFalse(Path(plan).exists())
        current = pool.with_name("applied.pool.json")
        self.assertEqual(current.read_text(), "reviewed")
        self.assertEqual(current.stat().st_mode & 0o077, 0)
        self.invoke(*args, REFUSE="verify", ok=False)
        self.assertEqual(current.read_text(), "reviewed")
        self.invoke(*args, TF_CLI_ARGS_plan="-refresh=false", ok=False)
        self.invoke(*args, REPLACE_REVIEW="1", ok=False)
        self.assertFalse(current.exists())

    def test_selection_requires_pool_and_is_forwarded(self):
        pool = self.enroll("cache", "test")
        pool.unlink()
        selection = pool.with_name("selection.json")
        selection.write_text('{"topology": {"mode": "maintenance"}}')
        for name in ("all", "cache"):
            (self.tier / f"ansible/group_vars/{name}.test.yml").touch()
        args = ("cache", "--env", "test", "--terraform-only", "--auto-approve")
        self.assertEqual(self.invoke(*args, ok=False), [])
        pool.symlink_to(selection)
        self.assertEqual(self.invoke(*args, ok=False), [])
        pool.unlink()
        pool.write_text("{}")
        reviews = [row for row in self.invoke(*args) if row[0] == "review"]
        self.assertEqual([row[1] for row in reviews], ["plan", "verify"])
        for row in reviews:
            self.assertEqual(row[2:4], ["tier-2/cache", "test"])
            self.assertEqual(row[5:], [str(pool), str(selection)])

    def test_saved_guest_and_kubernetes_reviews_cannot_be_dropped(self):
        for setup, filename in (("edge", "edge.tfplan"), ("kubernetes", "talos.tfplan")):
            with self.subTest(setup=setup):
                pool = self.enroll(setup)
                plan = self.tier / ".terraform/plans" / filename
                receipt = Path(str(plan) + ".pool.json")
                apply = (setup, "--plan-file", str(plan), "--terraform-only")
                prepare = (*apply, "--plan-only")
                if setup == "kubernetes":
                    prepare, apply = ("plan",), ("apply",)
                for failure in ({"REFUSE": "plan"}, {"FAIL_SHOW": "1"}):
                    self.invoke(*prepare, ok=False, **failure)
                    self.assertFalse(plan.exists())
                    self.assertFalse(receipt.exists())
                reviewed = self.invoke(*prepare)
                expected = [f"tier-2/{setup}", "prod", str(plan), str(pool), None]
                self.assertIn(["review", "plan", *expected], reviewed)
                self.assertEqual(receipt.stat().st_mode & 0o077, 0)
                self.invoke(*apply, REFUSE="verify", ok=False)
                for path in (pool, receipt, plan):
                    original = path.read_bytes()
                    path.write_text("changed")
                    self.invoke(*apply, ok=False)
                    path.write_bytes(original)
                pool.unlink()
                receipt.unlink()
                self.invoke(*apply, ok=False)
                pool.write_text("{}")
                self.invoke(*apply, ok=False)
                self.invoke(*prepare)
                applied = self.invoke(*apply)
                self.assertIn(["review", "verify", *expected], applied)
                self.assertEqual([r[-1] for r in applied if r[0] == "apply"], [str(plan)])
                self.assertFalse(plan.exists())
                current = pool.with_name("applied.pool.json")
                self.assertEqual(current.read_text(), "reviewed")
                self.assertEqual(current.stat().st_mode & 0o077, 0)
                self.invoke(*prepare)
                self.invoke(*apply, FAIL_APPLY="1", ok=False)
                self.assertFalse(current.exists())
                self.assertEqual(pool.with_name("previous-applied.pool.json").read_text(), "reviewed")

    def test_kubernetes_requires_replan_for_old_binary_or_new_enrollment(self):
        self.invoke("plan")
        context = self.tier / ".terraform/plans/talos.tfplan.context"
        context.unlink()
        self.invoke("apply", ok=False)
        self.invoke("plan")
        pool = self.enroll("kubernetes")
        self.invoke("apply", ok=False)
        pool.unlink()
        applied = self.invoke("apply")
        self.assertNotIn("review", [call[0] for call in applied])
        self.assertFalse(context.exists())

    def test_real_gate_rechecks_a_peer_before_recording_the_guest_apply(self):
        args = ("edge", "--terraform-only", "--plan-file", ".terraform/plans/edge.tfplan")
        self.check_peer("edge", (*args, "--plan-only"), args)

    def test_real_gate_rechecks_a_peer_before_recording_the_kubernetes_apply(self):
        self.tier = self.tier.rename(self.tier.with_name("verify-tier-0"))
        self.check_peer("kubernetes", ("plan",), ("apply",))

    def check_peer(self, setup, prepare, apply):
        from test_workload_pool import APP, K8S, fixture

        baseline, data, reviews, plans = fixture()
        for script in ("check_workload.py", "workload_plan.py", "workload_capacity.py", "check_capacity.py",
                       "check_restoration.py", "guest_plan.py", "proxmox_capacity.py", "guest_sizes.py",
                       "quorum.py", "hardware_sizing.py", "ceph_capacity.py", "outage_analysis.py",
                       "check_inventory.py", "host_inventory.py", "cluster_inventory.py",
                       "storage_qualification.py", "ceph_placement.py", "pve_storage.py", "osd_media.py"):
            shutil.copyfile(SCRIPTS / script, self.scripts / script)
        shutil.copyfile(SCRIPTS.parent / "config/guest-sizes.json", self.scripts.parent / "config/guest-sizes.json")
        (self.scripts / "capacity-model.json").write_text(json.dumps(baseline))
        pool = self.enroll(setup)
        current, other = (K8S, APP) if setup == "kubernetes" else (APP, K8S)
        root = f"{current.split('/')[0]}/{setup}"
        for workload in data["workloads"].values():
            if workload["root"] == current:
                workload["root"] = root
        peer = pool.with_name("peer.json")
        peer.write_text(json.dumps(reviews[other]))
        original = peer.read_bytes()
        data["peerPlans"][other] = dict(file=peer.name, sha256=sha256(original).hexdigest())
        pool.write_text(json.dumps(data))
        source = self.tier / "synthetic.json"
        source.write_text(json.dumps(plans[current]))
        self.env["PLAN_JSON"] = str(source)
        self.invoke(*prepare)
        peer.write_bytes(original + b"\n")
        self.invoke(*apply, ok=False)
        applied = pool.with_name("applied.pool.json")
        self.assertFalse(applied.exists())
        peer.write_bytes(original)
        self.invoke(*apply)
        self.assertEqual(set(json.loads(applied.read_bytes())["reviews"]), {root, other})
        self.assertNotIn(b"unrelated-secret", applied.read_bytes())
