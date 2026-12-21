"""Exercise the controller-only human SSH review with synthetic addresses and names."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from tier_repo_test_support import UPSTREAM


ANSIBLE = UPSTREAM / "shared/ansible"
PLAY = ANSIBLE / "playbooks/render-human-ssh.yml"
SSHD = os.getenv("HOST_SECURITY_SSHD") or shutil.which("sshd")


def example(tier):
    network = f"10.27.{tier}"
    policy = {
        "render": True,
        "audience": f"tier{tier}",
        "management_cidr": f"{network}.0/24",
        "targets": [{"name": "alpha", "address": f"{network}.10"},
                    {"name": "beta", "address": f"{network}.11"}],
        "grants": [{"uid": "samplea", "workstation": "192.0.2.10", "targets": ["alpha", "beta"]},
                   {"uid": "sampleb", "workstation": "192.0.2.11", "targets": ["beta"]}],
    }
    if tier != 2:
        policy["jump"] = {"name": f"jump{tier}", "address": f"{network}.2"}
    return policy


@unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
class HumanSsh(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.work = Path(work.name)

    def render(self, policy, *, reject=False):
        directory = Path(tempfile.mkdtemp(dir=self.work))
        env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ANSIBLE / "roles"), TMPDIR=str(directory),
                   ANSIBLE_NOCOLOR="1")
        run = subprocess.run(
            ["ansible-playbook", "-i", "localhost,", str(PLAY), "-e", json.dumps({"human_ssh": policy})],
            env=env, cwd=UPSTREAM, text=True, capture_output=True, timeout=120,
        )
        outputs = list(directory.glob("homelab-human-ssh.*"))
        if reject:
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("failed=1", run.stdout, run.stderr)
            self.assertEqual(outputs, [])
            return
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        output, = outputs
        self.assertEqual(output.stat().st_mode & 0o777, 0o700)
        return output

    def test_only_the_personal_uid_and_requested_destinations_are_bound(self):
        for tier in range(3):
            with self.subTest(tier=tier):
                policy = example(tier)
                output = self.render(policy)
                expected = {"alpha", "beta"}
                if tier != 2:
                    expected.add(f"jump{tier}")
                self.assertEqual({entry.name for entry in output.iterdir()}, expected | {"clients.d"})
                clients = output / "clients.d"
                self.assertEqual({p.name for p in clients.iterdir()}, {"samplea.conf", "sampleb.conf"})
                for grant in policy["grants"]:
                    config = clients / (grant["uid"] + ".conf")
                    self.assertEqual(config.stat().st_mode & 0o777, 0o600)
                    endpoints = [t for t in policy["targets"] if t["name"] in grant["targets"]]
                    if tier != 2:
                        endpoints.append(policy["jump"])
                    aliases = {f"tier{tier}-{t['name']}" for t in endpoints}
                    self.assertEqual({l.split()[1] for l in config.read_text().splitlines()
                                      if l.startswith("Host ")}, aliases | {"*"})
                    for endpoint in endpoints:
                        alias = f"tier{tier}-{endpoint['name']}"
                        # ssh -G expands client configuration locally without opening a connection.
                        review = subprocess.run(["ssh", "-G", "-F", str(config), alias], check=True,
                                                text=True, capture_output=True, timeout=10)
                        settings = dict(line.split(" ", 1) for line in review.stdout.splitlines())
                        self.assertEqual(settings["user"], grant["uid"])
                        self.assertEqual(settings["hostname"], endpoint["address"])
                        self.assertEqual(settings["hostkeyalias"], alias)
                        self.assertEqual(settings["pubkeyacceptedalgorithms"],
                                         "ecdsa-sha2-nistp256-cert-v01@openssh.com")
                        self.assertTrue(settings["certificatefile"].endswith(
                            f"/human-access/tier{tier}/{endpoint['name']}-cert.pub"))
                        self.assertIn(settings["forwardagent"], ("no", "false"))
                        self.assertIn(settings["stricthostkeychecking"], ("yes", "true"))
                        jump = tier != 2 and endpoint != policy["jump"]
                        self.assertEqual(settings.get("proxyjump", "none"), f"tier{tier}-jump{tier}" if jump else "none")
                for name in expected:
                    jump = name.startswith("jump")
                    users = {"samplea"} if name == "alpha" else {"samplea", "sampleb"}
                    files = output / name / "principals"
                    self.assertEqual({p.name for p in files.iterdir()}, users)
                    for user in users:
                        binding = files / user
                        self.assertEqual(binding.stat().st_mode & 0o777, 0o600)
                        self.assertEqual(binding.read_text(), f"{user}@tier{tier}:{'jump' if jump else 'target'}:{name}\n")
                    config = (output / name / "sshd_config").read_text()
                    sources = [f"AllowUsers {g['uid']}@{g['workstation'] if jump or tier == 2 else policy['jump']['address']}"
                               for g in policy["grants"] if g["uid"] in users]
                    self.assertEqual([line for line in config.splitlines() if line.startswith("AllowUsers ")], sources)
                    self.assertIn(f"AuthorizedPrincipalsFile /etc/ssh/human-access/tier{tier}/{name}/principals/%u", config)
                    self.assertIn("MaxSessions 0" if jump else "DisableForwarding yes", config)

    def test_reject_unsafe_accounts_routes_and_input_injection_before_render(self):
        for key, value in [("uid", "root"), ("uid", "samplea_adm"), ("uid", "automation"),
                           ("uid", "samplea\nAllowUsers *"), ("workstation", "0.0.0.0/0"),
                           ("workstation", "10.27.0.2"), ("targets", ["*"]),
                           ("principal", "root"), ("targets", ["beta"])]:
            with self.subTest(key=key, value=value):
                policy = example(0)
                policy["grants"][0][key] = value
                self.render(policy, reject=True)

    def test_reject_missing_or_extra_jump_and_invalid_listener(self):
        for key, value in [("address", "10.27.0.10"), ("address", "10.21.1.1"),
                           ("name", "../../etc"), ("name", "alpha")]:
            with self.subTest(key=key, value=value):
                policy = example(0)
                policy["jump"][key] = value
                self.render(policy, reject=True)
        self.render(dict(example(2), audience="tier1"), reject=True)
        self.render(dict(example(0), audience="tier2"), reject=True)
        self.render(dict(example(0), management_cidr="0.0.0.0/0"), reject=True)
        self.render(dict(example(1), render=False), reject=True)

    @unittest.skipUnless(SSHD and shutil.which("ssh-keygen"), "OpenSSH server parser and ssh-keygen required")
    def test_effective_openssh_policies(self):
        # A disposable host key lets the parser run unprivileged. No CA or daemon is needed.
        key = self.work / "synthetic-host"
        subprocess.run(["ssh-keygen", "-q", "-t", "ecdsa", "-b", "256", "-N", "", "-f", key],
                       check=True, timeout=15)
        output = self.render(example(1))

        def effective(host, user, source):
            run = subprocess.run([SSHD, "-T", "-h", key, "-f", output / host / "sshd_config",
                                  "-C", f"user={user},addr={source},host=fixture.invalid"],
                                 text=True, capture_output=True, timeout=15)
            self.assertEqual(run.returncode, 0, run.stderr)
            lines = run.stdout.splitlines()
            for rule in ("authenticationmethods publickey", "pubkeyacceptedalgorithms ecdsa-sha2-nistp256-cert-v01@openssh.com",
                         "authorizedkeysfile none", "permitrootlogin no", "passwordauthentication no",
                         "kbdinteractiveauthentication no", "allowagentforwarding no", "allowstreamlocalforwarding no",
                         "permitlisten none", "permittunnel no", "x11forwarding no",
                         "trustedusercakeys /etc/ssh/human-access/tier1/user-ca.pub",
                         "revokedkeys /etc/ssh/human-access/tier1/revoked.krl"):
                self.assertIn(rule, lines)
            return lines

        first = effective("jump1", "samplea", "192.0.2.10")
        self.assertIn("permitopen 10.27.1.10:22 10.27.1.11:22", first)
        self.assertIn("maxsessions 0", first)
        self.assertIn("permittty no", first)
        self.assertIn("allowtcpforwarding local", first)
        self.assertIn("permitopen 10.27.1.11:22", effective("jump1", "sampleb", "192.0.2.11"))
        self.assertIn("permitopen none", effective("jump1", "sampleb", "192.0.2.10"))
        self.assertIn("permitopen none", effective("jump1", "samplea_adm", "192.0.2.10"))
        target = effective("alpha", "samplea", "10.27.1.2")
        self.assertIn("allowusers samplea@10.27.1.2", target)
        self.assertIn("disableforwarding yes", target)
        self.assertIn("permitopen none", target)
