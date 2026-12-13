"""Synthetic saved-plan and observation checks without a provider or deployment."""

from contextlib import redirect_stdout
from copy import deepcopy
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts/skyview"
sys.path.insert(0, str(SCRIPTS))
import check_control_plan as gate


SLOTS = ["pve01", "pve02", "pve03"]
VOTERS = ["k8ctl-1", "k8ctl-2", "k8ctl-3"]
CLUSTER = "fixture-control"


def item(resource_type, key, values):
    return {"address": f'{resource_type}.node["{key}"]', "mode": "managed", "type": resource_type,
            "name": "node", "index": key, "values": values}


def plan_for_test(workers):
    resources, outputs, inputs = [], {}, {}
    population = list(zip(VOTERS, SLOTS, [101, 102, 103]))
    if workers:
        population.append(("k8node-1", SLOTS[0], 201))
    for index, (key, host, vmid) in enumerate(population, start=10):
        role = "controlplane" if key in VOTERS else "worker"
        ip = f"192.0.2.{index}"
        vm = {"name": key, "node_name": host, "vm_id": vmid, "tags": ["tier-0", "talos", role]}
        resources.extend([item("proxmox_virtual_environment_vm", key, vm),
                          item("talos_machine_configuration_apply", key, {"node": ip})])
        outputs[key] = {"node_name": host, "vm_id": vmid, "role": role, "ip": ip, "pool": None}
        inputs[key] = {"node_name": host, "vm_id": vmid}
    return {"format_version": "1.2", "terraform_version": "1.11.0", "complete": True, "errored": False,
            "variables": {"nodes": {"value": inputs}, "cluster": {"value": {"name": CLUSTER}}},
            "planned_values": {"root_module": {"resources": resources},
                               "outputs": {"nodes": {"value": outputs}}}}


def selection_for_test():
    sources = {"example.sysml": gate.sha(b"test input")}
    tool = {"revision": "fixture", "executableSHA256": "fixture"}
    lock = {"skyview": tool, "standardsLockSHA256": "fixture"}
    source_digest = gate.sha(json.dumps(sources, sort_keys=True, separators=(",", ":")).encode())
    receipt = {"status": "passed", "selectedConfiguration": gate.CONFIGURATION, "tool": tool,
               "standardsLockSHA256": "fixture", "allMaterialToolInputsUnchanged": True,
               "modelSourcesSHA256": source_digest, "sourceHashes": sources, "modelFiles": len(sources),
               "nativeOutcomes": {"platformCounts": True, "controlPopulationBinding": True,
                                  "controlQuorumPlacement": True},
               "selectedParameters": {"hostCount": [3], "oneHostFailureBudget": [1],
                                      "control.controlPlaneMemberCount": [3], "control.quorum": [2],
                                      "control.controlPlaneMembersByHost": [1, 1, 1], "control.workerCount": None},
               "placementConsistency": {"status": "passed", "observedVoterVectors": {"control": [1, 1, 1]},
                                        "collectionSizes": {"control": 3}}}
    return {"nativeValidation": {"status": "passed"}, "configurationAssessment": receipt}, sources, lock


