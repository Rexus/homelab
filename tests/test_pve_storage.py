"""Exercise the node collector using only synthetic PVE, Ceph and OpenZFS responses."""

import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from proxmox_capacity import Rejected
from pve_storage import capture_stores, validate_stores


def vdev(**fields):
    return dict(state="HEALTHY", read_errors=0, write_errors=0, checksum_errors=0, **fields)


class ProxmoxDatastores(unittest.TestCase):
    def setUp(self):
        self.host = dict(nodeName="pve03", systemId="2d3f762d-736c-4c98-b92d-25ef6a1cb953",
                         physicalCores=8, memoryMiB=32768, nics=[dict(name="eno1", mac="02:12:34:56:78:90")],
                         disks=[dict(id="wwn:0x1234", bytes=1000), dict(id="serial:disk2", bytes=1000)])
        self.local = dict(storage="local-zfs", type="zfspool", pool="rpool/data", content="images,rootdir",
                          digest="revision1")
        self.shared = dict(storage="vm-data", type="rbd", pool="guests", content="images", nodes="pve01,pve03",
                           digest="revision1")
        self.resources = [
            dict(type="storage", id=f"storage/pve03/{store['storage']}", node="pve03", storage=store["storage"],
                 plugintype=store["type"], content="images", shared=i, status="available",
                 disk=0, maxdisk=1) for i, store in enumerate((self.local, self.shared))]
        self.resources += [dict(type="node"), dict(type="storage", node="pve02", storage="local-zfs")]
        self.leaves = {d: vdev(vdev_type="disk", path=f"/dev/{d}") for d in ("sda3", "sdb3")}
        self.mirror = vdev(vdev_type="mirror", vdevs=self.leaves)
        self.tree = vdev(vdevs={"mirror-0": self.mirror})
        self.pool = dict(name="rpool", state="ONLINE", error_count=0, vdevs={"rpool": self.tree})
        self.stats = dict(stored=600, bytes_used=1800, max_avail=2000, quota_objects=0, quota_bytes=0)
        self.fsid = "69ba755e-57ed-433d-b1ab-f9ff9d6149ac"
        self.pools = [dict(name="vm-data", stats=dict(max_avail=4000)), dict(id=7, name="guests", stats=self.stats)]
        self.readonly = "off\n"
        self.dataset = "rpool/data\tfilesystem\toff\tnone\t300\t500\n"
        self.media = {}
        for i, leaf in enumerate(self.leaves):
            disk = {"type": "disk", "size": 1000, "kname": leaf[:-1], "maj:min": f"8:{16 * i}",
                    "tran": "sas", "wwn": None if i else "0x1234", "serial": f"disk{i + 1}"}
            self.media[f"/dev/{leaf}"] = {"type": "part", "size": 900, "kname": leaf,
                                         "maj:min": f"8:{16 * i + 3}", "children": [disk]}
        commands = patch("subprocess.run", side_effect=self.respond)
        self.command = commands.start()
        self.addCleanup(commands.stop)
        devices = patch("osd_media._block_device", side_effect=lambda path: (Path(path), self.media[path]["maj:min"]))
        self.device = devices.start()
        self.addCleanup(devices.stop)
        local_disk = patch("host_inventory._local_disk", return_value=True)
        local_disk.start()
        self.addCleanup(local_disk.stop)

    def respond(self, argv, **kwargs):
        self.assertTrue(kwargs["check"])
        self.assertFalse(kwargs.get("shell"))
        self.assertEqual(kwargs["stderr"], subprocess.DEVNULL)
        self.assertEqual(kwargs["stdin"], subprocess.DEVNULL)
        self.assertNotIn("CEPH_ARGS", kwargs["env"])
        responses = {
            ("/usr/bin/ceph", "-c", "/etc/pve/ceph.conf", "status", "--format", "json"):
                {"fsid": self.fsid},
            ("/usr/bin/ceph", "-c", "/etc/pve/ceph.conf", "df", "detail", "--format", "json"):
                {"pools": self.pools},
            ("/usr/sbin/zpool", "get", "-H", "-o", "value", "readonly", "rpool"): self.readonly,
            ("/usr/sbin/zpool", "status", "-jp", "--json-int", "rpool"): {"pools": {"rpool": self.pool}},
            ("/usr/sbin/zfs", "list", "-Hp", "-o", "name,type,readonly,keystatus,used,available",
             self.local["pool"]): self.dataset,
        }
        for path, data in [("/cluster/resources", self.resources), ("/storage/local-zfs", self.local),
                           ("/storage/vm-data", self.shared)]:
            responses[("/usr/bin/pvesh", "get", path, "--output-format", "json")] = data
        for path, device in self.media.items():
            responses[("/usr/bin/lsblk", "--json", "--bytes", "--inverse", "--tree", "--output",
                       "NAME,KNAME,MAJ:MIN,TYPE,SIZE,WWN,SERIAL,TRAN", path)] = {"blockdevices": [device]}
        # A node storage status GET could activate a missing pool. Only accept these exact commands.
        self.assertIn(argv, responses)
        output = responses[argv]
        if not isinstance(output, str):
            output = json.dumps(output)
        return subprocess.CompletedProcess(argv, 0, stdout=output.encode())

    def capture(self):
        return capture_stores(self.host, "local-zfs", "vm-data")

    def rejects_changes(self, target, changes, action=None):
        for change in changes:
            with self.subTest(change=change), patch.dict(target, change), self.assertRaises(Rejected):
                (action or self.capture)()

    def test_selected_node_and_pool_use_live_logical_bytes(self):
        self.assertEqual(self.capture(), {
            "local": dict(datastoreId="local-zfs", zfsPool="rpool/data", mediaIds=["serial:disk2", "wwn:0x1234"],
                          totalBytes=800, availableBytes=500),
            "shared": dict(datastoreId="vm-data", poolName="guests", fsid=self.fsid, poolId=7,
                           totalBytes=2600, availableBytes=2000)})
        self.assertEqual(self.device.call_count, 2)

    def test_single_disk_encrypted_dataset_and_byte_quota(self):
        self.tree["vdevs"] = {"sda3": self.leaves["sda3"]}
        self.dataset = self.dataset.replace("\tnone\t", "\tavailable\t")
        self.stats["quota_bytes"] = 1000
        result = self.capture()
        self.assertEqual(result["local"]["mediaIds"], ["wwn:0x1234"])
        self.assertEqual(result["shared"]["availableBytes"], 400)
        self.assertEqual(result["shared"]["totalBytes"], 1000)

    def test_reject_unsafe_selection_before_any_command(self):
        for local, shared in (("x/../y", "vm-data"), ("local", "LOCAL"), ("local", "-a")):
            with self.assertRaises(Rejected):
                capture_stores(self.host, local, shared)
        self.command.assert_not_called()

    def test_reject_non_image_wrong_type_or_disabled_storage(self):
        for store in (self.local, self.shared):
            self.rejects_changes(store, [dict(type="dir"), dict(content="rootdir"), dict(disable=1),
                                         dict(nodes="pve02"), dict(storage="different")])
        self.rejects_changes(self.shared, [dict(monhost="other"), {"data-pool": "ec"}, dict(namespace="tenant"),
                                           dict(digest="revision2")])
        self.rejects_changes(self.local, [dict(pool="-foo"), dict(pool="rpool/../data")])

    def test_reject_missing_duplicate_or_unavailable_node_report(self):
        for row in self.resources[:2]:
            self.rejects_changes(row, [dict(node="other"), dict(status="unknown"), dict(shared=2),
                                       dict(content="rootdir"), dict(plugintype="lvm")])
        self.resources.append(self.resources[1])
        with self.assertRaises(Rejected):
            self.capture()

    def test_reject_degraded_ambiguous_or_unusable_zfs(self):
        self.rejects_changes(self.pool, [dict(state="DEGRADED"), dict(name="other"), dict(special={}),
                                         dict(error_count=1)])
        self.rejects_changes(self.mirror, [dict(vdev_type="replacing"), dict(vdevs={}), dict(state="OFFLINE")])
        self.rejects_changes(self.leaves["sdb3"], [dict(path="/dev/sda3"), dict(path="/file"),
                                                 dict(vdev_type="file"), dict(checksum_errors=1)])
        for change in ("other\tfilesystem\toff\t-\t20\t60", "rpool/data\tfilesystem\ton\t-\t20\t60",
                       "rpool/data\tfilesystem\toff\tunavailable\t20\t60", "rpool/data\tfilesystem\toff\t-\t0\t0",
                       "rpool/data\tfilesystem\toff\t-\t500\t1400"):
            with self.subTest(change=change), patch.object(self, "dataset", change), self.assertRaises(Rejected):
                self.capture()
        self.readonly = "on"
        with self.assertRaises(Rejected):
            self.capture()

    def test_refuse_wrong_parent_disk_identity_size_or_hidden_raid(self):
        self.rejects_changes(self.media["/dev/sda3"]["children"][0], [dict(wwn="0x9876"), dict(size=1050)])
        self.rejects_changes(self.media["/dev/sdb3"]["children"][0], [dict(serial="wrong")])
        self.rejects_changes(self.media["/dev/sdb3"], [dict(type="raid1"), dict(children=[])])

    def test_reject_rbd_ambiguity_full_pool_and_unknown_quotas(self):
        self.rejects_changes(self.stats, [dict(stored=-1), dict(max_avail=0), dict(stored=True),
                                          dict(quota_objects=1000), dict(quota_bytes=500)])
        self.rejects_changes(self.pools[1], [dict(name="other"), dict(stats={"max_avail": 1000})])
        self.pools.append(self.pools[1])
        with self.assertRaises(Rejected):
            self.capture()

    def test_retained_evidence_rechecks_media_and_capacity(self):
        row = self.capture()
        self.command.reset_mock()
        self.rejects_changes(row["local"], [dict(mediaIds=[]), dict(mediaIds=["wwn:0x1234"] * 2),
                                            dict(mediaIds=["wwn:0x8888"]), dict(totalBytes=2001)],
                             lambda: validate_stores(row, self.host))
        self.rejects_changes(row["shared"], [dict(totalBytes=True), dict(availableBytes=2601),
                                             dict(unexpected="value"), dict(poolName=None)],
                             lambda: validate_stores(row, self.host))
        self.command.assert_not_called()

    def test_command_failure_and_malformed_json_do_not_disclose_output(self):
        self.command.side_effect = subprocess.CalledProcessError(1, ["private"])
        with self.assertRaisesRegex(Rejected, "^inventory-command-unavailable$"):
            self.capture()
        self.command.side_effect = None
        self.command.return_value.stdout = b'{"private": 1, "private": 2}'
        with self.assertRaisesRegex(Rejected, "^incomplete-or-malformed-datastore-response$"):
            self.capture()
