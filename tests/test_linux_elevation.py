"""Use disposable PAM files, synthetic accounts and a mocked privileged command."""

import ctypes
import importlib.util
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest.mock import ANY, Mock, patch

ROLE = Path(__file__).resolve().parents[1] / "shared/ansible/roles/host_elevation"


def load(name):
    spec = importlib.util.spec_from_file_location(name, ROLE / "files" / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


gate = load("linux_elevation")
policy = load("elevation_commands")
PAM = dict(PAM_SERVICE="su", PAM_TYPE="auth", PAM_RUSER="samplea", PAM_USER="samplea_adm")
SUDO = dict(SUDO_USER="samplea_adm", SUDO_UID="2100", SUDO_COMMAND=str(gate.SCRIPT))
DIAGNOSTIC = policy.COMMANDS["showEffectiveUid"]


@unittest.skipUnless(sys.platform == "linux", "The target requires Linux audit and PAM")
class LinuxGate(unittest.TestCase):
    def setUp(self):
        self.login = SimpleNamespace(pw_name="samplea", pw_uid=1100, pw_gid=1100)
        self.admin = SimpleNamespace(pw_name="samplea_adm", pw_uid=2100, pw_gid=2100)
        self.audit = {"loginuid": "1100", "sessionid": "41"}
        self.start(patch.object(gate.pwd, "getpwuid", side_effect={1100: self.login, 2100: self.admin}.__getitem__))
        self.start(patch.object(gate.pwd, "getpwnam", side_effect={"samplea": self.login,
                                                                 "samplea_adm": self.admin}.__getitem__))
        self.start(patch.object(Path, "read_text", lambda path, **kwargs: self.audit[path.name]))
        self.execute = self.start(patch.object(gate.subprocess, "run"))
        self.execute.return_value.returncode = 0
        now = int(time.time())
        self.permit = Mock(return_value=dict(login="samplea", session="41", action="sudo",
                                             admin="samplea_adm", argv=DIAGNOSTIC,
                                             created=now, expires=now + 60, until=now + 120))

    def start(self, patcher):
        self.addCleanup(patcher.stop)
        return patcher.start()

    def invoke(self, args, env):
        return gate.authorize(args, env, self.permit, policy.COMMANDS)

    def test_only_the_admitted_pair_can_switch(self):
        self.permit.return_value.update(action="switch", argv=[])
        self.start(patch.dict(sys.modules, {"elevation_state": Mock()}))
        for service in ("su", "su-l"):
            self.assertEqual(self.invoke(["switch"], dict(PAM, PAM_SERVICE=service)), 0)
            self.permit.assert_called_with(gate.HOME, "samplea", "41", "switch", "samplea_adm", validate=ANY)
        self.permit.side_effect = ValueError("already used")
        with self.assertRaises(ValueError):
            self.invoke(["switch"], PAM)
        self.execute.assert_not_called()

    def test_no_decision_for_wrong_identity_or_invocation(self):
        for change in (dict(PAM_SERVICE="sshd"), dict(PAM_TYPE="account"),
                       dict(PAM_USER="root"), dict(PAM_USER="other_adm"), dict(PAM_RUSER="other")):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.invoke(["switch"], dict(PAM, **change))
        for change in (dict(SUDO_USER="samplea"), dict(SUDO_UID="1100"), dict(SUDO_COMMAND="/bin/bash")):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.invoke([], dict(SUDO, **change))
        for args in (["rootShell"], ["switch", "--help"], DIAGNOSTIC):
            with self.assertRaises(ValueError):
                self.invoke(args, SUDO)
        self.admin.pw_uid = 1100
        with self.assertRaises(ValueError):
            self.invoke(["switch"], PAM)
        self.permit.assert_not_called()
        self.execute.assert_not_called()

    def test_unset_or_ambiguous_kernel_session_fails_closed(self):
        for field in ("loginuid", "sessionid"):
            for value in ("0", "4294967295", "041", "-1", "41\n42", ""):
                with patch.dict(self.audit, {field: value}), self.assertRaises(ValueError):
                    self.invoke([], SUDO)
        self.permit.assert_not_called()
        self.execute.assert_not_called()

    def test_sudo_executes_only_the_consumed_vector_with_fixed_environment(self):
        self.execute.return_value.returncode = 3
        env = dict(SUDO, SYSTEMD_BUS_ADDRESS="invalid", PATH="/tmp", HOME="/tmp")
        expected = {"showEffectiveUid": ["/usr/bin/id", "-u"],
                    "checkSshService": ["/usr/bin/systemctl", "--no-pager", "is-active", "sshd.service"]}
        self.assertEqual(policy.COMMANDS, expected)
        for argv in expected.values():
            self.permit.return_value["argv"] = argv
            self.assertEqual(self.invoke([], env), 3)
            self.permit.assert_called_with(gate.HOME, "samplea", "41", "sudo", "samplea_adm", validate=ANY)
            self.execute.assert_called_with(argv, env=gate.ENV, cwd="/", stdin=subprocess.DEVNULL,
                                            close_fds=True, timeout=15, check=False)
        self.assertEqual(self.permit.call_count, self.execute.call_count)
        self.assertNotIn("SYSTEMD_BUS_ADDRESS", gate.ENV)
        self.assertNotIn("/tmp", gate.ENV.values())

    def test_invalid_permit_cannot_execute(self):
        for change in (dict(admin="other_adm"), dict(login="other"), dict(session="42"),
                       dict(action="switch"), dict(action="rootShell"), dict(argv=DIAGNOSTIC + ["extra"]),
                       dict(argv=policy.ROOT_SHELL), dict(argv=["/bin/sh"]), dict(expires=int(time.time()))):
            with patch.dict(self.permit.return_value, change), self.assertRaises(ValueError):
                self.invoke([], SUDO)
        self.execute.assert_not_called()

    def test_journal_adapter_cannot_delay_dispatch(self):
        def observe(operation, outcome):
            self.execute.assert_called_once()
            self.assertEqual((operation, outcome), ("sudo", "authorized"))

        self.assertEqual(gate.authorize([], SUDO, self.permit, policy.COMMANDS, observe), 0)

    def test_numeric_identity_rechecked_before_release(self):
        def reserve(*args, validate):
            decision = self.permit.return_value
            validate(decision)
            self.admin.pw_uid += 1
            validate(decision)
            self.fail("changed administrator UID was accepted")

        self.permit.side_effect = reserve
        with self.assertRaises((ValueError, KeyError)):
            self.invoke([], SUDO)
        self.execute.assert_not_called()

    def test_reject_writable_or_redirected_command_parent(self):
        normal = SimpleNamespace(st_uid=0, st_mode=stat.S_IFREG | 0o755)
        for bad in (stat.S_IFDIR | 0o775, stat.S_IFLNK | 0o755):
            unsafe = SimpleNamespace(st_uid=0, st_mode=bad)
            with patch.object(Path, "lstat", side_effect=[normal, unsafe]), self.assertRaises(ValueError):
                self.invoke([], SUDO)
        self.execute.assert_not_called()


@unittest.skipUnless(sys.platform == "linux", "Requires Linux-PAM")
class CandidatePolicy(unittest.TestCase):
    def test_pam_requires_positive_gate_and_completes_setcred(self):
        # Exercise pam_exec and its control flags without touching system stacks or credentials.
        source = (ROLE / "templates/paired-su.pam.j2").read_text()
        command = f"{gate.SCRIPT} switch"
        self.assertIn(f"pam_exec.so seteuid {command}", source)
        pam = ctypes.CDLL("libpam.so.0")
        ptr = ctypes.c_void_p
        string = ctypes.c_char_p
        pam.pam_start_confdir.argtypes = [string, string, ptr, string, ctypes.POINTER(ptr)]
        pam.pam_authenticate.argtypes = pam.pam_setcred.argtypes = pam.pam_end.argtypes = [ptr, ctypes.c_int]
        with tempfile.TemporaryDirectory() as directory:
            for program, allowed in (("/usr/bin/true", True), ("/usr/bin/false", False), ("/missing", False)):
                with self.subTest(program=program):
                    (Path(directory) / "fixture").write_text(source.replace(command, program) + "\n")
                    handle = ptr()
                    conversation = (ptr * 2)()
                    self.assertEqual(pam.pam_start_confdir(b"fixture", b"samplea_adm", conversation,
                                                           os.fsencode(directory), ctypes.byref(handle)), 0)
                    result = pam.pam_authenticate(handle, 0)
                    if allowed:
                        self.assertEqual(pam.pam_setcred(handle, 2), 0)
                    self.assertEqual(pam.pam_end(handle, result), 0)
                    self.assertEqual(result == 0, allowed)


@unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
class ControllerReview(unittest.TestCase):
    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.directory = Path(private.name)

    def render(self, accounts, valid, **options):
        source = ROLE.parents[1] / "playbooks/host-elevation.yml"
        policy = self.directory / "policy.json"
        policy.write_text(json.dumps({"host_elevation_admins": accounts, **options}))
        env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ROLE.parent), TMPDIR=str(self.directory),
                   ANSIBLE_NOCOLOR="1")
        result = subprocess.run(["ansible-playbook", "-i", "localhost,", str(source), "-e", "@" + str(policy)],
                                cwd=self.directory, env=env, capture_output=True, text=True, timeout=90)
        self.assertEqual(result.returncode == 0, valid, result.stdout + result.stderr)
        outputs = list(self.directory.glob("homelab-elevation.*"))
        if valid:
            self.assertEqual(len(outputs), 1)
            self.assertIn(str(outputs[0]), result.stdout)
            return outputs[0]
        self.assertIn("failed=1", result.stdout)
        if "host_elevation_audit" in options:
            self.assertEqual(len(outputs), 1)
            self.assertFalse(any((outputs[0] / name).exists()
                                 for name in ("diagnostics.sudoers", "paired-su.pam", "audit.json")))
            self.assertNotIn("private-example", result.stdout + result.stderr)
            return
        self.assertFalse(outputs)

    def test_rendered_no_argument_dispatcher_and_paired_gate(self):
        accounts = ["samplea_adm", "sampleb_adm"]
        directory = self.render(accounts, True)
        self.assertEqual(stat.S_IMODE(directory.stat().st_mode), 0o700)
        self.assertEqual({p.name for p in directory.iterdir()},
                         {"diagnostics.sudoers", "paired-su.pam", "elevation_state.py", "linux_elevation.py",
                          "elevation_commands.py", "terminate_session.py", "target_receipt.py", "audit_receipt.py"})
        client = ROLE.parents[3] / "tier-0/ansible/roles/audit_receipt/files/audit_receipt.py"
        self.assertEqual((directory / "audit_receipt.py").read_bytes(), client.read_bytes())
        for path in directory.iterdir():
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        path = directory / "diagnostics.sudoers"
        rules = path.read_text().splitlines()
        self.assertEqual([line for line in rules if line and not line.startswith(("#", "Defaults:"))],
                         [f'{user} ALL=(root:root) NOPASSWD: NOSETENV: {gate.SCRIPT} ""' for user in accounts])
        result = subprocess.run(["/usr/sbin/visudo", "-cf", path], capture_output=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((directory / "paired-su.pam").read_text(), (ROLE / "templates/paired-su.pam.j2").read_text())

    def test_no_render_for_unapproved_account_shapes(self):
        for accounts in (["samplea_adm", "samplea_adm"], ["samplea_adm\nroot ALL=(ALL) ALL"],
                         ["root_adm"], ["samplea_adm_adm"], ["samplea"]):
            with self.subTest(accounts=accounts):
                self.render(accounts, False)

    def test_selected_receipt_profile_must_belong_to_target(self):
        wrong = dict(classification="audit-required", producer="workstation", scope="control",
                     endpoints=["https://a.example.test:443", "https://b.example.test:443"],
                     stateStore="private-example", qualificationKeySHA256="a" * 64, authorityCAsha256="b" * 64)
        self.render(["samplea_adm"], False, host_elevation_audit=wrong)


if __name__ == "__main__":
    unittest.main()
