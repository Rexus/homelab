"""Use synthetic registrations and a redirected, unprivileged Ansible fixture only."""

import base64
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import types
import unittest
from unittest.mock import patch

import yaml

from tier_repo_test_support import UPSTREAM


ANSIBLE = UPSTREAM / "shared/ansible"
ROLE = ANSIBLE / "roles/workstation_fido2"
PLAY = ANSIBLE / "playbooks/workstation-fido2.yml"
HOST = "client.example.test"
ROSTER = ["samplea", "sampleb"]


def registration(uid, value):
    encoded = base64.b64encode(bytes([value]) * 64).decode()
    return f"{uid}:{encoded},{encoded},es256,+presence+pin"


@unittest.skipUnless(sys.platform == "linux", "Requires Linux-PAM with pam_start_confdir")
class LocalAuthDecision(unittest.TestCase):
    def test_pam_dispatch_refuses_fallback(self):
        # Exercise only the actual PAM control flags. No vendor stack, device,
        # password, account lookup, host lockout counter or real service file.
        lines = (ROLE / "templates/auth.j2").read_text().splitlines()
        rules = [re.fullmatch(r"auth (\[.*?\]|\w+) (pam_\w+\.so)(?: .*)?", line) for line in lines]
        self.assertTrue(all(rules))
        self.assertEqual([rule[2] for rule in rules], [
            "pam_env.so", "pam_faillock.so", "pam_u2f.so", "pam_faillock.so", "pam_faillock.so"])
        for option in ("pinverification=1", "userpresence=1", "userverification=0"):
            self.assertIn(option, lines[2].split())
        self.assertFalse({"nouserok", "alwaysok"} & set(lines[2].split()))

        pam = ctypes.CDLL("libpam.so.0")
        ptr, string = ctypes.c_void_p, ctypes.c_char_p
        pam.pam_start_confdir.argtypes = [string, string, ptr, string, ctypes.POINTER(ptr)]
        pam.pam_authenticate.argtypes = pam.pam_end.argtypes = [ptr, ctypes.c_int]
        with tempfile.TemporaryDirectory() as directory:
            service = Path(directory) / "fixture"
            for failure in (None, "environment", "preauth", "key", "authsucc"):
                with self.subTest(failure=failure):
                    steps = ("environment", "preauth", "key", "authfail", "authsucc")
                    modules = ["pam_deny.so" if name == failure else "pam_permit.so" for name in steps]
                    # Append an opposing result to detect accidental fallthrough.
                    tail = "auth sufficient pam_permit.so" if failure else "auth required pam_deny.so"
                    stack = [f"auth {rule[1]} {module}" for rule, module in zip(rules, modules)]
                    service.write_text("\n".join([*stack, tail, ""]))
                    handle = ptr()
                    conversation = (ptr * 2)()  # No prompts from permit/deny
                    self.assertEqual(pam.pam_start_confdir(b"fixture", b"samplea", conversation,
                                                           os.fsencode(directory), ctypes.byref(handle)), 0)
                    result = pam.pam_authenticate(handle, 0)
                    self.assertEqual(pam.pam_end(handle, result), 0)
                    self.assertEqual(result, 7 if failure else 0)  # PAM_AUTH_ERR or PAM_SUCCESS


@unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
class WorkstationFido2(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        self.pam = self.root / "etc/pam.d"
        self.mapping = self.root / "etc/homelab-fido2"
        self.program = self.root / "usr/local/sbin/workstation-fido2-enroll"
        self.services = [self.pam / "login", self.pam / "gdm-password"]
        self.pam.mkdir(parents=True)
        self.program.parent.mkdir(parents=True)
        self.vendor = "auth substack system-auth\naccount include system-auth\nsession include system-auth\n"
        for service in self.services:
            service.write_text(self.vendor)
            service.chmod(0o644)
        self.inventory = self.root / "hosts"
        self.inventory.write_text("[workstation_fido2_hosts]\nfixture ansible_connection=local\n")

    def fixture(self):
        # Never pass mutation inputs to the real play. Redirect every destination,
        # drop become, and substitute the package and platform facts only.
        sandbox = self.root / "roles/workstation_fido2"
        shutil.copytree(ROLE, sandbox)
        for file in [sandbox / "tasks/main.yml", *(sandbox / "templates").glob("*.j2")]:
            content = file.read_text().replace("/etc/", f"{self.root}/etc/")
            content = content.replace("/usr/local/", f"{self.root}/usr/local/")
            file.write_text(content)
        path = sandbox / "tasks/main.yml"
        content = path.read_text().replace("become: true", "become: false")
        content = content.replace(".uid == 0", f".uid == {os.geteuid()}")
        content = content.replace("owner: root", f"owner: '{os.geteuid()}'")
        content = content.replace("group: root", f"group: '{os.getegid()}'")
        tasks = yaml.safe_load(content)
        for block in tasks:
            for task in block.get("block", []):
                if packages := task.pop("ansible.builtin.dnf", None):
                    self.assertIn("pam-u2f >= 1.3.2", packages["name"])
                    task["ansible.builtin.debug"] = {"msg": "isolated package fixture"}
                if task.pop("ansible.builtin.package_facts", None):
                    task["ansible.builtin.debug"] = {"msg": "synthetic release"}
        path.write_text(yaml.safe_dump(tasks, sort_keys=False))
        play = yaml.safe_load(PLAY.read_text())
        play[0]["gather_facts"] = False
        (self.root / "test.yml").write_text(yaml.safe_dump(play))

    def run_play(self, action=None, *, reject=False, version="1.3.2", **options):
        selection = {"host": HOST, "uids": ROSTER, **options}
        if action:
            selection["action"] = action
        variables = {
            "ansible_facts": {"fqdn": HOST, "distribution": "AlmaLinux", "distribution_major_version": "10",
                              "packages": {"pam-u2f": [{"version": version}]}},
            "workstation_fido2": selection,
        }
        run = subprocess.run(
            ["ansible-playbook", "-i", str(self.inventory), "test.yml", "-e", json.dumps(variables)],
            cwd=self.root, env=dict(os.environ, ANSIBLE_ROLES_PATH=str(self.root / "roles"),
                                    ANSIBLE_NOCOLOR="1"), text=True, capture_output=True, timeout=90,
        )
        if reject:
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("failed=1", run.stdout, run.stderr)
        else:
            self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        return run.stdout

    def helper(self):
        module = types.ModuleType("test_enroll")
        exec(compile(self.program.read_text(), str(self.program), "exec"), module.__dict__)
        self.assertEqual(module.ROOT, self.mapping)
        self.assertEqual(module.USERS, ROSTER)
        return module

    def enroll(self, responses):
        module = self.helper()
        replies = ["primary", "removed", "spare", "removed"] * 2
        accounts = [types.SimpleNamespace(pw_name=u, pw_uid=1001 + i) for i, u in enumerate(ROSTER)]
        supplied = [types.SimpleNamespace(stdout=s) for s in responses]
        with patch("builtins.input", side_effect=replies), patch.object(module.pwd, "getpwnam", side_effect=accounts), \
                patch.object(module.subprocess, "run", side_effect=supplied) as command:
            data = module.enroll()
        self.assertEqual(command.call_count, 4)
        for call, user in zip(command.call_args_list, [u for u in ROSTER for _ in range(2)]):
            self.assertEqual(call.args[0], ["/usr/bin/pamu2fcfg", "-N", "-t", "ES256", "-u", user, "-o", "pam://" + HOST])
        return data

    def test_syntax_and_default_review(self):
        subprocess.run(["ansible-playbook", "-i", str(self.inventory), "--syntax-check", str(PLAY)],
                       env=dict(os.environ, ANSIBLE_ROLES_PATH=str(ANSIBLE / "roles")), check=True,
                       capture_output=True, text=True, timeout=60)
        self.fixture()
        self.assertIn("changed=0", self.run_play())
        self.assertFalse(self.mapping.exists())
        self.assertFalse(self.program.exists())
        for users in ([], ["root"], ["sample_adm"], ["bad\nname"]):
            self.run_play("stage", reject=True, uids=users)
        self.run_play("stage", reject=True, mappings={"samplea": "unapproved"})
        self.assertFalse(self.program.exists())

    def test_supervised_registration_refuses_reuse_or_weakened_flags(self):
        self.fixture()
        self.run_play("stage")
        good = registration("samplea", 1)
        different = registration("samplea", 2)
        reused_handle = good.split(",", 1)[0] + "," + different.split(",", 1)[1]
        for bad in (good, reused_handle, different + "\n" + good, good.replace("+pin", ""),
                    good.replace("+presence", ""), registration("other", 2)):
            with self.assertRaises(SystemExit):
                self.enroll([good, bad])
        for service in self.services:
            self.assertEqual(service.read_text(), self.vendor)

    def test_protected_activation_and_reversal(self):
        self.fixture()
        self.run_play("stage")
        service = (self.pam / "homelab-fido2-test").read_text()
        data = self.enroll([registration(uid, i * 2 + slot) for i, uid in enumerate(ROSTER) for slot in (1, 2)])
        self.assertEqual([line.count(b":") for line in data.splitlines()], [2, 2])
        pending = Path(service.split("authfile=")[1].split()[0])
        self.assertEqual(pending.parent, self.mapping)
        helper = self.helper()
        program = self.root / "usr/local/libexec/homelab/identity_event.py"

        def trusted_program(component):
            self.assertIn(component, (program, *program.parents))
            return types.SimpleNamespace(st_uid=0, st_mode=0o100755 if component == program else 0o40755)

        with patch.object(sys.stdin, "isatty", return_value=True), patch.object(sys.stdout, "isatty", return_value=True), \
                patch("os.geteuid", return_value=0), patch("os.umask"), patch.dict(os.environ, {}, clear=True), \
                patch.object(Path, "lstat", trusted_program), \
                patch("builtins.print"), patch.object(helper, "enroll", side_effect=[SystemExit(), data]), \
                patch.object(helper.subprocess, "run", side_effect=FileNotFoundError()) as send:
            with self.assertRaises(SystemExit):
                helper.main()
            self.assertFalse(pending.exists())
            helper.main()
        self.assertEqual([list(map(str, call.args[0])) for call in send.call_args_list], [
            [str(program), "workstation-fido2", "enroll", "refused"],
            [str(program), "workstation-fido2", "enroll", "staged"]])
        self.assertEqual(pending.read_bytes(), data)
        self.assertEqual(pending.stat().st_mode & 0o777, 0o600)
        accepted = dict(approval="activate " + HOST, recovery_verified=True, both_keys_verified=True,
                        alternate_routes_closed=True, reviewed_sha256=hashlib.sha256(data).hexdigest())
        for override in ({"recovery_verified": False}, {"reviewed_sha256": "0" * 64},
                         {"version": "1.3.0"}, {"alternate_routes_closed": False}):
            self.run_play("activate", reject=True, **(accepted | override))
        approved = self.mapping / ("approved-" + accepted["reviewed_sha256"])
        self.assertFalse(approved.exists())
        self.run_play("activate", **accepted)
        self.assertIn("changed=0", self.run_play("activate", **accepted))
        pending.write_bytes(b"replacement enrollment")
        self.assertEqual(approved.read_bytes(), data)
        for path in self.services:
            policy = path.read_text()
            self.assertTrue(policy.startswith("# BEGIN HOMELAB LOCAL FIDO2\n"))
            self.assertIn(service.replace(pending.name, approved.name), policy)
            self.assertIn("pinverification=1 userverification=0 userpresence=1", policy)
            self.assertIn("auth [success=1 default=bad] pam_u2f.so", policy)
            self.assertIn("auth [default=die] pam_faillock.so authfail", policy)
            self.assertIn("auth [success=done default=die] pam_faillock.so authsucc", policy)
            self.assertNotIn("nouserok", policy)
            self.assertNotIn("alwaysok", policy)
            self.assertTrue(policy.endswith(self.vendor))
        self.run_play("rollback", approval="rollback " + HOST, recovery_verified=True, uids=[])
        for path in self.services:
            self.assertEqual(path.read_text(), self.vendor)
