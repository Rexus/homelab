"""Synthetic plan, provider inventory, loss and requalification for the three platform examples."""

from argparse import Namespace
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import selection, plan_for, seconds_ago

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import check_capacity as gate


def encoded(record):
    return json.dumps(record).encode()


def hashed(record):
    return sha256(encoded(record)).hexdigest()


def readback(selected, report, *, age=5):
    sample = dict(observedAt=seconds_ago(age), bindingSHA256=hashed(selected),
                  inventoryComplete=True, hosts=deepcopy(selected["hosts"]), startEventIdentity="fault-1")
    if not report:
        for host in sample["hosts"]:
            host.update(online=True, caughtUp=True)
        return dict(sample, quorate=True, writerSafe=True, storageAvailable=True, networkAvailable=True,
                    affectedServicesVerified=True, fencingConfirmed=True, placementVerified=True,
                    storageHealthy=True, capacityVerified=True)
    guests = [dict(vm, type="qemu", template=False, status="running", vipOwner=i == 0,
                   policyChecked=True, independentDisk=True, networkVerified=True, storageHealthy=True,
                   takeoverReady=True) for i, vm in enumerate(report["members"])]
    sample.update(proxmox=guests, hosts=sample["hosts"][:len(guests)], planSHA256=report["planSHA256"],
                  recoveryInputsVerified=True)
    if selected["setup"] == "intake":
        return dict(sample, workspaceMounted=True, authorizedWriter=True, freshPublication=True,
                    readerVerified=True, invalidRefused=True, independentRecovery=True)
    sample.update(sameVip=True, coldRetrieval=True, denial=True, noBypass=True)
    if selected["claim"] == "redundant":
        resources = [dict(sid="vm:" + str(g["vmid"]), node=g["node"], state="started", status="started")
                     for g in guests]
        rule = dict(rule=selected["rule"], type="resource-affinity", affinity="negative", disable=False,
                    effective=True, resources=[r["sid"] for r in resources])
        sample["ha"] = dict(observedAt=sample["observedAt"], quorate=True, crm="active", fencing="armed",
                            resources=resources, rules=[rule])
    return sample


