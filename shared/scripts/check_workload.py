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
from check_restoration import parse_json, read_json
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, unique_fields, valid_id
from workload_capacity import RESOURCES, assess_workloads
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
    rows = planned_workloads(plan)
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


def host_limits(pool):
    hosts = approved_hosts(pool)
    require(hosts.keys() == pool["limits"].keys() and pool["inventoryComplete"] is True,
            "incomplete-host-inventory")
    result = {}
    local = {key for key, store in pool["storage"].items() if store["kind"] == "local"}
    for node, row in pool["limits"].items():
        require(len(local.intersection(row["storage"])) <= 1, "multiple-local-capacity-domains")
        require(row["physicalHostId"] == hosts[node] and row["online"] is True
                and row["pathsVerified"] is True, "unqualified-host-or-path")
        result[node] = {k: net(row["capacity"][k], row["reserved"][k]) for k in RESOURCES}
        result[node].update(networks=row["networks"], storage=row["storage"])
    return result


def check_domains(pool, hosts, maintenance):
    """Check all outages analytically. The worst case removes distinct in-pool domains first."""
    losses = 2 if maintenance else 1

    def domains(nodes):
        require(isinstance(nodes, list) and len(nodes) == len(set(nodes)) > 0
                and set(nodes) <= hosts.keys(), "unknown-or-duplicate-domain")
        return len(nodes)

    voting = pool["voting"]
    require("cluster" in voting, "missing-cluster-votes")
    for key, group in voting.items():
        n = domains(group["nodes"])
        witness = group["externalVote"]
        require(name(key) and type(witness) is bool
                and (not witness or group.get("externalVoteQualified") is True), "unqualified-external-vote")
        votes = n + int(witness)
        quorum = group["quorum"]
        require(valid_id(quorum) and votes // 2 < quorum <= votes - min(n, losses), "insufficient-host-quorum")

    for store, backing in pool["storage"].items():
        kind = backing["kind"]
        require(name(store) and kind in ("shared", "external", "local")
                and backing["qualified"] is True, "unqualified-storage")
        if kind == "shared":
            floor = backing["minimumOnline"]
            require(valid_id(floor) and domains(backing["replicaHosts"]) - losses >= floor,
                    "insufficient-storage-domains")
        if kind == "local":
            require(backing["recoveryVerified"] is True, "no-independent-disk-recovery")


def workload_inputs(pool, reviews, scope):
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
                        pool["maxAgeSeconds"])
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
    for store, backing in storage.items():
        if backing["kind"] != "local":
            require(totals[store] <= net(backing["capacityGiB"], backing["reservedGiB"]),
                    "insufficient-shared-storage")
    return vms, groups, totals


def assess_pool(pool, reviews, baseline):
    scope = host_scope(pool, baseline)
    require(valid_id(pool["maxAgeSeconds"]) and pool["exclusiveChange"] is True,
            "missing-change-control-or-inventory-window")
    check_freshness(pool, datetime.min.replace(tzinfo=timezone.utc), pool["maxAgeSeconds"])
    hosts = host_limits(pool)
    maintenance = pool["topology"]["profile"] == "maintenance"
    check_domains(pool, hosts, maintenance)
    vms, groups, totals = workload_inputs(pool, reviews, scope)
    result = assess_workloads(hosts, vms, groups, maintenance=maintenance)
    require(result["status"] == "passed", result.get("reason", "incomplete-workload-search"))
    return {"topologySHA256": scope, "profile": pool["topology"]["profile"],
            "modelSourcesSHA256": pool["modelSourcesSHA256"], "netBudgets": hosts,
            "reviews": reviews, "sharedGiB": totals, "assessment": result}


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


def readback(observation, receipt, raw, pool):
    """Match independent post-apply observations before accepting placement evidence."""
    applied = timestamp(observation["appliedAt"])
    require(observation["receiptSHA256"] == hashed(raw) and observation["inventoryComplete"] is True
            and applied >= max(timestamp(r["plannedAt"]) for r in receipt["reviews"].values()),
            "unmatched-apply-evidence")
    check_freshness(observation, max(applied, timestamp(pool["observedAt"])), pool["maxAgeSeconds"])
    for field in ("limits", "voting", "storage"):
        require(canonical(observation[field]) == canonical(pool[field]), "changed-provider-capacity")
    expected = {}
    for review in receipt["reviews"].values():
        for vm in review["workloads"]:
            expected[vm["vmid"]] = {k: v for k, v in vm.items() if k != "address"} | {"running": True}
    actual = unique_fields((row["vmid"], row) for row in observation["guests"])
    require(canonical(actual) == canonical(expected), "unmatched-guest-inventory")
    return {"status": "matched", "observedAt": observation["observedAt"], "receiptSHA256": hashed(raw)}


def run(args):
    baseline = model()
    raw = args.pool.read_bytes()
    pool = parse_json(raw)
    inputs = [args.pool]
    if args.command == "observe":
        report = args.receipt.read_bytes()
        saved = parse_json(report)
        root = saved["root"]
        current = saved["reviews"][root]
        inputs.extend((args.receipt, args.observation))
    else:
        root = args.root
        inputs.append(args.plan_file)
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
        if args.command == "observe":
            require(canonical(saved) == canonical(result), "changed-pool-review")
            result = readback(read_json(args.observation), saved, report, pool)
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
