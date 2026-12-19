"""Size physical host resources for independently selected VM and outage populations.

These are arithmetic lower bounds. The placement check still has to accommodate
whole VMs together on eligible survivors, including after any approved drain.
"""

from collections import Counter
from fractions import Fraction
from math import ceil

from proxmox_capacity import name, require, valid_id


_RESOURCES = ("physicalCores", "memoryMiB", "localGiB")


def policy(pool):
    """Keep the one planned absence separate from the simultaneous SLA loss budget."""
    sizing = pool.get("sizing")
    topology = pool.get("topology")
    plan = pool.get("restorationPlan")
    require(isinstance(sizing, dict) and isinstance(topology, dict) and isinstance(plan, dict)
            and isinstance(plan.get("sla"), dict), "missing-hardware-policy")
    sla = plan["sla"]
    losses, first = sla.get("requiredHostLosses"), sla.get("firstHostDeadlineSeconds")
    require(valid_id(losses) and valid_id(first) and valid_id(sla.get("protectionDeadlineSeconds"))
            and first <= sla["protectionDeadlineSeconds"], "invalid-host-restoration-sla")
    minimum, count = sizing.get("minimumOnlineHosts"), topology.get("hostCount")
    unavailable = losses + int(topology.get("profile") == "maintenance")
    require(topology.get("profile") in ("ha", "maintenance") and valid_id(count)
            and valid_id(minimum) and count - unavailable >= minimum >= 2, "insufficient-online-hosts")
    peak, target = sizing.get("cpuPeakPercent", 100), sizing.get("cpuTargetPercent")
    growth, cap = sizing.get("growthPercent"), sizing.get("cpuRatioCapPercent")
    require(type(growth) is int and growth >= 0 and valid_id(cap) and cap >= 100
            and valid_id(peak) and peak <= 100 and valid_id(target) and target <= 100,
            "invalid-hardware-sizing")
    require(peak == 100 or name(sizing.get("cpuEvidence")), "missing-cpu-evidence")
    return {"losses": losses, "unavailable": unavailable, "growthPercent": growth,
            "cpuPeakPercent": peak, "cpuTargetPercent": target, "cpuRatioCapPercent": cap,
            "minimumOnlineHosts": minimum, "firstHostDeadlineSeconds": first}


def _net(row):
    installed, reserved = row.get("capacity"), row.get("reserved")
    require(isinstance(installed, dict) and isinstance(reserved, dict)
            and installed.keys() == reserved.keys() == set(_RESOURCES)
            and all(type(installed[k]) is int and type(reserved[k]) is int
                    and 0 <= reserved[k] <= installed[k] for k in _RESOURCES), "invalid-capacity-or-reserve")
    return {key: installed[key] - reserved[key] for key in _RESOURCES}


def _cost(policy):
    """Exact net physical units per demand unit, including growth once in both directions."""
    growth = 100 + policy["growthPercent"]
    cores = max(Fraction(growth, policy["cpuRatioCapPercent"]),
                Fraction(growth * policy["cpuPeakPercent"], 100 * policy["cpuTargetPercent"]))
    return {"physicalCores": cores, "memoryMiB": Fraction(growth, 100), "localGiB": Fraction(growth, 100)}


def budgets(row, policy):
    """Return admission limits in whole vCPUs, MiB and GiB after host reserves."""
    net, cost = _net(row), _cost(policy)
    return {"cpu": net["physicalCores"] // cost["physicalCores"],
            "memoryMiB": net["memoryMiB"] // cost["memoryMiB"],
            "localGiB": net["localGiB"] // cost["localGiB"]}


def _demand(reviews, vms):
    """Count the effective projections once per VMID. Cores already include sockets."""
    counts = Counter()
    demand = dict(vcpu=0, memoryMiB=0, localGiB=0, diskGiB=0, bootGiB=0, dataGiB=0)
    seen = set()
    for review in reviews.values():
        for vm in review["workloads"]:
            key = str(vm["vmid"])
            require(key in vms and key not in seen, "inconsistent-sizing-membership")
            seen.add(key)
            guest = vms[key]
            sizing = vm.get("sizing")
            require(isinstance(sizing, dict) and "size" in sizing and valid_id(sizing.get("sockets"))
                    and (name(sizing["size"]) or (sizing["size"] is None and sizing.get("source") == "explicit")),
                    "invalid-guest-sizing")
            require(valid_id(vm["cores"]) and vm["cores"] % sizing["sockets"] == 0
                    and valid_id(vm["memoryMiB"]) and guest["cpu"] == vm["cores"]
                    and guest["memoryMiB"] == vm["memoryMiB"], "inconsistent-guest-sizing")
            boot, data = sizing.get("bootGiB"), sizing.get("dataGiB")
            require(valid_id(boot) and isinstance(data, dict) and "scsi0" not in data
                    and all(name(port) and valid_id(n) for port, n in data.items())
                    and valid_id(vm["diskGiB"]) and boot + sum(data.values()) == vm["diskGiB"]
                    and type(guest["localGiB"]) is int and 0 <= guest["localGiB"] <= vm["diskGiB"],
                    "inconsistent-sizing-disks")
            counts[sizing["size"] or "explicit"] += 1
            demand["vcpu"] += vm["cores"]
            demand["memoryMiB"] += vm["memoryMiB"]
            demand["localGiB"] += guest["localGiB"]
            demand["diskGiB"] += vm["diskGiB"]
            demand["bootGiB"] += boot
            demand["dataGiB"] += sum(data.values())
    require(seen and seen == vms.keys(), "incomplete-sizing-membership")
    return demand, dict(sorted(counts.items()))


def report(pool, reviews, vms, policy):
    """Compare required totals, a homogeneous purchase floor and the actual host mix.

    The limiting survivor set may differ for CPU, RAM and local disks. For identical
    hosts each resource must cover both the rounded average and the largest single
    guest. Use the largest declared host reserve in each dimension for installed size.
    """
    rows = list(pool["limits"].values())
    require(len(rows) == pool["topology"]["hostCount"], "incomplete-sizing-hosts")
    survivors = len(rows) - policy["unavailable"]
    net = [_net(row) for row in rows]
    demand, counts = _demand(reviews, vms)
    cost = _cost(policy)
    total, per_host, installed, worst = {}, {}, {}, {}
    for key in _RESOURCES:
        quantity = demand["vcpu" if key == "physicalCores" else key]
        largest = max(vm["cpu" if key == "physicalCores" else key] for vm in vms.values())
        units = max(largest, (quantity + survivors - 1) // survivors)
        total[key] = ceil(quantity * cost[key])
        per_host[key] = ceil(units * cost[key])
        installed[key] = per_host[key] + max(row["reserved"][key] for row in rows)
        worst[key] = sum(sorted(host[key] for host in net)[:survivors])
    return {"policy": policy, "demand": demand, "bySize": counts, "survivingHosts": survivors,
            "minimumNet": total, "minimumNetPerHost": per_host, "minimumInstalledPerHost": installed,
            "worstSurvivingNet": worst}
