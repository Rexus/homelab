"""Read a healthy, integrated replicated Ceph pool without changing its placement.

The retained rows describe one observation. They cannot establish future rebuild
capacity, prove I/O, or replace a new capture after a configuration change.
"""

import re

from cluster_inventory import _ceph, _flag, validate_cluster
from osd_media import validate_ceph_uuid
from proxmox_capacity import Rejected, name, require, unique_fields, valid_id


def _index(value):
    return type(value) is int and value >= 0


def _validate_pgs(row, hosts, size):
    pgs = row["pgs"]
    require(isinstance(pgs, list) and valid_id(row["pgCount"]) and len(pgs) == row["pgCount"],
            "incomplete-pg-inventory")
    seen = set()
    for pg in pgs:
        require(isinstance(pg, dict) and pg.keys() == {"id", "up", "acting"} and name(pg["id"])
                and re.fullmatch(r"[1-9][0-9]{0,18}\.[0-9a-f]{1,8}", pg["id"]), "invalid-pg-inventory")
        for field in ("up", "acting"):
            members = pg[field]
            require(isinstance(members, list) and len(members) == size
                    and all(_index(i) and i in hosts for i in members)
                    and len({hosts[i] for i in members}) == size, "invalid-pg-host-placement")
        require(pg["up"] == pg["acting"], "unsettled-pg-placement")
        seen.add(pg["id"])
    # Ceph prints the pool number in decimal and the PG index in hexadecimal.
    pool = pgs[0]["id"].split(".")[0]
    require(seen == {f"{pool}.{i:x}" for i in range(len(pgs))}, "incomplete-pg-inventory")


def validate_placement(row, cluster):
    """Recheck normalized evidence against the independently collected cluster inventory."""
    validate_cluster(cluster)
    require(isinstance(row, dict) and row.keys() == {
        "fsid", "poolName", "ruleId", "ruleName", "maxAvailBytes", "pgCount", "pgs", "osds"
    } and row["fsid"] == cluster["fsid"] and row["poolName"] == cluster["poolName"]
        and _index(row["ruleId"]) and name(row["ruleName"]) and row["ruleName"].isprintable()
        and cluster["minSize"] >= 2, "invalid-ceph-placement")
    hosts = {o["id"]: o["host"] for o in cluster["osds"]}
    require(isinstance(row["osds"], list) and len(row["osds"]) == len(hosts), "incomplete-osd-statistics")
    identities = {cluster["fsid"]}
    seen = set()
    for osd in row["osds"]:
        require(isinstance(osd, dict) and osd.keys() == {"id", "uuid", "totalBytes", "availableBytes"}
                and _index(osd["id"]) and osd["id"] in hosts and osd["id"] not in seen
                and valid_id(osd["totalBytes"]) and valid_id(osd["availableBytes"])
                and osd["availableBytes"] <= osd["totalBytes"], "invalid-osd-statistics")
        uuid = validate_ceph_uuid(osd["uuid"])
        require(uuid not in identities, "repeated-osd-identity")
        seen.add(osd["id"])
        identities.add(uuid)
    require(valid_id(row["maxAvailBytes"]) and row["maxAvailBytes"] * cluster["size"]
            <= sum(o["availableBytes"] for o in row["osds"]), "invalid-pool-availability")
    _validate_pgs(row, hosts, cluster["size"])
    return row


def _pool(osd_map, cluster):
    require(osd_map["fsid"] == cluster["fsid"] and valid_id(osd_map["epoch"]), "wrong-ceph-map")
    pools = unique_fields((p["pool"], p) for p in osd_map["pools"])
    pool, = (p for p in pools.values() if p["pool_name"] == cluster["poolName"])
    require(valid_id(pool["pool"]) and valid_id(pool["type"]) and pool["type"] == 1
            and _index(pool["crush_rule"]) and valid_id(pool["size"]) and valid_id(pool["min_size"])
            and pool["size"] == cluster["size"] and pool["min_size"] == cluster["minSize"],
            "changed-replicated-pool")
    # max_avail describes the rule's free space. A separate quota could limit writes first.
    require(all(type(pool[k]) is int and pool[k] == 0 for k in ("quota_max_bytes", "quota_max_objects")),
            "unsupported-pool-quota")
    require(all(valid_id(pool[k]) and pool[k] == pool["pg_num"] for k in (
        "pg_num", "pg_num_target", "pg_num_pending", "pg_placement_num", "pg_placement_num_target"
    )), "unsettled-pg-count")
    return pool


def _children(bucket, kind):
    require(type(bucket["id"]) is int and bucket["id"] < 0 and bucket["type_name"] == kind
            and name(bucket["name"]) and "~" not in bucket["name"]
            and valid_id(bucket["weight"]) and isinstance(bucket["items"], list) and bucket["items"]
            and all(type(i["id"]) is int and valid_id(i["weight"]) for i in bucket["items"]),
            "unsupported-crush-bucket")
    children = unique_fields((i["id"], i["weight"]) for i in bucket["items"])
    require(sum(children.values()) == bucket["weight"], "inconsistent-crush-weight")
    return children


