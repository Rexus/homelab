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


def plan_for_test(workers, tier="tier-0"):
    resources, outputs, inputs = [], {}, {}
    population = list(zip(VOTERS, SLOTS, [101, 102, 103]))
    if workers:
        population.append(("k8node-1", SLOTS[0], 201))
    for index, (key, host, vmid) in enumerate(population, start=10):
        role = "controlplane" if key in VOTERS else "worker"
        ip = f"192.0.2.{index}"
        vm = {"name": key, "node_name": host, "vm_id": vmid, "tags": [tier, "talos", role]}
        resources.extend([item("proxmox_virtual_environment_vm", key, vm),
                          item("talos_machine_configuration_apply", key, {"node": ip, "endpoint": ip})])
        outputs[key] = {"node_name": host, "vm_id": vmid, "role": role, "ip": ip, "pool": None}
        inputs[key] = {"node_name": host, "vm_id": vmid}
    resources.append({"address": "talos_machine_bootstrap.cluster", "mode": "managed", "type": "talos_machine_bootstrap",
                      "name": "cluster", "values": {"node": outputs[VOTERS[0]]["ip"]}})
    settings = {"name": CLUSTER, "bootstrap_node": VOTERS[0], "allow_scheduling_on_control_planes": not workers}
    return {"format_version": "1.2", "terraform_version": "1.11.0", "complete": True, "errored": False,
            "variables": {"nodes": {"value": inputs}, "cluster": {"value": settings}},
            "planned_values": {"root_module": {"resources": resources},
                               "outputs": {"nodes": {"value": outputs}}}}


