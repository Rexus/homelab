#!/usr/bin/env python3
"""Evaluate a private, complete set of VM reviews against the selected hardware and native rules."""

import argparse
from pathlib import Path
import sys

from check_topology import capacity, native_assessment
from check_restoration import parse_json
from check_workload import assess_pool, canonical, hashed, peer_reviews
from outage_analysis import cases
from proxmox_capacity import Rejected, require
from topology_comparison import compare, comparison_scope


def expression(predicate, *inputs):
    # All arguments come from validated integer commitments, never from site identifiers.
    def literal(value):
        if type(value) is bool:
            return str(value).lower()
        if isinstance(value, list):
            return "(" + ", ".join(literal(n) for n in value) + ")"
        require(type(value) is int and value >= 0, "invalid-sizing-input")
        return str(value)
    return "PlatformConfiguration::" + predicate + "(" + ", ".join(map(literal, inputs)) + ")"


def outage_checks(result):
    """Reduce equivalent population counts and the lowest available votes per floor.

    Numerical arguments only. The Python assessment retains identities and placement
    witnesses. Grouping identical predicates keeps large pools within the native mask.
    """
    assessment = result["assessment"]
    if "healthy" not in assessment:
        return []
    counts, votes = set(), {}
    policy = result["sizing"]["policy"]
    for target, failed, row in cases(assessment):
        counts.add((int(target is not None), len(failed), row["remainingHosts"]))
        for domain in row["voting"].values():
            floor = (domain["configuredVotes"], domain["requiredVotes"])
            votes[floor] = min(votes.get(floor, floor[0]), domain["availableVotes"])
    populations = [expression("OutagePopulation", len(result["netBudgets"]), result["profile"] == "maintenance",
                              drained, failed, policy["losses"], available, policy["minimumOnlineHosts"])
                   for drained, failed, available in sorted(counts)]
    return populations + [expression("QuorumRetained", *floor, live) for floor, live in sorted(votes.items())]


def sizing_checks(result):
    """Preserve duplicate quantities and one position per VM, including identical peers."""
    rows = [vm for _, review in sorted(result["reviews"].items()) for vm in review["workloads"]]
    report = result["sizing"]
    policy, total, net = report["policy"], report["demand"], report["worstSurvivingNet"]
    growth = policy["growthPercent"]
    checks = {
        "survivors": expression("SurvivingPopulation", len(result["netBudgets"]),
                                result["profile"] == "maintenance", policy["losses"],
                                policy["minimumOnlineHosts"]),
        "guestCpu": expression("CpuCapacity", total["vcpu"], growth, net["physicalCores"],
                               policy["cpuPeakPercent"], policy["cpuTargetPercent"], policy["cpuRatioCapPercent"]),
        "guestRam": expression("UnsharedCapacity", total["memoryMiB"], growth, net["memoryMiB"]),
        "localDisks": expression("UnsharedCapacity", total["localGiB"], growth, net["localGiB"]),
    }
    for field, key in (("cores", "vcpu"), ("memoryMiB", "memoryMiB"), ("diskGiB", "diskGiB")):
        checks["sum_" + key] = expression("TotalCommitment", len(rows), [vm[field] for vm in rows], total[key])
    if "inventory" in report:
        # The evaluator has one signed 32-bit result mask. Use one bit for the complete
        # host set, independent of pool size. The private report retains every input row.
        hosts = report["inventory"]["hosts"]
        require(len(hosts) == len(result["netBudgets"]) > 0, "missing-host-inventory-check")
        checks["hostInventory"] = " and ".join(
            expression("HostCapacityMatches", row["physicalCores"], row["onlineCores"],
                       row["memoryMiB"], row["usableMiB"])
            for row in hosts)
    checks["survivors"] = " and ".join([checks["survivors"], *outage_checks(result)])
    replicas = [expression("ReplicatedCapacity", store["size"], store["minSize"], store["storageHosts"],
                           policy["unavailable"], store["requiredGiB"],
                           min(store["logicalCapacityGiB"], store["survivingLogicalGiB"]))
                for store in report["ceph"].values()]
    # A quorum refusal can stop the aggregate screen before it reaches any storage.
    # In that case keep the independent replica floor visible in the native verdict.
    if not replicas and "healthy" in result["assessment"]:
        for store in result["assessment"]["healthy"]["storage"].values():
            if "minSize" in store:
                replicas.append(expression("ReplicatedCapacity", store["survivingCopies"], store["minSize"],
                                           store["survivingHosts"], policy["unavailable"],
                                           store["requiredGiB"], store["survivingLogicalGiB"]))
    if "healthy" in result["assessment"]:
        # Preserve timing and the number of domains actually credited. At each
        # population the tightest space bound covers every equivalent return order.
        assessment = result["assessment"]
        for key, store in assessment["healthy"]["storage"].items():
            if "survivingManagers" not in store:
                continue
            samples = [case["storage"][key] for _, _, case in cases(assessment)]
            checks["survivors"] += " and " + expression(
                "ManagerRetained", store["survivingManagers"], min(s["survivingManagers"] for s in samples))
            immediate = store["requireRebuildWhileDown"]
            limits = {}
            for sample in samples:
                survivors = sample["survivingHosts"]
                readings = [sample] if immediate else sample.get("firstReturns", {}).values()
                for row in readings:
                    counts = survivors, row["survivingHosts"] - survivors
                    available = row["rebuildLogicalGiB"]
                    limits[counts] = min(limits.get(counts, available), available)
            for (survivors, returned), available in sorted(limits.items()):
                replicas.append(expression("RebuildAtMilestone", store["survivingCopies"], survivors, returned,
                                           immediate, store["requiredGiB"], available))
    if replicas:
        checks["replicatedStorage"] = " and ".join(replicas)
        storage = report.get("inventory", {}).get("storage")
        if storage is not None:
            budgets = storage["budgets"]
            require("shared" in budgets and len(budgets) >= len(result["netBudgets"]) + 1,
                    "missing-storage-budget")
            checks["replicatedStorage"] += " and " + " and ".join(
                expression("StorageHeadroom", row["availableGiB"], row["additionalGiB"], row["recoveryGiB"])
                for row in budgets.values())
    return checks


