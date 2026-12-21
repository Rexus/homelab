"""Use disposable identities, a private agent and redirected Ansible writes."""

import argparse
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile
import time
import types
import unittest
from unittest.mock import patch

import yaml


ROOT = Path(__file__).resolve().parents[1] / "shared/ansible"
ROLE = ROOT / "roles/workstation_ssh"
HELPER = ROLE / "files/workstation-ssh-proof.py"
PLAY = ROOT / "playbooks/workstation-ssh.yml"
HOST = "client.example.test"


@unittest.skipUnless(all(shutil.which(x) for x in ("ssh-agent", "ssh-add", "ssh-keygen")), "OpenSSH required")
class LocalProof(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.dir = Path(private.name)
        self.helper = runpy.run_path(str(HELPER))
        sock = str(self.dir / "agent")
        agent = subprocess.Popen(["ssh-agent", "-D", "-a", sock], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(agent.wait, timeout=5)
        self.addCleanup(agent.terminate)
        env = patch.dict(os.environ, SSH_AUTH_SOCK=sock)
        env.start()
        self.addCleanup(env.stop)
        for _ in range(100):
            if Path(sock).is_socket():
                break
            time.sleep(0.02)
        self.assertTrue(Path(sock).is_socket())
        key = self.dir / "device"
        subprocess.run(["ssh-keygen", "-q", "-t", "ecdsa", "-b", "256", "-N", "", "-f", key], check=True)
        subprocess.run(["ssh-add", "-q", key], check=True)
        key.unlink()  # A real workstation keeps the corresponding operation inside the TPM.
        public = self.dir / "device.pub"
        public.chmod(0o600)
        self.key = " ".join(public.read_text().split()[:2])
        self.request = self.dir / "challenge"
        self.proof = self.dir / "challenge.sig"
        self.fields = dict(purpose="issue", issuer="https://id.example.test/realms/platform", uid="samplea",
                           subject="person-id", device=HOST, audience="tier1", target="beta", jump="jump1")

    def request_proof(self, *, approve=True, **changes):
        data = dict(self.fields, key=self.key, version=1, nonce="a" * 64, expires=int(time.time()) + 90)
        data.update(changes)
        encoded = (json.dumps(data, sort_keys=True, separators=(",", ":")) + "\n").encode()
        self.request.write_bytes(encoded)
        self.request.chmod(0o600)
        args = argparse.Namespace(challenge=self.request, **self.fields)
        with patch("builtins.input", return_value=args.purpose if approve else ""), patch("builtins.print"):
            self.helper["prove"](args, self.dir)
        return encoded

    def test_exact_detached_proof_and_each_route(self):
        allowed = self.dir / "allowed"
        allowed.write_text(f"samplea {self.key}\n")
        for purpose, audience, jump in (("enroll", "tier0", None), ("issue", "tier0", "jump0"),
                                        ("issue", "tier1", "jump1"), ("issue", "tier2", None)):
            self.fields.update(purpose=purpose, audience=audience, jump=jump,
                               target="beta" if purpose == "issue" else None)
            encoded = self.request_proof()
            subprocess.run(["ssh-keygen", "-Y", "verify", "-I", "samplea", "-n", "homelab-ssh-v1",
                            "-f", allowed, "-s", self.proof], input=encoded, capture_output=True, check=True)
            with self.assertRaises(ValueError):
                self.request_proof()
            self.proof.unlink()

    def test_no_proof_for_mismatched_selection_expiry_or_missing_agent(self):
        for changes in ({"purpose": "enroll"}, {"subject": "other"}, {"uid": "samplea_adm"},
                        {"device": "another.example.test"}, {"issuer": "https://other.example.test"},
                        {"audience": "tier2"}, {"jump": "wrong"}, {"target": "other"}, {"key": "other"},
                        {"nonce": ""}, {"expires": int(time.time())}, {"expires": int(time.time()) + 240},
                        {"unknown": True}, {"approve": False}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.request_proof(**changes)
            self.assertFalse(self.proof.exists())
        subprocess.run(["ssh-add", "-D"], check=True, capture_output=True)
        with self.assertRaises(subprocess.CalledProcessError):
            self.request_proof()
        self.assertFalse(self.proof.exists())

    @unittest.skipUnless(os.name == "posix" and os.getuid() >= 1000, "Interactive entry requires an ordinary Linux user")
    def test_interactive_entry_binds_real_user_host_and_private_key_selection(self):
        user = types.SimpleNamespace(pw_name="samplea", pw_uid=os.getuid(), pw_dir=str(self.dir))
        local = self.dir / ".ssh/human-access"
        local.parent.mkdir(mode=0o700)
        local.mkdir(mode=0o700)
        (self.dir / "device.pub").rename(local / "device.pub")
        payload = dict(self.fields, key=self.key, version=1, nonce="b" * 64, expires=int(time.time()) + 90)
        self.request.write_text(json.dumps(payload, sort_keys=True, separators=(",", ":")) + "\n")
        self.request.chmod(0o600)
        argv = ["workstation-ssh-proof", str(self.request)]
        for field, value in self.fields.items():
            argv.extend(["--" + field, value])
        self.addCleanup(os.umask, os.umask(0o077))
        with patch("sys.argv", argv), patch("pwd.getpwuid", return_value=user), \
                patch("sys.stdin.isatty", return_value=True), patch("sys.stdout.isatty", return_value=True), \
                patch("builtins.input", return_value="issue"), patch("builtins.print"), \
                patch.dict(os.environ, SSH_CLIENT="", SSH_CONNECTION=""), patch("socket.getfqdn") as host:
            host.return_value = "wrong.example.test"
            with self.assertRaises(ValueError):
                self.helper["main"]()
            self.assertFalse(self.proof.exists())
            host.return_value = HOST
            self.helper["main"]()
        self.assertEqual(self.proof.stat().st_mode & 0o777, 0o600)

    def test_key_generation_calls_only_the_selected_provider_and_never_replaces(self):
        (self.dir / "tpm").mkdir(mode=0o700)
        (self.dir / "device.pub").unlink()
        real_lstat = os.lstat
        real_run = subprocess.run
        with patch("os.lstat", side_effect=lambda p: real_lstat("/dev/null" if p == "/dev/tpmrm0" else p)), \
                patch("builtins.input", return_value="generate"), patch("builtins.print"), \
                patch("subprocess.run", side_effect=[None, argparse.Namespace(stdout=self.key.encode()),
                      real_run(["ssh-keygen", "-lf", "-"], input=(self.key + "\n").encode(),
                               capture_output=True, check=True)]) as commands:
            self.helper["provision"](self.dir)
            with self.assertRaises(ValueError):
                self.helper["provision"](self.dir)
        self.assertEqual((self.dir / "device.pub").read_text().strip(), self.key)
        call = commands.call_args_list[0]
        self.assertEqual(call.args[0][:3], ["/usr/bin/pkcs11-tool", "--module", self.helper["MODULE"]])
        self.assertIn("--keypairgen", call.args[0])
        self.assertIn("--usage-sign", call.args[0])
        self.assertNotIn("--pin", call.args[0])
        self.assertEqual(call.kwargs["env"]["TPM2_PKCS11_TCTI"], "device:/dev/tpmrm0")


@unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
class WorkstationPlay(unittest.TestCase):
    def test_review_and_idempotent_stage(self):
        with tempfile.TemporaryDirectory() as work:
            directory = Path(work)
            output = directory / "workstation-ssh-proof"
            inventory = directory / "inventory"
            inventory.write_text("[workstation_fido2_hosts]\nfixture ansible_connection=local\n")
            cmd = ["ansible-playbook", "-i", str(inventory)]
            subprocess.run([*cmd, "--syntax-check", PLAY], cwd=work, check=True, capture_output=True,
                           env=dict(os.environ, ANSIBLE_ROLES_PATH=str(ROOT / "roles")))
            fixture = directory / "roles/workstation_ssh"
            shutil.copytree(ROLE, fixture)
            tasks = fixture / "tasks/main.yml"
            rules = yaml.safe_load(tasks.read_text())
            rules[1]["ansible.builtin.stat"]["path"] = "/dev/null"
            rules[-1]["become"] = False
            install, inspect, _, publish = rules[-1]["block"]
            self.assertIn("tpm2-pkcs11", install.pop("ansible.builtin.dnf")["name"])
            install["ansible.builtin.debug"] = {"msg": "isolated package fixture"}
            inspect["loop"] = ["/usr/bin/ssh-keygen"]
            publish["ansible.builtin.copy"].update(dest=str(output), owner=str(os.getuid()), group=str(os.getgid()))
            tasks.write_text(yaml.safe_dump(rules))
            plays = yaml.safe_load(PLAY.read_text())
            plays[0]["gather_facts"] = False
            play = directory / "test.yml"
            play.write_text(yaml.safe_dump(plays))
            facts = dict(fqdn=HOST, distribution="AlmaLinux", distribution_major_version="10", architecture="x86_64")

            def execute(good=True, **settings):
                inputs = dict(workstation_ssh={"host": HOST, **settings}, ansible_facts=facts)
                run = subprocess.run([*cmd, play, "-e", json.dumps(inputs)], cwd=work, capture_output=True,
                                     text=True, timeout=90, env=dict(os.environ, ANSIBLE_ROLES_PATH=str(directory / "roles")))
                self.assertEqual(run.returncode == 0, good, run.stdout + run.stderr)
                return run.stdout

            self.assertIn("changed=0", execute())
            execute(False, action="stage")
            execute(False, host="wrong.example.test")
            self.assertFalse(output.exists())
            self.assertIn("changed=1", execute(action="stage", approval="stage " + HOST))
            self.assertIn("changed=0", execute(action="stage", approval="stage " + HOST))
            self.assertEqual(output.read_bytes(), HELPER.read_bytes())


if __name__ == "__main__":
    unittest.main()
