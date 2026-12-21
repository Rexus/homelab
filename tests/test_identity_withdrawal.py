"""Synthetic owner records for HL-VC-IDENTITY-WITHDRAWAL. No live access required."""

from copy import deepcopy
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "shared/scripts"))
import check_identity_withdrawal as check


def records(now, reason="keyLoss"):
    """Different owners, two clocks, one credential and one retained session."""
    def at(offset):
        return (now + timedelta(seconds=offset)).isoformat()

    plan = dict(case="synthetic", subject="person-1", permission="target-1", approved=True,
                inventoryRef="roster-1", reason=reason, decisionAt=at(-30), maxAgeSeconds=60,
                paths={}, excluded={}, restorations={})
    evidence = dict(case=plan["case"], subject=plan["subject"], permission=plan["permission"],
                    paths={}, restorations={}, controls=dict(
                        observedAt=at(0), evidenceRef="control-1", unrelatedAccessVerified=True,
                        selectedAccessPreserved=reason != "departure", allPersonalAccessRemoved=reason == "departure"))
    for domain, limit, keys, sessions in (("local", 10, ["registration"], []),
                                         ("listener", 20, ["serial"], ["login-1"])):
        window = dict(domain=domain, owner=domain+"-owner", authority=domain+"-host",
                      revision="test-1", approved=True, limitSeconds=limit, priorMiss=False,
                      credentials=keys, sessions=sessions)
        plan["paths"][domain] = window
        evidence["paths"][domain] = dict(
            owner=window["owner"], revision=window["revision"], authority=window["authority"],
            evidenceRef=domain+"-report", observedAt=at(0), verifiedAt=at(-30+limit),
            stillOutstanding=False, grantRemoved=True, freshDenied=True,
            credentialsDenied=dict.fromkeys(keys, True), sessionsClosed=dict.fromkeys(sessions, True))
    plan["excluded"] = {domain: "isolated fixture without "+domain
                        for domain in sorted(check.DOMAINS - set(plan["paths"]))}
    if reason in check.LOSSES:
        policy = dict(approvedPlanAndSla=True, scenario=reason, affectedService="login",
                      responsibleOwner="iam", procedure="restore-test", serviceProbe="new-login",
                      protectionProbe="all-bindings", startEventIdentity="event-1", startedAt=at(-40),
                      sla=dict(revision="test-2", startEvent="loss", serviceDeadlineSeconds=15,
                               protectionDeadlineSeconds=40))
        plan["restorations"]["login"] = policy
        checks = dict(independentlyAuthorized=True, oldAccessDenied=True)
        if reason == "authorityLoss":
            checks.update(federationUnavailable=True, originalAuthority=True, independentCredential=True,
                          directAccess=True, normalEndpointAccess=True, federationRestored=True,
                          protectionRestored=True)
        else:
            checks.update(replacementVerified=True, currentSpareSeparatelyEnrolled=True,
                          spareIndependentlyHeld=True)
        incident = dict(scenario=reason, affectedService="login", startEvent="loss",
                        startEventIdentity="event-1", startedAt=at(-40), observedAt=at(0), checks=checks)
        for key, offset in (("service", -25), ("protection", 0)):
            incident[key] = dict(startEventIdentity="event-1", affectedService="login", slaRevision="test-2",
                                 probe=policy[key+"Probe"], evidenceRef=key+"-report", priorMiss=False,
                                 verified=True, stillOutstanding=False, verifiedAt=at(offset))
        evidence["restorations"]["login"] = incident
    return plan, evidence


def bind(plan, evidence):
    data = json.dumps(plan, indent=2).encode()
    evidence["planSha256"] = hashlib.sha256(data).hexdigest()
    return data


