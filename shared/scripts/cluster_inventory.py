"""Read current membership of one Proxmox-managed Ceph cluster on a PVE node.

The inventory covers the cluster's OSD set and CRUSH host assignments. An OSD's
physical media, the pool's CRUSH rule, PG placement and I/O still need evidence.
"""

import re

from check_restoration import parse_json
from host_inventory import read_command, validate_node_name
from proxmox_capacity import Rejected, name, require, unique_fields, valid_id


def _storage_id(value):
    require(name(value) and re.fullmatch(r"[a-zA-Z][a-zA-Z0-9._-]*", value), "invalid-storage-id")


def _distinct(values):
    require(isinstance(values, list) and values and all(name(v) for v in values)
            and len({v.casefold() for v in values}) == len(values), "invalid-cluster-members")
    return set(values)


def validate_cluster(row):
    """Validate both newly collected and retained evidence. Managers are active first."""
    require(isinstance(row, dict) and row.keys() == {
        "nodes", "fsid", "datastoreId", "poolName", "size", "minSize", "monitors", "managers", "osds"
    }, "invalid-cluster-inventory")
    nodes = _distinct(row["nodes"])
    for node in nodes:
        validate_node_name(node)
    _storage_id(row["datastoreId"])
    fsid = row["fsid"]
    require(name(fsid) and re.fullmatch(r"[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}", fsid)
            and int(fsid.replace("-", ""), 16) != 0, "invalid-ceph-cluster-id")
    require(name(row["poolName"]) and re.fullmatch(r"[a-zA-Z0-9._-]+", row["poolName"])
            and valid_id(row["size"]) and valid_id(row["minSize"]) and row["minSize"] <= row["size"],
            "invalid-replicated-pool")
    require(_distinct(row["monitors"]) <= nodes and _distinct(row["managers"]) <= nodes
            and len(row["managers"]) >= 2, "invalid-ceph-daemon-hosts")
    require(isinstance(row["osds"], list) and row["osds"], "missing-osd-inventory")
    seen = set()
    for osd in row["osds"]:
        require(isinstance(osd, dict) and osd.keys() == {"id", "host"}
                and type(osd["id"]) is int and osd["id"] >= 0 and osd["id"] not in seen
                and name(osd["host"]) and osd["host"] in nodes, "invalid-osd-inventory")
        seen.add(osd["id"])
    return row


def _pve(path):
    return parse_json(read_command("/usr/bin/pvesh", "get", path, "--output-format", "json"))


def _ceph(*args):
    # PVE::CephConfig::ceph_connect_option selects this config only without monhost.
    return parse_json(read_command("/usr/bin/ceph", "-c", "/etc/pve/ceph.conf", *args, "--format", "json"))


def _flag(value, expected=True):
    return type(value) in (int, bool) and value == expected


def _proxmox(datastore_id):
    status = _pve("/cluster/status")
    cluster, = (r for r in status if r["type"] == "cluster")
    members = [r for r in status if r["type"] == "node"]
    require(valid_id(cluster["nodes"]) and cluster["nodes"] == len(members) == len(status) - 1
            and _flag(cluster["quorate"]) and all(_flag(r["online"]) for r in members),
            "incomplete-proxmox-cluster")
    nodes = _distinct([r["name"] for r in members])
    require(all(valid_id(r["nodeid"]) for r in members)
            and len({r["nodeid"] for r in members}) == len(nodes), "invalid-proxmox-node-ids")
    store = _pve("/storage/" + datastore_id)
    require(store["storage"] == datastore_id and store["type"] == "rbd"
            and _flag(store.get("disable", 0), False) and "images" in store["content"].split(",")
            and "monhost" not in store and "data-pool" not in store and name(store.get("pool")),
            "unconfirmed-local-cluster-rbd-pool")
    if "nodes" in store:
        require(_distinct(store["nodes"].split(",")) == nodes, "restricted-rbd-storage")
    return sorted(nodes), store["pool"]


def _daemon_hosts(kind, daemons):
    # Ceph daemon names can differ from host names. Join the live map to metadata by daemon ID.
    metadata = unique_fields((r["name"], r["hostname"]) for r in _ceph(kind, "metadata"))
    require(_distinct(daemons) == metadata.keys(), "incomplete-ceph-daemon-metadata")
    return [metadata[daemon] for daemon in daemons]


