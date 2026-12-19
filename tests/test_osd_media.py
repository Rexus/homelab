"""Synthetic ceph-volume metadata, block ancestry and sysfs. No device or cluster access."""

import copy
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import host_inventory
import osd_media as media
from proxmox_capacity import Rejected


CLUSTER = "d1f9263c-d0d3-4ad4-8dc6-39c738609bad"
UUIDS = {0: "b110672c-638d-4c0c-ad93-3bec66f36f53", 12: "97468838-3e08-4388-aa7c-684c087580f4"}
GIB = 1024 ** 3


def block(kind, kernel, number, gib, **fields):
    return {"type": kind, "kname": kernel, "maj:min": number, "size": gib * GIB, **fields}


class BlockDevice(unittest.TestCase):
    def test_device_numbers_come_from_the_resolved_block_node(self):
        device = SimpleNamespace(st_mode=stat.S_IFBLK, st_rdev=os.makedev(253, 4))
        target = Path("/dev/dm-4")
        with patch.object(Path, "resolve", return_value=target), patch.object(Path, "stat", return_value=device):
            self.assertEqual(media._block_device("/dev/mapper/osd"), (target, "253:4"))
            device.st_mode = stat.S_IFREG
            with self.assertRaises(Rejected):
                media._block_device("/dev/mapper/osd")


