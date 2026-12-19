"""Synthetic host incidents with an independently observed management interval."""

from copy import deepcopy
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import seconds_ago
from test_capacity import hashed, readback
from test_protected_topology import candidate
from test_workload_pool import APP
import check_workload as workload
import test_requalification


class ManagerRecovery(unittest.TestCase):
    file = test_requalification.Requalification.file
    check = test_requalification.Requalification.check

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.directory = Path(work.name)
        self.baseline, self.pool, self.reviews = candidate(5, 4, manager_count=3, rebuild_while_down=False)
        self.pool["observedAt"] = seconds_ago(450)
        self.reviews[APP]["plannedAt"] = seconds_ago(400)
        self.receipt = workload.assess_pool(self.pool, self.reviews, self.baseline)
        self.receipt.update(root=APP, poolSHA256=hashed(self.pool))
        self.sample = readback(self.pool, None, age=1)
        self.observed = test_requalification.Requalification.provider(self, self.sample, 3)
        self.observed.update(cephManagers=self.pool["cephManagers"], cephManagement={
            "ceph": dict(activeHost="pve03", standbyHosts=["pve01", "pve02"], available=True, probePassed=True)})
        self.sample["poolObservationSHA256"] = hashed(self.observed)

        self.service = readback(self.pool, None, age=195)
        for row in self.service["hosts"][:2]:
            row["online"] = False
        self.first = readback(self.pool, None, age=150)
        self.first["poolReceiptSHA256"] = hashed(self.receipt)
        self.first["hosts"][0]["releasedForPlacement"] = False
        self.first["hosts"][1]["releasedForPlacement"] = True
        self.rebuild = dict(survivingHosts=sorted(self.pool["limits"].keys() - {"pve01"}),
                            rebuildLogicalGiB=1440, headroomVerified=True)
        self.first["cephRebuild"] = {"vm-data": self.rebuild}

        plan = self.pool["restorationPlan"]
        event = dict(startEventIdentity="fault-1", affectedService="hosts")
        self.incident = dict(event, scenario="host-loss", startEvent=plan["sla"]["startEvent"],
                             startedAt=seconds_ago(200), observedAt=self.sample["observedAt"],
                             maintenanceTarget="pve01", failedHosts=["pve02"])
        self.reading = dict(activeHost="pve03", available=True, probePassed=True, uninterrupted=True,
                            missedSamples=0, since=self.incident["startedAt"], through=self.incident["observedAt"])
        self.management = dict(deepcopy(self.sample), cephManagement={"ceph": self.reading})
        for kind, probe, instant in (
            ("service", plan["serviceProbe"], self.service["observedAt"]),
            ("firstHost", "first-host-return", self.first["observedAt"]),
            ("protection", plan["protectionProbe"], self.sample["observedAt"]),
            ("management", "ceph-management-continuity", self.incident["startedAt"]),
        ):
            self.incident[kind] = dict(event, slaRevision=plan["sla"]["revision"], probe=probe,
                                       verifiedAt=instant, priorMiss=False, verified=True, stillOutstanding=False)
        self.incident["firstHost"]["nodeName"] = "pve02"
        self.incident["management"]["continuous"] = True

    def assess(self, *, separate=True, **overrides):
        for kind, sample in (("service", self.service), ("firstHost", self.first), ("protection", self.sample),
                             ("management", self.management if separate else self.sample)):
            if kind in self.incident:
                self.incident[kind]["evidenceRef"] = hashed(sample)
        args = dict(incident=self.file("incident", self.incident), service_observation=self.file("service", self.service),
                    first_host_observation=self.file("first", self.first),
                    management_observation=self.file("interval", self.management) if separate else None)
        return self.check(**(args | overrides))

    def test_continuity_needs_the_entire_interval_even_after_full_protection_returns(self):
        self.assertTrue(self.assess()["accepted"])
        self.assertEqual(self.assess(separate=False)["sla"]["managementVerdict"], "open")
        self.sample["cephManagement"] = self.management["cephManagement"]
        self.assertTrue(self.assess(separate=False)["accepted"])
        for changes in (dict(missedSamples=1), dict(missedSamples=False), dict(uninterrupted=None),
                        dict(since=self.first["observedAt"]), dict(through=self.first["observedAt"]),
                        dict(activeHost="pve01"), dict(activeHost="pve02"), dict(activeHost="pve04")):
            with self.subTest(changes=changes), patch.dict(self.reading, changes):
                result = self.assess()
                self.assertEqual(result["sla"]["managementVerdict"], "open")
                self.assertEqual(result["sla"]["verdict"], "open")
                self.assertEqual(result["sla"]["protectionVerdict"], "met")
                self.assertTrue(result["serviceQualified"])
                self.assertFalse(result["accepted"])

    def test_scoped_break_and_prior_miss_survive_recovery(self):
        for key in ("available", "probePassed", "uninterrupted"):
            with self.subTest(key=key), patch.dict(self.reading, {key: False}):
                result = self.assess()
                self.assertEqual(result["sla"]["managementVerdict"], "missed")
                self.assertEqual(result["sla"]["verdict"], "missed")
                self.assertEqual(result["sla"]["firstHostVerdict"], "met")
                self.assertEqual(result["sla"]["serviceVerdict"], "met")
                self.assertFalse(result["accepted"])
        for changes in (dict(priorMiss=True), dict(continuous=False), dict(verifiedAt=self.first["observedAt"])):
            with self.subTest(changes=changes), patch.dict(self.incident["management"], changes):
                self.assertEqual(self.assess()["sla"]["verdict"], "missed")
        self.incident["service"]["priorMiss"] = True
        del self.incident["management"]
        self.assertEqual(self.assess()["sla"]["verdict"], "missed")

    def test_foreign_or_unbound_management_record_cannot_qualify(self):
        for changes in (dict(startEventIdentity="other"), dict(bindingSHA256="0" * 64),
                        dict(observedAt=self.first["observedAt"]), dict(cephManagement={}),
                        dict(cephManagement={"other": self.reading})):
            with self.subTest(changes=changes), patch.dict(self.management, changes):
                self.assertEqual(self.assess()["sla"]["managementVerdict"], "open")
        for changes in (dict(probe="other"), dict(slaRevision="other"), dict(continuous=None)):
            with self.subTest(changes=changes), patch.dict(self.incident["management"], changes):
                self.assertEqual(self.assess()["sla"]["managementVerdict"], "open")
        other = self.file("unbound", dict(self.management, extra=True))
        self.assertEqual(self.assess(management_observation=other)["sla"]["managementVerdict"], "open")
        with patch.dict(self.management["hosts"][2], online=False):
            self.assertEqual(self.assess()["sla"]["managementVerdict"], "open")

    def test_rebuild_space_must_be_observed_when_the_failed_host_returns(self):
        for changes in (dict(survivingHosts=sorted(self.pool["limits"])), dict(rebuildLogicalGiB=857),
                        dict(headroomVerified=False), dict(rebuildLogicalGiB=True)):
            with self.subTest(changes=changes), patch.dict(self.rebuild, changes):
                result = self.assess()
                self.assertEqual(result["sla"]["firstHostVerdict"], "open")
                self.assertEqual(result["sla"]["managementVerdict"], "met")
                self.assertEqual(result["sla"]["protectionVerdict"], "met")
                self.assertFalse(result["accepted"])
        for changes in (dict(cephRebuild={}), dict(poolReceiptSHA256="0" * 64)):
            with self.subTest(changes=changes), patch.dict(self.first, changes):
                self.assertFalse(self.assess()["accepted"])
        without = self.assess(pool_receipt=None)
        self.assertEqual(without["sla"]["firstHostVerdict"], "open")

    def test_first_return_reconstructs_demand_at_the_sample_time(self):
        self.receipt["sizing"]["ceph"]["vm-data"]["requiredGiB"] = 0
        self.first["poolReceiptSHA256"] = hashed(self.receipt)
        self.rebuild["rebuildLogicalGiB"] = 0
        self.assertEqual(self.assess()["sla"]["firstHostVerdict"], "open")

        self.reviews[APP]["plannedAt"] = seconds_ago(100)
        self.receipt = workload.assess_pool(self.pool, self.reviews, self.baseline)
        self.receipt.update(root=APP, poolSHA256=hashed(self.pool))
        self.first["poolReceiptSHA256"] = hashed(self.receipt)
        self.rebuild["rebuildLogicalGiB"] = 1440
        self.assertEqual(self.assess()["sla"]["firstHostVerdict"], "open")

    def test_incomplete_coverage_cannot_erase_a_scoped_break(self):
        self.management["cephManagement"]["other"] = {}
        self.assertEqual(self.assess()["sla"]["managementVerdict"], "open")
        self.reading["uninterrupted"] = False
        self.assertEqual(self.assess()["sla"]["managementVerdict"], "missed")

    def test_ordinary_failure_needs_the_same_continuity(self):
        del self.incident["maintenanceTarget"]
        self.service["hosts"][0]["online"] = True
        self.first["hosts"][0]["releasedForPlacement"] = True
        self.rebuild["survivingHosts"] = sorted(self.pool["limits"])
        self.assertTrue(self.assess()["accepted"])
        del self.incident["management"]
        self.assertFalse(self.assess()["accepted"])

    def test_interval_cannot_replace_fresh_active_and_standby_evidence(self):
        self.observed["cephManagement"]["ceph"]["standbyHosts"] = ["pve01"]
        self.sample["poolObservationSHA256"] = hashed(self.observed)
        result = self.assess()
        self.assertEqual(result["sla"]["managementVerdict"], "met")
        self.assertEqual(result["sla"]["protectionVerdict"], "open")
        self.assertTrue(result["serviceQualified"])
        self.assertFalse(result["protectionQualified"])
        self.assertFalse(result["accepted"])