def _manager_roles():
    # Squid MgrMap::dump identifies each daemon incarnation by its global ID.
    mgr = _ceph("mgr", "dump")
    require(_flag(mgr["available"]) and isinstance(mgr["standbys"], list)
            and mgr["standbys"], "missing-active-or-standby")
    standbys = unique_fields((r["name"], r["gid"]) for r in mgr["standbys"])
    _distinct([mgr["active_name"], *standbys])
    ids = [mgr["active_gid"], *standbys.values()]
    require(valid_id(mgr["epoch"]) and all(valid_id(gid) for gid in ids)
            and len(set(ids)) == len(ids), "invalid-ceph-manager-identities")
    return mgr["epoch"], (mgr["active_name"], mgr["active_gid"]), standbys


def _manager_hosts():
    # A role exchange between complete samples is valid. Discard a mixed sample.
    epoch, active, standbys = _manager_roles()
    hosts = _daemon_hosts("mgr", [active[0], *sorted(standbys)])
    require(_manager_roles() == (epoch, active, standbys), "changed-ceph-manager-map")
    return hosts


def _osds(osd_map, tree):
    # Join OSDMap::dump_osds (up/in) with the unfiltered OSD tree, including stray leaves.
    current = unique_fields((r["osd"], r) for r in osd_map["osds"])
    require(current and all(type(i) is int and i >= 0 and _flag(r["up"]) and _flag(r["in"])
                            for i, r in current.items()), "unavailable-osd")
    require(tree["stray"] == [], "unassigned-osd")
    records = unique_fields((r["id"], r) for r in tree["nodes"])
    leaves, hosts, placed = set(), set(), {}
    for index, record in records.items():
        kind = record["type"]
        require(type(index) is int and name(kind) and (index >= 0) == (kind == "osd"), "invalid-crush-node")
        if kind == "osd":
            require(record["status"] == "up" and _flag(record["exists"]), "unavailable-crush-osd")
            leaves.add(index)
            continue
        if kind == "host":
            host = record["name"]
            require(name(host) and host not in hosts, "invalid-crush-host")
            hosts.add(host)
        require(isinstance(record["children"], list), "invalid-crush-bucket")
        for child in record["children"]:
            require(type(child) is int and child in records and (child >= 0) == (kind == "host"),
                    "expected-osds-on-crush-hosts")
            if kind == "host":
                require(child not in placed, "multiple-crush-parents")
                placed[child] = record["name"]
    require(current.keys() == leaves == placed.keys(), "incomplete-crush-host-placement")
    return [{"id": i, "host": placed[i]} for i in sorted(placed)]


def capture_cluster(datastore_id):
    """Collect only the reviewed fields. Never include administrative output in diagnostics."""
    _storage_id(datastore_id)
    try:
        nodes, pool_name = _proxmox(datastore_id)
        quorum = _ceph("quorum_status")
        monmap = quorum["monmap"]
        monitors = _distinct([r["name"] for r in monmap["mons"]])
        require(monitors == _distinct(quorum["quorum_names"])
                and all(type(rank) is int for rank in quorum["quorum"])
                and sorted(quorum["quorum"]) == list(range(len(monitors))), "incomplete-monitor-quorum")
        osd_map = _ceph("osd", "dump")
        require(name(monmap["fsid"]) and monmap["fsid"] == osd_map["fsid"], "mixed-ceph-clusters")
        pool, = (r for r in osd_map["pools"] if r["pool_name"] == pool_name)
        # Ceph pg_pool_t::TYPE_REPLICATED == 1. Erasure-coded pools have different capacity rules.
        require(type(pool["type"]) is int and pool["type"] == 1, "expected-replicated-pool")
        return validate_cluster({
            "nodes": nodes, "fsid": monmap["fsid"], "datastoreId": datastore_id, "poolName": pool_name,
            "size": pool["size"], "minSize": pool["min_size"],
            "monitors": sorted(_daemon_hosts("mon", sorted(monitors))),
            "managers": _manager_hosts(),
            "osds": _osds(osd_map, _ceph("osd", "tree")),
        })
    except Rejected:
        raise
    except (AttributeError, KeyError, TypeError, ValueError):
        raise Rejected("incomplete-or-malformed-cluster-response") from None