def selection_for_test(role="control"):
    sources = {"example.sysml": gate.sha(b"test input")}
    tool = {"revision": "fixture", "executableSHA256": "fixture"}
    lock = {"skyview": tool, "standardsLockSHA256": "fixture"}
    source_digest = gate.sha(json.dumps(sources, sort_keys=True, separators=(",", ":")).encode())
    receipt = {"status": "passed", "selectedConfiguration": gate.CONFIGURATION, "tool": tool,
               "standardsLockSHA256": "fixture", "allMaterialToolInputsUnchanged": True,
               "modelSourcesSHA256": source_digest, "sourceHashes": sources, "modelFiles": len(sources),
               "nativeOutcomes": {"platformCounts": True, role + "PopulationBinding": True,
                                  role + "VoterSeparation": True, role + "QuorumPlacement": True},
               "selectedParameters": {"hostCount": [3], "oneHostFailureBudget": [1],
                                      f"{role}.controlPlaneMemberCount": [3], f"{role}.quorum": [2],
                                      f"{role}.controlPlaneMembersByHost": [1, 1, 1], f"{role}.workerCount": None},
               "placementConsistency": {"status": "passed", "observedVoterVectors": {role: [1, 1, 1]},
                                        "collectionSizes": {role: 3}}}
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

    def test_selects_each_owning_tier_and_rejects_another_or_conflicting_root(self):
        for role, tier in (("lab", "tier-2"), ("services", "tier-1"), ("control", "tier-0")):
            with self.subTest(role=role):
                manifest, sources, lock = selection_for_test(role)
                topology = gate.selected_topology(manifest, sources, lock, role)
                plan = plan_for_test(workers=False, tier=tier)
                self.assertEqual(gate.check_plan(plan, SLOTS, *topology, role)[3]["controlVoters"], 3)
                tags = plan["planned_values"]["root_module"]["resources"][0]["values"]["tags"]
                tags.append("tier-2" if tier != "tier-2" else "tier-0")
                with self.assertRaisesRegex(gate.Rejected, "inconsistent-tier"):
                    gate.check_plan(plan, SLOTS, *topology, role)
                tags.remove(tier)
                with self.assertRaisesRegex(gate.Rejected, "inconsistent-tier"):
                    gate.check_plan(plan, SLOTS, *topology, role)
                manifest["configurationAssessment"]["nativeOutcomes"][role + "VoterSeparation"] = False
                with self.assertRaisesRegex(gate.Rejected, "obligations-not-passed"):
                    gate.selected_topology(manifest, sources, lock, role)

    def test_selected_worker_count_needs_its_own_native_outcome(self):
        manifest, sources, lock = selection_for_test("services")
        selection = manifest["configurationAssessment"]
        selection["selectedParameters"]["services.workerCount"] = [1]
        selection["nativeOutcomes"]["servicesCounts"] = False
        with self.assertRaisesRegex(gate.Rejected, "native-selection-incomplete"):
            gate.selected_topology(manifest, sources, lock, "services")
        selection["nativeOutcomes"]["servicesCounts"] = True
        topology = gate.selected_topology(manifest, sources, lock, "services")
        gate.check_plan(plan_for_test(True, "tier-1"), SLOTS, *topology, "services")
        with self.assertRaisesRegex(gate.Rejected, "selected-worker-count-mismatch"):
            gate.check_plan(plan_for_test(False, "tier-1"), SLOTS, *topology, "services")

    def test_bootstrap_target_and_effective_machine_endpoint_must_match(self):
        settings = self.plan["variables"]["cluster"]["value"]
        settings["bootstrap_node"] = "k8node-1"
        with self.assertRaisesRegex(gate.Rejected, "bootstrap-must-target-selected-voter"):
            self.check()
        settings["bootstrap_node"] = VOTERS[1]
        with self.assertRaisesRegex(gate.Rejected, "bootstrap-must-target-selected-voter"):
            self.check()
        self.resources[-1]["values"]["node"] = self.outputs[VOTERS[1]]["ip"]
        self.check()
        self.resources[1]["values"]["endpoint"] = self.outputs[VOTERS[1]]["ip"]
        with self.assertRaisesRegex(gate.Rejected, "unknown-or-inconsistent-talos-apply-endpoint"):
            self.check()

    def test_compact_selection_needs_explicit_control_plane_scheduling(self):
        plan = plan_for_test(workers=False)
        settings = plan["variables"]["cluster"]["value"]
        for scheduling in (False, None, "true"):
            with self.subTest(scheduling=scheduling):
                settings["allow_scheduling_on_control_planes"] = scheduling
                with self.assertRaisesRegex(gate.Rejected, "no-workload-scheduling-path"):
                    self.check(plan)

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

    def test_published_selection_against_each_tiers_simulated_plan_and_observation(self):
        publication = gate.ROOT / "architecture/generated/manifest.json"
        with tempfile.TemporaryDirectory() as directory:
            hosts, plan, observation = (Path(directory) / key for key in ("hosts", "plan", "observation"))
            hosts.write_text(json.dumps({"hosts": [{"nodeName": node, "physicalHostId": f"host-{i}"}
                                                   for i, node in enumerate(SLOTS)]}))
            for role, tier in (("lab", "tier-2"), ("services", "tier-1"), ("control", "tier-0")):
                with self.subTest(role=role):
                    plan.write_text(json.dumps(plan_for_test(workers=False, tier=tier)))
                    guests = [{"name": key, "vmId": 101 + i, "nodeName": SLOTS[i], "resourceType": "qemu",
                               "template": False} for i, key in enumerate(VOTERS)]
                    observation.write_text(json.dumps({
                        "clusterName": CLUSTER, "observedAt": datetime.now(timezone.utc).isoformat(),
                        "planSHA256": gate.sha(plan.read_bytes()), "proxmoxGuests": guests, "talosVotingMembers": VOTERS,
                    }))
                    args = ["--selection", str(publication), "--cluster-role", role, "--terraform-plan", str(plan),
                            "--host-slots", str(hosts), "--observation", str(observation), "--max-observation-age", "60"]
                    with redirect_stdout(io.StringIO()) as output:
                        self.assertEqual(gate.main(args), 0, output.getvalue())
                    result = json.loads(output.getvalue())
                    self.assertEqual(result["clusterRole"], role)
                    for phase in ("plan", "observation"):
                        self.assertEqual(result[phase]["status"], "passed")
                        self.assertEqual(result[phase]["minimumVotersAfterOneHostLoss"], 2)


if __name__ == "__main__":
    unittest.main()
