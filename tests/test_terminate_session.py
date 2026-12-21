"""Use real private SQLite state and synthetic procfs, cgroup and logind observations only."""

from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
FILES = ROOT / "shared/ansible/roles/host_elevation/files"
CLIENT = ROOT / "tier-0/ansible/roles/audit_receipt/files"
with patch.object(sys, "path", [str(FILES), str(CLIENT), *sys.path]):
    import audit_receipt
    import linux_elevation
    import target_receipt
    import terminate_session as tool


@unittest.skipUnless(sys.platform == "linux", "Requires Linux file modes")
class SessionFixture(unittest.TestCase):
    profile = None

    def setUp(self):
        private = tempfile.TemporaryDirectory()
        self.addCleanup(private.cleanup)
        self.home = Path(private.name)
        self.proc = self.home / "proc"
        self.cgroup = self.home / "cgroup"
        self.boot = "12345678-9abc-4def-b012-3456789abcde"
        self.clock = 110 * tool.SECOND
        self.live = True
        self.commands = []
        self.start(patch.object(tool, "PROC", self.proc))
        self.start(patch.object(tool, "CGROUP", self.cgroup))
        self.start(patch.object(tool.state, "boot_id", return_value=self.boot))
        self.start(patch.object(tool.time, "time_ns", side_effect=lambda: self.clock))
        self.start(patch.object(tool.subprocess, "run", side_effect=self.command))
        self.admission = dict(session="41", subject="person-1", login="samplea", target="alpha", boot=self.boot,
                              verified=True, admitted=10, expires=40, audience="tier1", jump="jump1",
                              serial=7, key_id="a" * 64)
        self.intent = dict(session="41", subject="person-1", login="samplea", target="alpha", boot=self.boot,
                           case="incident-1", reviewer="operator2", approved=True, uid=1201, logind="c42",
                           leader=832, start_ticks=3602, issued=100, expires=300, deadline=120)
        self.write("session", self.admission)
        self.write("termination", self.intent)
        if self.profile:
            path = self.home / "audit.json"
            path.write_text(json.dumps(self.profile))
            path.chmod(0o600)
        tool.state.initialize(self.home)
        with tool.state.transaction(self.home) as db:
            for session in ("41", "43"):
                db.execute("INSERT INTO switched VALUES(?,?,?,?)", (session, "binding", "nonce", 300))
                db.execute("INSERT INTO pending VALUES(?,?,?)", (session, b"private", 1))
        self.scope = self.cgroup / "user.slice/user-1201.slice/session-c42.scope"
        self.scope.mkdir(parents=True)
        (self.cgroup / "cgroup.controllers").write_text("cpu memory")
        (self.scope / "cgroup.events").write_text("populated 1\nfrozen 0\n")
        for pid, session in (("832", "41"), ("833", "43"), ("self", "77")):
            (self.proc / pid).mkdir(parents=True)
            (self.proc / pid / "sessionid").write_text(session)
        leader = self.proc / "832"
        (leader / "loginuid").write_text("1201")
        (leader / "cgroup").write_text("0::/user.slice/user-1201.slice/session-c42.scope\n")
        (leader / "stat").write_text("832 (sshd) worker) S " + "0 " * 18 + "3602 0 0\n")
        self.properties = "Id=c42\nName=samplea\nAudit=41\nLeader=832\nScope=session-c42.scope\nService=sshd\nRemote=yes\n"
        self.session = dict(session="c42", uid=1201, user="samplea", leader=832)
        self.others = [dict(session="43", uid=1201, user="samplea", leader=833)]

    def start(self, patcher):
        self.addCleanup(patcher.stop)
        return patcher.start()

    def write(self, name, data):
        path = self.home / f"{name}-41.json"
        path.write_text(json.dumps(data))
        path.chmod(0o600)
        return path

    def command(self, argv, **kwargs):
        self.assertEqual(argv[:3], ["/usr/bin/loginctl", "--no-pager", "--no-ask-password"])
        self.assertTrue(kwargs["check"])
        self.commands.append(argv[3:])
        if argv[3:] == ["--json=short", "list-sessions"]:
            output = json.dumps(self.others + ([self.session] if self.live else []))
        elif argv[-2:] == ["show-session", "c42"]:
            output = self.properties
        else:
            self.assertEqual(argv[3:], ["terminate-session", "c42"])
            self.assert_frozen()
            self.live = False
            (self.proc / "832").rename(self.home / "exited")
            (self.scope / "cgroup.events").write_text("populated 0\nfrozen 0\n")
            output = ""
        return subprocess.CompletedProcess(argv, 0, stdout=output.encode(), stderr=b"")

    def assert_frozen(self):
        with tool.state.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT * FROM closed").fetchall(), [(self.boot, "41")])
            self.assertEqual(db.execute("SELECT session FROM switched").fetchall(), [("43",)])
            self.assertEqual(db.execute("SELECT session FROM pending").fetchall(), [("43",)])

    def review(self):
        result = tool.operate(self.home, "41")
        self.assertEqual(result["status"], "reviewed")
        self.assertFalse(any("terminate-session" in argv for argv in self.commands))
        return result["approval"]


