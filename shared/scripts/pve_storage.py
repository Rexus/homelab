"""Read VM datastore availability on one PVE node without activating any storage."""

import re

from check_restoration import parse_json
from cluster_inventory import _ceph, _flag, _pve, _storage_id
from host_inventory import read_command, validate_host
from osd_media import resolve_extent, validate_ceph_uuid
from proxmox_capacity import Rejected, name, require, valid_id


def _selection(local_id, shared_id):
    _storage_id(local_id)
    _storage_id(shared_id)
    require(local_id.casefold() != shared_id.casefold(), "ambiguous-vm-datastores")


def _dataset(value):
    require(name(value) and re.fullmatch(r"[a-zA-Z][a-zA-Z0-9._:-]*(?:/[a-zA-Z0-9_][a-zA-Z0-9._:-]*)*",
                                         value), "invalid-zfs-dataset")
    return value.split("/", 1)[0]


def validate_stores(row, host):
    """Recheck a private observation, including its backing media on this host."""
    validate_host(host)
    require(isinstance(row, dict) and row.keys() == {"local", "shared"}, "invalid-vm-datastores")
    local, shared = row["local"], row["shared"]
    fields = {"datastoreId", "totalBytes", "availableBytes"}
    require(isinstance(local, dict) and local.keys() == fields | {"zfsPool", "mediaIds"}
            and isinstance(shared, dict) and shared.keys() == fields | {"poolName", "poolId", "fsid"},
            "invalid-vm-datastore")
    _selection(local["datastoreId"], shared["datastoreId"])
    _dataset(local["zfsPool"])
    validate_ceph_uuid(shared["fsid"])
    require(valid_id(shared["poolId"]) and name(shared["poolName"])
            and re.fullmatch(r"[a-zA-Z0-9._-]+", shared["poolName"]),
            "invalid-rbd-pool")
    for store in (local, shared):
        require(valid_id(store["totalBytes"]) and valid_id(store["availableBytes"])
                and store["availableBytes"] <= store["totalBytes"], "unusable-datastore-capacity")
    disks = {disk["id"]: disk["bytes"] for disk in host["disks"]}
    media = local["mediaIds"]
    require(isinstance(media, list) and media and all(name(m) and m in disks for m in media)
            and len(set(media)) == len(media), "invalid-zfs-media")
    require(local["totalBytes"] <= sum(disks[m] for m in media), "zfs-capacity-exceeds-media")
    return row


def _registration(resources, node, store_id, kind):
    config = _pve("/storage/" + store_id)
    require(config["storage"] == store_id and config["type"] == kind
            and _flag(config.get("shared", kind == "rbd"), kind == "rbd")
            and _flag(config.get("disable", 0), False) and "images" in config["content"].split(",")
            and ("nodes" not in config or node in config["nodes"].split(",")), "invalid-vm-storage-registration")
    if kind == "rbd":
        require(not {"monhost", "data-pool", "namespace"} & config.keys(), "unsupported-rbd-backing")
    matches = [r for r in resources if r["type"] == "storage" and r["node"] == node
               and r["storage"] == store_id]
    require(len(matches) == 1, "missing-or-duplicate-node-storage")
    resource = matches[0]
    require(resource["id"] == f"storage/{node}/{store_id}" and resource["status"] == "available"
            and resource.get("plugintype", kind) == kind and _flag(resource["shared"], kind == "rbd")
            and "images" in resource["content"].split(","), "unavailable-node-storage")
    return config["pool"], config["digest"]


def _vdev_paths(vdev, *, root=False):
    state = vdev.get("state", "HEALTHY" if root else None)
    counters = ("read_errors", "write_errors", "checksum_errors")
    require(vdev.get("class", "normal") == "normal" and state in ("HEALTHY", "ONLINE")
            and all(type(vdev[key]) is int and vdev[key] == 0 for key in counters)
            and not {"removing", "noalloc", "not_present", "resilver_deferred"} & vdev.keys(),
            "unhealthy-zfs-device")
    if not root:
        if vdev["vdev_type"] == "disk":
            path = vdev["path"]
            require("vdevs" not in vdev and name(path) and path.startswith("/dev/")
                    and ".." not in path.split("/"), "invalid-zfs-device")
            yield path
            return
        require(vdev["vdev_type"] in ("mirror", "raidz"), "unsupported-zfs-device")
    children = vdev["vdevs"]
    require(isinstance(children, dict) and len(children) >= (1 if root else 2), "missing-zfs-devices")
    for child in children.values():
        require(root or child["vdev_type"] == "disk", "unsupported-zfs-topology")
        yield from _vdev_paths(child)


