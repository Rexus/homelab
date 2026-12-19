"""Reconcile PVE stores, BlueStore extents and Ceph maps for one reviewed pool."""

from collections import Counter

from ceph_capacity import GIB, logical_capacity, rebuild_absences, recovery_gib, storage_headroom
from ceph_placement import validate_placement
from hardware_sizing import policy
from osd_media import validate_media
from proxmox_capacity import require
from pve_storage import validate_stores


def propose_storage(rows, sample):
    """Derive stable identities for owner review. Never copy free space into the selection."""
    require(isinstance(sample, dict) and sample.keys() == {"observedAt", "cluster", "placement"},
            "missing-placement-sample")
    cluster = sample["cluster"]
    placement = validate_placement(sample["placement"], cluster)
    pool_id = int(placement["pgs"][0]["id"].split(".")[0])
    require(set(cluster["nodes"]) == rows.keys(), "changed-storage-nodes")
    uuids = {o["id"]: o["uuid"] for o in placement["osds"]}
    datasets, identities = {}, {}
    local_ids = set()
    for node, row in rows.items():
        host = row["host"]
        stores = validate_stores(row.get("stores"), host)
        local, shared = stores["local"], stores["shared"]
        local_ids.add(local["datastoreId"])
        datasets[node] = local["zfsPool"]
        require(shared["datastoreId"] == cluster["datastoreId"] and shared["poolName"] == cluster["poolName"]
                and shared["fsid"] == cluster["fsid"] and shared["poolId"] == pool_id,
                "changed-shared-datastore")
        expected = {o["id"] for o in cluster["osds"] if o["host"] == node}
        if not expected:
            require("media" not in row, "unexpected-osd-media")
            continue
        media = validate_media(row.get("media"), host)
        require(media["fsid"] == cluster["fsid"] and {o["id"] for o in media["osds"]} == expected,
                "changed-osd-membership")
        for osd in media["osds"]:
            require(osd["uuid"] == uuids[osd["id"]], "unmatched-osd-uuid")
            identity = {"uuid": osd["uuid"]}
            for role in ("data", "db", "wal"):
                if role in osd:
                    medium = osd[role]["mediaId"]
                    require(medium not in local["mediaIds"], "shared-local-and-ceph-medium")
                    # The backing selection already owns the data disk ID.
                    if role != "data":
                        identity[role + "MediaId"] = medium
            identities[f"osd.{osd['id']}"] = identity
    require(len(local_ids) == 1, "inconsistent-local-datastore")
    return {"localDatasets": datasets, "osds": identities, "poolId": pool_id,
            **{k: placement[k] for k in ("ruleId", "ruleName", "pgCount")}}


def _demand(reviews, local_id, shared_id, growth, applied):
    """Full VM demand is assessed by the design screen. Only pending work uses free space."""
    final, pending = Counter(), Counter()
    for review in (reviews or {}).values():
        for vm in review["workloads"]:
            action = vm["sizing"].get("storageAction")
            require(action in ("create", "update", "no-op"), "missing-storage-action")
            for store, size in vm["diskGiBByStorage"].items():
                if store in (local_id, shared_id):
                    key = (store, vm["node"] if store == local_id else None)
                    final[key] += size
                    if not applied and action != "no-op":
                        pending[key] += size
    for key, size in final.items():
        pending[key] += (size * growth + 99) // 100
    return pending


def _osd_space(rows, placement, backing):
    """Use whole GiB after per-disk reserves. Include other pools in real occupancy."""
    free, used = Counter(), Counter()
    approved = {o["id"]: o for o in backing["osds"]}
    headroom = backing.get("headroomPercent", 20)
    require(type(headroom) is int and 0 <= headroom < 100, "invalid-ceph-policy")
    stats = {o["id"]: o for o in placement["osds"]}
    for node, row in rows.items():
        for osd in row.get("media", {}).get("osds", []):
            selected = approved[f"osd.{osd['id']}"]
            actual = stats[osd["id"]]
            size, available = actual["totalBytes"], actual["availableBytes"]
            reserve = selected["reservedGiB"]
            require(selected["mediaId"] == osd["data"]["mediaId"]
                    and selected["rawGiB"] * GIB <= size <= osd["data"]["bytes"]
                    and type(reserve) is int and 0 <= reserve < selected["rawGiB"], "changed-osd-backing")
            # Never grant capacity above the approved allocation, even on a larger disk.
            budget = min(available, selected["rawGiB"] * GIB) - reserve * GIB
            budget -= (size * headroom + 99) // 100
            require(budget >= 0, "osd-below-headroom")
            free[node] += budget // GIB
            used[node] += size - available
    return {node: {"freeRawGiB": free[node], "usedRawBytes": used[node]} for node in free}


