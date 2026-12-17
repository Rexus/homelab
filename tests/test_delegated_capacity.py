"""Run the generated Tier 0 writer and Shared wrapper with isolated provider doubles."""

from copy import deepcopy
from datetime import datetime, timedelta, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest

from capacity_fixture import selection, plan_for
from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM

if os.name == "posix":
    import pwd
    sys.path.insert(0, str(UPSTREAM / "tier-0/scripts/lib"))
    import template_baseline as baseline


def store(path, value):
    path.write_text(json.dumps(value))
    path.chmod(0o600)
    return sha256(path.read_bytes()).hexdigest()


@unittest.skipUnless(os.name == "posix", "Protected writer requires Linux")
class DelegatedCapacityCase(TierRepositoryTestCase):
    def qualify(self, image_sha, plan_sha):
        source = self.plan["variables"]["proxmox_template_catalog"]["value"]["9101"]
        baseline.publish(self.registry, {"linux": dict(source, vm_id=9101, sha256=image_sha)},
                         plan_sha, endpoint=self.endpoint)
        candidate = baseline.read_registry(self.registry)["candidates"]["linux"]
        now = datetime.now(timezone.utc)
        evidence = dict(candidate, profileRevision="profile-1", observedAt=now.isoformat(),
                        approvedAt=now.isoformat(), expiresAt=(now + timedelta(hours=1)).isoformat(),
                        approvedBy="fixture", changeId="qualify-" + image_sha[:8],
                        observedImageSHA256=candidate["imageSHA256"], cloneVmid=8158, rollback="restore",
                        checks={k: True for k in baseline.QUALIFICATION_CHECKS})
        return baseline.qualify(self.registry, "linux", evidence)["revision"]

    def replace_template(self, revision, image_sha, plan_sha):
        baseline.withdraw(self.registry, "linux", revision)
        return self.qualify(image_sha, plan_sha)

    def prepare(self, setup="cache"):
        tier = "tier-2" if setup == "cache" else "tier-1"
        self.generate("--repo", "shared", "--repo", "tier-0", "--repo", tier)
        self.tier = self.root / ("verify-" + tier)
        self.control = self.root / "verify-tier-0"
        self.setup = setup
        self.launch = [sys.executable, "-I", "scripts/delegated-capacity.py"]
        self.args = ["--setup", setup, "--environment", "prod"]
        self.scope = self.control / ".terraform/protection/delegation" / setup / "prod"
        self.scope.mkdir(mode=0o700, parents=True)
        self.registry = self.control / ".terraform/protection/template-baselines.json"
        self.selection = selection(setup)
        self.private = self.tier / ".terraform/protection" / setup / "prod"
        self.private.mkdir(mode=0o700, parents=True)
        self.binding = self.private / "selection.json"
        self.plan = plan_for(self.selection)
        variables = self.plan["variables"]
        self.endpoint = "https://provider.invalid"
        credentials = dict(PROXMOX_API_URL=self.endpoint, PROXMOX_API_TOKEN_ID="writer!fixture",
                           PROXMOX_API_TOKEN_SECRET="private-fixture")
        variables.update({k.lower(): {"value": value} for k, value in credentials.items()})
        keys = ["test-public-key"]
        variables.update(ssh_public_keys={"value": keys}, ssh_public_key_files={"value": []})
        self.revision = self.qualify("d" * 64, "e" * 64)
        now = datetime.now(timezone.utc)
        expiry = (now + timedelta(hours=1)).isoformat()
        self.selection["guestProfiles"]["linux"]["revision"] = self.revision
        store(self.binding, self.selection)
        self.tools = self.parent / "commands"
        self.tools.mkdir()
        self.log = self.tools / "calls"
        self.env = dict(credentials, HOME=self.temp.name, PATH=str(self.tools) + ":" + os.environ["PATH"],
                        TF_CLI_ARGS_plan="-destroy", BASH_ENV="/untrusted", TF_VAR_proxmox_api_url="untrusted")
        for tool, body in (("ansible-playbook", "import sys\nassert any(s.endswith('/control-node.yml') for s in sys.argv)"),
                           ("terraform", r"""
from pathlib import Path
import os, sys
root = Path(__file__).parent
command = sys.argv[1]
assert not any(k in os.environ for k in ("BASH_ENV", "TF_CLI_ARGS_plan"))
with (root / "calls").open("a") as out:
    print(command, file=out)
if command == "workspace":
    assert sys.argv[2] == "show"
    print("other" if (root / "workspace").exists() else "default")
if command == "plan":
    Path(next(a[5:] for a in sys.argv if a.startswith("-out="))).write_bytes(b"plan")
if command == "show":
    print((root / "show.json").read_text())
    # Revoke while Shared rechecks the plan under the workspace lock.
    if (root / "revoke").exists() and os.getenv("HOMELAB_DELEGATED_REQUEST"):
        Path((root / "revoke").read_text()).write_text("{}")
if command == "apply":
    assert Path(sys.argv[-1]).read_bytes() == b"plan"
    if (root / "fail").exists():
        sys.exit(1)
    (Path(os.environ["TF_DATA_DIR"].replace("/data/", "/state/")) / "terraform.tfstate").write_text("fixture")
""")):
            path = self.tools / tool
            path.write_text("#!/usr/bin/env python3\n" + body + "\n")
            path.chmod(0o755)
        subprocess.run(["bash", "scripts/init-local-files.sh", "--setup", setup], cwd=self.tier,
                       capture_output=True, check=True)
        self.inputs = self.tier / "terraform/deployments" / setup / "terraform.tfvars.json"
        vms = variables["vm_instances"]["value"]
        store(self.inputs, {"vm_instances": vms, "ssh_public_keys": keys})
        snapshot = self.invoke("snapshot")
        self.request = dict(project="project-a", setup=setup, environment="prod", requesterIdentity="operator",
                            changeId="fixture-change-1", securityProfileRevision="profile-1", **snapshot, members={})
        for key, module, row in zip(vms, self.plan["planned_values"]["root_module"]["child_modules"],
                                    self.plan["resource_changes"]):
            vm = module["resources"][0]["values"]
            vm.update(cpu=[{"cores": 4, "sockets": 1}], memory=[{"dedicated": 4096}])
            vm["initialization"][0]["user_account"] = [{"username": "automation", "keys": keys}]
            row["change"]["after"] = deepcopy(vm)
            self.request["members"][key] = dict(cores=4, memoryMiB=4096, baseline=self.revision,
                                                disksGiB={d["interface"]: d["size"] for d in vm["disk"]})
        quota = dict(cores=8, members=2, memoryMiB=8192, diskGiB=560)
        self.policy = dict(project="project-a", setup=setup, environment="prod", requesters=["operator"],
                           securityProfileRevision="profile-1", configurationRevision=snapshot["configurationRevision"],
                           executionIdentity=pwd.getpwuid(os.geteuid()).pw_name, quota=quota, providerUrl=self.endpoint,
                           providerTokenId=credentials["PROXMOX_API_TOKEN_ID"], datastores=["local"],
                           attachments=[{"bridge": "vmbr0", "vlanId": 22}])
        self.decision = dict(validFrom=now.isoformat(), expiresAt=expiry, authenticatedRequester="operator",
                             authenticated=True, granted=True, scopePermitted=True, writerAuthorized=True,
                             protectedBaselinePolicyRespected=True, availableAfterReserve=dict(quota))
        self.authorize()

    def authorize(self):
        self.raw = json.dumps(self.request).encode()
        self.decision.update(policySHA256=store(self.scope / "policy.json", self.policy),
                             requestSHA256=sha256(self.raw).hexdigest())
        store(self.scope / "decision.json", self.decision)
        self.run_dir = self.scope / "runs" / self.decision["requestSHA256"]

    def reauthorize(self, change_id, revision):
        self.selection["guestRequest"]["changeId"] = self.request["changeId"] = change_id
        self.selection["guestProfiles"]["linux"]["revision"] = revision
        for member in self.request["members"].values():
            member["baseline"] = revision
        store(self.binding, self.selection)
        self.request.update(self.invoke("snapshot"))
        self.policy["configurationRevision"] = self.request["configurationRevision"]
        self.authorize()

    def invoke(self, action, *, accepted=True, raw=None):
        store(self.tools / "show.json", self.plan)
        result = subprocess.run([*self.launch, action, *self.args], input=self.raw if raw is None and action != "snapshot"
                                else raw or b"", env=self.env, cwd=self.control, capture_output=True, timeout=30)
        self.assertNotIn(b"private-fixture", result.stdout + result.stderr)
        if not accepted:
            self.assertEqual((result.returncode, result.stdout, result.stderr), (1, b"", b'{"status":"refused"}\n'))
            return
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = json.loads(result.stdout)
        if action != "snapshot":
            self.assertEqual(payload, {"status": "planned" if action == "plan" else "applied",
                                       "requestSHA256": self.decision["requestSHA256"]})
        return payload


