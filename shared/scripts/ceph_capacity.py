"""Screen a replicated Ceph pool using the selected host failure domain.

Capacity assumes rebalancing of whole GiB units. It is an upper bound on placement,
not evidence of an actual CRUSH map, PG distribution, backfill or recovery time.
"""

from collections import Counter

from proxmox_capacity import host_slots, name, require, valid_id
from quorum import quorum_retained


GIB = 1024 ** 3


def recovery_gib(used_bytes):
    """Round once after summing occupied bytes on the unavailable storage hosts."""
    return (used_bytes + GIB - 1) // GIB


def rebuild_absences(backing, losses):
    """Keep the drain and every other loss excluded when the first failed host returns."""
    immediate = backing.get("requireRebuildWhileDown")
    require(type(immediate) is bool, "unqualified-ceph-pool")
    return losses if immediate else max(0, losses - 1)


def storage_headroom(available, additional, recovery=0):
    """Apply StorageHeadroom to one budget, with all quantities in the same GiB basis."""
    return additional >= 0 and recovery >= 0 and available >= additional + recovery


def _nonnegative(value):
    return type(value) is int and value >= 0


def _device_budgets(storage, store, hosts):
    """Credit each OSD and physical medium only once across all declared Ceph stores."""
    identifiers, media = set(), set()
    raw = reserved = 0
    budgets = Counter()
    for key, backing in storage.items():
        require(isinstance(backing, dict), "invalid-storage-backing")
        if backing.get("kind") != "ceph":
            continue
        devices = backing.get("osds")
        require(isinstance(devices, list) and devices, "missing-ceph-devices")
        for device in devices:
            require(isinstance(device, dict)
                    and device.keys() == {"id", "host", "mediaId", "rawGiB", "reservedGiB"}
                    and all(name(device[k]) for k in ("id", "host", "mediaId"))
                    and device["host"] in hosts and valid_id(device["rawGiB"])
                    and _nonnegative(device["reservedGiB"]) and device["reservedGiB"] < device["rawGiB"],
                    "invalid-ceph-device")
            identity, medium = device["id"].casefold(), device["mediaId"].casefold()
            require(identity not in identifiers and medium not in media, "duplicate-ceph-device")
            identifiers.add(identity)
            media.add(medium)
            if key == store:
                raw += device["rawGiB"]
                reserved += device["reservedGiB"]
                budgets[device["host"]] += device["rawGiB"] - device["reservedGiB"]
    return raw, reserved, budgets


def _monitors(pool, backing, hosts, losses):
    domain = backing.get("monitorDomain")
    voting = pool.get("voting")
    require(name(domain) and domain != "cluster" and isinstance(voting, dict)
            and isinstance(voting.get(domain), dict), "missing-ceph-monitors")
    group = voting[domain]
    nodes = group.get("nodes")
    require(group.get("externalVote") is False and isinstance(nodes, list) and nodes
            and all(name(h) and h in hosts for h in nodes) and len(nodes) == len(set(nodes)),
            "invalid-ceph-monitors")
    require(quorum_retained(len(nodes), group.get("quorum"), len(nodes) - losses),
            "insufficient-ceph-monitor-quorum")
    return set(nodes), group["quorum"]


def manager_hosts(pool, hosts):
    """Resolve distinct active and standby host candidates once per monitor domain."""
    domains = set()
    for backing in pool["storage"].values():
        require(isinstance(backing, dict), "invalid-storage-backing")
        if backing.get("kind") == "ceph":
            domain = backing.get("monitorDomain")
            require(name(domain) and domain != "cluster", "missing-ceph-monitors")
            domains.add(domain)
    selected = pool.get("cephManagers", {})
    require(isinstance(selected, dict) and selected.keys() == domains, "unmatched-ceph-manager-domains")
    for members in selected.values():
        require(isinstance(members, list) and len(members) >= 2 and all(name(h) and h in hosts for h in members)
                and len({h.casefold() for h in members}) == len(members), "invalid-ceph-manager-hosts")
    return {domain: sorted(members) for domain, members in selected.items()}


