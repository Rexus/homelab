"""Host voting, current protection and retained SLA evidence with synthetic inventories."""

from argparse import Namespace
from copy import deepcopy
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import seconds_ago, selection
from test_capacity import encoded, hashed, readback
from test_workload_pool import APP, fixture

import check_capacity as capacity
import check_workload as workload
from quorum import quorum_retained, voting_retained


class Voting(unittest.TestCase):
    def test_strict_majority_and_higher_configured_threshold(self):
        self.assertTrue(quorum_retained(5, 3, 3))
        for values in ((4, 2, 2), (5, 4, 3), (3, 2, 4), (0, 0, 0), (1, True, 1)):
            self.assertFalse(quorum_retained(*values))

    def test_loss_of_voters_is_independent_of_host_population(self):
        hosts = list("abcde")
        voting = dict(cluster=dict(nodes=list("abc"), quorum=2, externalVote=False))
        self.assertTrue(voting_retained(voting, hosts, losses=1))
        self.assertFalse(voting_retained(voting, hosts, losses=2))
        self.assertTrue(voting_retained(voting, hosts, online={"a", "c"}))
        self.assertFalse(voting_retained(voting, hosts, online={"c", "d", "e"}))
        for nodes in (["a", "b", "b"], ["a", "b", "z"], [], "abc"):
            with patch.dict(voting["cluster"], nodes=nodes):
                self.assertFalse(voting_retained(voting, hosts))
        with patch.dict(voting["cluster"], weights=[2, 1, 1]):
            self.assertFalse(voting_retained(voting, hosts))

    def test_witness_is_counted_only_in_its_own_domain_and_never_removes_a_vote(self):
        hosts = list("abcd")
        group = dict(nodes=hosts, externalVote=True, externalVoteQualified=True, quorum=3)
        voting = dict(cluster=group, storage=deepcopy(group))
        self.assertTrue(voting_retained(voting, hosts, losses=2))
        for evidence in (None, {}, {"cluster": True}, {"cluster": False, "storage": True},
                         {"cluster": True, "storage": 1}, {"unknown": True}):
            self.assertFalse(voting_retained(voting, hosts, online={"a", "d"}, external_reachable=evidence))
        witnesses = dict(cluster=True, storage=True)
        self.assertTrue(voting_retained(voting, hosts, online={"a", "d"}, external_reachable=witnesses))
        # A third vote is still required even when only three hosts and no witness are online.
        self.assertTrue(voting_retained(voting, hosts, online={"a", "b", "c"}, external_reachable={}))
        with patch.dict(group, externalVoteQualified=False):
            self.assertFalse(voting_retained(voting, hosts, losses=2))
            self.assertFalse(voting_retained(voting, hosts, online={"a", "d"}, external_reachable=witnesses))


class FirstHostClock(unittest.TestCase):
    def test_deadline_is_inclusive_and_recovery_cannot_erase_a_prior_miss(self):
        plan = selection("hosts")["restorationPlan"]
        plan["sla"]["firstHostDeadlineSeconds"] = 180
        incident = dict(startEventIdentity="fault", scenario="host-loss", affectedService="hosts",
                        startEvent=plan["sla"]["startEvent"], startedAt="2026-01-02T00:00:00Z",
                        observedAt="2026-01-02T00:04:00Z")
        row = dict(startEventIdentity="fault", affectedService="hosts", slaRevision=plan["sla"]["revision"],
                   verified=True, stillOutstanding=False, priorMiss=False, verifiedAt="2026-01-02T00:03:00Z",
                   evidenceRef="sample", probe="first-host-return")
        incident["firstHost"] = row
        self.assertEqual(capacity.first_host_verdict(plan, incident, True), "met")
        self.assertEqual(capacity.first_host_verdict(plan, incident, False), "open")
        with patch.dict(row, verifiedAt="2026-01-02T00:03:00.000001Z"):
            self.assertEqual(capacity.first_host_verdict(plan, incident, True), "missed")
        with patch.dict(row, priorMiss=True):
            self.assertEqual(capacity.first_host_verdict(plan, incident, True), "missed")
        with patch.dict(row, verified=False, stillOutstanding=True, verifiedAt=None):
            self.assertEqual(capacity.first_host_verdict(plan, incident, False), "missed")


