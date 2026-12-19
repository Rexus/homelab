"""Exercise the local collector with synthetic procfs, sysfs and util-linux output only."""

import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import host_inventory as inventory
from proxmox_capacity import Rejected


class HostInventory(unittest.TestCase):
    def setUp(self):
        area = tempfile.TemporaryDirectory()
        self.addCleanup(area.cleanup)
        root = Path(area.name)
        self.sys, self.memory = root / "sys", root / "meminfo"
        self.identity = self.sys / "class/dmi/id/product_uuid"
        self.identity.parent.mkdir(parents=True)
        self.identity.write_text("0F479E3B-67D1-4BC8-9DBA-BCBC06544821\n")
        self.memory.write_text("MemTotal:       16778239 kB\nMemAvailable: 999 kB\n")
        self.cpu = "# CPU,Socket,Core\n0,0,0\n1,0,0\n4,0,2\n6,1,0\n"
        self.devices = [
            dict(type="disk", kname="sda", tran="sas", wwn="0x5000CCA042123456", serial="X", size=2**40),
            dict(type="disk", kname="nvme1n1", tran="nvme", wwn=None, serial="Y", size=2**39),
            dict(type="disk", kname="sdb", tran="iscsi"),
            dict(type="disk", kname="rbd0"), dict(type="disk", kname="zd0"),
            dict(type="part", kname="sda1"), dict(type="lvm", kname="dm-0"),
            dict(type="loop", kname="loop0"),
        ]
        (self.sys / "block/sda/device").mkdir(parents=True)
        self.nvme = self.sys / "block/nvme1n1/device/nvme1"
        self.nvme.mkdir(parents=True)
        (self.nvme / "transport").write_text("pcie\n")
        self.net = self.sys / "class/net"
        for port in ("eno2", "eno1", "vf0"):
            (self.net / port / "device").mkdir(parents=True)
            (self.net / port / "type").write_text("1\n")
            (self.net / port / "operstate").write_text("down\n")
            (self.net / port / "address").write_text("02:00:00:00:00:AA\n")
        (self.net / "eno2/bonding_slave").mkdir()
        (self.net / "eno2/bonding_slave/perm_hwaddr").write_text("02:00:00:00:00:BB\n")
        (self.net / "vf0/device/physfn").mkdir()
        (self.net / "vmbr0").mkdir()
        for mock in (patch.object(inventory, "SYS", self.sys), patch.object(inventory, "MEMINFO", self.memory),
                     patch.object(inventory.socket, "gethostname", return_value="pve01.example.test"),
                     patch.object(inventory.subprocess, "run", side_effect=self.command)):
            mock.start()
            self.addCleanup(mock.stop)

    def command(self, argv, **kwargs):
        self.assertTrue(kwargs["check"])
        self.assertFalse(kwargs.get("shell"))
        self.assertEqual(kwargs["stderr"], subprocess.DEVNULL)
        self.assertGreater(kwargs["timeout"], 0)
        if argv[0] == "/usr/bin/lscpu":
            self.assertEqual(argv[1:], ("--online", "--physical", "--parse=CPU,SOCKET,CORE"))
            return subprocess.CompletedProcess(argv, 0, stdout=self.cpu.encode())
        self.assertEqual(argv, ("/usr/bin/lsblk", "--json", "--bytes", "--nodeps",
                                "--output", "KNAME,TYPE,SIZE,WWN,SERIAL,TRAN"))
        return subprocess.CompletedProcess(argv, 0, stdout=json.dumps({"blockdevices": self.devices}).encode())

    def test_inventory_preserves_physical_identities_and_floors_kernel_memory(self):
        self.devices.reverse()
        self.assertEqual(inventory.capture_host(), {
            "nodeName": "pve01", "systemId": "0f479e3b-67d1-4bc8-9dba-bcbc06544821",
            "physicalCores": 3, "memoryMiB": 16384,
            "disks": [{"id": "serial:Y", "bytes": 2**39},
                      {"id": "wwn:0x5000cca042123456", "bytes": 2**40}],
            "nics": [{"name": "eno1", "mac": "02:00:00:00:00:aa"},
                     {"name": "eno2", "mac": "02:00:00:00:00:bb"}],
        })

    def test_fabric_nvme_is_excluded_and_missing_local_transport_is_refused(self):
        (self.nvme / "transport").write_text("tcp\n")
        self.assertEqual(len(inventory.capture_host()["disks"]), 1)
        (self.nvme / "transport").unlink()
        with self.assertRaises(Rejected):
            inventory.capture_host()

    def test_rejects_unknown_topology_and_ambiguous_threads(self):
        for cpu in ("# empty\n", "0,-,3", "0,0,-", "0,1,3\n0,2,4"):
            self.cpu = cpu
            with self.subTest(cpu=cpu), self.assertRaises(Rejected):
                inventory.capture_host()

    def test_rejects_incomplete_or_inconsistent_memory_information(self):
        for data in ("MemAvailable: 1024 kB", "MemTotal: 4 GB", "MemTotal: 0 kB",
                     "MemTotal: 2048 kB\nMemTotal: 4096 kB"):
            self.memory.write_text(data)
            with self.subTest(data=data), self.assertRaises(Rejected):
                inventory.capture_host()

    def test_rejects_disk_aliases_missing_identities_and_invalid_sizes(self):
        for change in ({"wwn": "0x5000cca042123456"}, {"serial": None}, {"serial": "unknown"},
                       {"size": True}, {"size": 0}, {"size": "123"}):
            with self.subTest(change=change), patch.dict(self.devices[1], change), self.assertRaises(Rejected):
                inventory.capture_host()

    def test_refuses_multiple_namespaces_of_one_medium(self):
        other = self.sys / "block/nvme1n2/device"
        other.mkdir(parents=True)
        (other / "transport").write_text("pcie\n")
        self.devices.append(dict(self.devices[1], kname="nvme1n2", wwn="0x5000cca042123457"))
        with self.assertRaisesRegex(Rejected, "ambiguous-physical-disk"):
            inventory.capture_host()

    def test_rejects_unknown_system_identity(self):
        for identity in ("", "board-serial", "00000000-0000-0000-0000-000000000000",
                         "ffffffff-ffff-ffff-ffff-ffffffffffff", "03000200-0400-0500-0006-000700080009"):
            self.identity.write_text(identity)
            with self.subTest(identity=identity), self.assertRaises(Rejected):
                inventory.capture_host()
        self.identity.unlink()
        with self.assertRaisesRegex(Rejected, "^host-inventory-unavailable$"):
            inventory.capture_host()

    def test_rejects_unavailable_tools_without_leaking_details(self):
        for error in (PermissionError("private"), subprocess.TimeoutExpired("private", 30),
                      subprocess.CalledProcessError(1, ["private"])):
            with patch.object(inventory.subprocess, "run", side_effect=error):
                with self.assertRaisesRegex(Rejected, "^inventory-command-unavailable$"):
                    inventory.capture_host()
        for malformed in (b"\xff", b"x" * (16 * 1024 * 1024 + 1)):
            with patch.object(inventory.subprocess, "run") as run:
                run.return_value.stdout = malformed
                with self.assertRaises(Rejected):
                    inventory.read_command("/usr/bin/lscpu")

    def test_validates_retained_records_independently(self):
        row = inventory.capture_host()
        for change in ({"systemId": "unknown"}, {"memoryMiB": False}, {"physicalCores": 0},
                       {"nodeName": "a/b"}, {"nics": []}, {"disks": []}, {"disks": row["disks"] * 2},
                       {"nics": row["nics"] * 2}, {"unexpected": True}):
            with self.subTest(change=change), self.assertRaises(Rejected):
                inventory.validate_host({**row, **change})
        for mac in ("01:00:00:00:00:01", "00:00:00:00:00:00", "missing", row["nics"][1]["mac"]):
            invalid = copy.deepcopy(row)
            invalid["nics"][0]["mac"] = mac
            with self.subTest(mac=mac), self.assertRaises(Rejected):
                inventory.validate_host(invalid)
