#!/usr/bin/env python3
"""Collect private host/cluster facts and bind independent samples to a reviewed workload pool."""

import argparse
from copy import deepcopy
from datetime import datetime, timezone
from pathlib import Path
import sys

from check_capacity import approved_hosts, check_selection, model, topology_digest, write_private
from check_restoration import read_json
from cluster_inventory import capture_cluster, validate_cluster
from host_inventory import capture_host, validate_host
from proxmox_capacity import Rejected, check_freshness, require, timestamp, unique_fields, valid_id
from ceph_placement import capture_placement
from osd_media import capture_media
from pve_storage import capture_stores
from storage_qualification import GIB, assess_storage, propose_storage


def _records(hosts, samples):
    """Keep distinct physical identities across hosts, including equal-sized servers."""
    require(isinstance(samples, list) and len(samples) == len(hosts), "incomplete-host-samples")
    rows = {}
    seen = set()
    for sample in samples:
        require(isinstance(sample, dict) and {"observedAt", "host"} <= sample.keys()
                and sample.keys() <= {"observedAt", "host", "stores", "media"}, "invalid-host-sample")
        timestamp(sample["observedAt"])
        row = validate_host(sample["host"])
        node = row["nodeName"]
        require(node in hosts and node not in rows, "unexpected-or-repeated-node")
        for key in [row["systemId"], *(disk["id"].casefold() for disk in row["disks"]),
                    *(nic["mac"] for nic in row["nics"])]:
            require(key not in seen, "reused-hardware-identity")
            seen.add(key)
        rows[node] = sample
    return rows


def draft(selection, samples, cluster=None):
    """Propose an incomplete inventory. Never infer usable storage, reserves or approvals."""
    hosts = approved_hosts(selection)
    rows = _records(hosts, samples)
    hardware, limits = {}, {}
    for node, asset in hosts.items():
        row = rows[node]["host"]
        hardware[asset] = {key: deepcopy(row[key]) for key in ("systemId", "disks", "nics")}
        hardware[asset]["localMediaIds"] = []
        limits[node] = {"physicalHostId": asset,
                        "capacity": {key: row[key] for key in ("physicalCores", "memoryMiB")}}
    proposal = {"hardware": hardware, "limits": limits}
    if cluster is not None or any("stores" in row or "media" in row for row in rows.values()):
        proposal["storageQualification"] = propose_storage(rows, cluster)
        for node, asset in hosts.items():
            hardware[asset]["localMediaIds"] = list(rows[node]["stores"]["local"]["mediaIds"])
    return proposal


def _match_host(asset, selected, limits, actual):
    require(isinstance(selected, dict) and selected.keys() == {"systemId", "disks", "nics", "localMediaIds"}
            and limits["physicalHostId"] == asset and actual["systemId"] == selected["systemId"],
            "changed-physical-server")
    capacity = limits["capacity"]
    cores, memory, local = (capacity[k] for k in ("physicalCores", "memoryMiB", "localGiB"))
    require(valid_id(cores) and cores == actual["physicalCores"], "changed-physical-core-count")
    require(valid_id(memory) and memory <= actual["memoryMiB"], "insufficient-host-memory")
    for field, key in (("disks", "id"), ("nics", "name")):
        require(isinstance(selected[field], list) and
                sorted(selected[field], key=lambda v: v[key]) == sorted(actual[field], key=lambda v: v[key]),
                "changed-host-" + field)
    media = {disk["id"]: disk["bytes"] for disk in actual["disks"]}
    local_ids = selected["localMediaIds"]
    require(isinstance(local_ids, list) and len(local_ids) == len(set(local_ids)) and set(local_ids) <= media.keys(),
            "invalid-local-media-selection")
    # Raw bytes are only an upper bound. RAID, formatting and reserves need site evidence.
    require(type(local) is int and 0 <= local * GIB <= sum(media[key] for key in local_ids),
            "insufficient-local-media")
    return {"physicalCores": cores, "onlineCores": actual["physicalCores"],
            "memoryMiB": memory, "usableMiB": actual["memoryMiB"]}


