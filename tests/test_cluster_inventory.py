"""Read-only inventory at the CLI boundary, using synthetic PVE and Ceph responses only."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
import check_inventory
from cluster_inventory import capture_cluster, validate_cluster
from proxmox_capacity import Rejected


def responses(count=4, disks=2):
    hosts = [f"pve{i + 1:02d}" for i in range(count)]
    fsid = "69ba755e-57ed-433d-b1ab-f9ff9d6149ac"
    # Daemon IDs deliberately differ from the physical hosts. Active is on the second host.
    mons = [dict(name=f"mon{i}", hostname=h) for i, h in enumerate(hosts)]
    mgrs = [dict(name="first", hostname=hosts[0]), dict(name="second", hostname=hosts[1])]
    branches = [dict(id=-i - 2, name=h, type="host", children=[i * disks + k for k in range(disks)])
                for i, h in enumerate(hosts)]
    data = [dict(id=i, name=f"osd.{i}", type="osd", status="up", exists=1, reweight=1.0)
            for i in range(count * disks)]
    return {
        "/cluster/status": [dict(type="cluster", quorate=1, nodes=count, name="example")] +
                           [dict(type="node", name=h, nodeid=i + 1, online=1) for i, h in enumerate(hosts)],
        "/storage/vm-data": dict(storage="vm-data", type="rbd", content="images,rootdir",
                                 pool="guests", nodes=",".join(hosts)),
        "quorum_status": dict(quorum=list(range(count)), quorum_names=[m["name"] for m in mons],
                              monmap=dict(fsid=fsid, mons=[dict(name=m["name"], rank=i) for i, m in enumerate(mons)])),
        "mon metadata": mons,
        "mgr dump": dict(epoch=15, available=True, active_name="second", active_gid=21,
                         standbys=[dict(name="first", gid=13)]),
        "mgr metadata": mgrs,
        "osd dump": dict(fsid=fsid, osds=[{"osd": r["id"], "up": 1, "in": 1} for r in data],
                         pools=[dict(pool_name="other"), dict(pool_name="guests", type=1, size=3, min_size=2)]),
        "osd tree": dict(nodes=[dict(id=-1, type="root", name="default", children=[b["id"] for b in branches])]
                         + branches + data, stray=[]),
    }


class ClusterInventory(unittest.TestCase):
    def setUp(self):
        self.data = responses()
        self.calls = []
        commands = patch("subprocess.run", side_effect=self.run_fixture)
        self.command = commands.start()
        self.addCleanup(commands.stop)

    def run_fixture(self, argv, **kwargs):
        self.assertTrue(kwargs["check"])
        self.assertFalse(kwargs.get("shell"))
        self.assertEqual(kwargs["stdin"], subprocess.DEVNULL)
        self.assertEqual(kwargs["stderr"], subprocess.DEVNULL)
        self.assertGreater(kwargs["timeout"], 0)
        self.assertNotIn("CEPH_ARGS", kwargs["env"])
        if argv[0] == "/usr/bin/pvesh":
            self.assertEqual(argv[1], "get")
            self.assertEqual(argv[3:], ("--output-format", "json"))
            key = argv[2]
        else:
            self.assertEqual(argv[:3], ("/usr/bin/ceph", "-c", "/etc/pve/ceph.conf"))
            self.assertEqual(argv[-2:], ("--format", "json"))
            key = " ".join(argv[3:-2])
        self.assertIn(key, self.data)
        self.calls.append(key)
        return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(self.data[key]).encode())

    def test_selected_cluster_resolves_daemon_hosts_and_all_osds(self):
        self.data["osd tree"]["nodes"].reverse()
        self.data["/cluster/status"].reverse()
        cluster = capture_cluster("vm-data")
        hosts = ["pve01", "pve02", "pve03", "pve04"]
        self.assertEqual(cluster, {
            "fsid": self.data["osd dump"]["fsid"],
            "nodes": hosts, "datastoreId": "vm-data", "poolName": "guests", "size": 3, "minSize": 2,
            "monitors": hosts, "managers": ["pve02", "pve01"],
            "osds": [dict(id=i, host=hosts[i // 2]) for i in range(8)],
        })
        self.assertCountEqual(self.calls, [*self.data, "mgr dump"])
        self.assertEqual([cmd for cmd in self.calls if cmd.startswith("mgr ")],
                         ["mgr dump", "mgr metadata", "mgr dump"])
        self.assertIs(validate_cluster(cluster), cluster)

    def test_manager_roles_may_exchange_between_complete_captures(self):
        self.assertEqual(capture_cluster("vm-data")["managers"], ["pve02", "pve01"])
        self.data["mgr dump"].update(epoch=16, active_name="first", active_gid=13,
                                     standbys=[dict(name="second", gid=27)])
        self.assertEqual(capture_cluster("vm-data")["managers"], ["pve01", "pve02"])

    def test_multiple_standbys_need_independent_hosts_and_complete_identities(self):
        standby = dict(name="third", gid=32)
        metadata = dict(name="third", hostname="pve03")
        self.data["mgr dump"]["standbys"].insert(0, standby)
        with self.assertRaisesRegex(Rejected, "incomplete-ceph-daemon-metadata"):
            capture_cluster("vm-data")
        self.data["mgr metadata"].append(metadata)
        self.assertEqual(capture_cluster("vm-data")["managers"], ["pve02", "pve01", "pve03"])
        for owner, change in ((standby, {"name": "first"}), (standby, {"gid": 13}),
                              (standby, {"gid": 21}), (metadata, {"hostname": "pve01"}),
                              (metadata, {"hostname": "pve02"})):
            with self.subTest(change=change), patch.dict(owner, change), self.assertRaises(Rejected):
                capture_cluster("vm-data")

    def test_manager_map_must_stay_consistent_through_metadata_lookup(self):
        for change in (dict(epoch=16), dict(active_gid=25), dict(standbys=[dict(name="first", gid=27)]),
                       dict(active_name="first", active_gid=13, standbys=[dict(name="second", gid=21)]),
                       dict(available=False)):
            with self.subTest(change=change), self.assertRaises(Rejected):
                self.data = responses()

                def transition(argv, **kwargs):
                    response = self.run_fixture(argv, **kwargs)
                    if self.calls[-1] == "mgr metadata":
                        self.data["mgr dump"].update(change)
                    return response

                self.command.side_effect = transition
                capture_cluster("vm-data")

    def test_cluster_cli_writes_only_normalized_fields_after_success(self):
        self.data["mgr dump"]["services"] = {"dashboard": "private"}
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "cluster.json"
            argv = ["check_inventory.py", "cluster", "--datastore-id", "vm-data", "--output", str(path)]
            with patch.object(sys, "argv", argv):
                check_inventory.main()
                self.assertEqual(path.stat().st_mode & 0o077, 0)
                self.assertNotIn("private", path.read_text())
                evidence = json.loads(path.read_text())
                self.assertEqual(evidence.keys(), {"observedAt", "cluster"})
                self.assertEqual(validate_cluster(evidence["cluster"])["poolName"], "guests")
                path.unlink()
                self.data["osd dump"]["osds"][0]["in"] = 0
                with self.assertRaisesRegex(SystemExit, "unavailable-osd"):
                    check_inventory.main()
                self.assertFalse(path.exists())

    def test_different_topology_and_independent_datastore_id(self):
        self.data = responses(5, 1)
        store = self.data.pop("/storage/vm-data")
        del store["nodes"]
        self.data["/storage/alternate"] = {**store, "storage": "alternate"}
        self.data["mon metadata"].pop()
        self.data["quorum_status"]["monmap"]["mons"].pop()
        self.data["quorum_status"]["quorum"].pop()
        self.data["quorum_status"]["quorum_names"].pop()
        cluster = capture_cluster("alternate")
        self.assertEqual((len(cluster["nodes"]), len(cluster["monitors"]), len(cluster["osds"])), (5, 4, 5))
        self.assertEqual((cluster["datastoreId"], cluster["poolName"]), ("alternate", "guests"))

    def test_invalid_store_identifiers_never_reach_a_command(self):
        for value in ("", None, True, "../storage", "vm data", "--force"):
            with self.subTest(value=value), self.assertRaises(Rejected):
                capture_cluster(value)
        self.command.assert_not_called()

    def test_partial_or_misdirected_storage_and_cluster_state_is_refused(self):
        for change in ({"type": "zfspool"}, {"storage": "local"}, {"pool": None}, {"pool": "not-found"},
                       {"nodes": "pve01,pve02"}, {"content": "rootdir"}, {"disable": 1},
                       {"monhost": "external"}, {"data-pool": "other"}):
            with self.subTest(change=change), self.assertRaises(Rejected):
                self.data = responses()
                self.data["/storage/vm-data"].update(change)
                capture_cluster("vm-data")
        for path, replacement in (
            (("/cluster/status", 0, "quorate"), 0), (("/cluster/status", 2, "online"), 0),
            (("/cluster/status", 0, "nodes"), 5), (("/cluster/status", 1, "nodeid"), 2),
            (("/cluster/status", 1, "name"), "pve02"), (("osd dump", "fsid"), "other"),
            (("osd dump", "pools", 1, "type"), 3), (("osd dump", "pools", 1, "size"), True),
            (("osd dump", "pools", 0, "pool_name"), "guests"), (("osd dump", "pools", 1, "min_size"), 4),
            (("quorum_status", "quorum_names"), ["mon0", "mon1", "mon2"]),
            (("quorum_status", "quorum"), [0, 1, 2]),
            (("mon metadata", 0, "hostname"), "pve03"), (("mon metadata", 0, "name"), "wrong"),
            (("mgr dump", "available"), False), (("mgr dump", "standbys"), []),
            (("mgr dump", "epoch"), None), (("mgr dump", "active_gid"), 0),
            (("mgr dump", "active_gid"), True), (("mgr dump", "standbys", 0, "gid"), "13"),
            (("mgr dump", "standbys", 0, "gid"), 21), (("mgr dump", "standbys"), [{"name": "first"}]),
            (("mgr dump", "active_name"), "first"), (("mgr dump", "active_name"), "Second"),
            (("mgr metadata", 0, "name"), "second"), (("mgr metadata", 0, "hostname"), "pve01.example"),
            (("mgr metadata", 0, "hostname"), "pve02"), (("mgr metadata", 1, "hostname"), "unknown"),
            (("osd dump", "osds", 0, "up"), 0), (("osd dump", "osds", 0, "in"), 0),
            (("osd dump", "osds", 0, "osd"), 1), (("osd tree", "nodes", 5, "status"), "down"),
            (("osd tree", "nodes", 1, "children"), [0]), (("osd tree", "nodes", 1, "children"), [0, 1, 2]),
            (("osd tree", "nodes", 1, "name"), "foreign"), (("osd tree", "stray"), [{"id": 8}]),
        ):
            with self.subTest(path=path, replacement=replacement), self.assertRaises(Rejected):
                self.data = responses()
                parent = self.data
                for field in path[:-1]:
                    parent = parent[field]
                parent[path[-1]] = replacement
                capture_cluster("vm-data")

    def test_malformed_offline_records_are_rejected(self):
        cluster = capture_cluster("vm-data")
        for change in ({"extra": "unreviewed"}, {"nodes": []}, {"monitors": None}, {"managers": ["pve01"]},
                       {"poolName": " "}, {"size": 0}, {"osds": []}, {"osds": cluster["osds"] * 2},
                       {"osds": [{"id": True, "host": "pve01"}]}, {"osds": [{"id": 0, "host": []}]}):
            with self.subTest(change=change), self.assertRaises(Rejected):
                validate_cluster({**cluster, **change})

    def test_cli_errors_and_ambiguous_json_do_not_disclose_output(self):
        for error in (subprocess.TimeoutExpired("ceph", 30, output=b"private"),
                      subprocess.CalledProcessError(1, ["ceph"], stderr=b"private"),
                      FileNotFoundError("private")):
            self.command.side_effect = error
            with self.assertRaisesRegex(Rejected, "^inventory-command-unavailable$"):
                capture_cluster("vm-data")
        for raw in (b"private", b'{"a":1,"a":2}', b'[{"type":"node","name":"private"}]'):
            self.command.side_effect = None
            self.command.return_value = subprocess.CompletedProcess([], 0, stdout=raw)
            with self.assertRaisesRegex(Rejected, "^incomplete-or-malformed-cluster-response$"):
                capture_cluster("vm-data")
