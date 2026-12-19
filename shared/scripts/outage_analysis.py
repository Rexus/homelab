"""Join one fixed workload placement with the providers surviving each exact outage."""

from collections import Counter
from math import comb

from ceph_capacity import outage_storage
from proxmox_capacity import require
from quorum import voting_report
from workload_capacity import assess_workloads


def _losses(report):
    for host, case in report["losses"].items():
        yield (host,), case
    for case in report.get("multipleLosses", ()):
        yield tuple(case["hosts"]), case


def cases(report):
    """Yield the healthy selection, ordinary losses, drains and their distinct interruptions."""
    yield None, (), report["healthy"]
    for failed, case in _losses(report):
        yield None, failed, case
    for target, drain in report["drains"].items():
        yield target, (), drain
        if "evacuationTargets" in drain:
            for failed, case in _losses(drain):
                yield target, failed, case


def _coverage(count, budget, maintenance):
    def losses(n):
        return sum(comb(n, k) for k in range(1, budget + 1))

    return 1 + losses(count) + (count * (1 + losses(count - 1)) if maintenance else 0)


def verify_return_capacity(selected, sample, incident, online, review):
    """Check fresh space against the reconstructed demand before crediting first return."""
    readings = sample.get("cephRebuild")
    stores = review["sizing"]["ceph"]
    expected = {key for key, store in selected["storage"].items() if store["kind"] == "ceph"}
    if (review["poolSHA256"] != sample["bindingSHA256"]
            or review["modelSourcesSHA256"] != selected["modelSourcesSHA256"]
            or review["assessment"]["status"] != "passed" or not expected
            or not isinstance(readings, dict) or readings.keys() != stores.keys() or stores.keys() != expected):
        return False
    still_failed = set(incident["failedHosts"]) - {incident["firstHost"]["nodeName"]}
    eligible = online - still_failed - {incident.get("maintenanceTarget")}
    for key, budget in stores.items():
        store = selected["storage"][key]
        hosts = eligible & {disk["host"] for disk in store["osds"]}
        row = readings[key]
        if (row["survivingHosts"] != sorted(hosts) or len(hosts) < store["size"]
                or row.get("headroomVerified") is not True
                or type(row["rebuildLogicalGiB"]) is not int
                or row["rebuildLogicalGiB"] < budget["requiredGiB"]):
            return False
    return True


def _storage_cases(project, absent, failed):
    """Keep initial survival independent of every possible first safe return."""
    stores = project(absent)
    if not stores:
        return stores
    for row in stores.values():
        if not row["survivingManagers"]:
            row["blockers"].append("lost-ceph-management")
            row["passed"] = False
    if all(row["requireRebuildWhileDown"] for row in stores.values()):
        return stores
    for node in failed:
        # A planned absence remains excluded. No other failed member has returned.
        restored = project(absent - {node}, rebuild_required=True)
        for key, row in restored.items():
            initial = stores[key]
            if initial["requireRebuildWhileDown"]:
                continue
            initial.setdefault("firstReturns", {})[node] = {
                field: row[field] for field in ("survivingHosts", "rebuildLogicalGiB", "canRebuildWhileDown",
                                                "lostRawGiB", "survivingFreeRawGiB", "additionalRawGiB")
                if field in row}
            if not row["canRebuildWhileDown"]:
                initial["passed"] = False
                if "insufficient-rebuild-at-first-return" not in initial["blockers"]:
                    initial["blockers"].append("insufficient-rebuild-at-first-return")
    return stores


def limit_local_moves(hosts, vms, inventory, growth):
    """Cap additional incoming local disks at measured space after pending work and growth."""
    if not inventory or "storage" not in inventory:
        return
    resident = Counter()
    for vm in vms.values():
        resident[vm["host"]] += vm["localGiB"]
    for node, host in hosts.items():
        space = inventory["storage"]["budgets"]["local/" + node]
        extra = (space["availableGiB"] - space["additionalGiB"]) * 100 // (100 + growth)
        host["localGiB"] = min(host["localGiB"], resident[node] + extra)