def _local(host, store_id, dataset):
    root = _dataset(dataset)
    readonly = read_command("/usr/sbin/zpool", "get", "-H", "-o", "value", "readonly", root)
    require(readonly.strip() == "off", "read-only-zpool")
    pools = parse_json(read_command("/usr/sbin/zpool", "status", "-jp", "--json-int", root))["pools"]
    require(pools.keys() == {root}, "wrong-zpool")
    pool = pools[root]
    auxiliary = {"logs", "cache", "l2cache", "dedup", "special", "spares"}
    require(pool["name"] == root and pool["state"] == "ONLINE" and pool.get("status", "OK") == "OK"
            and type(pool["error_count"]) is int and pool["error_count"] == 0
            and pool["vdevs"].keys() == {root} and not auxiliary & pool.keys(), "unsupported-or-unhealthy-zpool")
    extents = [resolve_extent(path, host) for path in _vdev_paths(pool["vdevs"][root], root=True)]
    output = read_command("/usr/sbin/zfs", "list", "-Hp", "-o",
                          "name,type,readonly,keystatus,used,available", dataset)
    identity, kind, readonly, key, used, available = output.rstrip("\n").split("\t")
    require(identity == dataset and kind == "filesystem" and readonly == "off"
            and key in ("-", "none", "available") and used.isdecimal() and available.isdecimal(),
            "unusable-zfs-dataset")
    total = int(used) + int(available)
    require(total <= sum(e["bytes"] for e in extents), "zfs-capacity-exceeds-extents")
    return {"datastoreId": store_id, "zfsPool": dataset, "mediaIds": sorted(e["mediaId"] for e in extents),
            "totalBytes": total, "availableBytes": int(available)}


def _shared(store_id, pool):
    # Match PVE's RBDPlugin. These are logical bytes in the selected pool, never raw OSD bytes.
    matches = [row for row in _ceph("df", "detail")["pools"] if row["name"] == pool]
    require(len(matches) == 1, "missing-or-duplicate-rbd-pool")
    stats = matches[0]["stats"]
    stored, available = stats["stored"], stats["max_avail"]
    quota, objects = stats["quota_bytes"], stats["quota_objects"]
    require(type(stored) is int and stored >= 0 and valid_id(available)
            and type(quota) is int and quota >= 0 and type(objects) is int and objects == 0,
            "invalid-rbd-pool-capacity-or-unsupported-quota")
    if quota:
        available = min(available, quota - stored)
    return {"datastoreId": store_id, "poolName": pool, "poolId": matches[0]["id"],
            "fsid": _ceph("status")["fsid"], "totalBytes": stored + available, "availableBytes": available}


def capture_stores(host, local_id, shared_id):
    """Join enabled registrations and PVE availability to fresh, direct capacity reads."""
    validate_host(host)
    _selection(local_id, shared_id)
    try:
        # /nodes/.../storage/status calls activate_storage and can import or mount pools.
        # /cluster/resources reads PVE's availability report. Never size a pool from that cache.
        resources = _pve("/cluster/resources")
        dataset, digest = _registration(resources, host["nodeName"], local_id, "zfspool")
        pool, revision = _registration(resources, host["nodeName"], shared_id, "rbd")
        stores = {"local": _local(host, local_id, dataset), "shared": _shared(shared_id, pool)}
        # Both registrations carry the digest of the same PVE storage.cfg.
        require(name(digest) and digest == revision == _pve("/storage/" + shared_id)["digest"],
                "changed-datastore-registrations")
        return validate_stores(stores, host)
    except Rejected:
        raise
    except (AttributeError, KeyError, TypeError, ValueError):
        raise Rejected("incomplete-or-malformed-datastore-response") from None
