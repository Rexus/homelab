"""Trace local BlueStore extents to host inventory. Sizes are raw bytes, never free space."""

import os
from pathlib import Path
import re
import stat
from uuid import UUID

from check_restoration import parse_json
import host_inventory
from proxmox_capacity import Rejected, name, require, valid_id


OSD_ROOT = Path("/var/lib/ceph/osd")
EXTENTS = {"data": "block", "db": "block.db", "wal": "block.wal"}


def validate_ceph_uuid(value):
    require(name(value), "missing-ceph-uuid")
    try:
        identity = UUID(value)
    except ValueError:
        raise Rejected("invalid-ceph-uuid") from None
    require(identity.int and str(identity) == value, "invalid-ceph-uuid")
    return value


def validate_media(row, host):
    """Recheck a capture against the physical disks of its host sample."""
    host_inventory.validate_host(host)
    require(isinstance(row, dict) and row.keys() == {"fsid", "osds"}
            and isinstance(row["osds"], list) and row["osds"], "invalid-osd-media")
    remaining = {disk["id"]: disk["bytes"] for disk in host["disks"]}
    identifiers, uuids, data_media = set(), {validate_ceph_uuid(row["fsid"])}, set()
    for osd in row["osds"]:
        require(isinstance(osd, dict) and {"id", "uuid", "data"} <= osd.keys()
                and osd.keys() <= {"id", "uuid", *EXTENTS}
                and type(osd["id"]) is int and osd["id"] >= 0, "invalid-osd-identity")
        require(osd["id"] not in identifiers and validate_ceph_uuid(osd["uuid"]) not in uuids,
                "repeated-osd-identity")
        identifiers.add(osd["id"])
        uuids.add(osd["uuid"])
        for role in EXTENTS:
            if role not in osd:
                continue
            extent = osd[role]
            require(isinstance(extent, dict) and extent.keys() == {"mediaId", "bytes"}
                    and name(extent["mediaId"]) and extent["mediaId"] in remaining
                    and valid_id(extent["bytes"]), "invalid-osd-extent")
            medium = extent["mediaId"]
            remaining[medium] -= extent["bytes"]
            require(remaining[medium] >= 0, "osd-extents-exceed-disk")
            if role == "data":
                # The capacity screen credits each data medium only once.
                require(medium not in data_media, "repeated-osd-data-medium")
                data_media.add(medium)
    return row


def _block_device(path):
    target = Path(path).resolve(strict=True)
    require(target.parent == Path("/dev"), "invalid-block-device-path")
    device = target.stat()
    require(stat.S_ISBLK(device.st_mode), "missing-block-device")
    return target, f"{os.major(device.st_rdev)}:{os.minor(device.st_rdev)}"


def resolve_extent(path, host, *, claims=None):
    """Follow a disk, partition, LVM or encrypted volume to exactly one local medium."""
    try:
        target, number = _block_device(path)
        roots = parse_json(host_inventory.read_command(
            "/usr/bin/lsblk", "--json", "--bytes", "--inverse", "--tree", "--output",
            "NAME,KNAME,MAJ:MIN,TYPE,SIZE,WWN,SERIAL,TRAN", str(target)))["blockdevices"]
        require(isinstance(roots, list) and len(roots) == 1, "ambiguous-block-device")
        device = roots[0]
        require(isinstance(device, dict) and device["maj:min"] == number and device["kname"] == target.name,
                "changed-block-device")
        size = device["size"]
        chain = set()
        while True:
            key = device["maj:min"]
            require(name(key) and re.fullmatch(r"[0-9]+:[0-9]+", key) and key not in chain
                    and valid_id(device["size"]), "invalid-block-ancestry")
            chain.add(key)
            parents = device.get("children", [])
            if device["type"] == "disk":
                require(parents == [], "ambiguous-disk-ancestry")
                break
            require(device["type"] in ("lvm", "crypt", "part") and isinstance(parents, list)
                    and len(parents) == 1, "unsupported-block-ancestry")
            parent = parents[0]
            require(isinstance(parent, dict) and valid_id(parent["size"]) and device["size"] <= parent["size"],
                    "invalid-block-capacity")
            device = parent
        medium = host_inventory.disk_identity(device)
        require({"id": medium, "bytes": device["size"]} in host["disks"], "unmatched-physical-disk")
        if claims is not None:
            # Siblings may share a parent. An extent cannot also back another extent.
            require(all(other not in chain and number not in ancestry
                        for other, ancestry in claims.items()), "overlapping-block-extents")
            claims[number] = chain
        return {"mediaId": medium, "bytes": size}
    except Rejected:
        raise
    except (OSError, ValueError, RuntimeError, TypeError, KeyError):
        raise Rejected("block-ancestry-unavailable") from None


def _metadata(directory, key):
    path = directory / key
    require(not path.is_symlink() and path.is_file(), "missing-osd-metadata")
    with path.open(encoding="ascii") as source:
        value = source.read(64)
        require(len(value) < 64, "invalid-osd-metadata")
        return value.removesuffix("\n")


def capture_media(host):
    """Read activated ceph-volume directories. The caller checks cluster and host membership."""
    osds, clusters, claims = [], set(), {}
    try:
        for directory in OSD_ROOT.iterdir():
            match = re.fullmatch(r"ceph-(0|[1-9][0-9]*)", directory.name)
            require(match and not directory.is_symlink() and directory.is_dir()
                    and _metadata(directory, "whoami") == match[1]
                    and _metadata(directory, "type") == "bluestore", "invalid-osd-directory")
            clusters.add(validate_ceph_uuid(_metadata(directory, "ceph_fsid")))
            osd = {"id": int(match[1]), "uuid": validate_ceph_uuid(_metadata(directory, "fsid"))}
            for role, filename in EXTENTS.items():
                link = directory / filename
                if link.is_symlink():
                    osd[role] = resolve_extent(link, host, claims=claims)
                else:
                    require(role != "data" and not link.exists(), "invalid-osd-block-link")
            osds.append(osd)
        require(len(clusters) == 1, "missing-or-mixed-ceph-clusters")
        return validate_media({"fsid": clusters.pop(), "osds": sorted(osds, key=lambda o: o["id"])}, host)
    except Rejected:
        raise
    except (OSError, ValueError, RuntimeError):
        raise Rejected("osd-media-unavailable") from None