def _rule_name(crush, rule_id, cluster):
    # Squid CrushWrapper::dump includes class shadows. Follow the actual take ID,
    # never the first root, and decline alternate per-pool or compatibility weights.
    rules = unique_fields((r["rule_id"], r) for r in crush["rules"])
    rule = rules[rule_id]
    take, choose, emit = rule["steps"]
    require(crush["choose_args"] == {} and _index(rule["rule_id"]) and valid_id(rule["type"])
            and rule["type"] == 1 and take["op"] == "take" and type(take["item"]) is int and take["item"] < 0
            and choose == {"op": "chooseleaf_firstn", "num": 0, "type": "host"} and type(choose["num"]) is int
            and emit == {"op": "emit"}, "unsupported-crush-rule")
    buckets = unique_fields((b["id"], b) for b in crush["buckets"])
    root = buckets[take["item"]]
    require(root["name"] == take["item_name"], "mismatched-crush-root")
    placed, names = {}, set()
    for child, weight in _children(root, "root").items():
        host = buckets[child]
        require(host["name"] not in names and host["weight"] == weight, "invalid-crush-host")
        names.add(host["name"])
        for osd in _children(host, "host"):
            require(osd not in placed, "multiple-crush-parents")
            placed[osd] = host["name"]
    require(placed == {o["id"]: o["host"] for o in cluster["osds"]}, "unexpected-crush-scope")
    return rule["rule_name"]


def _pgs(pool_id):
    report = _ceph("pg", "dump", "pgs_brief")
    require(report["pg_ready"] is True, "ceph-pg-map-not-ready")
    rows = []
    for pg in report["pg_stats"]:
        if not pg["pgid"].startswith(f"{pool_id}."):
            continue
        require(pg["state"] == "active+clean" and _index(pg["up_primary"]) and _index(pg["acting_primary"])
                and pg["up_primary"] == pg["acting_primary"] and pg["up_primary"] in pg["up"],
                "unhealthy-pg")
        rows.append({"id": pg["pgid"], "up": pg["up"], "acting": pg["acting"]})
    return sorted(rows, key=lambda pg: pg["id"])


def _osd_stats(osd_map):
    usage = _ceph("osd", "df")
    current = unique_fields((o["osd"], o) for o in osd_map["osds"])
    stats = unique_fields((o["id"], o) for o in usage["nodes"])
    require(usage["stray"] == [] and current.keys() == stats.keys(), "incomplete-osd-statistics")
    rows = []
    for i, osd in current.items():
        stat = stats[i]
        require(_index(i) and _index(stat["id"]) and _flag(osd["up"]) and _flag(osd["in"])
                and stat["type"] == "osd" and stat["status"] == "up"
                and type(stat["reweight"]) in (int, float) and type(osd["weight"]) in (int, float)
                and 0 < stat["reweight"] == osd["weight"] <= 1
                and valid_id(stat["kb"]) and valid_id(stat["kb_avail"]), "unavailable-osd-statistics")
        rows.append({"id": i, "uuid": osd["uuid"], "totalBytes": stat["kb"] * 1024,
                     "availableBytes": stat["kb_avail"] * 1024})
    return sorted(rows, key=lambda osd: osd["id"])


def capture_placement(cluster):
    """Capture only reviewed fields. Reject changes across independent command reads."""
    validate_cluster(cluster)
    try:
        start = _ceph("osd", "dump")
        pool = _pool(start, cluster)
        rule = _rule_name(_ceph("osd", "crush", "dump"), pool["crush_rule"], cluster)
        pgs = _pgs(pool["pool"])
        osds = _osd_stats(start)
        stats, = (p for p in _ceph("df", "detail")["pools"]
                  if p["name"] == cluster["poolName"] or p["id"] == pool["pool"])
        require(stats["name"] == cluster["poolName"] and valid_id(stats["id"])
                and stats["id"] == pool["pool"], "mismatched-pool-statistics")
        status = _ceph("status")
        health = status["health"]
        require(status["fsid"] == cluster["fsid"] and status["osdmap"]["epoch"] == start["epoch"]
                and health["status"] == "HEALTH_OK" and health["checks"] == {} and health["mutes"] == [],
                "unhealthy-ceph-cluster")
        end = _ceph("osd", "dump")
        require(_pool(end, cluster) == pool and end["epoch"] == start["epoch"] and end["osds"] == start["osds"],
                "changed-ceph-map")
        return validate_placement({
            "fsid": start["fsid"], "poolName": pool["pool_name"], "ruleId": pool["crush_rule"],
            "ruleName": rule, "maxAvailBytes": stats["stats"]["max_avail"],
            "pgCount": pool["pg_num"], "pgs": pgs, "osds": osds,
        }, cluster)
    except Rejected:
        raise
    except (AttributeError, KeyError, TypeError, ValueError):
        raise Rejected("incomplete-or-malformed-ceph-placement") from None