class Delegation(DelegatedCapacityCase):
    def test_two_cache_slots_one_write_no_replay(self):
        self.prepare()
        self.invoke("plan")
        projected = json.loads((self.run_dir / "capacity.tfvars.json").read_text())["vm_instances"]
        self.assertEqual({key: vm["memory"] for key, vm in projected.items()}, {"cache-1": 4096, "cache-2": 4096})
        self.invoke("apply")
        self.invoke("apply", accepted=False)
        self.assertEqual(self.log.read_text().splitlines().count("apply"), 1)
        self.assertTrue((self.private / "applied.json").exists())
        self.assertTrue((self.run_dir / "completed.json").exists())
        self.assertFalse((self.private / "handoff.json").exists())

    def test_intake_retains_original_approval_after_retirement(self):
        self.prepare("intake")
        self.invoke("plan")
        self.invoke("apply")
        state = self.tier / ".terraform/state/intake/prod/terraform.tfstate"
        state.unlink()
        self.invoke("snapshot", accepted=False)
        state.write_text("fixture")
        baseline.withdraw(self.registry, "linux", self.revision)
        self.reauthorize("denied-new-clone", self.revision)
        self.invoke("plan", accepted=False)
        self.reauthorize("retained-change", self.revision)
        change = self.plan["resource_changes"][0]["change"]
        change.update(actions=["update"], before=deepcopy(change["after"]))
        change["before"]["cpu"][0]["cores"] = 2
        self.plan["variables"]["proxmox_template_catalog"]["value"].clear()
        self.invoke("plan")
        change["before"]["disk"][0]["size"] += 1
        self.invoke("apply", accepted=False)
        change["before"]["disk"][0]["size"] -= 1
        change["before"]["started"] = False
        self.invoke("apply", accepted=False)
        change["before"]["started"] = True
        self.invoke("apply")
        self.assertEqual(self.log.read_text().splitlines().count("apply"), 2)

    def test_approval_scope_quota_and_caller_isolation(self):
        self.prepare()
        for raw in (self.raw + b"{}", self.raw.replace(b"{", b'{"setup":"cache",', 1),
                    json.dumps(dict(self.request, argv=["destroy"])).encode(), self.raw + b" "):
            self.invoke("plan", raw=raw, accepted=False)
        for obj, key, bad in ((self.request, "project", "b"), (self.request, "securityProfileRevision", "old"),
                              (self.request, "requesterIdentity", "wrong"), (self.request, "setup", "intake"),
                              (self.request, "changeId", "other"), (self.request, "members", {}),
                              (self.decision, "expiresAt", "2000-01-01T00:00:00Z"),
                              (self.decision, "scopePermitted", False), (self.decision, "writerAuthorized", False),
                              (self.decision["availableAfterReserve"], "members", 1),
                              (self.policy, "executionIdentity", "unknown"), (self.policy, "providerTokenId", "wrong"),
                              (self.policy["quota"], "diskGiB", 559),
                              (self.request["members"]["cache-1"], "cores", True),
                              (self.request["members"]["cache-1"], "baseline", "0" * 64)):
            with self.subTest(field=key):
                old, obj[key] = obj[key], bad
                self.authorize()
                self.invoke("plan", accepted=False)
                obj[key] = old
        self.authorize()
        self.selection["rule"] = "different"
        store(self.binding, self.selection)
        self.invoke("plan", accepted=False)
        self.assertFalse(self.log.exists())

    def test_refuse_unapproved_workspace(self):
        self.prepare()
        (self.tools / "workspace").touch()
        self.invoke("plan", accepted=False)
        self.assertNotIn("plan", self.log.read_text().splitlines())

    def test_revocation_under_lock_blocks_the_final_write(self):
        self.prepare()
        self.invoke("plan")
        (self.tools / "revoke").write_text(str(self.scope / "decision.json"))
        self.invoke("apply", accepted=False)
        self.assertNotIn("apply", self.log.read_text().splitlines())

    def test_changed_plan_scope_state_and_partial_failure(self):
        self.prepare()
        self.invoke("plan")
        final = self.plan["planned_values"]["root_module"]["child_modules"][0]["resources"][0]["values"]
        delta = self.plan["resource_changes"][0]["change"]
        catalog = self.plan["variables"]["proxmox_template_catalog"]["value"]["9101"]
        for obj, field, wrong in ((delta["after"]["cpu"][0], "cores", 8), (final["memory"][0], "dedicated", 1),
                                  (delta, "actions", ["delete", "create"]), (catalog, "tags", ["different"]),
                                  (delta["after_unknown"], "cpu", True),
                                  (delta["after"]["initialization"][0]["user_account"][0], "keys", ["other"])):
            with self.subTest(field=field):
                old, obj[field] = obj.get(field), wrong
                self.invoke("apply", accepted=False)
                if old is None:
                    del obj[field]
                else:
                    obj[field] = old
        state = self.tier / ".terraform/state/cache/prod/terraform.tfstate"
        state.write_text("changed")
        self.invoke("apply", accepted=False)
        state.unlink()
        (self.tools / "fail").touch()
        self.invoke("apply", accepted=False)
        self.assertTrue((self.run_dir / "attempted").exists())
        self.invoke("apply", accepted=False)
        self.assertEqual(self.log.read_text().splitlines().count("apply"), 1)
        self.assertFalse((self.run_dir / "completed.json").exists())
        self.raw += b" "
        self.decision["requestSHA256"] = sha256(self.raw).hexdigest()
        store(self.scope / "decision.json", self.decision)
        self.invoke("plan", accepted=False)
        self.assertEqual(self.log.read_text().splitlines().count("plan"), 1)