class Termination(SessionFixture):
    def test_scoped_termination_of_expired_admission_preserves_unrelated_session(self):
        digest = self.review()
        self.clock = 120 * tool.SECOND
        result = tool.operate(self.home, "41", digest)
        self.assertEqual((result["status"], result["observed"], result["timing"]), ("closed", 120, "on-time"))
        self.assertEqual((result["receipt_status"], result["checked"]), ("unselected", 120))
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", digest)
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)
        self.assert_frozen()

    def test_late_is_different_from_stale(self):
        digest = self.review()
        self.clock = 120 * tool.SECOND + 1
        result = tool.operate(self.home, "41", digest)
        self.assertEqual((result["timing"], result["observed"]), ("late", 121))
        self.clock = 300 * tool.SECOND
        with self.assertRaises(tool.Stale):
            tool.operate(self.home, "41", check_closed=True)

    def test_expiry_during_unselected_commit_withholds_closure(self):
        approval = self.review()

        def delayed(*_):
            self.clock = self.intent["expires"] * tool.SECOND

        with patch.object(target_receipt, "selection", side_effect=delayed), self.assertRaises(tool.Stale):
            tool.operate(self.home, "41", approval)
        self.assert_frozen()
        self.assertFalse(self.live)

    def test_expiry_during_reservation_prevents_logind_call(self):
        approval = self.review()
        frozen = tool.frozen

        def delayed(*args):
            frozen(*args)
            self.clock = self.intent["expires"] * tool.SECOND

        with patch.object(tool, "frozen", side_effect=delayed), self.assertRaises(tool.Stale):
            tool.operate(self.home, "41", approval)
        self.assert_frozen()
        self.assertTrue(self.live)
        self.assertNotIn(["terminate-session", "c42"], self.commands)

    def test_approval_is_bound_to_both_immutable_records(self):
        digest = self.review()
        for change in (dict(subject="person-2"), dict(case="different"), dict(reviewer="samplea_adm"),
                       dict(target="beta"), dict(boot="bad"), dict(uid=True), dict(approved=False),
                       dict(logind=""), dict(session="42"), dict(leader=1), dict(extra=True), dict(expires=401)):
            self.write("termination", dict(self.intent, **change))
            with self.subTest(change=change), self.assertRaises(ValueError):
                tool.operate(self.home, "41", digest)
        self.write("termination", self.intent)
        path = self.write("session", dict(self.admission, serial=9))
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", digest)
        self.write("session", dict(self.admission, expires=0))
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41")
        self.write("session", self.admission)
        path.chmod(0o644)
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41")
        self.assertFalse(any("terminate-session" in argv for argv in self.commands))

    def test_recycled_leader_rejected_after_review(self):
        digest = self.review()
        (self.proc / "832/stat").write_text("832 (other) S " + "0 " * 18 + "3603 0 0")
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", digest)
        self.assert_frozen()
        self.assertFalse(any("terminate-session" in argv for argv in self.commands))

    def test_wrong_or_ambiguous_live_identity(self):
        for change in (dict(leader=9), dict(uid=9999), dict(user="other")):
            with patch.dict(self.session, change), self.assertRaises(ValueError):
                tool.operate(self.home, "41")
        self.others.append(self.session)
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41")
        self.others.pop()
        self.properties += "Id=c42\n"
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41")

    def test_operator_needs_a_distinct_positive_audit_session(self):
        for value in ("", "n/a", "0", "041", "41", "4294967295"):
            (self.proc / "self/sessionid").write_text(value)
            with self.subTest(value=value), self.assertRaises(ValueError):
                tool.operate(self.home, "41")
        self.assertFalse(self.commands)

    def test_standalone_privilege_freeze_never_qualifies_as_termination(self):
        tool.state.close(self.home, "41")
        self.live = False
        self.scope.rename(self.home / "removed")
        (self.proc / "832").rename(self.home / "exited")
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        self.assertFalse(self.commands)

    def test_uncertain_termination_allows_fresh_readback_only_for_the_original_case(self):
        digest = self.review()
        with patch.object(tool, "verify_absent", side_effect=subprocess.TimeoutExpired("loginctl", 10)):
            with self.assertRaises(subprocess.TimeoutExpired):
                tool.operate(self.home, "41", digest)
        self.clock = 310 * tool.SECOND
        renewed = dict(self.intent, issued=305, expires=490)
        for change in (dict(deadline=480), dict(case="changed"), dict(logind="c45"), dict(leader=999)):
            self.write("termination", dict(renewed, **change))
            with self.subTest(change=change), self.assertRaises(ValueError):
                tool.operate(self.home, "41", check_closed=True)
        self.write("termination", renewed)
        self.write("session", dict(self.admission, serial=9))
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        self.write("session", self.admission)
        self.assertEqual(tool.operate(self.home, "41", check_closed=True)["timing"], "late")
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_failed_authority_never_confirms_or_reopens(self):
        digest = self.review()
        with patch.object(tool, "loginctl", side_effect=subprocess.TimeoutExpired("loginctl", 10)):
            with self.assertRaises(subprocess.TimeoutExpired):
                tool.operate(self.home, "41", digest)
            self.assert_frozen()
            with self.assertRaises(ValueError):
                tool.operate(self.home, "41", check_closed=True)
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", digest)

    def test_retained_process_or_scope_or_recycled_session_keeps_result_open(self):
        digest = self.review()
        (self.proc / "841").mkdir()
        (self.proc / "841/sessionid").write_text("41")
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", digest)
        (self.proc / "841").rename(self.home / "gone")
        (self.scope / "cgroup.events").write_text("populated 1\n")
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        self.scope.rename(self.home / "removed")
        self.live = True
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        self.live = False
        self.assertEqual(tool.operate(self.home, "41", check_closed=True)["status"], "closed")
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_cli_reports_missing_and_stale_intent_separately(self):
        for session, status in (("42", "unconfirmed"), ("41", "stale")):
            self.clock = 310 * tool.SECOND
            argv = ["terminate_session.py", "--home", str(self.home), "--session", session]
            with patch.object(linux_elevation, "protected"), patch.object(tool.os, "umask"), \
                    patch.object(sys, "argv", argv), redirect_stdout(io.StringIO()) as output:
                self.assertEqual(tool.main(), 1)
            self.assertEqual(json.loads(output.getvalue()), {"status": status, "timing": "unassessed"})
        self.assertFalse(self.commands)


