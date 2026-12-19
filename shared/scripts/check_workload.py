#!/usr/bin/env python3
"""Check all reviewed VM roots sharing a physical pool. Never retain Terraform plan JSON."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

from check_capacity import GUESTS, approved_hosts, check_selection, digest, model, topology_digest, write_private
from check_inventory import assess_inventory
from check_restoration import parse_json, read_json
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, unique_fields, valid_id
from ceph_capacity import assess_ceph, manager_hosts
from guest_sizes import resolve_size, vm_sizes
import hardware_sizing
from quorum import voting_retained
from outage_analysis import assess_outages
from workload_plan import planned_workloads


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


def hashed(raw):
    return sha256(raw).hexdigest()


def host_scope(pool, baseline):
    check_selection(pool, baseline)
    require(pool["setup"] == "hosts" and "topology" in pool, "explicit-host-topology-required")
    return topology_digest(pool)


def demand(plan, root, environment, binary_sha, pool, baseline, selected=None):
    """Project the current plan in memory. Bind exported rows to one site and selection."""
    scope = host_scope(pool, baseline)
    require(re.fullmatch(r"tier-[012]/[a-z0-9][a-z0-9_-]*", root) and environment == pool["environment"]
            and digest(binary_sha), "wrong-workload-scope")
    rows = planned_workloads(plan, storage_actions="storageQualification" in pool)
    tier, setup = root.split("/")
    require((setup == "kubernetes") == ("nodes" in plan["variables"]), "wrong-workload-root")
    if setup == "kubernetes":
        require(all(tier in vm["values"]["tags"] for vm in plan["planned_values"]["root_module"]["resources"]
                    if vm["type"] == "proxmox_virtual_environment_vm"), "wrong-workload-tier")
    timestamp(plan["timestamp"])
    result = {"root": root, "environment": environment, "modelSourcesSHA256": pool["modelSourcesSHA256"],
              "topologySHA256": scope, "planSHA256": binary_sha, "plannedAt": plan["timestamp"],
              "workloads": rows}
    require(setup not in GUESTS or selected is not None, "missing-protected-selection")
    if selected is not None:
        check_selection(selected, baseline)
        expected = {"module.vms[" + json.dumps(key, ensure_ascii=False) + "].proxmox_virtual_environment_vm.this": vmid
                    for key, vmid in selected["members"].items()}
        require(selected["setup"] == setup and selected["environment"] == environment
                and tier == "tier-" + str(selected["guestRequest"]["ownerTier"])
                and approved_hosts(selected) == approved_hosts(pool)
                and selected.get("topology", pool["topology"]) == pool["topology"]
                and expected == {row["address"]: row["vmid"] for row in rows},
                "inconsistent-guest-pool-selection")
        result["selectionSHA256"] = hashed(canonical(selected))
        if selected["claim"] == "redundant":
            result["separate"] = sorted(str(row["vmid"]) for row in rows)
    return result


def net(capacity, reserved):
    require(type(capacity) is int and type(reserved) is int and 0 <= reserved <= capacity,
            "invalid-capacity-or-reserve")
    return capacity - reserved


def host_limits(pool, policy):
    hosts = approved_hosts(pool)
    require(hosts.keys() == pool["limits"].keys() and pool["inventoryComplete"] is True,
            "incomplete-host-inventory")
    result = {}
    local = {key for key, store in pool["storage"].items() if store["kind"] == "local"}
    for node, row in pool["limits"].items():
        require(len(local.intersection(row["storage"])) <= 1, "multiple-local-capacity-domains")
        require(row["physicalHostId"] == hosts[node] and row["online"] is True
                and row["pathsVerified"] is True, "unqualified-host-or-path")
        result[node] = hardware_sizing.budgets(row, policy)
        result[node].update(networks=row["networks"], storage=row["storage"])
    return result


def check_domains(pool, hosts, losses, baseline):
    """Check all outages analytically. The worst case removes distinct in-pool domains first."""

    def domains(nodes):
        require(isinstance(nodes, list) and len(nodes) == len(set(nodes)) > 0
                and set(nodes) <= hosts.keys(), "unknown-or-duplicate-domain")
        return len(nodes)

    voting = pool["voting"]
    require("cluster" in voting, "missing-cluster-votes")
    for group in voting.values():
        require(not group["externalVote"] or group.get("externalVoteQualified") is True,
                "unqualified-external-vote")
    require(voting_retained(voting, hosts, losses=losses), "insufficient-host-quorum")

    # The site supplies the actual pool independently of the Proxmox datastore ID.
    # Readback compares the complete storage mapping, including that approved pool.
    selected = baseline.get("cephGuestDatastore")
    require(isinstance(selected, dict) and name(selected.get("datastoreId")),
            "invalid-ceph-guest-datastore-selection")
    if selected["datastoreId"] in pool["storage"]:
        backing = pool["storage"][selected["datastoreId"]]
        require(isinstance(backing, dict) and backing.get("kind") == "ceph" and name(backing.get("poolName")),
                "unmatched-ceph-guest-datastore")

    for store, backing in pool["storage"].items():
        kind = backing["kind"]
        require(name(store) and kind in ("shared", "external", "local", "ceph")
                and backing["qualified"] is True, "unqualified-storage")
        if kind == "shared":
            floor = backing["minimumOnline"]
            require(valid_id(floor) and domains(backing["replicaHosts"]) - losses >= floor,
                    "insufficient-storage-domains")
        if kind == "local":
            require(backing["recoveryVerified"] is True, "no-independent-disk-recovery")


def check_profile(vm, sizes, talos):
    """Re-resolve an exported review against the same authoritative catalog as the plan."""
    spec = vm["sizing"]
    overrides, size, source = spec["overrides"], spec["size"], spec["source"]
    require(isinstance(overrides, dict) and overrides.keys() <= {"cores", "memoryMiB"}
            and all(valid_id(value) for value in overrides.values())
            and valid_id(spec["sockets"]) and (
                (source == "member" and name(size)) or
                (source == "module-default" and size == ("medium" if talos else "small")) or
                (source == "cache-default" and not talos and name(size)) or
                (source == "explicit" and talos and size is None)), "invalid-size-selection")
    cores, memory = resolve_size(size, cores=overrides.get("cores"), memory_mib=overrides.get("memoryMiB"),
                                 sizes=sizes, talos=talos)
    require(vm["cores"] == cores * spec["sockets"] and vm["memoryMiB"] == memory,
            "changed-vm-size-profile")


def workload_inputs(pool, reviews, scope, *, as_of=None):
    catalog = vm_sizes()
    bindings, storage = pool["workloads"], pool["storage"]
    totals = {key: 0 for key in storage}
    groups = dict(pool["groups"])
    vms = {}
    expected_roots = {binding["root"] for binding in bindings.values()}
    require(reviews.keys() == expected_roots, "incomplete-workload-roots")
    for root, review in sorted(reviews.items()):
        require(review["root"] == root and review["environment"] == pool["environment"]
                and review["modelSourcesSHA256"] == pool["modelSourcesSHA256"]
                and review["topologySHA256"] == scope and digest(review["planSHA256"])
                and review["workloads"], "unmatched-workload-review")
        check_freshness({"observedAt": review["plannedAt"]}, datetime.min.replace(tzinfo=timezone.utc),
                        pool["maxAgeSeconds"], as_of=as_of)
        if root.split("/")[1] in GUESTS:
            require(digest(review.get("selectionSHA256"))
                    and (len(review["workloads"]) == 1 or "separate" in review),
                    "missing-protected-selection")
        voters, addresses, members = [], set(), []
        for vm in review["workloads"]:
            key = str(vm["vmid"])
            require(valid_id(vm["vmid"]) and key in bindings and key not in vms and name(vm["name"])
                    and name(vm["address"]) and vm["address"] not in addresses, "unexpected-or-repeated-vm")
            addresses.add(vm["address"])
            members.append(key)
            policy = bindings[key]
            require(policy["root"] == root and policy["address"] == vm["address"],
                    "incorrect-workload-binding")
            check_profile(vm, catalog, root.endswith("/kubernetes"))
            sizes = vm["diskGiBByStorage"]
            require(vm["networks"] and sizes and sizes.keys() <= set(vm["storage"]) <= storage.keys()
                    and all(valid_id(gib) for gib in sizes.values()) and valid_id(vm["diskGiB"])
                    and sum(sizes.values()) == vm["diskGiB"], "inconsistent-workload-disks")
            local = 0
            for store, size in sizes.items():
                if storage[store]["kind"] == "local":
                    local += size
                else:
                    totals[store] += size
            assignment = {k: policy[k] for k in ("eligibleHosts", "canEvacuate", "canRestart")}
            vms[key] = dict(assignment, host=vm["node"], cpu=vm["cores"], memoryMiB=vm["memoryMiB"],
                            localGiB=local, networks=vm["networks"], storage=vm["storage"])
            if root.endswith("/kubernetes"):
                require(type(vm["voter"]) is bool, "missing-voter-role")
                if vm["voter"]:
                    voters.append(key)
            else:
                require("voter" not in vm, "unexpected-voter-role")
        if root.endswith("/kubernetes") or "separate" in review:
            require(root not in groups, "reserved-workload-group")
            if root.endswith("/kubernetes"):
                require(voters, "missing-voter-set")
                quorum = len(voters) // 2 + 1
                groups[root] = dict(members=voters, voters=voters, minimumSurvivors=quorum, quorum=quorum)
            else:
                require(sorted(members) == review["separate"], "unmatched-protection-scope")
                groups[root] = dict(members=members, voters=[], minimumSurvivors=1, quorum=0)
    require(vms.keys() == bindings.keys(), "incomplete-workload-population")
    return vms, groups, totals


def _providers(pool, hosts, baseline, totals, losses, growth):
    check_domains(pool, hosts, losses, baseline)
    ceph = {}
    for store, backing in pool["storage"].items():
        if backing["kind"] == "ceph":
            ceph[store] = assess_ceph(pool, store, totals[store], losses, growth)
        elif backing["kind"] != "local":
            available = net(backing["capacityGiB"], backing["reservedGiB"])
            require(totals[store] * (100 + growth) <= 100 * available, "insufficient-shared-storage")
    if not ceph:
        manager_hosts(pool, hosts)  # Reject orphan assignments when there was no Ceph store to check.
    return ceph


def assess_pool(pool, reviews, baseline, *, as_of=None, design=False):
    scope = host_scope(pool, baseline)
    require(valid_id(pool["maxAgeSeconds"]) and pool["exclusiveChange"] is True,
            "missing-change-control-or-inventory-window")
    check_freshness(pool, datetime.min.replace(tzinfo=timezone.utc), pool["maxAgeSeconds"], as_of=as_of)
    policy = hardware_sizing.policy(pool)
    hosts = host_limits(pool, policy)
    vms, groups, totals = workload_inputs(pool, reviews, scope, as_of=as_of)
    inventory = assess_inventory(pool, as_of=as_of, reviews=reviews, design=design)
    sizing = hardware_sizing.report(pool, reviews, vms, policy)
    if inventory is not None:
        sizing["inventory"] = inventory
    sizing["ceph"] = {}
    aggregate_failure = initial_failure = None
    try:
        sizing["ceph"] = _providers(pool, hosts, baseline, totals, policy["unavailable"], policy["growthPercent"])
        if inventory and "storage" in inventory:
            require(inventory["storage"]["rebuildPassed"], "insufficient-observed-rebuild-capacity")
    except Rejected as error:
        if not design:
            raise
        aggregate_failure = str(error)
        # A worst-case refusal must remain binding. Validate the intact pool separately
        # before diagnosing which individual outages fail and why.
        try:
            _providers(pool, hosts, baseline, totals, 0, policy["growthPercent"])
        except Rejected as initial:
            initial_failure = str(initial)
    if initial_failure:
        result = {"status": "blocked", "reason": aggregate_failure, "initialFailure": initial_failure}
    else:
        result = assess_outages(pool, hosts, vms, groups, totals, policy, inventory)
        if aggregate_failure:
            result["aggregateFailure"] = aggregate_failure
            if result["status"] == "passed":
                result.update(status="blocked", reason=aggregate_failure)
    if not design:
        require(result["status"] == "passed", result.get("reason", "incomplete-workload-search"))
    return {"topologySHA256": scope, "profile": pool["topology"]["profile"],
            "modelSourcesSHA256": pool["modelSourcesSHA256"], "netBudgets": hosts,
            "reviews": reviews, "sharedGiB": totals, "sizing": sizing, "assessment": result}


def peer_reviews(pool, path, root):
    reviews, inputs = {}, []
    for key, ref in pool["peerPlans"].items():
        filename = ref["file"]
        require(key != root and re.fullmatch(r"tier-[012]/[a-z0-9][a-z0-9_-]*", key)
                and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*\.json", filename), "invalid-peer-reference")
        source = path.with_name(filename)
        require(not source.is_symlink() and source.is_file(), "missing-peer-review")
        raw = source.read_bytes()
        require(hashed(raw) == ref["sha256"], "changed-peer-review")
        reviews[key] = parse_json(raw)
        inputs.append(source)
    return reviews, inputs


def _manager_roles(observation, pool):
    """The inventory collector checks active/standby status for instrumented pools."""
    selected = pool.get("cephManagers", {})
    if not selected:
        return
    if "hardware" in pool:
        # assess_inventory already checked the complete active-first map.
        return
    readings = observation.get("cephManagement")
    require(isinstance(readings, dict) and readings.keys() == selected.keys(), "missing-ceph-manager-roles")
    for domain, hosts in selected.items():
        row = readings[domain]
        active = row.get("activeHost")
        standbys = row.get("standbyHosts")
        require(active in hosts and isinstance(standbys, list)
                and sorted(standbys) == sorted(set(hosts) - {active})
                and row.get("available") is True and row.get("probePassed") is True,
                "unconfirmed-ceph-management")


def readback(observation, receipt, raw, pool, *, as_of=None):
    """Match independent post-apply observations before accepting placement evidence."""
    applied = timestamp(observation["appliedAt"])
    require(observation["receiptSHA256"] == hashed(raw) and observation["inventoryComplete"] is True
            and applied >= max(timestamp(r["plannedAt"]) for r in receipt["reviews"].values()),
            "unmatched-apply-evidence")
    check_freshness(observation, max(applied, timestamp(pool["observedAt"])), pool["maxAgeSeconds"], as_of=as_of)
    for field in ("limits", "voting", "storage"):
        require(canonical(observation[field]) == canonical(pool[field]), "changed-provider-capacity")
    online = {host for host, row in observation["limits"].items() if row["online"] is True}
    require(manager_hosts(observation, online) == manager_hosts(pool, pool["limits"]),
            "changed-ceph-manager-placement")
    require(voting_retained(
        pool["voting"], pool["limits"], losses=hardware_sizing.policy(pool)["unavailable"],
        online=online, external_reachable=observation.get("externalVotes", {})),
        "insufficient-observed-votes")
    expected = {}
    for review in receipt["reviews"].values():
        for vm in review["workloads"]:
            expected[vm["vmid"]] = {k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
    actual = unique_fields((row["vmid"], row) for row in observation["guests"])
    require(canonical(actual) == canonical(expected), "unmatched-guest-inventory")
    inventory = assess_inventory(pool, observation=observation, as_of=as_of, reviews=receipt["reviews"])
    _manager_roles(observation, pool)
    proof = {"status": "matched", "observedAt": observation["observedAt"], "appliedAt": observation["appliedAt"],
             "receiptSHA256": hashed(raw), "poolSHA256": receipt["poolSHA256"], "root": receipt["root"],
             "modelSourcesSHA256": receipt["modelSourcesSHA256"], "topologySHA256": receipt["topologySHA256"]}
    if inventory is not None:
        proof["inventoryObservedFrom"] = inventory["observedFrom"]
        if "storage" in inventory:
            # Identical registrations can conceal lost recovery space or a changed PG map.
            # Recheck the new evidence and the full placement before crediting recovery.
            current = dict(pool, inventoryEvidence=observation["inventoryEvidence"])
            policy = hardware_sizing.policy(current)
            hosts = host_limits(current, policy)
            vms, groups, totals = workload_inputs(current, receipt["reviews"], receipt["topologySHA256"], as_of=as_of)
            assessment = assess_outages(current, hosts, vms, groups, totals, policy, inventory)
            require(assessment["status"] == "passed", "insufficient-observed-outage-capacity")
            proof["storage"] = inventory["storage"]
            proof["outageCoverage"] = assessment["coverage"]
    return proof


def verify_receipt(pool_path, receipt_raw, baseline, *, as_of=None, protected_inputs=None):
    """Rebuild the full review with its peer digests at the evidence boundary."""
    raw = pool_path.read_bytes()
    pool, saved = parse_json(raw), parse_json(receipt_raw)
    root = saved["root"]
    require(re.fullmatch(r"tier-[012]/[a-z0-9][a-z0-9_-]*", root) and saved["poolSHA256"] == hashed(raw),
            "unmatched-pool-or-root")
    peers, files = peer_reviews(pool, pool_path, root)
    if protected_inputs is not None:
        protected_inputs.extend(files)
    result = assess_pool(pool, peers | {root: saved["reviews"][root]}, baseline, as_of=as_of)
    result.update(poolSHA256=hashed(raw), root=root)
    require(canonical(saved) == canonical(result), "changed-pool-review")
    return pool, result


def verify_readback(pool_path, receipt_raw, observation_raw, baseline, *, as_of=None, protected_inputs=None):
    """Check current placement and health against a reconstructed review."""
    pool, saved = verify_receipt(pool_path, receipt_raw, baseline, as_of=as_of, protected_inputs=protected_inputs)
    verified = readback(parse_json(observation_raw), saved, receipt_raw, pool, as_of=as_of)
    return dict(verified, observationSHA256=hashed(observation_raw))


def run(args):
    baseline = model()
    if args.command == "observe":
        inputs = [args.pool, args.receipt, args.observation]
        result = verify_readback(args.pool, args.receipt.read_bytes(), args.observation.read_bytes(), baseline,
                                 protected_inputs=inputs)
        write_private(args.output, result, *inputs)
        return
    raw = args.pool.read_bytes()
    pool = parse_json(raw)
    inputs = [args.pool, args.plan_file]
    root = args.root
    if args.selection:
        inputs.append(args.selection)
    require(args.plan_file.is_file() and args.plan_file.stat().st_size > 0, "missing-binary-plan")
    current = demand(parse_json(sys.stdin.buffer.read()), root, args.environment,
                     hashed(args.plan_file.read_bytes()), pool, baseline,
                     read_json(args.selection) if args.selection else None)
    if args.command == "export":
        write_private(args.output, current, *inputs)
        return
    peers, files = peer_reviews(pool, args.pool, root)
    result = assess_pool(pool, peers | {root: current}, baseline)
    result.update(poolSHA256=hashed(raw), root=root)
    if args.command == "verify":
        require(canonical(read_json(args.output)) == canonical(result), "changed-pool-review")
    else:
        write_private(args.output, result, *inputs, *files)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    for mode in ("plan", "verify", "export", "observe"):
        cmd = commands.add_parser(mode)
        cmd.add_argument("--pool", required=True, type=Path)
        cmd.add_argument("--output", required=True, type=Path)
        if mode == "observe":
            cmd.add_argument("--receipt", required=True, type=Path)
            cmd.add_argument("--observation", required=True, type=Path)
        else:
            cmd.add_argument("--root", required=True)
            cmd.add_argument("--environment", required=True)
            cmd.add_argument("--plan-file", required=True, type=Path)
            cmd.add_argument("--selection", type=Path)
    try:
        run(cli.parse_args())
    except Rejected as error:
        sys.exit(f"Workload capacity refused ({error})")
    except (OSError, KeyError, ValueError, TypeError, IndexError, AttributeError, RecursionError, OverflowError):
        sys.exit("Workload capacity refused (incomplete or invalid evidence)")


if __name__ == "__main__":
    main()