def evaluate(projected, pool_hash):
    checks = sizing_checks(projected)
    evidence = native_assessment(checks)
    outcomes = evidence.get("nativeOutcomes", {})
    require(not outcomes or evidence.get("modelSourcesSHA256") == projected["modelSourcesSHA256"],
            "different-native-model-revision")
    complete = (evidence["status"] == "passed" and evidence.get("allMaterialToolInputsUnchanged") is True
                and all(outcomes.get(key) is True for key in checks))
    passed = complete and projected["assessment"]["status"] == "passed"
    summary = {k: projected[k] for k in ("sizing", "assessment", "modelSourcesSHA256", "topologySHA256")}
    summary.update(status="passed" if passed else "blocked", poolSHA256=pool_hash,
                   native={"status": "passed" if complete else "blocked",
                           "outcomes": {key: outcomes.get(key) for key in checks},
                           "tool": evidence.get("tool")})
    return summary


def check_sizing(source, destination, others=()):
    baseline = capacity.model()
    designs, inputs = [], []
    for path in (source, *others):
        raw = path.read_bytes()
        pool = parse_json(raw)
        reviews, peers = peer_reviews(pool, path, None)
        projected = assess_pool(pool, reviews, baseline, design=True)
        designs.append((path, pool, projected, hashed(raw)))
        inputs.extend((path, *peers))
    if others:
        scope = comparison_scope(designs, baseline["cephGuestDatastore"]["datastoreId"])
    results = [evaluate(projected, digest) for _, _, projected, digest in designs]
    # Recheck every candidate after the last native run, including the earliest review.
    latest = capacity.model()
    for path, pool, projected, digest in designs:
        require(hashed(path.read_bytes()) == digest, "pool-changed-during-assessment")
        reviews, _ = peer_reviews(pool, path, None)
        require(canonical(assess_pool(pool, reviews, latest, design=True)) == canonical(projected),
                "inputs-changed-during-assessment")
    summary = compare(scope, results) if others else results[0]
    capacity.write_private(destination, summary, *inputs)
    require(summary["status"] == "passed", "design-blocked-see-private-report")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pool", required=True, type=Path)
    parser.add_argument("--compare-with", type=Path, action="append", default=[],
                        help="Another private maintenance design with the same workload and SLA. Repeat per alternative.")
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    try:
        check_sizing(args.pool, args.output, args.compare_with)
    except Rejected as error:
        sys.exit(f"Hardware sizing refused ({error})")
    except (OSError, KeyError, ValueError, TypeError, IndexError, AttributeError, RecursionError, OverflowError):
        sys.exit("Hardware sizing refused (incomplete inputs or unavailable native assessment)")


if __name__ == "__main__":
    main()
