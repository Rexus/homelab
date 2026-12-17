"""Compare one tier's saved Talos plan with its checked native Kubernetes topology."""

import argparse
from collections import Counter
from datetime import datetime, timezone
from ipaddress import IPv4Address
import json
from pathlib import Path

import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "shared/scripts"))
from proxmox_capacity import Rejected, host_slots, name, require, valid_id
from selected_configurations import CONFIGURATION, HERE, MODEL_ROOT, ROOT, sha, snapshot

TIER_TAG = {"control": "tier-0", "services": "tier-1", "lab": "tier-2"}


def read_json(path):
    return json.loads(path.read_bytes())


def current_model_sources():
    return {path: sha(text.encode()) for path, text in snapshot(MODEL_ROOT).items()}


def checked_selection(receipt, sources, lock):
    """Return the checked selection from a publication manifest or a standalone receipt."""
    if "configurationAssessment" in receipt:
        require(receipt["nativeValidation"]["status"] == "passed", "native-validation-not-passed")
        receipt = receipt["configurationAssessment"]
    else:
        receipt = receipt.get("summary", receipt)
    require(receipt["status"] == "passed" and receipt["selectedConfiguration"] == CONFIGURATION
            and receipt["allMaterialToolInputsUnchanged"] is True, "native-selection-not-passed")
    require(all(receipt["tool"][key] == lock["skyview"][key] for key in ("revision", "executableSHA256"))
            and receipt["standardsLockSHA256"] == lock["standardsLockSHA256"], "native-selection-pin-mismatch")
    source_digest = sha(json.dumps(sources, sort_keys=True, separators=(",", ":")).encode())
    require(bool(sources) and receipt["sourceHashes"] == sources and receipt["modelSourcesSHA256"] == source_digest
            and receipt["modelFiles"] == len(sources), "native-selection-stale")
    return receipt


def selected_topology(receipt, sources, lock, role="control"):
    receipt = checked_selection(receipt, sources, lock)
    outcomes = receipt["nativeOutcomes"]
    require(role in TIER_TAG and outcomes["platformCounts"] is True and
            all(outcomes[role + check] is True for check in ("PopulationBinding", "VoterSeparation", "QuorumPlacement")),
            f"native-{role}-obligations-not-passed")
    parameters = receipt["selectedParameters"]
    hosts, = parameters["hostCount"]
    budget, = parameters["oneHostFailureBudget"]
    voters, = parameters[f"{role}.controlPlaneMemberCount"]
    quorum, = parameters[f"{role}.quorum"]
    vector = parameters[f"{role}.controlPlaneMembersByHost"]
    workers = parameters[f"{role}.workerCount"]
    placement = receipt["placementConsistency"]
    require(placement["status"] == "passed" and placement["observedVoterVectors"][role] == vector
            and placement["collectionSizes"][role] == voters, "native-placement-not-passed")
    require(all(valid_id(value) for value in (hosts, voters, quorum)) and type(budget) is int and budget == 1
            and isinstance(vector, list) and len(vector) == hosts
            and all(type(value) is int and value >= 0 for value in vector) and sum(vector) == voters
            and (workers is None or (isinstance(workers, list) and len(workers) == 1
                                    and type(workers[0]) is int and workers[0] >= 0
                                    and outcomes[role + "Counts"] is True)), "native-selection-incomplete")
    return vector, quorum, workers


def root_instances(resources, resource_type):
    found = {}
    for resource in resources:
        if resource.get("mode") != "managed" or resource.get("type") != resource_type:
            continue
        key = root_node_key(resource, resource_type)
        require(key not in found, "duplicate-root-resource-identity")
        found[key] = resource["values"]
    return found


def root_node_key(resource, resource_type):
    key = resource.get("index")
    require(name(key) and resource.get("name") == "node"
            and resource.get("address") == resource_type + ".node[" + json.dumps(key, ensure_ascii=False) + "]",
            "unexpected-root-resource-identity")
    return key


def effective_nodes_output(plan, final):
    fields = ("vm_id", "node_name", "role", "ip")
    value = final.get("outputs", {}).get("nodes", {}).get("value")
    change = plan.get("output_changes", {}).get("nodes", {})
    after = change.get("after")
    unknown = change.get("after_unknown", {})
    require(unknown is not True, "unknown-nodes-output")
    if value is None:
        value = after
    elif after is not None:
        require(value.keys() == after.keys() and all(value[key].get(field) == after[key].get(field)
                for key in value for field in fields), "ambiguous-nodes-output")
    require(isinstance(value, dict), "unknown-nodes-output")
    for key in value:
        row = unknown.get(key, {}) if isinstance(unknown, dict) else {}
        require(row is not True and not any(isinstance(row, dict) and row.get(field) is True for field in fields),
                "unknown-nodes-output")
    return value


