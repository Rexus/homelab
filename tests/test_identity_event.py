"""Use a private journal socket, synthetic decisions and redirected Ansible writes."""
from contextlib import ExitStack, redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml


ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "shared/ansible/roles"
TIER = ROOT / "tier-0/ansible/roles"
ROLE = SHARED / "identity_event"
ADAPTER = "/usr/local/libexec/homelab/identity_event.py"
with patch.object(sys, "path", [str(role / "files") for role in (
        ROLE, SHARED / "host_elevation", TIER / "ssh_issuer", TIER / "admin_approval", TIER / "audit_receipt",
        TIER / "identity_withdrawal", SHARED / "workstation_fido2")] + sys.path):
    import identity_event as event
    import admin_approval
    import elevation_state
    import keycloak_withdrawal
    import linux_elevation
    import ssh_issuer
    import terminate_session
    import withdraw_mapping


class EventContract(unittest.TestCase):
    @unittest.skipUnless(shutil.which("ansible-playbook"), "Linux Ansible required")
    def test_explicit_stage_on_one_producer_and_idempotent_repeat(self):
        with tempfile.TemporaryDirectory() as work, socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as receiver:
            receiver.bind(work + "/journal")
            directory = Path(work)
            (directory / "usr").mkdir(mode=0o755)
            role = directory / "roles/identity_event"
            shutil.copytree(ROLE, role)
            tasks = role / "tasks/main.yml"
            source = tasks.read_text().replace("/usr", work + "/usr").replace(event.JOURNAL, work + "/journal")
            source = source.replace("owner: root", f"owner: '{os.geteuid()}'")
            source = source.replace("group: root", f"group: '{os.getegid()}'")
            tasks.write_text(source.replace(".uid == 0", f".uid == {os.geteuid()}"))
            play = yaml.safe_load((SHARED.parent / "playbooks/identity-event.yml").read_text())[0]
            play.update(gather_facts=False, become=False)
            play["vars"] = {"ansible_facts": {"service_mgr": "systemd", "os_family": "RedHat"}}
            (directory / "play.yml").write_text(yaml.safe_dump([play]))
            (directory / "hosts").write_text("[identity_event_hosts]\nfixture ansible_connection=local\n")
            target = directory / ADAPTER.lstrip("/")
            for attempt, approval in enumerate(("wrong", "stage fixture", "stage fixture")):
                result = subprocess.run(["ansible-playbook", "-i", "hosts", "play.yml",
                                         "-e", json.dumps({"identity_event_approval": approval})], cwd=work,
                                        text=True, capture_output=True, timeout=60)
                self.assertEqual(result.returncode == 0, attempt > 0, result.stdout + result.stderr)
                if attempt:
                    self.assertEqual(target.read_bytes(), (ROLE / "files/identity_event.py").read_bytes())
                else:
                    self.assertFalse(target.exists())
            self.assertIn("changed=0", result.stdout)

    def test_native_journal_datagrams_are_private_and_correlatable(self):
        seen = set()
        with tempfile.TemporaryDirectory() as work, socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as receiver:
            receiver.settimeout(1)
            receiver.bind(work + "/journal")
            for (owner, operation), outcomes in event.EVENTS.items():
                for decision in outcomes:
                    with patch.object(event, "JOURNAL", work + "/journal"):
                        event.publish(owner, operation, decision)
                    fields = dict(line.split("=", 1) for line in receiver.recv(2048).decode("ascii").splitlines())
                    self.assertEqual(fields.pop("SYSLOG_IDENTIFIER"), "homelab-identity")
                    self.assertEqual(fields.pop("HOMELAB_DECISION_PID"), str(os.getppid()))
                    message = fields.pop("MESSAGE")
                    self.assertEqual(fields, {"PRIORITY": "5", "SYSLOG_FACILITY": "10"})
                    payload = json.loads(message)
                    self.assertEqual(message, event.encode_event(payload))
                    self.assertEqual(set(payload), {"owner", "operation", "decision", "eventId", "at"})
                    self.assertEqual((payload["owner"], payload["operation"], payload["decision"]),
                                     (owner, operation, decision))
                    self.assertRegex(payload["eventId"], "^[a-f0-9]{64}$")
                    self.assertNotIn(payload["eventId"], seen)
                    seen.add(payload["eventId"])

    def test_reject_unknown_fields_free_text_and_wrong_outcomes(self):
        base = dict(owner="target-authorization", operation="accept", decision="ready",
                    eventId="b" * 64, at=1)
        for change in (dict(uid="private"), dict(owner="unapproved"), dict(operation=[]), dict(decision="issued"),
                       dict(decision="ready\nother data"), dict(eventId="invalid"), dict(at=True)):
            with self.subTest(change=change), self.assertRaises(ValueError):
                event.encode_event(dict(base, **change))


def adapter_stat(path):
    mode = 0o100755 if path == Path(ADAPTER) else 0o40755
    return os.stat_result((mode, 0, 0, 1, 0, 0, 0, 0, 0, 0))