def _budget(available, additional, recovery=0, *, design=False):
    require(design or storage_headroom(available, additional, recovery), "insufficient-storage-headroom")
    return dict(availableGiB=available, additionalGiB=additional, recoveryGiB=recovery)


def assess_storage(pool, rows, sample, reviews, *, applied, design=False):
    """Keep failed rebuild budgets for design diagnosis only. Admission still refuses them."""
    require(type(applied) is bool and type(design) is bool, "invalid-storage-assessment-mode")
    identity = propose_storage(rows, sample)
    selected = pool["storageQualification"]
    require(isinstance(selected, dict) and selected == identity
            and all(type(selected[k]) is int for k in ("ruleId", "poolId", "pgCount")),
            "changed-storage-selection")
    placement = sample["placement"]
    shared = sample["cluster"]["datastoreId"]
    backing = pool["storage"][shared]
    local_ids = [k for k, v in pool["storage"].items() if v["kind"] == "local"]
    require(len(local_ids) == 1, "expected-one-local-datastore")
    local = local_ids[0]
    sizing = policy(pool)
    pending = _demand(reviews, local, shared, sizing["growthPercent"], applied)
    budgets = {}
    ceiling = placement["maxAvailBytes"]
    for node, row in sorted(rows.items()):
        host = pool["limits"][node]
        zfs = row["stores"]["local"]
        media = pool["hardware"][host["physicalHostId"]]["localMediaIds"]
        require({local, shared} <= set(host["storage"]) and local == zfs["datastoreId"]
                and set(media) == set(zfs["mediaIds"])
                and host["capacity"]["localGiB"] * GIB <= zfs["totalBytes"], "changed-local-datastore")
        reserve = host["reserved"]["localGiB"]
        require(type(reserve) is int and 0 <= reserve <= host["capacity"]["localGiB"], "invalid-local-reserve")
        budgets["local/" + node] = _budget(zfs["availableBytes"] // GIB - reserve, pending[local, node])
        ceiling = min(ceiling, row["stores"]["shared"]["availableBytes"])
    space = _osd_space(rows, placement, backing)
    free = sorted((s["freeRawGiB"] for s in space.values()), reverse=True)
    used = sorted((s["usedRawBytes"] for s in space.values()), reverse=True)
    copies = backing["size"]
    demand = pending[shared, None]
    budgets["shared"] = _budget(min(ceiling // GIB, logical_capacity(free, copies)), demand)
    # Independent worst cases bound every covered outage without assuming equal disks.
    # Aggregate free space cannot establish feasible backfill for a particular PG.
    losses = rebuild_absences(backing, sizing["unavailable"])
    survivors = free[losses:]
    recovery = recovery_gib(sum(used[:losses]))
    available = sum(survivors)
    require(design or len(survivors) >= copies, "insufficient-rebuild-domains")
    budgets["rebuild"] = _budget(available, demand * copies, recovery, design=design)
    rebuild_passed = len(survivors) >= copies and storage_headroom(available, demand * copies, recovery)
    return {"localDatastore": local, "sharedDatastore": shared, "osdCount": len(placement["osds"]),
            "pgCount": placement["pgCount"], "budgets": budgets, "rebuildAbsentHosts": losses, "lostRawGiB": recovery,
            "survivingFreeRawGiB": available, "osdSpaceByHost": space, "rebuildPassed": rebuild_passed}