class TestControlPlan(unittest.TestCase):
    def setUp(self):
        self.plan = plan_for_test(workers=True)
        self.resources = self.plan["planned_values"]["root_module"]["resources"]
        self.outputs = self.plan["planned_values"]["outputs"]["nodes"]["value"]

    def check(self, plan=None, workers=None, quorum=2):
        return gate.check_plan(plan or self.plan, SLOTS, [1, 1, 1], quorum, workers)

    def test_native_receipt_freshness_and_standalone_summary(self):
        manifest, sources, lock = selection_for_test()
        self.assertEqual(gate.selected_topology(manifest, sources, lock), ([1, 1, 1], 2, None))
        standalone = {"summary": manifest["configurationAssessment"]}
        self.assertEqual(gate.selected_topology(standalone, sources, lock), ([1, 1, 1], 2, None))
        with self.assertRaisesRegex(gate.Rejected, "native-selection-stale"):
            gate.selected_topology(manifest, {"example.sysml": gate.sha(b"different source")}, lock)

    def test_unique_site_host_identities(self):
        binding = {"hosts": [{"nodeName": host, "physicalHostId": f"fixture-hw-{i}"}
                             for i, host in enumerate(SLOTS)]}
        self.assertEqual(gate.host_slots(binding, 3), SLOTS)
        binding["hosts"][1]["physicalHostId"] = "FIXTURE-HW-0"
        with self.assertRaisesRegex(gate.Rejected, "site-host-slots-not-distinct"):
            gate.host_slots(binding, 3)

    def test_new_population_and_existing_noop(self):
        vm_type = "proxmox_virtual_environment_vm"
        self.plan["resource_changes"] = [
            {**item(vm_type, key, {}), "change": {"actions": actions}}
            for key, actions in (("k8ctl-1", ["create"]), ("k8ctl-2", ["delete", "create"]), ("retired", ["delete"]))
        ]
        self.assertEqual(self.check()[3], {"controlVoters": 3, "talosGuests": 4, "physicalHostSlots": 3,
                                           "minimumVotersAfterOneHostLoss": 2, "vmCreations": 1,
                                           "vmReplacements": 1, "vmDeletions": 1})
        self.plan["resource_changes"] = [
            {**resource, "change": {"actions": ["no-op"]}} for resource in self.resources
        ]
        self.plan["applyable"] = False
        self.assertEqual(self.check()[3]["controlVoters"], 3)
        self.assertEqual(self.check()[3]["vmCreations"], 0)

    def test_compact_population_and_optional_worker_constraint(self):
        self.assertEqual(self.check(plan_for_test(workers=False))[3]["talosGuests"], 3)
        with self.assertRaisesRegex(gate.Rejected, "selected-worker-count-mismatch"):
            self.check(workers=[0])

    def test_incomplete_plan_or_deferred_change(self):
        self.plan["complete"] = False
        with self.assertRaisesRegex(gate.Rejected, "unsupported-or-incomplete-terraform-plan"):
            self.check()
        self.plan["complete"] = True
        self.plan["deferred_changes"] = [{}]
        with self.assertRaisesRegex(gate.Rejected, "unsupported-or-incomplete-terraform-plan"):
            self.check()

    def test_unknown_vmid_refused(self):
        self.resources[0]["values"].pop("vm_id")
        with self.assertRaisesRegex(gate.Rejected, "unknown-or-inconsistent-control-vm-identity"):
            self.check()

    def test_output_changes_fallback_and_refusal_of_unknown_or_conflicting_fields(self):
        self.plan["output_changes"] = {"nodes": {"after": deepcopy(self.outputs), "after_unknown": {}}}
        self.plan["planned_values"]["outputs"]["nodes"].pop("value")
        self.assertEqual(self.check()[3]["controlVoters"], 3)
        self.plan["output_changes"]["nodes"]["after_unknown"] = {"k8ctl-1": {"role": True}}
        with self.assertRaisesRegex(gate.Rejected, "unknown-nodes-output"):
            self.check()
        self.plan["output_changes"]["nodes"]["after_unknown"] = {}
        self.plan["planned_values"]["outputs"]["nodes"]["value"] = self.outputs
        self.plan["output_changes"]["nodes"]["after"]["k8ctl-1"]["role"] = "worker"
        with self.assertRaisesRegex(gate.Rejected, "ambiguous-nodes-output"):
            self.check()

    def test_wrong_tier_or_ambiguous_role_refused(self):
        self.resources[0]["values"]["tags"] = ["tier-1", "talos", "controlplane"]
        with self.assertRaisesRegex(gate.Rejected, "inconsistent-tier-or-talos-role-tags"):
            self.check()
        self.resources[0]["values"]["tags"] = ["tier-0", "talos", "controlplane", "worker"]
        with self.assertRaisesRegex(gate.Rejected, "inconsistent-tier-or-talos-role-tags"):
            self.check()

    def test_missing_vm_or_extra_apply_refused(self):
        vm = self.resources.pop(0)
        with self.assertRaisesRegex(gate.Rejected, "control-input-and-guest-populations-differ"):
            self.check()
        self.resources.insert(0, vm)
        extra_apply = item("talos_machine_configuration_apply", "unexpected", {"node": "192.0.2.254"})
        self.resources.append(extra_apply)
        with self.assertRaisesRegex(gate.Rejected, "control-guest-apply-and-output-populations-differ"):
            self.check()

    def test_talos_apply_endpoint_must_match_known_nodes_output(self):
        self.resources[1]["values"]["node"] = "192.0.2.250"
        with self.assertRaisesRegex(gate.Rejected, "unknown-or-inconsistent-talos-apply-endpoint"):
            self.check()

    def test_duplicate_guest_identifier_refused(self):
        self.resources[2]["values"]["vm_id"] = 101
        self.outputs["k8ctl-2"]["vm_id"] = 101
        self.plan["variables"]["nodes"]["value"]["k8ctl-2"]["vm_id"] = 101
        with self.assertRaisesRegex(gate.Rejected, "unknown-or-inconsistent-control-vm-identity"):
            self.check()

    def test_together_or_unbound_voter_hosts_refused(self):
        for invalid_host in ("pve01", "another-host"):
            with self.subTest(invalid_host=invalid_host):
                self.resources[2]["values"]["node_name"] = invalid_host
                self.outputs["k8ctl-2"]["node_name"] = invalid_host
                self.plan["variables"]["nodes"]["value"]["k8ctl-2"]["node_name"] = invalid_host
                with self.assertRaisesRegex(gate.Rejected, "control-voter-host-vector-mismatch"):
                    self.check()

    def test_effective_plan_and_iac_must_agree_on_voter_host(self):
        self.plan["variables"]["nodes"]["value"]["k8ctl-2"]["node_name"] = "pve01"
        with self.assertRaisesRegex(gate.Rejected, "control-planned-voter-host-differs-from-iac-target"):
            self.check()

    def test_quorum_is_checked_after_each_host_loss(self):
        with self.assertRaisesRegex(gate.Rejected, "single-host-loss-quorum-not-met"):
            self.check(quorum=3)

    def test_fresh_observation_is_separate_from_plan_and_requires_real_voters(self):
        guests, voters, cluster, _ = self.check()
        fresh = datetime.now(timezone.utc) - timedelta(seconds=1)
        receipt = {"clusterName": CLUSTER, "planSHA256": "fixture-digest", "observedAt": fresh.isoformat(),
                   "proxmoxGuests": [{**row, "resourceType": "qemu", "template": False} for row in guests.values()],
                   "talosVotingMembers": list(VOTERS)}

        def verify():
            return gate.check_observation(receipt, "fixture-digest", guests, voters, cluster, SLOTS, [1, 1, 1], 2, 60)

        result = verify()
        self.assertEqual(result["minimumVotersAfterOneHostLoss"], 2)
        self.assertEqual(result["controlVotersAtPlannedHosts"], 3)
        receipt["proxmoxGuests"][0]["template"] = True
        with self.assertRaisesRegex(gate.Rejected, "observed-guest-identity-mismatch"):
            verify()
        receipt["proxmoxGuests"][0]["template"] = False
        receipt["proxmoxGuests"][0]["nodeName"] = "pve02"
        receipt["proxmoxGuests"][1]["nodeName"] = "pve01"
        self.assertEqual(verify()["controlVotersAtPlannedHosts"], 1)
        receipt["proxmoxGuests"][0]["nodeName"] = "pve01"
        receipt["proxmoxGuests"][1]["nodeName"] = "pve01"
        with self.assertRaisesRegex(gate.Rejected, "control-voter-host-vector-mismatch"):
            verify()
        receipt["proxmoxGuests"][1]["nodeName"] = "pve02"
        receipt["talosVotingMembers"].pop()
        with self.assertRaisesRegex(gate.Rejected, "observed-talos-voter-population-mismatch"):
            verify()
        receipt["talosVotingMembers"] = list(VOTERS)
        receipt["observedAt"] = (fresh - timedelta(minutes=3)).isoformat()
        with self.assertRaisesRegex(gate.Rejected, "observation-time-outside-approved-window"):
            verify()
        receipt["planSHA256"] = "another-plan"
        with self.assertRaisesRegex(gate.Rejected, "observation-plan-or-cluster-mismatch"):
            verify()

    def test_cli_verdict_contains_no_site_names_and_no_site_claim(self):
        manifest, sources, lock = selection_for_test()
        binding = {"hosts": [{"nodeName": host, "physicalHostId": f"fixture-hw-{i}"}
                             for i, host in enumerate(SLOTS)]}
        with tempfile.TemporaryDirectory() as directory:
            files = {name: Path(directory) / (name + ".json") for name in ("selection", "terraform-plan", "host-slots")}
            for key, value in zip(files, (manifest, self.plan, binding)):
                files[key].write_text(json.dumps(value), encoding="utf-8")
            (Path(directory) / "toolchain.lock.json").write_text(json.dumps(lock), encoding="utf-8")
            args = [word for key, path in files.items() for word in ("--" + key, str(path))]
            printed = io.StringIO()
            with (patch.object(gate, "current_model_sources", return_value=sources),
                  patch.object(gate, "HERE", Path(directory)), redirect_stdout(printed)):
                self.assertEqual(gate.main(args), 0)
        result = json.loads(printed.getvalue())
        self.assertEqual(result["plan"]["status"], "passed")
        self.assertEqual(result["observation"]["status"], "not-checked")
        self.assertEqual(result["failureTest"], "not-performed")
        for identifier in [*VOTERS, *SLOTS, CLUSTER, "fixture-hw-"]:
            self.assertNotIn(identifier, printed.getvalue())


if __name__ == "__main__":
    unittest.main()
