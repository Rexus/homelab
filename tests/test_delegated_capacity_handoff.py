"""Exercise a single protected request through generated Tier 0, Shared and consumer entry points."""

from copy import deepcopy
from hashlib import sha256
import json
import subprocess
import sys
from unittest.mock import patch

from capacity_fixture import guest_evidence, install_guest_tools
from test_capacity import readback
from test_delegated_capacity import DelegatedCapacityCase, store


class DelegatedHandoff(DelegatedCapacityCase):
    def test_cache_pair(self):
        self.exercise("cache", {"cache-1": "192.0.2.11", "cache-2": "192.0.2.12"})

    def test_publication_worker(self):
        self.exercise("intake", {"intake-1": "192.0.2.11"})

    def exercise(self, setup, addresses):
        self.prepare(setup)
        self.state = self.tier / ".terraform/state" / setup / "prod/terraform.tfstate"
        self.receipt = self.private / "applied.json"
        self.release = self.private / "handoff.json"
        self.samples = self.private / "guests.json"
        self.check_creation_refusals()

        # A reviewed plan cannot outlive template approval, even with an unchanged VMID and title.
        self.reauthorize("old-plan", self.revision)
        self.invoke("plan")
        origin = self.replace_template(self.revision, "a" * 64, "b" * 64)
        self.assertNotEqual(origin, self.revision)
        self.invoke("apply", accepted=False)
        self.assertFalse(self.receipt.exists())
        self.assertNotIn("apply", self.log.read_text().splitlines())

        self.reauthorize("create", origin)
        self.invoke("plan")
        self.invoke("apply")
        self.applied = json.loads(self.receipt.read_bytes())
        completed = json.loads((self.run_dir / "completed.json").read_bytes())
        self.assertEqual(completed["requestSHA256"], sha256(self.raw).hexdigest())
        self.assertEqual(completed["appliedAt"], self.applied["appliedAt"])
        self.assertEqual(completed["planSHA256"], self.applied["planSHA256"])
        self.assertEqual(self.applied["bindingSHA256"], sha256(self.binding.read_bytes()).hexdigest())
        self.assertEqual({m["key"]: m["guest"]["revision"] for m in self.applied["members"]},
                         dict.fromkeys(addresses, origin))
        groups = self.applied["proxmox_ha_protection"]
        if setup == "cache":
            self.assertEqual(groups["cache-separate"]["members"], self.selection["members"])
        else:
            self.assertEqual(groups, {})
        self.assertFalse(self.release.exists())

        # A later publication changes eligibility for new guests only.
        successor = self.replace_template(origin, "1" * 64, "2" * 64)
        self.targets, self.guest_log = install_guest_tools(self.tools, setup, addresses)
        self.config_env = dict(PATH=self.env["PATH"], HOME=self.env["HOME"],
                               TEST_TARGETS=str(self.targets), TEST_GUEST_LOG=str(self.guest_log),
                               TEST_LOCK_PATH=str(self.private))
        self.original = {path: path.read_bytes() for path in (self.receipt, self.state, self.binding, self.log)}
        self.check_hold_and_resume(origin, successor)
        self.check_service()

        # A no-op review against the original state may never relabel a retained full clone.
        for row in self.plan["resource_changes"]:
            change = row["change"]
            change.update(actions=["no-op"], before=deepcopy(change["after"]))
        self.reauthorize("relabel", successor)
        self.invoke("plan", accepted=False)
        self.reauthorize("retain", origin)
        self.invoke("plan")
        self.assertEqual(self.receipt.read_bytes(), self.original[self.receipt])
        self.assertEqual(self.state.read_bytes(), self.original[self.state])
        self.assertEqual(self.log.read_text().splitlines().count("apply"), 1)

    def check_creation_refusals(self):
        last = self.plan["resource_changes"][-1]["change"]
        vm = self.plan["planned_values"]["root_module"]["child_modules"][-1]["resources"][0]["values"]
        for reason in ("linked", "unknown"):
            self.reauthorize(reason, self.revision)
            if reason == "linked":
                with patch.dict(last["after"]["clone"][0], full=False), patch.dict(vm["clone"][0], full=False):
                    self.invoke("plan", accepted=False)
            else:
                with patch.dict(last["after_unknown"], clone=[{"full": True}]):
                    self.invoke("plan", accepted=False)
            self.assertFalse((self.run_dir / "review.json").exists())
            self.assertFalse(self.receipt.exists())
            self.assertFalse(self.state.exists())
            self.assertNotIn("apply", self.log.read_text().splitlines())

    def configure(self, evidence, *, refusal=None):
        if evidence is not None:
            store(self.samples, evidence)
        self.guest_log.write_text("")
        result = subprocess.run(["bash", "scripts/deploy.sh", self.setup, "--ansible-only"],
                                cwd=self.tier, env=self.config_env, capture_output=True, text=True, timeout=30)
        calls = [json.loads(row) for row in self.guest_log.read_text().splitlines()]
        for path, expected in self.original.items():
            self.assertEqual(path.read_bytes(), expected, path)
        if refusal:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(refusal, result.stdout + result.stderr)
            self.assertFalse(self.release.exists())
            self.assertFalse(any(call[0] == "ansible-playbook" for call in calls))
            return
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual([call[0] for call in calls], ["ansible-inventory", "ansible-playbook"])
        self.assertEqual(calls[-1][-1], str(self.tier / "ansible/playbooks" / (self.setup + ".yml")))
        release = json.loads(self.release.read_bytes())
        self.assertEqual(release["appliedSHA256"], sha256(self.receipt.read_bytes()).hexdigest())
        self.assertEqual(release["evidenceSHA256"], sha256(self.samples.read_bytes()).hexdigest())
        self.assertEqual(release["releasedMembers"], self.selection["members"])
        self.assertEqual(release["changeId"], "create")
        self.assertNotIn("proxmox_ha_protection", release)

    def check_hold_and_resume(self, origin, successor):
        self.configure(None, refusal="guests.json")
        sample = guest_evidence(self.applied, revision=origin, change_id="create")
        vm = sample["proxmox"][-1]
        with patch.dict(sample, appliedSHA256="0" * 64):
            self.configure(sample, refusal="different-apply-receipt")
        for row in (vm, sample["guests"][-1]):
            with patch.dict(row, changeId="old-plan"):
                self.configure(sample, refusal="wrong-guest-or-change")
        with patch.dict(vm["clone"], revision=successor):
            self.configure(sample, refusal="unqualified-template-or-linked-copy")
            # Even mutually consistent receipt and observation must match the approved origin.
            wrong = deepcopy(self.applied)
            wrong["members"][-1]["guest"]["revision"] = successor
            altered = (json.dumps(wrong, sort_keys=True, indent=2) + "\n").encode()
            self.receipt.write_bytes(altered)
            with patch.dict(self.original, {self.receipt: altered}), \
                    patch.dict(sample, appliedSHA256=sha256(altered).hexdigest()):
                self.configure(sample, refusal="guest-receipt-profile-mismatch")
            self.receipt.write_bytes(self.original[self.receipt])
        with patch.dict(vm["disks"]["scsi0"], backingVolumeId=vm["clone"]["sourceVolumeId"]):
            self.configure(sample, refusal="unexpected-disk-size-volume-or-backing")
        with patch.dict(sample["guests"][-1], agentRunning=False):
            self.configure(sample, refusal="agent-or-channel-unavailable")
        original = self.targets.read_bytes()
        self.targets.write_bytes(original.replace(b"192.0.2.11", b"192.0.2.99"))
        self.configure(sample, refusal="ansible-guest-address-mismatch")
        self.targets.write_bytes(original)
        self.configure(guest_evidence(self.applied, revision=origin, change_id="create"))

    def check_service(self):
        # Feed separate synthetic service observations into the generated operational gate.
        sample = readback(self.selection, self.applied, age=0)
        probe = "coldRetrieval" if self.setup == "cache" else "freshPublication"
        with patch.dict(sample, {probe: False}):
            self.observe(sample, service=False)
        if self.setup == "cache":
            with patch.dict(sample["ha"]["rules"][0], effective=False):
                self.observe(sample, protection=False)
        self.observe(sample)

    def observe(self, sample, *, service=True, protection=True):
        path = self.private / "observation.json"
        store(path, sample)
        check = self.root / "verify-shared/scripts/check_capacity.py"
        result = subprocess.run([sys.executable, check, "observe", "--selection", self.binding,
                                 "--receipt", self.receipt, "--observation", path, "--max-observation-age", "60"],
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, int(not (service and protection)), result.stdout + result.stderr)
        verdict = json.loads(result.stdout)
        self.assertIs(verdict["serviceQualified"], service)
        self.assertIs(verdict["protectionQualified"], protection)
        self.assertEqual(verdict["planSHA256"], self.applied["planSHA256"])
        self.assertEqual(verdict["sla"]["verdict"], "not-assessed")