class AuditedTermination(SessionFixture):
    profile = dict(classification="audit-required", producer="target", scope="control-audit",
                   endpoints=["https://a.invalid:8443", "https://b.invalid:8443"], stateStore="target-store",
                   qualificationKeySHA256="a" * 64, authorityCAsha256="b" * 64)

    def setUp(self):
        super().setUp()
        self.confirm = self.start(patch.object(audit_receipt, "confirm", side_effect=self.reply))
        self.witness = self.start(patch.object(audit_receipt, "qualification", return_value={"verified": True}))

    def reply(self, home, profile, operation, event):
        # An independent connection must already see both committed rows before any submission.
        with tool.state.transaction(home) as db:
            self.assertEqual(db.execute("SELECT session, outcome FROM audit WHERE outcome='terminated'").fetchall(),
                             [("41", "terminated")])
            self.assertEqual(db.execute("SELECT operation_id, terminal FROM audit_outbox").fetchall(),
                             [(operation, event)])
        body = json.loads(event)
        self.assertEqual((body["kind"], body["decision"]), ("session.terminate", "terminated"))
        self.assertNotIn(b"samplea", event)
        fields = dict(operationIdentity=operation, eventIdentity=body["eventIdentity"],
                      contentIdentity=audit_receipt.digest(event), authenticatedProducerIdentity=profile["producer"],
                      receiverScopeIdentity=profile["scope"])
        return audit_receipt.VerifiedReceipt(dict(fields, receiptIdentity="d" * 64),
                                             home, profile, fields, {"verified": True})

    def test_reconcile_original_observation_after_lost_reply_and_renewed_window(self):
        self.confirm.side_effect = TimeoutError
        pending = tool.operate(self.home, "41", self.review())
        self.assertEqual((pending["status"], pending["timing"]), ("unconfirmed", "unassessed"))
        self.assertNotIn("receiptIdentity", pending)
        self.assert_frozen()
        self.clock = 310 * tool.SECOND
        self.write("termination", dict(self.intent, issued=305, expires=490))
        self.confirm.side_effect = self.reply
        closed = tool.operate(self.home, "41", check_closed=True)
        self.assertEqual((closed["status"], closed["timing"], closed["observed"]), ("closed", "on-time", 110))
        self.assertEqual((closed["receipt_status"], closed["checked"]), ("verified", 310))
        self.assertEqual(closed["operationIdentity"], pending["operationIdentity"])
        self.assertEqual(closed["receiptIdentity"], "d" * 64)
        self.assertEqual(self.confirm.call_args_list[0], self.confirm.call_args_list[1])
        self.witness.return_value = {"verified": False}
        self.assertEqual(tool.operate(self.home, "41", check_closed=True)["status"], "unconfirmed")
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_missing_profile_or_failed_commit_cannot_block_containment_or_claim_success(self):
        profile = self.home / "audit.json"
        profile.rename(self.home / "offline")
        approval = self.review()
        with self.assertRaises((ValueError, FileNotFoundError)):
            tool.operate(self.home, "41", approval)
        self.assert_frozen()
        self.assertFalse(self.live)
        (self.home / "offline").rename(profile)
        with patch.object(target_receipt, "stage", side_effect=ValueError), self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        with tool.state.transaction(self.home) as db:
            self.assertFalse(db.execute("SELECT 1 FROM audit WHERE outcome='terminated'").fetchone())
            self.assertFalse(db.execute("SELECT 1 FROM audit_outbox").fetchone())
        self.confirm.assert_not_called()
        self.clock = 120 * tool.SECOND + 1
        result = tool.operate(self.home, "41", check_closed=True)
        self.assertEqual((result["status"], result["observed"], result["timing"]), ("closed", 121, "late"))
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_expired_review_cannot_confirm_or_bypass_the_session_checker(self):
        def delayed(*args):
            self.clock = self.intent["expires"] * tool.SECOND
            return self.reply(*args)

        self.confirm.side_effect = delayed
        pending = tool.operate(self.home, "41", self.review())
        self.assertEqual((pending["status"], pending["timing"]), ("stale", "unassessed"))
        with self.assertRaises(ValueError):
            target_receipt.reconcile(self.home, pending["operationIdentity"])
        self.confirm.assert_called_once()
        with tool.state.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT receipt_id FROM audit_outbox").fetchall(), [(None,)])
        self.assert_frozen()

    def test_changed_durable_observation_cannot_be_restaged_or_reconciled(self):
        self.confirm.side_effect = TimeoutError
        pending = tool.operate(self.home, "41", self.review())
        with tool.state.transaction(self.home) as db:
            db.execute("UPDATE audit SET at=at+1 WHERE outcome='terminated'")
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        with tool.state.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT operation_id,receipt_id FROM audit_outbox").fetchall(),
                             [(pending["operationIdentity"], None)])
        self.confirm.assert_called_once()
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_restored_switch_during_network_wait_inhibits_acknowledgment(self):
        def restored(*args):
            with tool.state.transaction(self.home) as db:
                db.execute("INSERT INTO switched VALUES(?,?,?,?)", ("41", "binding", "nonce", 300))
            return self.reply(*args)

        self.confirm.side_effect = restored
        pending = tool.operate(self.home, "41", self.review())
        self.assertEqual(pending["status"], "unconfirmed")
        with tool.state.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT receipt_id FROM audit_outbox").fetchall(), [(None,)])

    def test_absence_and_case_rechecked_after_network_before_acknowledgment(self):
        def reappeared(*args):
            self.live = True
            return self.reply(*args)

        self.confirm.side_effect = reappeared
        pending = tool.operate(self.home, "41", self.review())
        self.assertEqual(pending["status"], "unconfirmed")
        self.live = False

        def changed(*args):
            self.write("termination", dict(self.intent, deadline=150))
            return self.reply(*args)

        self.confirm.side_effect = changed
        self.assertEqual(tool.operate(self.home, "41", check_closed=True), pending)
        with tool.state.transaction(self.home) as db:
            self.assertEqual(db.execute("SELECT receipt_id FROM audit_outbox").fetchall(), [(None,)])
        self.assertEqual(self.commands.count(["terminate-session", "c42"]), 1)

    def test_renewal_never_resends_uncertain_logind_request(self):
        approval = self.review()
        original = tool.loginctl

        def timeout(*args):
            if args[0] == "terminate-session":
                raise subprocess.TimeoutExpired("loginctl", 10)
            return original(*args)

        with patch.object(tool, "loginctl", side_effect=timeout), self.assertRaises(subprocess.TimeoutExpired):
            tool.operate(self.home, "41", approval)
        self.clock = 310 * tool.SECOND
        self.write("termination", dict(self.intent, issued=305, expires=490))
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", self.review())
        with self.assertRaises(ValueError):
            tool.operate(self.home, "41", check_closed=True)
        self.assertTrue(self.live)
        self.assert_frozen()
        self.confirm.assert_not_called()