def assess_outages(pool, hosts, vms, groups, totals, policy, inventory, *, search_limit=100000):
    """Project approved losses. No projected return or SLA deadline is an observed verdict."""
    maintenance = pool["topology"]["profile"] == "maintenance"
    budget = policy["losses"]
    limit_local_moves(hosts, vms, inventory, policy["growthPercent"])
    report = assess_workloads(hosts, vms, groups, maintenance=maintenance, failure_budget=budget,
                              full_report=True, search_limit=search_limit)
    if "remaining" not in report:  # Initial assignment failed. There is no evacuation to simulate.
        return report
    report["healthy"] = dict(status="passed", groups=report.pop("groups"), remaining=report.pop("remaining"))
    ceph = outage_storage(pool, totals, policy["growthPercent"], inventory=inventory)
    replicas = {key: (set(row["replicaHosts"]), row["minimumOnline"])
                for key, row in pool["storage"].items() if row["kind"] == "shared"}
    # Only independently qualified external votes are admitted by check_domains.
    # Readback still requires evidence of reachability.
    witnesses = {k: True for k, v in pool["voting"].items() if v["externalVote"]}
    plan = pool["restorationPlan"]
    report["restoration"] = {
        "owner": plan["responsibleOwner"], "procedure": plan["procedure"],
        "slaRevision": plan["sla"]["revision"], "startEvent": plan["sla"]["startEvent"],
        "deadlinesSeconds": {k: plan["sla"][k + "DeadlineSeconds"] for k in ("service", "firstHost", "protection")},
        "verdict": "not-assessed",
    }
    checked = blocked = 0
    for target, failed, case in cases(report):
        absent = frozenset(failed) | ({target} if target else set())
        require(len(absent) == len(failed) + int(bool(target)) and absent <= hosts.keys(),
                "inconsistent-outage-membership")
        online = hosts.keys() - absent
        votes = voting_report(pool["voting"], hosts, online=online, external_reachable=witnesses)
        require(votes, "invalid-outage-votes")
        stores = _storage_cases(ceph, absent, failed)
        for key, (members, floor) in replicas.items():
            available = len(members & online)
            stores[key] = dict(survivingHosts=available, minimumOnline=floor, passed=available >= floor,
                               blockers=[] if available >= floor else ["insufficient-storage-domains"])
        # A feasible evacuation may still be unable to support all subsequent losses.
        drained = target is not None and not failed
        workload = "passed" if drained and "evacuationTargets" in case else case["status"]
        blockers = [] if workload == "passed" else [case["reason"]]
        if not all(row["retained"] for row in votes.values()):
            blockers.append("insufficient-host-quorum")
        for row in stores.values():
            blockers.extend(row["blockers"])
        case.update(remainingHosts=len(online), voting=votes, storage=stores,
                    workloadStatus=workload, blockers=sorted(set(blockers)))
        if failed:
            # Recover failed members first. An excluded maintenance target is never a substitute.
            case["recovery"] = dict(failedHosts=list(failed), requalifyHosts=len(hosts) - int(bool(target)))
            if target:
                case["recovery"]["maintenanceTarget"] = target
        if blockers and case["status"] == "passed":
            case.update(status="blocked", reason=blockers[0])
        if workload == "inconclusive":
            if drained:
                case["drainStatus"] = "inconclusive"
            continue
        if drained:
            case["drainStatus"] = "blocked" if blockers else "passed"
        checked += 1
        if blockers:
            blocked += 1
            if target and failed and report["drains"][target]["status"] == "passed":
                report["drains"][target].update(status="blocked", reason="interrupted-maintenance-unsafe")
            if report["status"] == "passed":
                report.update(status="blocked", reason=blockers[0],
                              witness={"maintenanceTarget": target, "failedHosts": list(failed)})
    expected = _coverage(len(hosts), budget, maintenance)
    report["coverage"] = dict(expected=expected, assessed=checked, refused=blocked, complete=checked == expected)
    if checked != expected and report["status"] == "passed":
        report.update(status="inconclusive", reason="missing-outage-cases")
    return report
