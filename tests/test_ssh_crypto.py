"""Use disposable OpenSSH identities and an isolated agent. No SSH listener or network."""

import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch


MODULE = Path(__file__).resolve().parents[1] / "tier-0/ansible/roles/ssh_issuer/files/ssh_crypto.py"
SPEC = importlib.util.spec_from_file_location("ssh_crypto", MODULE)
crypto = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(crypto)


@unittest.skipUnless(sys.platform == "linux", "Requires Linux and OpenSSH")
class OpenSSHFixture(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        # Do not inherit the caller's agent, askpass helper or key configuration.
        self.env = {"LC_ALL": "C", "TZ": "UTC", "SSH_ASKPASS_REQUIRE": "never"}
        self.device = self.generate("device")
        self.ca = self.generate("ca")

    def openssh(self, *args, data=b""):
        return subprocess.run(["/usr/bin/" + args[0], *args[1:]], input=data, capture_output=True,
                              env=self.env, cwd=self.root, timeout=10, check=True).stdout

    def generate(self, name, bits=256):
        self.openssh("ssh-keygen", "-q", "-t", "ecdsa", "-b", str(bits), "-N", "",
                     "-C", "temporary test identity", "-f", name)
        return self.root / (name + ".pub")

    def start_agent(self, identity="ca"):
        socket = str(self.root / (identity + ".agent"))
        self.env.pop("SSH_AUTH_SOCK", None)
        agent = subprocess.Popen(["/usr/bin/ssh-agent", "-D", "-a", socket], env=self.env,
                                 stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(agent.wait, timeout=5)
        self.addCleanup(agent.terminate)
        for _ in range(100):
            if Path(socket).is_socket():
                break
            time.sleep(0.02)
        self.assertTrue(Path(socket).is_socket())
        self.env["SSH_AUTH_SOCK"] = socket
        self.openssh("ssh-add", identity)


class IssuerOpenSSH(OpenSSHFixture):
    def setUp(self):
        super().setUp()
        self.grant = dict(ca_path=str(self.ca), key=self.device.read_text(), uid="samplea",
                          audience="tier1", role="target", listener="beta", source="10.27.1.2",
                          serial=41, valid_after=1893456000, valid_before=1893456300)

    def test_device_proof_binds_one_key_message_and_namespace(self):
        self.start_agent("device")
        key = self.device.read_text()
        self.assertEqual(crypto.normalize_key(key), " ".join(key.split()[:2]))
        message = b'{"audience":"tier1","nonce":"only-this-request"}\n'
        signature = self.openssh("ssh-keygen", "-Y", "sign", "-f", self.device, "-n",
                                 "homelab-ssh-v1", data=message)
        other = self.openssh("ssh-keygen", "-Y", "sign", "-f", self.device, "-n", "file", data=message)
        self.assertIsNone(crypto.verify_device(key, message, signature))
        for bad in ((key, message.rstrip(), signature), (self.ca.read_text(), message, signature),
                    (key, message, other), (key, message, b""), (key, message, b"x" * 8193)):
            with self.assertRaises(ValueError):
                crypto.verify_device(*bad)

    def test_only_one_ordinary_p256_key(self):
        key = self.device.read_text()
        for bad in ("", None, key + self.ca.read_text(), "* " + key, "ecdsa-sha2-nistp256 QUJD",
                    self.generate("other", bits=384).read_text(), key.replace("256", "384", 1),
                    (self.root / "device").read_text()):
            with self.assertRaises(ValueError):
                crypto.normalize_key(bad)

    def test_certificate_matches_listener_and_utc_interval(self):
        self.start_agent()
        ca = self.openssh("ssh-keygen", "-lf", self.ca).decode().split()[1]
        device = self.openssh("ssh-keygen", "-lf", self.device).decode().split()[1]
        for serial, (audience, role, listener, source) in enumerate((
                ("tier2", "target", "lab", "192.0.2.10"),
                ("tier1", "jump", "jump1", "192.0.2.10"),
                ("tier1", "target", "beta", "10.27.1.2"),
                ("tier0", "jump", "jump0", "192.0.2.10"),
                ("tier0", "target", "control", "10.27.0.2")), start=41):
            grant = dict(self.grant, audience=audience, role=role, listener=listener,
                         source=source, serial=serial)
            with self.subTest(role=role, audience=audience), patch.dict(os.environ, self.env):
                line = crypto.sign_certificate(**grant)
                self.assertEqual(len(line.split()), 2)
                with self.assertRaises(ValueError):
                    crypto.normalize_key(line)
                (self.root / "issued.pub").write_text(line + "\n")
                details = self.openssh("ssh-keygen", "-L", "-f", "issued.pub").decode()
                lines = [text.strip() for text in details.splitlines()]
                self.assertIn("Type: ecdsa-sha2-nistp256-cert-v01@openssh.com user certificate", lines)
                self.assertIn(f"Public key: ECDSA-CERT {device}", lines)
                self.assertIn(f"Signing CA: ECDSA {ca}", details)
                self.assertIn(f"Serial: {serial}", lines)
                self.assertIn("Valid: from 2030-01-01T00:00:00 to 2030-01-01T00:05:00", lines)
                self.assertEqual(lines[lines.index("Principals:"):], [
                    "Principals:", f"samplea@{audience}:{role}:{listener}",
                    "Critical Options:", f"source-address {source}/32", "Extensions:",
                    "permit-port-forwarding" if role == "jump" else "permit-pty"])

    def test_refuse_unusable_ca_and_absent_agent(self):
        with patch.dict(os.environ, {"SSH_AUTH_SOCK": ""}):
            with self.assertRaises(RuntimeError):
                crypto.sign_certificate(**self.grant)
        self.start_agent()
        unpinned = self.generate("unavailable")
        alias = self.root / "alias"
        alias.symlink_to(self.ca)
        with patch.dict(os.environ, self.env):
            for path in (unpinned, self.device, alias, self.root / "ca", "ca.pub"):
                with self.assertRaises((ValueError, RuntimeError)):
                    crypto.sign_certificate(**dict(self.grant, ca_path=str(path)))
            self.ca.chmod(0o666)
            with self.assertRaises(ValueError):
                crypto.sign_certificate(**self.grant)

    def test_refuse_unsafe_policy_before_calling_openssh(self):
        for change in ({"uid": "root"}, {"uid": "samplea_adm"}, {"uid": "automation"},
                       {"uid": "samplea,other"}, {"audience": "tier3"}, {"role": "admin"},
                       {"role": "jump", "audience": "tier2"}, {"listener": "beta\n"},
                       {"source": "10.27.1.2/24"}, {"source": "10.27.1.2,10.27.1.3"},
                       {"source": "127.0.0.1"}, {"source": "::1"}, {"source": 17},
                       {"serial": True}, {"serial": 0}, {"serial": 2**64},
                       {"valid_before": 1893456301}, {"valid_before": 1893456000},
                       {"valid_after": 1893456301}, {"valid_after": "1893456000"}):
            with self.subTest(change=change), patch.object(crypto, "_keygen") as keygen:
                with self.assertRaises(ValueError):
                    crypto.sign_certificate(**(self.grant | change))
                keygen.assert_not_called()


if __name__ == "__main__":
    unittest.main()