def _fabric(pool, store, hosts, required):
    """The Homelab selection qualifies both storage paths outside guest SDN."""
    paths = pool["storage"][store].get("fabric")
    limits = pool.get("limits")
    require(isinstance(limits, dict) and limits.keys() == hosts
            and all(isinstance(row, dict) and isinstance(row.get("storage"), list) for row in limits.values()),
            "missing-ceph-client-scope")
    clients = {node for node, row in limits.items() if store in row["storage"]}
    require(isinstance(paths, dict) and (required | clients) <= paths.keys() <= hosts, "missing-ceph-fabric")
    pairs = set()
    for path in paths.values():
        require(isinstance(path, dict)
                and path.keys() == {"hostFabric", "qualified", "publicVlan", "clusterVlan"}
                and path["hostFabric"] is True and path["qualified"] is True
                and all(valid_id(path[k]) and path[k] <= 4094 for k in ("publicVlan", "clusterVlan"))
                and path["publicVlan"] != path["clusterVlan"], "invalid-ceph-fabric")
        pairs.add((path["publicVlan"], path["clusterVlan"]))
    require(len(pairs) == 1, "inconsistent-ceph-fabric")


def logical_capacity(descending, copies):
    """Largest logical GiB count with each copy on a different physical host.

    The largest j hosts together can hold at most j copies of any GiB. Every other
    copy must fit on the remaining hosts. Check all such bounds including j = 0.
    """
    if len(descending) < copies:
        return 0
    remaining = sum(descending)
    limit = remaining // copies
    for j in range(1, copies):
        remaining -= descending[j - 1]
        limit = min(limit, remaining // (copies - j))
    return limit


def _net_by_host(budgets, headroom):
    return {node: n * (100 - headroom) // 100 for node, n in budgets.items()}


def _growth_gib(logical_gib, growth_percent):
    return (logical_gib * growth_percent + 99) // 100


def assess_ceph(pool, store, logical_gib, losses, growth_percent):
    """Charge growth once, rounding demand up and net headroom-adjusted host budgets down.

    The outage count includes any planned drain. Removing the largest host budgets
    gives the smallest possible surviving capacity. Monitor losses are checked
    independently against the configured voter set.
    """
    require(_nonnegative(logical_gib) and _nonnegative(losses) and _nonnegative(growth_percent),
            "invalid-ceph-demand")
    require(isinstance(pool, dict) and name(store) and isinstance(pool.get("storage"), dict)
            and isinstance(pool["storage"].get(store), dict), "missing-ceph-store")
    backing = pool["storage"][store]
    require(backing.keys() <= {"kind", "qualified", "failureDomain", "monitorDomain", "poolName", "size", "minSize",
                               "headroomPercent", "requireRebuildWhileDown", "osds", "fabric", "clusterFsid"}
            and backing.get("kind") == "ceph" and backing.get("qualified") is True
            and ("poolName" not in backing or name(backing["poolName"]))
            and ("clusterFsid" not in backing or name(backing["clusterFsid"]))
            and backing.get("failureDomain") == "host",
            "unqualified-ceph-pool")
    rebuild_losses = rebuild_absences(backing, losses)
    size, minimum = backing.get("size"), backing.get("minSize")
    headroom = backing.get("headroomPercent", 20)
    require(valid_id(size) and valid_id(minimum) and 2 <= minimum <= size
            and _nonnegative(headroom) and headroom < 100, "invalid-ceph-policy")
    require(isinstance(pool.get("hosts"), list) and pool["hosts"]
            and all(isinstance(h, dict) and {"nodeName", "physicalHostId"} <= h.keys() for h in pool["hosts"]),
            "invalid-ceph-hosts")
    hosts = set(host_slots(pool, len(pool["hosts"])))
    raw, reserved, budgets = _device_budgets(pool["storage"], store, hosts)
    require(len(budgets) >= size, "insufficient-ceph-hosts")
    surviving_copies = size - losses
    require(surviving_copies >= minimum, "insufficient-ceph-copies")
    monitors, quorum = _monitors(pool, backing, hosts, losses)
    managers = manager_hosts(pool, hosts)[backing["monitorDomain"]]
    _fabric(pool, store, hosts, monitors | set(managers) | budgets.keys())
    # MGR host coverage is independent of MON quorum and client I/O. Active and standby
    # daemon health still requires observation even when a host survives.
    surviving_managers = max(0, len(managers) - losses)

    growth = _growth_gib(logical_gib, growth_percent)
    required = logical_gib + growth
    usable = sorted(_net_by_host(budgets, headroom).values(), reverse=True)
    require(min(usable) > 0, "empty-ceph-host-budget")
    survivors = usable[losses:]
    capacity = logical_capacity(usable, size)
    degraded = logical_capacity(survivors, surviving_copies)
    rebuild = logical_capacity(survivors, size)
    require(required <= capacity and required <= degraded, "insufficient-ceph-capacity")
    can_rebuild = len(survivors) >= size and required <= rebuild
    # Even a deferred policy requires space for every replica. Only a failed host
    # may return before this check. Do not credit it to the earlier I/O or vote floor.
    rebuild_hosts = usable[rebuild_losses:]
    rebuild_capacity = logical_capacity(rebuild_hosts, size)
    require(len(rebuild_hosts) >= size and required <= rebuild_capacity, "insufficient-ceph-rebuild-capacity")
    return {
        **({"poolName": backing["poolName"]} if "poolName" in backing else {}),
        "logicalGiB": logical_gib, "growthGiB": growth, "requiredGiB": required,
        "size": size, "minSize": minimum, "headroomPercent": headroom,
        "osdCount": len(backing["osds"]), "storageHosts": len(usable),
        "rawGiB": raw, "reservedGiB": reserved, "usableGiB": sum(usable), "logicalCapacityGiB": capacity,
        "survivingHosts": len(survivors), "survivingCopies": surviving_copies,
        "survivingUsableGiB": sum(survivors), "survivingLogicalGiB": degraded,
        "rebuildLogicalGiB": rebuild, "canRebuildWhileDown": can_rebuild,
        "requireRebuildWhileDown": backing["requireRebuildWhileDown"],
        "rebuildAbsentHosts": rebuild_losses, "rebuildCapacityGiB": rebuild_capacity,
        "monitorCount": len(monitors), "survivingMonitors": len(monitors) - losses, "monitorQuorum": quorum,
        "managerHosts": managers, "managerCount": len(managers), "survivingManagers": surviving_managers,
        "managerCoverageRetained": surviving_managers > 0,
    }


def _observed_outages(pool, store, inventory, copies, minimum):
    """Index the verified acting map once. No credit for re-peering or repair between losses."""
    require(isinstance(inventory, dict) and inventory.get("storage", {}).get("sharedDatastore") == store,
            "missing-observed-storage")
    reading = inventory["storage"]
    sample = pool["inventoryEvidence"]["cluster"]
    nodes = {o["id"]: o["host"] for o in sample["cluster"]["osds"]}
    pgs = sample["placement"]["pgs"]
    space = reading["osdSpaceByHost"]
    require(len(pgs) == reading["pgCount"] and set(nodes.values()) == space.keys(),
            "incomplete-observed-storage")
    by_host = {h: [] for h in space}
    for index, pg in enumerate(pgs):
        for osd in pg["acting"]:
            by_host[nodes[osd]].append(index)
    free = sum(row["freeRawGiB"] for row in space.values())
    additional = reading["budgets"]["shared"]["additionalGiB"] * copies

    def project(absent):
        down = absent & space.keys()
        lost = Counter(index for host in down for index in by_host[host])
        return {
            "pgCount": len(pgs), "impactedPGs": len(lost),
            "belowMinSizePGs": sum(copies - n < minimum for n in lost.values()),
            "minimumObservedCopies": copies - max(lost.values(), default=0),
            "lostRawGiB": recovery_gib(sum(space[h]["usedRawBytes"] for h in down)),
            "survivingFreeRawGiB": free - sum(space[h]["freeRawGiB"] for h in down),
            "additionalRawGiB": additional,
        }

    return project


def _store_projection(pool, store, hosts, logical_gib, growth_percent, inventory):
    backing = pool["storage"][store]
    copies, minimum = backing["size"], backing["minSize"]
    immediate = backing["requireRebuildWhileDown"]
    _, _, budgets = _device_budgets(pool["storage"], store, hosts)
    net = _net_by_host(budgets, backing.get("headroomPercent", 20))
    ordered = sorted(net, key=net.get, reverse=True)
    required = logical_gib + _growth_gib(logical_gib, growth_percent)
    monitors, quorum = _monitors(pool, backing, hosts, 0)
    managers = set(pool["cephManagers"][backing["monitorDomain"]])
    observed = (_observed_outages(pool, store, inventory, copies, minimum)
                if "storageQualification" in pool else None)

    def project(absent, rebuild_required):
        if rebuild_required is None:
            rebuild_required = immediate
        survivors = [net[h] for h in ordered if h not in absent]
        # A favorable PG sample cannot relax the guarantee for any legal host placement.
        guaranteed = max(0, copies - len(absent & net.keys()))
        capacity_copies = max(guaranteed, minimum)
        degraded = logical_capacity(survivors, capacity_copies)
        rebuild = logical_capacity(survivors, copies)
        can_rebuild = len(survivors) >= copies and required <= rebuild
        votes = len(monitors - absent)
        blockers = []
        if not quorum_retained(len(monitors), quorum, votes):
            blockers.append("insufficient-ceph-monitor-quorum")
        if guaranteed < minimum:
            blockers.append("insufficient-ceph-copies")
        if required > degraded:
            blockers.append("insufficient-ceph-capacity")
        if rebuild_required and not can_rebuild:
            blockers.append("insufficient-ceph-rebuild-capacity")
        details = observed(absent) if observed else {}
        if details:
            if details["belowMinSizePGs"]:
                blockers.append("pg-below-min-size")
            if not storage_headroom(details["survivingFreeRawGiB"], details["additionalRawGiB"], details["lostRawGiB"]):
                can_rebuild = False
                if rebuild_required:
                    blockers.append("insufficient-storage-headroom")
        return {
            "passed": not blockers, "blockers": blockers, **details,
            "survivingMonitors": votes, "monitorQuorum": quorum, "survivingManagers": len(managers - absent),
            "survivingHosts": len(survivors), "survivingCopies": guaranteed, "minSize": minimum,
            "requiredGiB": required, "capacityCopies": capacity_copies, "survivingLogicalGiB": degraded,
            "rebuildLogicalGiB": rebuild, "requireRebuildWhileDown": immediate, "rebuildRequired": rebuild_required,
            "canRebuildWhileDown": can_rebuild,
        }

    return project


def outage_storage(pool, totals, growth_percent, *, inventory=None):
    """Project exact physical outages after healthy store and inventory checks.

    Use one pool revision, including its validated inventoryEvidence. These diagnostics
    supplement the independent worst-case admission screen in assess_ceph. Pass
    rebuild_required=True for the post-return population, even for deferred stores.
    """
    hosts = set(pool["limits"])
    stores = {key: _store_projection(pool, key, hosts, totals[key], growth_percent, inventory)
              for key, row in pool["storage"].items() if row["kind"] == "ceph"}

    def project(absent, *, rebuild_required=None):
        require(isinstance(absent, (set, frozenset)) and absent <= hosts, "invalid-ceph-outage")
        require(rebuild_required is None or type(rebuild_required) is bool, "invalid-rebuild-override")
        return {key: report(absent, rebuild_required) for key, report in stores.items()}

    return project