class Requalification(unittest.TestCase):
    def file(self, name, data):
        path = self.directory / name
        path.write_bytes(encoded(data))
        return path

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)
        self.baseline, self.pool, self.reviews, _ = fixture(cluster=False)
        self.pool["observedAt"] = seconds_ago(450)
        self.reviews[APP]["plannedAt"] = seconds_ago(400)
        self.receipt = workload.assess_pool(self.pool, self.reviews, self.baseline)
        self.receipt.update(root=APP, poolSHA256=hashed(self.pool))
        self.sample = readback(self.pool, None, age=1)
        self.observed = self.provider(self.sample, 3)

    def provider(self, sample, age):
        observed = {k: deepcopy(self.pool[k]) for k in ("limits", "voting", "storage")}
        guests = [{k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
                  for vm in self.reviews[APP]["workloads"]]
        observed.update(receiptSHA256=hashed(self.receipt), observedAt=seconds_ago(age),
                        appliedAt=seconds_ago(350), guests=guests, inventoryComplete=True)
        sample.update(poolReceiptSHA256=hashed(self.receipt), poolObservationSHA256=hashed(observed))
        return observed

    def check(self, **overrides):
        args = dict(command="observe", selection=self.file("pool", self.pool), receipt=None,
                    observation=self.file("sample", self.sample), max_observation_age=60,
                    pool_receipt=self.file("review", self.receipt),
                    pool_observation=self.file("provider", self.observed),
                    incident=None, service_observation=None, protection_observation=None)
        with patch.object(capacity, "model", return_value=self.baseline):
            return capacity.run(Namespace(**(args | overrides)))

    def test_only_a_fresh_post_apply_match_restores_protection(self):
        current = self.check()
        self.assertTrue(current["accepted"])
        self.assertEqual(current["poolReceiptSHA256"], hashed(self.receipt))
        self.assertEqual(current["poolObservationSHA256"], hashed(self.observed))
        for missing in ("pool_receipt", "pool_observation"):
            result = self.check(**{missing: None})
            self.assertTrue(result["serviceQualified"])
            self.assertFalse(result["protectionQualified"])
        for key in ("poolReceiptSHA256", "poolObservationSHA256"):
            with patch.dict(self.sample, {key: "0" * 64}):
                self.assertFalse(self.check()["protectionQualified"])
        for key in ("poolSHA256", "modelSourcesSHA256", "topologySHA256"):
            with patch.dict(self.receipt, {key: "0" * 64}):
                self.observed = self.provider(self.sample, 3)
                self.assertFalse(self.check()["protectionQualified"])
        for age in (90, 0):
            self.observed = self.provider(self.sample, age)
            self.assertFalse(self.check()["protectionQualified"])
        self.observed = self.provider(self.sample, 3)
        self.observed["guests"][0]["node"] = "pve05"
        self.sample["poolObservationSHA256"] = hashed(self.observed)
        self.assertFalse(self.check()["protectionQualified"])

    def test_external_vote_must_be_reachable_for_the_claimed_outage_budget_in_both_samples(self):
        # Four in-pool votes plus the selected witness can preserve three votes through two losses.
        self.pool["voting"]["cluster"].update(nodes=["pve01", "pve02", "pve03", "pve04"],
                                               externalVote=True, externalVoteQualified=True)
        self.receipt = workload.assess_pool(self.pool, self.reviews, self.baseline)
        self.receipt.update(root=APP, poolSHA256=hashed(self.pool))
        self.sample.update(bindingSHA256=hashed(self.pool), externalVotes={"cluster": True})
        self.observed = self.provider(self.sample, 3)
        self.assertFalse(self.check()["protectionQualified"])
        self.observed["externalVotes"] = {"cluster": True}
        self.sample.update(poolObservationSHA256=hashed(self.observed))
        self.assertTrue(self.check()["protectionQualified"])
        self.sample["externalVotes"]["cluster"] = False
        current = self.check()
        self.assertTrue(current["serviceQualified"])
        self.assertFalse(current["protectionQualified"])

    def test_host_survival_and_external_evidence_are_domain_specific(self):
        votes = self.pool["voting"]["cluster"]
        votes.update(nodes=["pve01", "pve02", "pve03", "pve04"], quorum=3,
                     externalVote=True, externalVoteQualified=True)
        self.sample.update(bindingSHA256=hashed(self.pool))
        for row in self.sample["hosts"][:2]:
            row.update(online=False)
        self.assertFalse(self.check()["serviceQualified"])
        self.sample.update(externalVotes={"cluster": True})
        result = self.check()
        self.assertTrue(result["serviceQualified"])
        self.assertEqual(result["protectionState"], "degraded")

    def test_original_host_only_selection_still_uses_its_own_contract(self):
        self.pool = selection("hosts")
        self.sample = readback(self.pool, None)
        self.assertTrue(self.check(pool_receipt=None, pool_observation=None)["accepted"])
        plan = self.pool["restorationPlan"]
        scope = dict(startEventIdentity="fault-1", affectedService="hosts")
        incident = dict(scope, scenario="host-loss", startEvent=plan["sla"]["startEvent"],
                        startedAt=seconds_ago(10), observedAt=self.sample["observedAt"])
        for kind in ("service", "protection"):
            incident[kind] = dict(scope, slaRevision=plan["sla"]["revision"], verified=True,
                                  stillOutstanding=False, priorMiss=False, verifiedAt=self.sample["observedAt"],
                                  evidenceRef=hashed(self.sample), probe=plan[kind + "Probe"])

        def assess():
            return self.check(pool_receipt=None, pool_observation=None, incident=self.file("incident", incident))

        self.assertTrue(assess()["accepted"])
        incident.update(maintenanceTarget=self.pool["hosts"][0]["nodeName"])
        self.assertEqual(assess()["sla"]["verdict"], "open")
        incident["service"].update(priorMiss=True)
        self.assertEqual(assess()["sla"]["verdict"], "missed")

    def test_explicit_placement_hold_withholds_full_protection_even_while_online(self):
        for value in (False, None, 1):
            with self.subTest(value=value), patch.dict(self.sample["hosts"][0], releasedForPlacement=value):
                result = self.check()
                self.assertTrue(result["serviceQualified"])
                self.assertFalse(result["protectionQualified"])
                self.assertFalse(result["accepted"])
        self.sample["hosts"][0].update(releasedForPlacement=True)
        self.assertTrue(self.check()["accepted"])

    def test_interruption_excludes_the_target_from_first_return_and_quorum(self):
        sample = self.sample
        incident = dict(maintenanceTarget="pve04", failedHosts=["pve01"], firstHost=dict(nodeName="pve01"))
        sample["hosts"][0].update(releasedForPlacement=True)
        sample["hosts"][3].update(releasedForPlacement=False)

        def returned():
            return capacity.first_host_returned(sample, self.pool, incident)

        self.assertTrue(returned())
        with patch.dict(self.pool["topology"], profile="ha"):
            self.assertFalse(returned())
        for failed in ([], ["pve01", "pve04"], ["pve01", "pve01"], ["pve01", "unknown"]):
            with self.subTest(failed=failed), patch.dict(incident, failedHosts=failed):
                self.assertFalse(returned())
        # Five votes require three. A still-online maintenance target cannot supply the third.
        for row in sample["hosts"][1:3]:
            row.update(online=False)
        self.assertFalse(returned())
        sample["hosts"][1].update(online=True)
        self.assertTrue(returned())

    def test_incident_uses_three_distinct_first_observations(self):
        service = readback(self.pool, None, age=195)
        service["hosts"][0].update(online=False)
        first = readback(self.pool, None, age=150)
        first["hosts"][0].update(releasedForPlacement=True)
        first.update(affectedServicesVerified=False, capacityVerified=False)
        protection = readback(self.pool, None, age=80)
        provider = self.provider(protection, 81)
        plan = self.pool["restorationPlan"]
        scope = dict(startEventIdentity="fault-1", affectedService="hosts")
        incident = dict(scope, scenario="host-loss", startEvent=plan["sla"]["startEvent"],
                        startedAt=seconds_ago(200), observedAt=self.sample["observedAt"], failedHosts=["pve01"])

        def assess(historical=True):
            for kind, sample in (("service", service), ("firstHost", first), ("protection", protection)):
                probe = "first-host-return" if kind == "firstHost" else plan[kind + "Probe"]
                incident[kind] = dict(scope, slaRevision=plan["sla"]["revision"], verified=True,
                                      stillOutstanding=False, priorMiss=False, verifiedAt=sample["observedAt"],
                                      evidenceRef=hashed(sample), probe=probe)
            incident["firstHost"]["nodeName"] = "pve01"
            return self.check(incident=self.file("incident", incident),
                              service_observation=self.file("service", service),
                              first_host_observation=self.file("first", first),
                              protection_observation=self.file("protection", protection),
                              protection_pool_receipt=self.file("first-review", self.receipt) if historical else None,
                              protection_pool_observation=self.file("first-provider", provider) if historical else None)

        self.assertEqual(assess()["sla"]["verdict"], "met")
        for target in ("pve04", "pve01", "unknown", "", None):
            with self.subTest(target=target), patch.dict(incident, maintenanceTarget=target):
                result = assess()
                self.assertEqual(result["sla"]["firstHostVerdict"], "open")
                self.assertEqual(result["sla"]["serviceVerdict"], "met")
                self.assertEqual(result["sla"]["protectionVerdict"], "met")
                self.assertFalse(result["accepted"])
        with patch.dict(incident, maintenanceTarget="pve04"):
            with patch.dict(first["hosts"][3], online=False, releasedForPlacement=False):
                self.assertTrue(assess()["accepted"])
            with patch.dict(first["hosts"][3], online=False, releasedForPlacement=True):
                self.assertFalse(assess()["accepted"])
            with patch.dict(first, observedAt=seconds_ago(10)):
                self.assertEqual(assess()["sla"]["verdict"], "missed")
        result = assess(historical=False)
        self.assertTrue(result["protectionQualified"])
        self.assertEqual(result["sla"]["serviceVerdict"], "met")
        self.assertEqual(result["sla"]["firstHostVerdict"], "met")
        self.assertEqual(result["sla"]["protectionVerdict"], "open")
        for field in ("releasedForPlacement", "online", "caughtUp"):
            with patch.dict(first["hosts"][0], {field: False}):
                result = assess()
                self.assertEqual(result["sla"]["firstHostVerdict"], "open")
                self.assertEqual(result["sla"]["protectionVerdict"], "met")
                self.assertFalse(result["accepted"])
        with patch.dict(incident, failedHosts=["pve04"]):
            self.assertEqual(assess()["sla"]["firstHostVerdict"], "open")
        with patch.dict(first, observedAt=seconds_ago(10)):
            result = assess()
            self.assertEqual(result["sla"]["firstHostVerdict"], "missed")
            self.assertEqual(result["sla"]["verdict"], "missed")
        with patch.dict(first, observedAt=seconds_ago(65)):
            self.assertEqual(assess()["sla"]["verdict"], "open")
