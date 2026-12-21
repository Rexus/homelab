"""Review only in a disposable controller directory. No listener or etcd process."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


TIER = Path(__file__).resolve().parents[1] / "tier-0"
SOURCE = TIER / "ansible/roles/audit_receipt/files/authority"
TOOLS = ("ansible-playbook", "go", "openssl")


@unittest.skipUnless(sys.platform == "linux" and all(shutil.which(name) for name in TOOLS),
                     "Requires Linux Ansible, local Go and OpenSSL")
class AuthorityReview(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory(prefix="receipt-role-")
        self.addCleanup(private.cleanup)
        self.root = Path(private.name)
        self.env = dict(os.environ, ANSIBLE_CONFIG=str(TIER / "ansible/ansible.cfg"),
                        ANSIBLE_LOCAL_TEMP=str(self.root / "ansible"), TMPDIR=str(self.root),
                        ANSIBLE_SSH_EXECUTABLE="/bin/false", GOFLAGS="-unapproved-flag",
                        GOWORK=str(self.root / "absent.work"), GOTOOLCHAIN="local")

    def run_review(self, *, reject=False, **variables):
        before = set(self.root.glob("homelab-audit-receipt.*"))
        result = subprocess.run(["ansible-playbook", "-i", "localhost,",
                                 "ansible/playbooks/deployment/audit-receipt.yml", "-e", json.dumps(variables)],
                                cwd=TIER, env=self.env, text=True, capture_output=True, timeout=180)
        self.assertEqual(result.returncode == 0, not reject, result.stdout + result.stderr)
        self.assertNotIn("private-input", result.stdout + result.stderr)
        return result.stdout, set(self.root.glob("homelab-audit-receipt.*")) - before

    def test_isolated_build_and_no_connection_or_redirected_output(self):
        for values in ({"ansible_connection": "ssh"}, {"ansible_become": True},
                       {"audit_receipt_review": {"path": str(self.root)}}):
            with self.subTest(values=values):
                _, directories = self.run_review(reject=True, **values)
                self.assertFalse(directories)
        output, (directory,) = self.run_review()
        self.assertIn("No configuration supplied.", output)
        self.assertEqual(directory.stat().st_mode & 0o777, 0o700)
        self.assertEqual({p.name for p in directory.iterdir()}, {"main.go", "etcd.go", "go.mod", "audit-receipt"})
        for name in ("main.go", "etcd.go", "go.mod"):
            self.assertEqual((directory / name).read_bytes(), (SOURCE / name).read_bytes())
        self.assertEqual((directory / "audit-receipt").stat().st_mode & 0o777, 0o700)

    def test_private_check_uses_only_disposable_local_inputs(self):
        # Disposable fixture CA and leaf for local parsing only. No TLS connection.
        ca, cert, key = self.root / "ca.pem", self.root / "fixture.pem", self.root / "fixture.key"
        request = ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1"]
        subprocess.run([*request, "-subj", "/CN=fixture-ca", "-addext", "basicConstraints=critical,CA:TRUE",
                        "-keyout", self.root / "ca.key", "-out", ca], check=True, capture_output=True, timeout=15)
        subprocess.run([*request, "-subj", "/CN=fixture", "-addext", "basicConstraints=critical,CA:FALSE",
                        "-addext", "extendedKeyUsage=serverAuth,clientAuth", "-keyout", key, "-out", cert],
                       check=True, capture_output=True, timeout=15)
        for item in (ca, cert, key):
            item.chmod(0o600)
        pair = dict(certificate=str(cert), privateKey=str(key))
        store = dict(**pair, ca=str(ca), clusterId="42", memberIds=["1", "2", "3"],
                     endpoints=[f"https://node-{n}.invalid:2379" for n in range(3)])
        config = dict(**pair, listen="127.0.0.1:8443", scope="control-audit", clientCA=str(ca), etcd=store,
                      producers={"a" * 64: dict(identity="admin-broker", kinds={"admin-approval.retire": ["retired"]})})
        path = self.root / "private-input.json"
        path.write_text(json.dumps(config))
        path.chmod(0o600)
        output, (directory,) = self.run_review(audit_receipt_config=str(path))
        self.assertIn("Local configuration checked.", output)
        self.assertEqual({p.name for p in directory.iterdir()}, {"main.go", "etcd.go", "go.mod", "audit-receipt"})
        self.assertEqual(json.loads(path.read_text()), config)
        path.chmod(0o644)
        self.run_review(audit_receipt_config=str(path), reject=True)
        path.chmod(0o600)
        path.write_text("{}")
        self.run_review(audit_receipt_config=str(path), reject=True)