class Capacity(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.baseline = gate.model()

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.select("cache")

    def select(self, setup, selected=None):
        self.selected = selected or selection(setup)
        self.file("selection", self.selected)
        self.report = None
        if setup != "hosts":
            plan = plan_for(self.selected)
            self.report = dict(self.review(plan), appliedAt=seconds_ago(500))
            self.file("receipt", self.report)
        self.sample = readback(self.selected, self.report)

    def file(self, filename, data):
        path = self.root / filename
        path.write_bytes(encoded(data))
        return path

    def review(self, plan):
        gate.check_selection(self.selected, self.baseline)
        return gate.receipt(self.selected, gate.guest_plan(plan, self.selected), plan["timestamp"],
                            "d" * 64, hashed(self.selected))

    def observe(self, incident=None, service=None, protection=None):
        args = dict(command="observe", selection=self.root / "selection",
                    receipt=self.root / "receipt" if self.report else None, max_observation_age=60,
                    observation=self.file("now", self.sample),
                    incident=incident and self.file("incident", incident),
                    service_observation=service and self.file("service", service),
                    protection_observation=protection and self.file("protection", protection))
        with patch.object(gate, "model", return_value=self.baseline):
            return gate.run(Namespace(**args))

    def test_selected_pair_standalone_and_expansion_use_the_same_gate(self):
        self.assertTrue(self.observe()["accepted"])
        group = self.report["proxmox_ha_protection"][self.selected["rule"]]
        self.assertEqual(group["members"], self.selected["members"])
        self.assertEqual(len(group["hosts"]), 3)
        expanded = selection()
        expanded["members"]["cache-3"] = 2413
        expanded["memberProfiles"]["cache-3"] = "linux"
        self.select("cache", expanded)
        self.assertEqual(self.observe()["remaining"], 3)
        self.assertTrue(self.observe()["accepted"])
        single = selection()
        single["members"].pop("cache-2")
        single["memberProfiles"].pop("cache-2")
        single.pop("rule")
        single.update(claim="standalone")
        self.select("cache", single)
        self.assertEqual(self.report["proxmox_ha_protection"], {})
        self.assertTrue(self.observe()["accepted"])
        self.sample["proxmox"].clear()
        self.assertFalse(self.observe()["serviceQualified"])

    def test_selection_rejects_weakened_or_unapproved_claims(self):
        for obj, change in (
                (self.selected, {"members": {"cache-1": 2411}}),
                (self.selected, {"claim": "standalone"}),
                (self.selected, {"rule": "unsupported:rule"}),
                (self.selected, {"members": {"cache-1": 10, "cache-2": 2412}}),
                (self.selected, {"members": {"cache-1": 2411, "cache-2": 2411}}),
                (self.selected, {"modelSourcesSHA256": "f" * 64}),
                (self.selected["hosts"][1], {"physicalHostId": "ASSET-a"}),
                (self.selected["restorationPlan"], {"scenario": "host-loss"}),
                (self.selected["restorationPlan"], {"responsibleOwner": ""}),
                (self.selected["restorationPlan"]["sla"], {"serviceDeadlineSeconds": False})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(gate.Rejected):
                gate.check_selection(self.selected, self.baseline)
        with self.assertRaises(gate.Rejected):
            gate.check_selection(dict(selection("hosts"), hosts=self.selected["hosts"][:2]), self.baseline)
        with self.assertRaises(gate.Rejected):
            gate.check_selection(dict(selection("intake"), members=self.selected["members"]), self.baseline)

    def test_full_plan_agreement_and_refusals(self):
        plan = plan_for(self.selected)
        rows = plan["resource_changes"]
        delta = rows[0]["change"]
        final = plan["planned_values"]["root_module"]["child_modules"][0]["resources"][0]
        for obj, change in (
                (plan, {"complete": False}), (plan, {"deferred_changes": [{}]}),
                (plan, {"resource_changes": rows[:1]}), (plan, {"resource_changes": rows + rows[:1]}),
                (plan["variables"]["lxc_instances"], {"value": {"extra": {}}}),
                (plan["variables"]["vm_instances"]["value"]["cache-1"], {"vm_id": 1411}),
                (rows[0], {"provider_name": "other"}), (rows[0], {"previous_address": "former"}),
                (delta, {"actions": ["delete", "create"]}), (delta, {"importing": {"id": "123"}}),
                (delta, {"after_unknown": {"clone": True}}), (delta, {"after_unknown": {"node_name": True}}),
                (delta["after"], {"vm_id": 1411}), (delta["after"], {"started": False}),
                (final["values"], {"node_name": "node-c"}), (final["values"]["clone"][0], {"full": False})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(gate.Rejected):
                self.review(plan)
        delta.update(before=deepcopy(delta["after"]), actions=["no-op"])
        self.assertEqual(len(self.review(plan)["members"]), 2)
        for node in ("node-b", "ineligible"):
            delta["after"]["node_name"] = final["values"]["node_name"] = node
            with self.assertRaises(gate.Rejected):
                self.review(plan)

    def test_cli_receipt_is_deterministic_private_and_does_not_leak_the_plan(self):
        plan = plan_for(self.selected)
        plan["variables"]["ignored"] = {"value": "sensitive-private-value"}
        binary = self.root / "binary"
        binary.write_bytes(b"fixture")
        output = self.root / "checked"
        cmd = [sys.executable, gate.__file__, "plan", "--selection", self.root / "selection",
               "--setup", "cache", "--environment", "prod", "--plan-file", binary, "--output", output]
        checked = None
        for raw in (encoded(plan), b'{"a":1,"a":2}', b'{"bad":NaN}', encoded(plan)):
            proc = subprocess.run(cmd, input=raw, capture_output=True)
            self.assertEqual(proc.returncode, int(raw != encoded(plan)), proc.stdout + proc.stderr)
            self.assertNotIn(b"sensitive-private-value", proc.stdout + proc.stderr + output.read_bytes())
            if not proc.returncode:
                prior = checked
                checked = output.read_bytes()
                if prior:
                    self.assertEqual(checked, prior)
                self.assertEqual(json.loads(checked)["planSHA256"], sha256(b"fixture").hexdigest())

    def test_loss_of_one_cache_preserves_only_a_verified_service_path(self):
        self.sample["proxmox"].pop()
        self.assertEqual(self.observe()["remaining"], 1)
        self.assertTrue(self.observe()["serviceQualified"])
        self.assertFalse(self.observe()["protectionQualified"])
        self.assertFalse(self.observe()["repairPrerequisitesMet"])
        self.sample.update(safePathConfirmed=True, recoveryAuthorized=True)
        for key in ("sameVip", "coldRetrieval", "denial", "noBypass"):
            with patch.dict(self.sample, {key: False}):
                self.assertFalse(self.observe()["serviceQualified"])
        self.assertTrue(self.observe()["repairPrerequisitesMet"])

    def test_rejoin_requires_actual_physical_separation_and_exact_supervision(self):
        ha = self.sample["ha"]
        for obj, change in (
                (ha, {"quorate": False}), (ha, {"observedAt": seconds_ago(180)}),
                (ha["rules"][0], {"effective": False}), (ha["rules"][0], {"rule": "different"}),
                (ha["resources"][1], {"state": "stopped"}),
                (self.sample["proxmox"][1], {"node": "node-a"}),
                (self.sample["proxmox"][0], {"takeoverReady": False}),
                (self.sample["proxmox"][0], {"independentDisk": False})):
            with self.subTest(change=change), patch.dict(obj, change):
                self.assertFalse(self.observe()["protectionQualified"])
        # A genuine move after apply is allowed when all provider and HA evidence agrees.
        self.sample["hosts"][1] = self.selected["hosts"][2]
        self.sample["proxmox"][1]["node"] = ha["resources"][1]["node"] = "node-c"
        self.assertTrue(self.observe()["accepted"])
        self.sample["proxmox"][1]["vipOwner"] = True
        self.assertFalse(self.observe()["serviceQualified"])

    def test_wrong_or_stale_sample_cannot_qualify(self):
        for obj, change in (
                (self.sample, {"bindingSHA256": "b" * 64}), (self.sample, {"planSHA256": "c" * 64}),
                (self.sample, {"observedAt": seconds_ago(501)}), (self.sample, {"observedAt": seconds_ago(-60)}),
                (self.sample, {"inventoryComplete": False}), (self.sample["hosts"][0], {"physicalHostId": "other"}),
                (self.sample["proxmox"][0], {"vmid": 1321}), (self.sample["proxmox"][1], {"name": "unknown"})):
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(gate.Rejected):
                self.observe()
        self.file("receipt", dict(self.report, appliedAt=seconds_ago(1)))
        with self.assertRaises(gate.Rejected):
            self.observe()

    def test_receipt_must_still_match_each_selected_template_and_boot_policy(self):
        guest = self.report["members"][-1]["guest"]
        firmware = guest["firmware"]
        for obj, change in (
                (guest, {"revision": "successor"}), (guest, {"templateVmid": 9102}),
                (guest, {"templateNode": "node-b"}), (guest, {"templateTitle": "other"}),
                (guest, {"agentEnabled": False}), (guest, {"secureBoot": 1}),
                (firmware, {"bios": "seabios"}), (firmware, {"machine": "other"}),
                (firmware, {"scsiHardware": "other"}), (firmware, {"tpm": None}),
                (firmware["tpm"], {"version": "v1.2"}), (firmware["efi"], {"preEnrolledKeys": False})):
            with self.subTest(change=change), patch.dict(obj, change):
                self.file("receipt", self.report)
                with self.assertRaises(gate.Rejected):
                    self.observe()

    def test_single_worker_loses_publication_and_must_regain_recoverability(self):
        self.select("intake")
        with patch.dict(self.sample, proxmox=[]):
            self.assertFalse(self.observe()["serviceQualified"])
            self.assertFalse(self.observe()["protectionQualified"])
        for key in ("workspaceMounted", "freshPublication", "readerVerified", "invalidRefused", "authorizedWriter"):
            with patch.dict(self.sample, {key: False}):
                self.assertFalse(self.observe()["serviceQualified"])
        with patch.dict(self.sample, independentRecovery=False):
            self.assertFalse(self.observe()["protectionQualified"])
        self.assertTrue(self.observe()["accepted"])

    def test_host_survival_is_neither_ha_nor_assurance_of_writer_safety(self):
        self.select("hosts")
        last = self.sample["hosts"][2]
        last.update(online=False, caughtUp=False)
        self.assertEqual(self.observe()["remaining"], 2)
        self.assertEqual(self.observe()["selectedCount"], 3)
        self.assertEqual(self.observe()["protectionState"], "degraded")
        self.assertTrue(self.observe()["serviceQualified"])
        self.assertFalse(self.observe()["protectionQualified"])
        with patch.dict(self.sample, writerSafe=False):
            self.assertFalse(self.observe()["serviceQualified"])
        with patch.dict(self.sample["hosts"][1], online=False):
            self.assertFalse(self.observe()["serviceQualified"])
        last.update(online=True)
        self.assertFalse(self.observe()["protectionQualified"])
        last.update(caughtUp=True)
        self.assertTrue(self.observe()["accepted"])

    def test_incident_uses_two_distinct_bound_samples_and_keeps_misses(self):
        for setup in ("cache", "intake", "hosts"):
            with self.subTest(setup=setup):
                self.select(setup)
                early = deepcopy(self.sample)
                early.update(observedAt=seconds_ago(96))
                if setup == "cache":
                    early["proxmox"].pop()
                if setup == "hosts":
                    early["hosts"][0].update(online=False)
                plan = self.selected["restorationPlan"]
                scope = dict(startEventIdentity="fault-1", affectedService=setup)
                incident = dict(scope, scenario=plan["scenario"], startEvent=plan["sla"]["startEvent"],
                                startedAt=seconds_ago(110), observedAt=self.sample["observedAt"])
                for key, sample in (("service", early), ("protection", self.sample)):
                    incident[key] = dict(scope, slaRevision="test", verified=True, stillOutstanding=False,
                                         priorMiss=False, verifiedAt=sample["observedAt"], evidenceRef=hashed(sample),
                                         probe=plan[key + "Probe"])
                self.assertEqual(self.observe(incident)["sla"]["serviceVerdict"], "open")
                self.assertEqual(self.observe(incident, early)["sla"]["verdict"], "met")
                with patch.dict(incident, startedAt=early["observedAt"]), patch.dict(incident["service"], continuous=True):
                    self.assertEqual(self.observe(incident, early)["sla"]["serviceVerdict"],
                                     "open" if setup == "intake" else "met")
                with patch.dict(self.sample, startEventIdentity="other"):
                    self.assertEqual(self.observe(incident, early)["sla"]["serviceVerdict"], "open")
                with patch.dict(incident["protection"], priorMiss=True):
                    self.assertEqual(self.observe(incident, early)["sla"]["verdict"], "missed")
                with patch.dict(incident, startedAt=seconds_ago(200)):
                    self.assertEqual(self.observe(incident, early)["sla"]["serviceVerdict"], "missed")
                early["startEventIdentity"] = "another"
                incident["service"].update(evidenceRef=hashed(early))
                self.assertFalse(self.observe(incident, early)["accepted"])


if __name__ == "__main__":
    unittest.main()