class ProducerDecisions(unittest.TestCase):
    def invoke(self, script, args, handler, result, expected, *, failure=False, inspect=adapter_stat):
        # Exercise the actual CLI decision boundary without authority, devices or a live journal.
        with ExitStack() as stack:
            stack.enter_context(patch.object(sys, "argv", ["fixture", "--home", "/private", *args]))
            stack.enter_context(patch.object(sys, "stdin", io.TextIOWrapper(io.BytesIO(b"private-input"))))
            stack.enter_context(redirect_stdout(io.TextIOWrapper(io.BytesIO())))
            stack.enter_context(redirect_stderr(io.StringIO()))
            stack.enter_context(patch("os.umask"))
            stack.enter_context(patch.object(Path, "lstat", inspect))
            stack.enter_context(patch.object(linux_elevation, "protected"))
            if hasattr(script, "incoming"):
                stack.enter_context(patch.object(script, "incoming", return_value={"secret": "private-claim"}))
            operation = stack.enter_context(patch.object(script, handler, return_value=result))
            if failure:
                operation.side_effect = ValueError("private reason")
            send = stack.enter_context(patch("subprocess.run", side_effect=FileNotFoundError()))
            if failure and script in (admin_approval, elevation_state):
                with self.assertRaises(ValueError):
                    script.main()
            else:
                self.assertIn(script.main(), (1,) if failure else (0, None))
            operation.assert_called_once()
            if expected is None:
                send.assert_not_called()
            else:
                self.assertIn(expected[2], event.EVENTS[expected[:2]])
                send.assert_called_once_with([ADAPTER, *expected], stdin=subprocess.DEVNULL,
                                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                             env={}, timeout=1, check=False)

    def test_untrusted_or_missing_adapter_cannot_run_or_affect_the_decision(self):
        helper = Path(ADAPTER)
        for component, mode, uid in ((helper, 0o120777, 0), (helper, 0o100775, 0),
                                     (helper, 0o100755, 1000), (helper.parent, 0o40777, 0),
                                     (helper.parent.parent, 0o120777, 0), (helper, None, 0)):
            def inspect(path):
                if path != component:
                    return adapter_stat(path)
                if mode is None:
                    raise FileNotFoundError
                return os.stat_result((mode, 0, 0, 1, uid, 0, 0, 0, 0, 0))

            with self.subTest(component=component, mode=mode, uid=uid):
                self.invoke(ssh_issuer, ["withdraw", "--uid", "private"], "execute",
                            {"status": "withdrawn"}, None, inspect=inspect)

    def test_actual_operation_outcomes_and_missing_sink(self):
        for script, args, handler, result, owner, operation, outcome, denied in (
            (ssh_issuer, ["complete", "--nonce", "private", "--signature", "/private"], "execute",
             {"status": "issued", "certificates": {"private": "key"}}, "ssh-issuer", "complete", "issued", "refused"),
            (ssh_issuer, ["withdraw", "--uid", "private"], "execute", {"status": "withdrawn"},
             "ssh-issuer", "withdraw", "withdrawn", "refused"),
            (admin_approval, ["complete", "--nonce", "private"], "complete", {"signature": "private"},
             "admin-approval", "complete", "approved", "refused"),
            (elevation_state, ["accept", "--session", "17"], "accept", {"status": "assessed-only"},
             "target-authorization", "accept", "assessed-only", "refused"),
            (keycloak_withdrawal, ["--apply", "private"], "run", {"status": "verified", "case_id": "private"},
             "keycloak-withdrawal", "apply", "verified", "unverified"),
            (terminate_session, ["--session", "17", "--approve", "private"], "operate", {"status": "closed"},
             "session-termination", "terminate", "closed", "unconfirmed"),
        ):
            for failure in (False, True):
                with self.subTest(owner=owner, operation=operation, failure=failure):
                    self.invoke(script, args, handler, result, (owner, operation, denied if failure else outcome),
                                failure=failure)
        self.invoke(keycloak_withdrawal, [], "run", {"status": "reviewed"}, None)
        self.invoke(terminate_session, ["--session", "17"], "operate", {"status": "reviewed"}, None)

    def test_command_authorization_is_separate_from_exit_status(self):
        events = []
        def record(operation, outcome):
            events.append((operation, outcome))

        with patch.object(linux_elevation, "select", return_value=["/private"]), \
                patch("subprocess.run") as command:
            command.return_value.returncode = 3
            self.assertEqual(linux_elevation.authorize([], {}, None, {}, record), 3)
        with patch.object(linux_elevation, "select", side_effect=ValueError("private")), self.assertRaises(ValueError):
            linux_elevation.authorize(["switch"], {}, None, {}, record)
        self.assertEqual(events, [("sudo", "authorized"), ("switch", "refused")])

    def test_withdrawal_candidate_staging_never_claims_activation(self):
        args = ["fixture", "--host", "fixture", "--uid", "private", "--approved-sha256", "private",
                "--retain", "private", "--stage", "private"]
        with patch.object(sys, "argv", args), patch.object(sys.stdin, "isatty", return_value=True), \
                patch.object(sys.stdout, "isatty", return_value=True), patch("os.getresuid", return_value=(0, 0, 0)), \
                patch.dict(os.environ, {}, clear=True), patch("os.umask"), patch("builtins.print"), \
                patch.object(withdraw_mapping, "prepare", return_value="private"), \
                patch.object(Path, "lstat", adapter_stat), \
                patch("subprocess.run", side_effect=subprocess.TimeoutExpired("fixture", 1)) as send:
            withdraw_mapping.main()
            self.assertEqual(send.call_args.args[0], [ADAPTER, "workstation-fido2", "withdraw", "staged"])