def _match_cluster(pool, store, actual):
    hosts = approved_hosts(pool)
    backing = pool["storage"][store]
    require(set(actual["nodes"]) == hosts.keys(), "changed-proxmox-nodes")
    require(actual["fsid"] == backing.get("clusterFsid"), "unmatched-ceph-cluster-id")
    require(actual["datastoreId"] == store and actual["poolName"] == backing["poolName"]
            and all(valid_id(backing[k]) and actual[k] == backing[k] for k in ("size", "minSize")),
            "changed-ceph-pool")
    domain = backing["monitorDomain"]
    voters = pool["voting"][domain]
    require(sorted(voters["nodes"]) == sorted(actual["monitors"]) and voters["externalVote"] is False
            and voters["quorum"] == len(actual["monitors"]) // 2 + 1, "changed-ceph-monitors")
    require(sorted(pool["cephManagers"][domain]) == sorted(actual["managers"]), "changed-ceph-managers")
    observed = {"osd." + str(row["id"]): row["host"] for row in actual["osds"]}
    require(unique_fields((d["id"], d["host"]) for d in backing["osds"]) == observed, "changed-osd-placement")
    used = set()
    for osd in backing["osds"]:
        # This is only the raw upper bound. Storage qualification checks the actual extent.
        hardware = pool["hardware"][hosts[osd["host"]]]
        media = {d["id"]: d["bytes"] for d in hardware["disks"]}
        key = osd["mediaId"]
        require(key in media and key not in used and key not in hardware["localMediaIds"]
                and valid_id(osd["rawGiB"]) and osd["rawGiB"] * GIB <= media[key], "unmatched-osd-media")
        used.add(key)


def assess_inventory(pool, *, observation=None, as_of=None, reviews=None, design=False):
    """Repeat the comparisons at every gate. A stored result flag is never an input."""
    if "hardware" not in pool:
        require("inventoryEvidence" not in pool and "storageQualification" not in pool and
                not any("clusterFsid" in store for store in pool["storage"].values()) and
                (observation is None or "inventoryEvidence" not in observation), "unbound-inventory-evidence")
        return None
    record = pool if observation is None else observation
    evidence = record.get("inventoryEvidence")
    stores = [k for k, v in pool["storage"].items() if v["kind"] == "ceph"]
    require(len(stores) <= 1, "multiple-ceph-stores-need-independent-review")
    qualify = "storageQualification" in pool
    require(not qualify or stores, "missing-ceph-datastore")
    fields = {"topologySHA256", "hosts"} | ({"cluster"} if stores else set())
    require(isinstance(evidence, dict) and evidence.keys() == fields
            and evidence["topologySHA256"] == topology_digest(pool), "missing-or-mismatched-inventory")
    hosts = approved_hosts(pool)
    require(hosts.keys() == pool["limits"].keys() and isinstance(pool["hardware"], dict)
            and set(hosts.values()) == pool["hardware"].keys(), "incomplete-hardware-selection")
    rows = _records(hosts, evidence["hosts"])
    require(qualify or all("media" not in r and "stores" not in r for r in rows.values()),
            "unbound-storage-evidence")
    now = as_of or datetime.now(timezone.utc)
    require(valid_id(pool["maxAgeSeconds"]), "invalid-inventory-window")
    after = datetime.min.replace(tzinfo=timezone.utc)
    if observation is not None:
        after = timestamp(observation["appliedAt"])
        prior = pool["inventoryEvidence"]
        previous = _records(hosts, prior["hosts"])

    def fresh(sample, old):
        check_freshness(sample, after, pool["maxAgeSeconds"], as_of=now)
        if old is not None:
            require(timestamp(sample["observedAt"]) > timestamp(old["observedAt"]), "replayed-inventory-sample")
            require(timestamp(sample["observedAt"]) <= timestamp(observation["observedAt"]),
                    "inventory-after-observation")

    checks = []
    for node, asset in sorted(hosts.items()):
        fresh(rows[node], previous[node] if observation is not None else None)
        checks.append(_match_host(asset, pool["hardware"][asset], pool["limits"][node], rows[node]["host"]))
    if stores:
        sample = evidence["cluster"]
        fields = {"observedAt", "cluster"} | ({"placement"} if qualify else set())
        require(isinstance(sample, dict) and sample.keys() == fields, "invalid-cluster-sample")
        fresh(sample, prior["cluster"] if observation is not None else None)
        _match_cluster(pool, stores[0], validate_cluster(sample["cluster"]))
    samples = list(rows.values()) + ([evidence["cluster"]] if stores else [])
    result = {"status": "matched", "hosts": checks, "cephDatastore": stores[0] if stores else None,
              "observedFrom": min(timestamp(s["observedAt"]) for s in samples).isoformat()}
    if qualify:
        result["storage"] = assess_storage(pool, rows, evidence["cluster"], reviews,
                                           applied=observation is not None, design=design)
    return result


def run(args):
    require(not args.output.exists() and not args.output.is_symlink(), "inventory-output-already-exists")
    if args.command in ("host", "cluster"):
        start = datetime.now(timezone.utc).isoformat()
        sample = {"observedAt": start}
        if args.command == "host":
            require(bool(args.local_id) == bool(args.shared_id) and (not args.ceph_media or args.shared_id),
                    "both-vm-datastores-required")
            sample["host"] = capture_host()
            if args.local_id:
                sample["stores"] = capture_stores(sample["host"], args.local_id, args.shared_id)
            if args.ceph_media:
                sample["media"] = capture_media(sample["host"])
        else:
            sample["cluster"] = capture_cluster(args.datastore_id)
            if args.placement:
                sample["placement"] = capture_placement(sample["cluster"])
        write_private(args.output, sample)
        return
    source = args.selection if args.command == "draft" else args.pool
    selection = read_json(source)
    check_selection(selection, model())
    require(selection["setup"] == "hosts" and "topology" in selection, "host-selection-required")
    inputs = [source, *args.host]
    samples = [read_json(path) for path in args.host]
    cluster = None
    if args.cluster:
        inputs.append(args.cluster)
        cluster = read_json(args.cluster)
    if args.command == "draft":
        write_private(args.output, draft(selection, samples, cluster), *inputs)
        return
    require("hardware" in selection, "missing-hardware-selection")
    require(not (args.design and args.observation), "design-cannot-bind-readback")
    evidence = {"topologySHA256": topology_digest(selection), "hosts": samples}
    if args.cluster:
        evidence["cluster"] = cluster
    if args.observation:
        inputs.append(args.observation)
        assess_inventory(selection)
        bound = dict(read_json(args.observation), inventoryEvidence=evidence)
        assess_inventory(selection, observation=bound)
    else:
        bound = dict(selection, inventoryEvidence=evidence)
        assess_inventory(bound, design=args.design)
    write_private(args.output, bound, *inputs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for mode in ("host", "cluster", "draft", "bind"):
        cmd = commands.add_parser(mode)
        cmd.add_argument("--output", type=Path, required=True)
        if mode == "host":
            cmd.add_argument("--local-id")
            cmd.add_argument("--shared-id")
            cmd.add_argument("--ceph-media", action="store_true")
        if mode == "cluster":
            cmd.add_argument("--datastore-id", required=True)
            cmd.add_argument("--placement", action="store_true")
        if mode in ("draft", "bind"):
            cmd.add_argument("--host", type=Path, action="append", required=True)
            cmd.add_argument("--cluster", type=Path)
        if mode == "draft":
            cmd.add_argument("--selection", type=Path, required=True)
        if mode == "bind":
            cmd.add_argument("--pool", type=Path, required=True)
            cmd.add_argument("--observation", type=Path)
            cmd.add_argument("--design", action="store_true",
                             help="Retain a failed rebuild budget for offline analysis only")
    try:
        run(parser.parse_args())
    except Rejected as error:
        sys.exit(f"Inventory refused ({error})")
    except (OSError, KeyError, TypeError, ValueError, AttributeError, OverflowError):
        sys.exit("Inventory refused (invalid or unavailable private input)")


if __name__ == "__main__":
    main()