def vm_action_counts(changes):
    totals = {"vmCreations": 0, "vmReplacements": 0, "vmDeletions": 0}
    kinds = {("create",): "vmCreations", ("delete",): "vmDeletions",
             ("delete", "create"): "vmReplacements", ("create", "delete"): "vmReplacements"}
    for change in changes:
        if change.get("mode") != "managed" or change.get("type") != "proxmox_virtual_environment_vm":
            continue
        root_node_key(change, "proxmox_virtual_environment_vm")
        actions = tuple(change["change"]["actions"])
        require(actions in kinds or actions in (("no-op",), ("update",)), "unsupported-control-vm-plan-action")
        if actions in kinds:
            totals[kinds[actions]] += 1
    return totals


def check_vector(guests, voters, slots, expected, quorum):
    by_host = Counter(guests[key]["nodeName"] for key in voters)
    counts = [by_host[host] for host in slots]
    require(set(by_host).issubset(slots) and counts == expected, "control-voter-host-vector-mismatch")
    survivors = len(voters) - max(counts)
    require(survivors >= quorum, "single-host-loss-quorum-not-met")
    return {"controlVoters": len(voters), "talosGuests": len(guests), "physicalHostSlots": len(slots),
            "minimumVotersAfterOneHostLoss": survivors}


def check_plan(plan, slots, expected, quorum, workers, role="control"):
    require(plan["format_version"].split(".")[0] == "1" and plan["complete"] is True and plan["errored"] is False
            and not plan.get("deferred_changes"), "unsupported-or-incomplete-terraform-plan")
    final = plan["planned_values"]
    root = final["root_module"]
    require(not root.get("child_modules"), "unexpected-modules-in-control-talos-root")
    resources = root["resources"]
    instances = root_instances(resources, "proxmox_virtual_environment_vm")
    configurations = root_instances(resources, "talos_machine_configuration_apply")
    output = effective_nodes_output(plan, final)
    inputs = plan["variables"]["nodes"]["value"]
    require(isinstance(inputs, dict) and instances.keys() == inputs.keys(), "control-input-and-guest-populations-differ")
    settings = plan["variables"]["cluster"]["value"]
    cluster = settings["name"]
    require(name(cluster), "unknown-control-cluster-name")
    guests, voters, counts = check_population(instances, configurations, output, slots, expected, quorum,
                                              workers, TIER_TAG[role])
    bootstrap = settings.get("bootstrap_node")
    bootstrap_targets = [resource for resource in resources if resource.get("mode") == "managed"
                         and resource.get("type") == "talos_machine_bootstrap"]
    require(name(bootstrap) and bootstrap in voters and len(bootstrap_targets) == 1
            and bootstrap_targets[0]["address"] == "talos_machine_bootstrap.cluster"
            and bootstrap_targets[0]["values"].get("node") == output[bootstrap]["ip"],
            "bootstrap-must-target-selected-voter")
    require(len(guests) > len(voters) or settings.get("allow_scheduling_on_control_planes") is True,
            "no-workload-scheduling-path")
    require(all(inputs[key].get("vm_id") == guest["vmId"] for key, guest in guests.items()),
            "control-planned-vmid-differs-from-iac-input")
    require(all(inputs[key].get("node_name") == guests[key]["nodeName"] for key in voters),
            "control-planned-voter-host-differs-from-iac-target")
    counts.update(vm_action_counts(plan.get("resource_changes", [])))
    return guests, voters, cluster, counts


def check_population(instances, configurations, output, slots, expected, quorum, workers, tier_tag):
    require(isinstance(output, dict) and instances and instances.keys() == output.keys() == configurations.keys(),
            "control-guest-apply-and-output-populations-differ")
    guests, voters, vmids, endpoints = {}, set(), set(), set()
    for key, vm in instances.items():
        row = output[key]
        vmid, node, role = vm.get("vm_id"), vm.get("node_name"), row.get("role")
        require(role in ("controlplane", "worker"), "unknown-talos-role")
        tags = vm.get("tags")
        require(isinstance(tags, list) and all(name(tag) for tag in tags)
                and set(tags).intersection(TIER_TAG.values()) == {tier_tag}
                and "talos" in tags and set(tags).intersection(("worker", "controlplane")) == {role},
                "inconsistent-tier-or-talos-role-tags")
        require(valid_id(vmid) and vmid not in vmids and name(node) and vm.get("name") == key
                and row.get("vm_id") == vmid and row.get("node_name") == node,
                "unknown-or-inconsistent-control-vm-identity")
        ip = row.get("ip")
        require(name(ip) and ip not in endpoints and configurations[key].get("node") == ip
                and configurations[key].get("endpoint") == ip,
                "unknown-or-inconsistent-talos-apply-endpoint")
        IPv4Address(ip)
        endpoints.add(ip)
        vmids.add(vmid)
        guests[key] = {"name": key, "vmId": vmid, "nodeName": node}
        if role == "controlplane":
            voters.add(key)
    require(workers is None or len(guests) - len(voters) == workers[0], "selected-worker-count-mismatch")
    return guests, voters, check_vector(guests, voters, slots, expected, quorum)