class OsdMedia(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        root = Path(area.name)
        self.osds = root / "osd"
        self.dev = root / "dev"
        self.dev.mkdir()
        self.host = host_inventory.validate_host({
            "nodeName": "pve01", "systemId": "0f479e3b-67d1-4bc8-9dba-bcbc06544821",
            "physicalCores": 4, "memoryMiB": 8192,
            "nics": [{"name": "eth0", "mac": "02:00:00:00:00:01"}],
            "disks": [{"id": "wwn:0x5abc", "bytes": 512 * GIB},
                      {"id": "serial:SECOND", "bytes": 512 * GIB},
                      {"id": "serial:FAST", "bytes": 64 * GIB}]})
        self.disk = block("disk", "sda", "8:0", 512, tran="sas", wwn="0x5ABC", serial="FIRST")
        part = block("part", "sda1", "8:1", 500, children=[self.disk])
        self.lv = block("lvm", "dm-1", "253:1", 490, children=[part])
        fast = block("disk", "sdc", "8:32", 64, tran="sata", wwn=None, serial="FAST")
        self.roots = {
            "dm-2": block("crypt", "dm-2", "253:2", 489, children=[self.lv]),
            "dm-1": self.lv,
            "sdb": block("disk", "sdb", "8:16", 512, tran="sas", wwn="", serial="SECOND"),
            "sdc1": block("part", "sdc1", "8:33", 40, children=[fast]),
            "sdc2": block("part", "sdc2", "8:34", 8, children=[fast]),
        }
        self.numbers = {kernel: device["maj:min"] for kernel, device in self.roots.items()}
        for kernel in self.roots:
            (self.dev / kernel).touch()
        for kernel in ("sda", "sdb", "sdc"):
            (root / "sys/block" / kernel / "device").mkdir(parents=True)
        for index, target in ((12, "sdb"), (0, "dm-2")):
            directory = self.osds / f"ceph-{index}"
            directory.mkdir(parents=True)
            for key, value in {"type": "bluestore", "whoami": index, "ceph_fsid": CLUSTER,
                               "fsid": UUIDS[index]}.items():
                (directory / key).write_text(f"{value}\n")
            (directory / "block").symlink_to(self.dev / target)
        self.first = self.osds / "ceph-0"
        for mock in (patch.object(media, "OSD_ROOT", self.osds),
                     patch.object(host_inventory, "SYS", root / "sys"),
                     patch.object(media, "_block_device", side_effect=self.device),
                     patch.object(host_inventory, "read_command", side_effect=self.command)):
            mock.start()
            self.addCleanup(mock.stop)

    def device(self, path):
        target = Path(path).resolve(strict=True)
        self.assertEqual(target.parent, self.dev)
        return Path("/dev") / target.name, self.numbers[target.name]

    def command(self, *argv):
        self.assertEqual(argv[:-1], ("/usr/bin/lsblk", "--json", "--bytes", "--inverse", "--tree",
                                     "--output", "NAME,KNAME,MAJ:MIN,TYPE,SIZE,WWN,SERIAL,TRAN"))
        return json.dumps({"blockdevices": [self.roots[Path(argv[-1]).name]]})

    def test_activated_osds_report_only_identity_and_extent_capacity(self):
        (self.first / "block.db").symlink_to(self.dev / "sdc1")
        (self.first / "block.wal").symlink_to(self.dev / "sdc2")
        self.assertEqual(media.capture_media(self.host), {"fsid": CLUSTER, "osds": [
            {"id": 0, "uuid": UUIDS[0], "data": {"mediaId": "wwn:0x5abc", "bytes": 489 * GIB},
             "db": {"mediaId": "serial:FAST", "bytes": 40 * GIB},
             "wal": {"mediaId": "serial:FAST", "bytes": 8 * GIB}},
            {"id": 12, "uuid": UUIDS[12], "data": {"mediaId": "serial:SECOND", "bytes": 512 * GIB}}
        ]})

    def test_mixed_clusters_wrong_metadata_and_missing_data_are_rejected(self):
        for field, value in (("ceph_fsid", UUIDS[12]), ("whoami", "1"), ("fsid", UUIDS[12]),
                             ("fsid", "invalid"), ("type", "filestore")):
            path = self.first / field
            previous = path.read_text()
            path.write_text(value)
            with self.subTest(field=field), self.assertRaises(Rejected):
                media.capture_media(self.host)
            path.write_text(previous)
        (self.first / "block").unlink()
        with self.assertRaises(Rejected):
            media.capture_media(self.host)

    def test_optional_link_cannot_be_broken_an_alias_or_an_ancestor(self):
        link = self.first / "block.db"
        for target in ("missing", "dm-2", "dm-1"):
            link.symlink_to(self.dev / target)
            with self.subTest(target=target), self.assertRaises(Rejected):
                media.capture_media(self.host)
            link.unlink()
        link.touch()
        with self.assertRaises(Rejected):
            media.capture_media(self.host)

    def test_unresolved_multidisk_remote_or_changed_volume_cannot_pass(self):
        for device, change in (
                (self.lv, {"children": [self.disk, self.roots["sdb"]]}), (self.lv, {"children": []}),
                (self.lv, {"type": "raid1"}), (self.lv, {"size": 4999 * GIB}),
                (self.disk, {"wwn": "other"}), (self.disk, {"tran": "iscsi"}),
                (self.disk, {"size": 513 * GIB}), (self.roots["dm-2"], {"maj:min": "253:99"})):
            with self.subTest(change=change), patch.dict(device, change), self.assertRaises(Rejected):
                media.capture_media(self.host)

    def test_malformed_device_tree_fails_without_exposing_output(self):
        for raw in ('{"blockdevices": [], "blockdevices": []}', '{"blockdevices": [null]}',
                    '{"blockdevices": [{}, {}]}', "private diagnostic"):
            with patch.object(host_inventory, "read_command", return_value=raw), self.assertRaises(Rejected) as exc:
                media.capture_media(self.host)
            self.assertNotIn(raw, str(exc.exception))

    def test_retained_extents_must_fit_their_host_and_cannot_repeat_data_media(self):
        row = media.capture_media(self.host)
        for change in ({"id": False}, {"id": 12}, {"uuid": UUIDS[12]}, {"uuid": CLUSTER},
                       {"data": {"mediaId": "serial:OTHER", "bytes": 1}},
                       {"data": {"mediaId": "wwn:0x5abc", "bytes": True}},
                       {"db": {"mediaId": "wwn:0x5abc", "bytes": 24 * GIB}},
                       {"wal": None}, {"unexpected": True}):
            invalid = copy.deepcopy(row)
            invalid["osds"][0].update(change)
            with self.subTest(change=change), self.assertRaises(Rejected):
                media.validate_media(invalid, self.host)
        row["osds"][1]["data"] = {"mediaId": "wwn:0x5abc", "bytes": GIB}
        with self.assertRaises(Rejected):
            media.validate_media(row, self.host)
