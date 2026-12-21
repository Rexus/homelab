"""Reduce a disposable FIDO2 roster. Never read or edit the host's actual PAM configuration."""

import hashlib
import os
from pathlib import Path
import shutil
import stat
import sys
import tempfile
import types
import unittest
from unittest.mock import patch

import test_tier_workstation_fido2 as enrollment


HOST = enrollment.HOST
SOURCE = enrollment.ROLE / "files/withdraw_mapping.py"
tool = types.ModuleType("withdraw_mapping")
exec(compile(SOURCE.read_text(), str(SOURCE), "exec"), tool.__dict__)


def mapping_row(uid, number):
    primary = enrollment.registration(uid, number)
    spare = enrollment.registration(uid, number + 1).split(":", 1)[1]
    return f"{primary}:{spare}\n".encode()


def prepare(root, pam, *args):
    def account(name):
        return types.SimpleNamespace(pw_name=name, pw_uid=1000 + ord(name[-1]))

    with patch.object(tool, "ROOT", root), patch.object(tool, "PAM", pam), \
            patch.object(tool.socket, "getfqdn", return_value=HOST), patch.object(tool.pwd, "getpwnam", account):
        return tool.prepare(*args)


@unittest.skipUnless(sys.platform == "linux", "Requires Linux file modes")
class Withdrawal(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.root = Path(private.name) / "mapping"
        self.root.mkdir(mode=0o700)
        self.pam = self.root.parent / "pam"
        self.pam.mkdir()
        self.rows = [mapping_row(uid, i * 2 + 1) for i, uid in enumerate(("samplea", "sampleb", "samplec"))]
        self.original = b"".join(self.rows)
        self.retained = ["samplea", "samplec"]
        self.digest = hashlib.sha256(self.original).hexdigest()
        self.source = self.root / ("approved-" + self.digest)
        self.source.write_bytes(self.original)
        self.source.chmod(0o600)
        selection = hashlib.sha256(b"client.example.test:samplea:samplec").hexdigest()
        self.pending = self.root / ("pending-" + selection)
        template = (enrollment.ROLE / "templates/auth.j2").read_text()
        block = template.replace("/etc/homelab-fido2/{{ mapping }}", str(self.source)).replace(
            "{{ workstation_fido2.host }}", HOST)
        for service in ("login", "gdm-password"):
            path = self.pam / service
            path.write_text("# BEGIN HOMELAB LOCAL FIDO2\n" + block + "# END HOMELAB LOCAL FIDO2\n")
            path.chmod(0o644)
        self.isolated = self.pam / "homelab-fido2-test"
        self.isolated.write_text(block.replace(str(self.source), str(self.pending)))
        self.isolated.chmod(0o644)

    def select(self, stage=None, *, host=HOST, removed="sampleb"):
        return prepare(self.root, self.pam, host, removed, self.digest, self.retained, stage)

    def test_only_the_requested_uid_loses_both_keys_in_the_candidate(self):
        before = {p: p.read_bytes() for p in self.pam.iterdir()}
        review = self.select()
        self.assertFalse(self.pending.exists())
        expected = self.rows[0] + self.rows[2]
        self.assertEqual(review, hashlib.sha256(expected).hexdigest())
        self.assertEqual(self.select(review), review)
        self.assertEqual(self.pending.read_bytes(), expected)
        self.assertEqual(stat.S_IMODE(self.pending.stat().st_mode), 0o600)
        with self.assertRaises(FileExistsError):
            self.select(review)
        self.assertEqual(before, {p: p.read_bytes() for p in self.pam.iterdir()})
        self.assertEqual(self.source.read_bytes(), self.original)

    def test_wrong_host_snapshot_selection_or_partial_activation(self):
        digest = self.select()
        for change in (dict(host="wrong.example.test"), dict(removed="missing"), dict(stage="1" * 64)):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.select(**change)
        self.isolated.write_text("auth sufficient pam_permit.so\n")
        with self.assertRaises(ValueError):
            self.select(digest)
        (self.pam / "login").write_text("auth sufficient pam_permit.so\n")
        with self.assertRaises(ValueError):
            self.select()
        self.source.write_bytes(self.original[::-1])
        with self.assertRaises(ValueError):
            self.select()
        self.assertFalse(self.pending.exists())

    def test_reject_incomplete_reordered_or_weaker_rosters(self):
        for retain in ([], ["samplea"], self.retained[::-1], ["samplea", "samplec", "extra"]):
            with self.subTest(retain=retain), self.assertRaises(ValueError):
                tool.reduced(self.original, "sampleb", retain)
        for data in (self.rows[1], self.original.replace(b"+pin", b""), self.original + self.rows[0],
                     self.original.replace(b"sampleb", b"sampleb_adm"), self.original.replace(b"es256", b"rsa"),
                     self.original + mapping_row("sampled", 1), self.original[:-1]):
            with self.assertRaises(ValueError):
                tool.reduced(data, "sampleb", self.retained)

    def test_unprotected_or_linked_files_never_replace_a_mapping(self):
        digest = self.select()
        self.source.chmod(0o644)
        with self.assertRaises(ValueError):
            self.select(digest)
        self.source.chmod(0o600)
        self.pending.symlink_to(self.source)
        with self.assertRaises(FileExistsError):
            self.select(digest)
        os.link(self.source, self.root / "other")
        with self.assertRaises(ValueError):
            self.select()
        self.assertEqual(self.source.read_bytes(), self.original)

    @unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
    def test_reduced_candidate_uses_the_existing_activation_guards(self):
        # Reuse the redirected, unprivileged role fixture from the original registration tests.
        fixture = enrollment.WorkstationFido2()
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.fixture()
        fixture.run_play("stage")
        test = fixture.pam / "homelab-fido2-test"
        pending = Path(test.read_text().split("authfile=")[1].split()[0])
        content = self.rows[0] + self.rows[1]
        pending.write_bytes(content)
        pending.chmod(0o600)
        current = hashlib.sha256(content).hexdigest()
        accepted = dict(approval="activate " + HOST, recovery_verified=True, both_keys_verified=True,
                        alternate_routes_closed=True, reviewed_sha256=current)
        fixture.run_play("activate", **accepted)
        snapshot = fixture.mapping / ("approved-" + current)
        kept = ["samplea"]
        args = fixture.mapping, fixture.pam, HOST, "sampleb", current, kept
        review = prepare(*args)
        fixture.run_play("stage", uids=kept)
        self.assertEqual(prepare(*args, review), review)
        accepted.update(uids=kept, reviewed_sha256=review)
        fixture.run_play("activate", reject=True, **(accepted | {"both_keys_verified": False}))
        for path in fixture.services:
            self.assertIn(snapshot.name, path.read_text())
        fixture.run_play("activate", **accepted)
        candidate = fixture.mapping / ("approved-" + review)
        self.assertEqual(snapshot.read_bytes(), content)
        self.assertEqual(candidate.read_bytes(), self.rows[0])
        for path in fixture.services:
            self.assertIn(candidate.name, path.read_text())


if __name__ == "__main__":
    unittest.main()