def check_observation(receipt, plan_sha, plan_guests, plan_voters, cluster, slots, vector, quorum, max_age):
    require(receipt["planSHA256"] == plan_sha and receipt["clusterName"] == cluster, "observation-plan-or-cluster-mismatch")
    timestamp = datetime.fromisoformat(receipt["observedAt"].replace("Z", "+00:00"))
    require(timestamp.utcoffset() is not None, "observation-time-missing-zone")
    age = (datetime.now(timezone.utc) - timestamp).total_seconds()
    require(0 <= age <= max_age, "observation-time-outside-approved-window")
    guests, vmids = {}, set()
    for vm in receipt["proxmoxGuests"]:
        key, vmid, node = vm.get("name"), vm.get("vmId"), vm.get("nodeName")
        require(name(key) and key not in guests and valid_id(vmid) and vmid not in vmids and name(node)
                and vm.get("resourceType") == "qemu" and vm.get("template") is False
                and key in plan_guests and plan_guests[key]["vmId"] == vmid, "observed-guest-identity-mismatch")
        vmids.add(vmid)
        guests[key] = vm
    require(guests.keys() == plan_guests.keys(), "observed-guest-population-mismatch")
    voters = receipt["talosVotingMembers"]
    require(isinstance(voters, list) and all(name(voter) for voter in voters)
            and len(set(voters)) == len(voters) and set(voters) == plan_voters, "observed-talos-voter-population-mismatch")
    counts = check_vector(guests, voters, slots, vector, quorum)
    counts["controlVotersAtPlannedHosts"] = sum(guests[key]["nodeName"] == plan_guests[key]["nodeName"] for key in voters)
    return counts


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selection", required=True, type=Path, help="Current native report or publication manifest")
    parser.add_argument("--cluster-role", choices=TIER_TAG, default="control", help="Selected KaaS role (default control)")
    parser.add_argument("--terraform-plan", required=True, type=Path, help="Private tier-local plan from terraform show -json")
    parser.add_argument("--host-slots", required=True, type=Path, help="Private physical host mapping in selected native order")
    parser.add_argument("--observation", type=Path, help="Optional normalized read-only Proxmox and Talos observations")
    parser.add_argument("--max-observation-age", type=int, help="Site-approved observation age in seconds")
    args = parser.parse_args(argv)
    result = {"clusterRole": args.cluster_role, "plan": {"status": "not-checked"}, "observation": {"status": "not-checked"},
              "failureTest": "not-performed", "ceph": "out-of-scope"}
    purpose = "plan"
    try:
        vector, quorum, workers = selected_topology(read_json(args.selection), current_model_sources(),
                                                     read_json(HERE / "toolchain.lock.json"), args.cluster_role)
        slots = host_slots(read_json(args.host_slots), len(vector))
        raw_plan = args.terraform_plan.read_bytes()
        guests, voters, cluster, counts = check_plan(json.loads(raw_plan), slots, vector, quorum, workers, args.cluster_role)
        result[purpose] = {"status": "passed", **counts}
        if args.observation or args.max_observation_age is not None:
            purpose = "observation"
            require(args.observation and valid_id(args.max_observation_age), "observation-needs-approved-age-window")
            counts = check_observation(read_json(args.observation), sha(raw_plan), guests, voters, cluster, slots,
                                       vector, quorum, args.max_observation_age)
            result[purpose] = {"status": "passed", **counts}
    except Rejected as error:
        result[purpose] = {"status": "failed", "reason": str(error)}
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        result[purpose] = {"status": "failed", "reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps(result, sort_keys=True))
    return int(any(record["status"] == "failed" for record in (result["plan"], result["observation"])))


if __name__ == "__main__":
    raise SystemExit(main())
