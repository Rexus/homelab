"""Private Tier 0 publication, independent-clone qualification and source retirement."""

from datetime import datetime, timedelta, timezone
import importlib.util
import json
import os
import subprocess
import unittest
from unittest.mock import patch

from tier_repo_test_support import TierRepositoryTestCase, UPSTREAM


if os.name == "posix":
    spec = importlib.util.spec_from_file_location("template_baseline", UPSTREAM / "tier-0/scripts/lib/template_baseline.py")
    baseline = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(baseline)


@unittest.skipUnless(os.name == "posix", "Tier 0 uses Linux advisory locks")
class TemplateBaseline(TierRepositoryTestCase):
    def setUp(self):
        super().setUp()
        self.endpoint = "https://fixture.invalid:8006/"
        environment = patch.dict(os.environ, PROXMOX_VE_ENDPOINT=self.endpoint)
        environment.start()
        self.addCleanup(environment.stop)
        self.registry = self.parent / ".terraform/protection/template-baselines.json"
        self.source = dict(vm_id=110, title="rocky-10", node_name="pve01", sha256="a" * 64,
                           bios="ovmf", machine="q35", scsi_hardware="virtio-scsi-single",
                           efi_pre_enrolled_keys=True, tpm_state_present=False, family="redhat", tags=["rocky"])
        baseline.publish(self.registry, {"rocky": self.source}, "b" * 64)

    def read(self):
        return baseline.read_registry(self.registry)

    def approval(self, key="rocky"):
        now = datetime.now(timezone.utc)
        source = self.read()["candidates"][key]
        return dict(source, profileRevision="linux-1", cloneVmid=710, observedImageSHA256=source["imageSHA256"],
                    observedAt=now.isoformat(), approvedAt=now.isoformat(),
                    expiresAt=(now + timedelta(hours=1)).isoformat(), approvedBy="tier0-operator",
                    changeId="test-approval", rollback="previous retained base",
                    checks={name: True for name in baseline.QUALIFICATION_CHECKS})

    def test_only_current_complete_independent_trial_authorizes_exact_candidate(self):
        self.assertEqual(self.read()["active"], {})
        evidence = self.approval()
        now = datetime.now(timezone.utc)
        old, future = (now - timedelta(days=1)).isoformat(), (now + timedelta(days=1)).isoformat()
        for field, value in (("imageSHA256", "0" * 64), ("planSHA256", "c" * 64),
                             ("candidateSHA256", "f" * 64), ("templateVmid", 115), ("observedImageSHA256", "c" * 64),
                             ("endpointSHA256", "f" * 64), ("consumerSHA256", "0" * 64),
                             ("templateNode", "elsewhere"), ("templateTitle", "other"),
                             ("cloneVmid", 110), ("profileRevision", ""), ("approvedBy", " "),
                             ("approvedAt", future), ("expiresAt", old), ("observedAt", old),
                             ("rollback", ""), ("checks", {})):
            with self.subTest(field=field), self.assertRaises(ValueError):
                baseline.qualify(self.registry, "rocky", dict(evidence, **{field: value}))
        for check in baseline.QUALIFICATION_CHECKS:
            with self.subTest(check=check), self.assertRaises(ValueError):
                baseline.qualify(self.registry, "rocky",
                                 dict(evidence, checks=dict(evidence["checks"], **{check: False})))
        self.assertFalse(self.read()["revisions"])
        self.assertFalse(self.read()["active"])
        row = baseline.qualify(self.registry, "rocky", evidence)
        self.assertEqual(self.read()["active"], {"110": row["revision"]})
        self.assertEqual(self.read()["revisions"][row["revision"]]["evidenceSHA256"], baseline.digest(evidence))
        self.assertEqual(baseline.qualify(self.registry, "rocky", evidence), row)
        self.assertEqual(self.registry.stat().st_mode & 0o777, 0o600)

    def test_new_failed_trial_blocks_further_creation_but_preserves_original_revision(self):
        row = baseline.qualify(self.registry, "rocky", self.approval())
        failed = self.approval()
        failed["checks"]["guestManagement"] = False
        with self.assertRaisesRegex(ValueError, "withdrawn"):
            baseline.qualify(self.registry, "rocky", failed)
        self.assertFalse(self.read()["active"])
        self.assertFalse(self.read()["candidates"])
        self.assertEqual(self.read()["revisions"][row["revision"]], row)

    def test_publish_successor_restore_only_unchanged_sources_and_keep_history(self):
        first = baseline.qualify(self.registry, "rocky", self.approval())
        resources = [dict(module_address="module.templates", change={"actions": ["no-op"]},
                          address=f'module.templates.proxmox_virtual_environment_{kind}["rocky"]')
                     for kind in ("vm.template", "file.image")]
        retained, _ = baseline.suspend(self.registry, {"resource_changes": resources})
        self.assertFalse(self.read()["active"], "An interrupted publication may not authorize clones")
        self.assertFalse(self.read()["candidates"])
        successor = dict(self.source, vm_id=111, title="rocky-11", sha256="d" * 64)
        baseline.publish(self.registry, {"rocky": self.source, "new": successor}, "c" * 64, retained)
        self.assertEqual(self.read()["active"], {"110": first["revision"]})
        second = baseline.qualify(self.registry, "new", self.approval("new"))
        with self.assertRaises(ValueError):
            baseline.withdraw(self.registry, "new", first["revision"])
        baseline.withdraw(self.registry, "new", second["revision"])
        self.assertEqual(self.read()["active"], {"110": first["revision"]})
        self.assertEqual(self.read()["revisions"][second["revision"]], second)
        resources[0]["change"]["actions"] = ["update"]
        retained, _ = baseline.suspend(self.registry, {"resource_changes": resources})
        self.assertEqual(retained, [])
        baseline.publish(self.registry, {"rocky": self.source}, "e" * 64, retained)
        self.assertFalse(self.read()["active"])
        self.assertEqual(self.read()["revisions"][first["revision"]], first)

    def test_same_id_replacement_refuses_wrong_source_and_invalidates_before_change(self):
        evidence = self.approval()
        old = baseline.qualify(self.registry, "rocky", evidence)
        disk = dict(vm_id=110, name="rocky-10", node_name="pve01", sha256=self.source["sha256"])
        outputs = {"template_disk_sources": {"value": {"rocky": disk}},
                   "template_candidates": {"value": {"rocky": dict(self.source, machine="other")}}}
        with self.assertRaises(ValueError):
            baseline.before_replacement(self.registry, "rocky", outputs, endpoint=self.endpoint)
        self.assertEqual(self.read()["active"], {"110": old["revision"]})
        outputs["template_candidates"]["value"]["rocky"] = self.source
        with self.assertRaises(ValueError):
            baseline.before_replacement(self.registry, "rocky", outputs, endpoint="https://elsewhere.invalid")
        baseline.before_replacement(self.registry, "rocky", outputs, endpoint=self.endpoint)
        self.assertFalse(self.read()["active"])
        self.assertFalse(self.read()["candidates"])
        new = dict(self.source, sha256="d" * 64)
        baseline.publish(self.registry, {"rocky": new}, "e" * 64)
        with self.assertRaises(ValueError):
            baseline.qualify(self.registry, "rocky", evidence)
        approved = baseline.qualify(self.registry, "rocky", self.approval())
        self.assertEqual(self.read()["active"], {"110": approved["revision"]})
        self.assertEqual(self.read()["revisions"][old["revision"]], old)
        self.assertNotEqual(approved["revision"], old["revision"])

    def test_missing_legacy_or_tampered_records_never_authorize(self):
        for missing in ("sha256", "tpm_state_present", "bios"):
            altered = self.source.copy()
            del altered[missing]
            baseline.publish(self.registry, {"legacy": altered}, "d" * 64)
            self.assertFalse(self.read()["candidates"])
        baseline.publish(self.registry, {"rocky": self.source}, "d" * 64)
        baseline.qualify(self.registry, "rocky", self.approval())
        data = self.read()
        data["active"].clear()
        self.registry.write_text(json.dumps(data))
        with self.assertRaises(ValueError):
            self.read()
        self.registry.unlink()
        with self.assertRaises(ValueError):
            self.read()

    def test_generated_qualification_and_withdrawal_hold_lock_without_provider_access(self):
        self.generate("--repo", "tier-0")
        tier = self.root / "verify-tier-0"
        target = tier / ".terraform/protection/template-baselines.json"
        target.parent.mkdir(parents=True)
        self.registry.rename(target)
        self.registry = target
        evidence = self.parent / "review.json"
        evidence.write_text(json.dumps(self.approval()))

        def run(action, *args):
            return subprocess.run(["bash", "scripts/proxmox-templates.sh", action, "--template", "rocky", *args],
                                  text=True, capture_output=True, cwd=tier)

        with baseline.registry_lock(target):
            result = run("qualify", "--evidence", evidence)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Another Tier 0", result.stderr)
        result = run("qualify", "--evidence", evidence)
        self.assertEqual(result.returncode, 0, result.stderr)
        revision = self.read()["active"]["110"]
        self.assertIn(revision, result.stdout)
        result = run("withdraw", "--revision", revision)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.read()["active"])
        self.assertIn(revision, self.read()["revisions"])
        self.assertNotEqual(run("qualify", "--evidence", evidence).returncode, 0)
        self.assertFalse((tier / ".terraform/state").exists())
