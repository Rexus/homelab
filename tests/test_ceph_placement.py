"""Synthetic Squid responses for the integrated, replicated Proxmox storage path."""

from copy import deepcopy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from test_cluster_inventory import responses as cluster_responses
import check_inventory
from ceph_placement import capture_placement, validate_placement
from cluster_inventory import capture_cluster
from proxmox_capacity import Rejected


GIB = 1024 ** 3


def responses(count=4, disks=2):
    data = cluster_responses(count, disks)
    osd_map = data["osd dump"]
    osd_map["epoch"] = 91
    osd_map["pools"][0]["pool"] = 70
    osd_map["pools"][1].update(pool=7, crush_rule=0, pg_num=16, pg_num_target=16, pg_num_pending=16,
                               pg_placement_num=16, pg_placement_num_target=16,
                               quota_max_bytes=0, quota_max_objects=0)
    usage = []
    for i, osd in enumerate(osd_map["osds"]):
        osd.update(uuid=f"00000000-0000-4000-8000-{i + 1:012x}", weight=1.0)
        usage.append(dict(id=i, type="osd", status="up", reweight=1.0,
                          kb=1000 * 1024 ** 2, kb_avail=800 * 1024 ** 2))
    data["osd df"] = dict(nodes=usage[::-1], stray=[])
    data["df detail"] = dict(pools=[dict(id=70, name="other", stats=dict(max_avail=0)),
                                    dict(id=7, name="guests", stats=dict(max_avail=600 * GIB))])
    data["status"] = dict(fsid=osd_map["fsid"], osdmap=dict(epoch=91),
                          health=dict(status="HEALTH_OK", checks={}, mutes=[]))
    buckets = []
    for node in data["osd tree"]["nodes"]:
        if node["type"] != "osd":
            weight = 65536 * (disks if node["type"] == "root" else 1)
            items = [dict(id=i, weight=weight) for i in node["children"]]
            buckets.append(dict(id=node["id"], name=node["name"], type_name=node["type"],
                                weight=len(items) * weight, items=items))
    rule = dict(rule_id=0, rule_name="replicated_rule", type=1, steps=[
        dict(op="take", item=-1, item_name="default"),
        dict(op="chooseleaf_firstn", num=0, type="host"), dict(op="emit")])
    data["osd crush dump"] = dict(buckets=buckets, choose_args={}, rules=[rule])
    pgs = []
    for i in range(16):
        members = [((i + r) % count) * disks + (i // count) % disks for r in range(3)]
        pgs.append(dict(pgid=f"7.{i:x}", state="active+clean", up=members, acting=list(members),
                        up_primary=members[0], acting_primary=members[0]))
    pgs.append(dict(pgid="70.0", state="active+clean", up=[0, 2], acting=[0, 2], up_primary=0, acting_primary=0))
    data["pg dump pgs_brief"] = dict(pg_ready=True, pg_stats=pgs)
    return data


class CephPlacement(unittest.TestCase):
    def setUp(self):
        self.data = responses()
        self.calls = []
        commands = patch("cluster_inventory.read_command", side_effect=self.read)
        commands.start()
        self.addCleanup(commands.stop)
        self.cluster = capture_cluster("vm-data")
        self.calls.clear()

    def read(self, *argv):
        if argv[0] == "/usr/bin/pvesh":
            return json.dumps(self.data[argv[2]])
        self.assertEqual(argv[:3], ("/usr/bin/ceph", "-c", "/etc/pve/ceph.conf"))
        self.assertEqual(argv[-2:], ("--format", "json"))
        key = " ".join(argv[3:-2])
        self.calls.append(key)
        return json.dumps(self.data[key])

    def test_selected_pool_complete_sets_and_units(self):
        row = capture_placement(self.cluster)
        self.assertEqual(self.calls, ["osd dump", "osd crush dump", "pg dump pgs_brief",
                                      "osd df", "df detail", "status", "osd dump"])
        self.assertEqual(row["ruleId"], 0)
        self.assertEqual(row["ruleName"], "replicated_rule")
        self.assertEqual(row["poolName"], "guests")
        self.assertEqual(row["pgCount"], 16)
        self.assertEqual(len(row["pgs"]), 16)
        self.assertEqual(row["pgs"][0], dict(id="7.0", up=[0, 2, 4], acting=[0, 2, 4]))
        self.assertEqual(row["pgs"][-1]["id"], "7.f")
        self.assertEqual(row["maxAvailBytes"], 600 * GIB)
        self.assertEqual(row["osds"][0], dict(id=0, uuid=self.data["osd dump"]["osds"][0]["uuid"],
                                             totalBytes=1000 * GIB, availableBytes=800 * GIB))
        self.assertIs(validate_placement(row, self.cluster), row)

    def test_cluster_cli_writes_private_placement_only_on_success(self):
        self.data["status"]["private"] = "excluded"
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "evidence.json"
            argv = ["check_inventory.py", "cluster", "--datastore-id", "vm-data", "--placement", "--output", str(path)]
            with patch.object(sys, "argv", argv):
                check_inventory.main()
                self.assertEqual(path.stat().st_mode & 0o077, 0)
                self.assertNotIn("excluded", path.read_text())
                evidence = json.loads(path.read_text())
                self.assertEqual(evidence.keys(), {"observedAt", "cluster", "placement"})
                self.assertEqual(evidence["cluster"], self.cluster)
                self.assertEqual(validate_placement(evidence["placement"], self.cluster)["pgCount"], 16)
                path.unlink()
                self.data["pg dump pgs_brief"]["pg_ready"] = False
                with self.assertRaisesRegex(SystemExit, "ceph-pg-map-not-ready"):
                    check_inventory.main()
                self.assertFalse(path.exists())

    def test_different_topology_with_unselected_class_shadow(self):
        self.data = responses(5, 1)
        crush = self.data["osd crush dump"]
        crush["buckets"].insert(0, dict(id=-10, type_name="root", name="default~ssd"))
        row = capture_placement(capture_cluster("vm-data"))
        self.assertEqual(len(row["osds"]), 5)
        self.assertEqual(row["pgs"][0]["up"], [0, 1, 2])

    def check_fields(self, record, changes):
        for key, value in changes.items():
            saved = record[key]
            record[key] = value
            with self.subTest(field=key, value=value), self.assertRaises(Rejected):
                capture_placement(self.cluster)
            record[key] = saved

    def test_wrong_rule_or_partial_crush_scope(self):
        crush = self.data["osd crush dump"]
        rule = crush["rules"][0]
        self.check_fields(crush, dict(choose_args={"7": []}))
        self.check_fields(rule, dict(type=3, rule_id=1, steps=rule["steps"] * 2))
        self.check_fields(rule["steps"][0], dict(item=-2, item_name="default~ssd"))
        self.check_fields(rule["steps"][1], dict(op="choose_firstn", num=2, type="osd"))
        root, host = crush["buckets"][:2]
        self.check_fields(root, dict(items=root["items"][1:]))
        self.check_fields(host, dict(name="pve02", type_name="rack"))
        self.check_fields(host["items"][0], dict(weight=0, id=1))
        removed = root["items"].pop()
        root["weight"] -= removed["weight"]
        with self.assertRaisesRegex(Rejected, "unexpected-crush-scope"):
            capture_placement(self.cluster)
        root["name"] = rule["steps"][0]["item_name"] = "default~ssd"
        with self.assertRaisesRegex(Rejected, "unsupported-crush-bucket"):
            capture_placement(self.cluster)

    def test_wrong_cluster_pool_or_unsettled_map(self):
        osd_map = self.data["osd dump"]
        self.check_fields(osd_map, dict(fsid="other", epoch=92))
        self.check_fields(osd_map["pools"][1], dict(type=3, size=2, min_size=1, pg_num_pending=8,
                                                   pg_placement_num_target=32, quota_max_bytes=GIB,
                                                   quota_max_objects=1000))
        self.check_fields(self.data["status"]["health"], dict(status="HEALTH_WARN", checks={"OSD_FULL": {}},
                                                             mutes=[{"code": "OSD_FULL"}]))

    def test_map_changes_during_capture(self):
        def drifting_map(*argv):
            if self.calls and self.calls[-1] == "status":
                self.data["osd dump"]["epoch"] += 1
            return self.read(*argv)

        with patch("cluster_inventory.read_command", side_effect=drifting_map), \
                self.assertRaisesRegex(Rejected, "changed-ceph-map"):
            capture_placement(self.cluster)

    def test_partial_unhealthy_or_colocated_replicas(self):
        report = self.data["pg dump pgs_brief"]
        pgs = report["pg_stats"]
        self.check_fields(report, dict(pg_ready=False, pg_stats=pgs[1:]))
        self.check_fields(pgs[0], dict(pgid="7.1", state="active+clean+inconsistent", up_primary=2,
                                       acting_primary=4, up=[0, 1, 4], acting=[0, 4, 2]))
        for members in ([0, 1, 4], [0, 0, 2], [0, 2], [0, 2, 15], [0, 2, True]):
            pgs[0].update(up=members, acting=members)
            with self.subTest(members=members), self.assertRaisesRegex(Rejected, "invalid-pg-host-placement"):
                capture_placement(self.cluster)

    def test_osd_identity_and_capacity(self):
        osds = self.data["osd dump"]["osds"]
        self.check_fields(osds[0], {"up": 0, "in": 0, "uuid": osds[1]["uuid"], "weight": 0.9})
        usage = self.data["osd df"]
        self.check_fields(usage, dict(stray=[0], nodes=usage["nodes"][1:]))
        self.check_fields(usage["nodes"][0], dict(status="down", reweight=0.0, kb=0, kb_avail=True))
        stats = self.data["df detail"]["pools"][1]
        self.check_fields(stats, dict(id=8, name="different", stats={"max_avail": 0}))
        del osds[0]["uuid"]
        with self.assertRaisesRegex(Rejected, "incomplete-or-malformed-ceph-placement"):
            capture_placement(self.cluster)

    def test_retained_evidence_is_revalidated(self):
        row = capture_placement(self.cluster)
        for field, change in (
            (None, dict(fsid="other")), (None, dict(poolName="other")), (None, dict(ruleId=False)),
            (None, dict(pgCount=15)), (None, dict(maxAvailBytes=9000 * GIB)), (None, dict(extra=True)),
            ("osds", dict(id=1)), ("osds", dict(uuid=self.cluster["fsid"])), ("osds", dict(availableBytes=1001 * GIB)),
            ("pgs", dict(id="70.0")), ("pgs", dict(id="7.10")), ("pgs", dict(acting=[0, 2, 6])),
        ):
            modified = deepcopy(row)
            (modified[field][0] if field else modified).update(change)
            with self.subTest(change=change), self.assertRaises(Rejected):
                validate_placement(modified, self.cluster)


if __name__ == "__main__":
    unittest.main()