class Withdrawal(unittest.TestCase):
    def setUp(self):
        self.now = datetime.now(timezone.utc)
        self.plan, self.evidence = records(self.now)
        self.host = self.evidence["paths"]["listener"]
        self.recovery = self.evidence["restorations"]["login"]

    def assess(self):
        return check.assess(bind(self.plan, self.evidence), self.evidence, now=self.now)

    def test_owner_windows_inclusive_and_loss_clock_independent(self):
        for reason in check.REASONS:
            with self.subTest(reason=reason):
                self.plan, self.evidence = records(self.now, reason)
                result = self.assess()
                self.assertEqual(result["verdict"], "met")
                self.assertTrue(result["observedClosed"])
                self.assertFalse(result["escalate"])

    def test_late_termination_preserves_miss_after_protection_returns(self):
        self.host["verifiedAt"] = (self.now-timedelta(seconds=9, microseconds=999999)).isoformat()
        result = self.assess()
        self.assertTrue(result["observedClosed"])
        self.assertEqual(result["withdrawalVerdict"], "missed")
        self.assertEqual(result["restorations"]["login"]["verdict"], "met")
        self.assertEqual(result["verdict"], "missed")

    def test_immediate_window_and_earliest_confirmed_denial(self):
        self.plan["paths"]["listener"]["limitSeconds"] = 0
        self.host["verifiedAt"] = self.plan["decisionAt"]
        self.assertEqual(self.assess()["verdict"], "met")
        self.host["verifiedAt"] = (self.now-timedelta(seconds=29, microseconds=999999)).isoformat()
        self.assertEqual(self.assess()["verdict"], "missed")

    def test_repeated_owner_does_not_cover_a_missing_target(self):
        self.plan["paths"]["other"] = dict(self.plan["paths"]["listener"], authority="another-host")
        self.evidence["paths"]["other"] = deepcopy(self.host)
        self.assertEqual(self.assess()["verdict"], "open")
        self.evidence["paths"]["other"]["authority"] = "another-host"
        self.assertEqual(self.assess()["verdict"], "met")
        self.evidence["paths"]["unexpected"] = self.evidence["paths"].pop("other")
        self.assertEqual(self.assess()["verdict"], "open")

    def test_unobserved_is_open_and_confirmed_outstanding_is_missed(self):
        self.host["verifiedAt"] = None
        self.host["sessionsClosed"]["login-1"] = False
        self.assertEqual(self.assess()["verdict"], "open")
        self.host["stillOutstanding"] = True
        result = self.assess()
        self.assertEqual(result["verdict"], "missed")
        self.assertFalse(result["observedClosed"])
        self.assertEqual(result["restorations"]["login"]["serviceVerdict"], "met")
        self.assertEqual(result["restorations"]["login"]["protectionVerdict"], "open")
        del self.evidence["paths"]["local"]
        self.assertEqual(self.assess()["verdict"], "missed")

    def test_history_cannot_be_erased_by_a_later_pass_or_missing_row(self):
        self.plan["paths"]["listener"]["priorMiss"] = True
        self.assertEqual(self.assess()["verdict"], "missed")
        del self.evidence["paths"]["listener"]
        self.assertEqual(self.assess()["verdict"], "missed")

    def test_ownership_inventory_and_time(self):
        for key, value in (("owner", "other"), ("revision", "other"), ("authority", "other"),
                           ("freshDenied", 1), ("grantRemoved", False), ("evidenceRef", ""),
                           ("observedAt", (self.now+timedelta(seconds=1)).isoformat()),
                           ("verifiedAt", "2020-01-01"), ("sessionsClosed", {}),
                           ("sessionsClosed", {"wrong": True}), ("credentialsDenied", {"serial": 1}),
                           ("credentialsDenied", {"serial": True, "unknown": True})):
            with self.subTest(key=key):
                original = self.host[key]
                self.host[key] = value
                self.assertEqual(self.assess()["verdict"], "open")
                self.host[key] = original
        self.now += timedelta(seconds=61)
        self.assertEqual(self.assess()["verdict"], "open")

    def test_selective_withdrawal_and_departure_are_distinct(self):
        for reason, control in (("grantWithdrawal", "selectedAccessPreserved"),
                                ("departure", "allPersonalAccessRemoved"), ("keyLoss", "unrelatedAccessVerified")):
            self.plan, self.evidence = records(self.now, reason)
            self.evidence["controls"][control] = False
            self.assertEqual(self.assess()["withdrawalVerdict"], "open")

    def test_independent_authority_and_spare_checks(self):
        for reason, key in (("authorityLoss", "directAccess"), ("authorityLoss", "originalAuthority"),
                            ("deviceLoss", "independentlyAuthorized"), ("keyLoss", "spareIndependentlyHeld")):
            self.plan, self.evidence = records(self.now, reason)
            self.evidence["restorations"]["login"]["checks"][key] = False
            result = self.assess()
            self.assertEqual(result["withdrawalVerdict"], "met")
            self.assertEqual(result["verdict"], "open")

    def test_loss_needs_a_named_credential_and_the_matching_scenario(self):
        self.plan["restorations"]["login"]["scenario"] = self.recovery["scenario"] = "authorityLoss"
        self.assertEqual(self.assess()["verdict"], "open")
        for window in self.plan["paths"].values():
            window["credentials"] = []
        with self.assertRaises(ValueError):
            self.assess()

    def test_departure_requires_consistent_final_control_and_boolean_history(self):
        self.plan, self.evidence = records(self.now, "departure")
        controls = self.evidence["controls"]
        controls["selectedAccessPreserved"] = True
        self.assertEqual(self.assess()["verdict"], "open")
        controls["selectedAccessPreserved"] = False
        controls["observedAt"] = self.plan["decisionAt"]
        self.assertEqual(self.assess()["verdict"], "open")
        controls["observedAt"] = self.now.isoformat()
        self.evidence["paths"]["listener"]["priorMiss"] = 1
        self.assertEqual(self.assess()["verdict"], "open")

    def test_no_protection_before_last_confirmation(self):
        self.recovery["protection"]["verifiedAt"] = self.recovery["service"]["verifiedAt"]
        self.assertEqual(self.assess()["verdict"], "open")
        self.recovery["service"]["priorMiss"] = True
        self.assertEqual(self.assess()["verdict"], "missed")

    def test_missing_recovery_plan_does_not_hide_late_withdrawal(self):
        self.plan["restorations"] = {}
        self.assertEqual(self.assess()["verdict"], "open")
        self.host["verifiedAt"] = self.host["observedAt"]
        result = self.assess()
        self.assertEqual(result["withdrawalVerdict"], "missed")
        self.assertEqual(result["verdict"], "missed")

    def test_wrong_service_probe_cannot_support_protection(self):
        self.recovery["service"]["probe"] = "different"
        self.assertEqual(self.assess()["restorations"]["login"]["protectionVerdict"], "open")

    def test_recovery_scope_missing_changed_or_extra(self):
        self.recovery["startedAt"] = self.plan["decisionAt"]
        self.assertEqual(self.assess()["verdict"], "open")
        self.recovery["startedAt"] = self.plan["restorations"]["login"]["startedAt"]
        self.evidence["restorations"]["another"] = self.recovery
        self.assertEqual(self.assess()["verdict"], "open")
        self.evidence["restorations"] = {}
        self.assertEqual(self.assess()["verdict"], "open")

    def test_each_service_has_its_own_sla_and_verdict(self):
        policy = deepcopy(self.plan["restorations"]["login"])
        policy["affectedService"] = "broker"
        policy["sla"]["protectionDeadlineSeconds"] = 39
        self.plan["restorations"]["broker"] = policy
        self.assertEqual(self.assess()["verdict"], "open")
        other = deepcopy(self.recovery)
        for row in (other, other["service"], other["protection"]):
            row["affectedService"] = "broker"
        self.evidence["restorations"]["broker"] = other
        result = self.assess()
        self.assertEqual(result["restorations"]["broker"]["protectionVerdict"], "missed")
        self.assertEqual(result["restorations"]["login"]["protectionVerdict"], "met")
        self.assertEqual(result["verdict"], "missed")

    def test_changed_plan_or_wrong_person_never_meets(self):
        data = bind(self.plan, self.evidence)
        self.assertEqual(check.assess(data+b"\n", self.evidence)["verdict"], "open")
        self.evidence["subject"] = "another"
        self.assertEqual(self.assess()["verdict"], "open")

    def test_no_implicit_scope_or_default_limit(self):
        for key, value in (("approved", False), ("paths", {}),
                           ("excluded", {}), ("maxAgeSeconds", False)):
            original = self.plan[key]
            self.plan[key] = value
            with self.assertRaises(ValueError):
                self.assess()
            self.plan[key] = original
        self.plan["paths"]["listener"]["limitSeconds"] = -1
        with self.assertRaises(ValueError):
            self.assess()

    def test_private_cli_rejects_duplicate_fields(self):
        with tempfile.TemporaryDirectory() as work:
            policy, report = Path(work)/"plan", Path(work)/"report"
            policy.write_bytes(bind(self.plan, self.evidence))
            for data, code in ((json.dumps(self.evidence), 0), ('{"ok":1,"ok":2}', 1)):
                report.write_text(data)
                result = subprocess.run([sys.executable, "-ISB", check.__file__, "--plan", policy,
                                         "--evidence", report], capture_output=True, text=True, timeout=15)
                self.assertEqual(result.returncode, code, result.stderr)
                self.assertEqual(json.loads(result.stdout)["escalate"], bool(code))
                self.assertNotIn("person-1", result.stdout)

    @unittest.skipUnless(shutil.which("ansible-playbook"), "Requires Ansible")
    def test_controller_role_is_local_and_never_acts(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            policy, report = root/"plan", root/"report"
            policy.write_bytes(bind(self.plan, self.evidence))
            play = root/"review.yml"
            play.write_text(json.dumps([dict(hosts="localhost", connection="local", gather_facts=False,
                vars=dict(identity_withdrawal_plan=str(policy), identity_withdrawal_evidence=str(report),
                          identity_withdrawal_checker=check.__file__,
                          ansible_python_interpreter="{{ ansible_playbook_python }}"),
                roles=["identity_withdrawal"])]))
            env = dict(os.environ, ANSIBLE_ROLES_PATH=str(ROOT/"tier-0/ansible/roles"))
            for ok in (True, False):
                self.host["freshDenied"] = ok
                report.write_text(json.dumps(self.evidence))
                result = subprocess.run(["ansible-playbook", "-i", "localhost,", play], cwd=work, env=env,
                                        text=True, capture_output=True, timeout=75)
                self.assertEqual(result.returncode == 0, ok, result.stdout+result.stderr)
                self.assertIn("changed=0", result.stdout)
                self.assertNotIn("person-1", result.stdout+result.stderr)


if __name__ == "__main__":
    if sys.argv[1:] == ["--example"]:
        policy, findings = records(datetime.now(timezone.utc))
        bind(policy, findings)
        print(json.dumps({"plan": policy, "evidence": findings}, indent=2))
    else:
        unittest.main()
