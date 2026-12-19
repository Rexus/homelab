"""Synthetic PVE, ZFS and Ceph observations bound to complete Terraform reviews."""

from copy import deepcopy
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from capacity_fixture import seconds_ago
from test_ceph_placement import responses
from test_check_inventory import site
from test_workload_plan import linux_plan, talos_plan
from test_workload_pool import APP, K8S

import check_inventory as inventory
import check_workload as gate
from proxmox_capacity import Rejected

GIB = inventory.GIB


def qualified(count=4):
    baseline, pool, _ = site(count)
    pool["storage"]["local-zfs"] = pool["storage"].pop("local")
    for limits in pool["limits"].values():
        limits["storage"].remove("local")
        limits["storage"].append("local-zfs")
    evidence = pool["inventoryEvidence"]
    sample = evidence["cluster"]
    data = responses(count)
    with patch("cluster_inventory.read_command", side_effect=lambda *a: json.dumps(data[" ".join(a[3:-2])])):
        sample["placement"] = inventory.capture_placement(sample["cluster"])
    osds = {d["id"]: d for d in sample["placement"]["osds"]}
    for i, reading in enumerate(evidence["hosts"]):
        host = reading["host"]
        reading["stores"] = dict(
            local=dict(datastoreId="local-zfs", zfsPool="rpool/data", mediaIds=[host["disks"][2]["id"]],
                       totalBytes=800 * GIB, availableBytes=(400 + i) * GIB),
            shared=dict(datastoreId="vm-data", poolName="guests", fsid=sample["cluster"]["fsid"], poolId=7,
                        totalBytes=900 * GIB,
                        availableBytes=(500 + i) * GIB))
        reading["media"] = dict(fsid=sample["cluster"]["fsid"], osds=[
            dict(id=i * 2 + j, uuid=osds[i * 2 + j]["uuid"],
                 data=dict(mediaId=host["disks"][j]["id"], bytes=1000 * GIB)) for j in range(2)])
    proposal = inventory.draft(pool, evidence["hosts"], sample)
    pool["storageQualification"] = proposal["storageQualification"]
    pool["storage"]["vm-data"]["requireRebuildWhileDown"] = True
    plans = {APP: linux_plan(local_store="local-zfs"), K8S: talos_plan("vm-data")}
    plans[K8S]["timestamp"] = seconds_ago(180)
    reviews = {k: gate.demand(plan, k, "prod", "d" * 64, pool, baseline) for k, plan in plans.items()}
    return baseline, pool, reviews


class StorageQualification(unittest.TestCase):
    def setUp(self):
        self.baseline, self.pool, self.reviews = qualified()

    def assess(self, pool):
        return gate.assess_pool(pool, self.reviews, self.baseline)

    def test_selected_and_larger_pool_use_live_headroom_and_pending_plan_actions(self):
        for count in (4, 5):
            baseline, pool, reviews = qualified(count)
            report = gate.assess_pool(pool, reviews, baseline)["sizing"]
            storage = report["inventory"]["storage"]
            self.assertEqual((storage["localDatastore"], storage["sharedDatastore"]), ("local-zfs", "vm-data"))
            self.assertEqual((storage["pgCount"], storage["osdCount"]), (16, count * 2))
            self.assertEqual(storage["budgets"]["shared"],
                             dict(availableGiB=500, additionalGiB=160, recoveryGiB=0))
            self.assertEqual(storage["budgets"]["rebuild"],
                             dict(availableGiB=(count - 1) * 1000, additionalGiB=480, recoveryGiB=400))
            self.assertEqual(storage["budgets"]["local/pve01"]["additionalGiB"], 0)
            self.assertEqual(storage["budgets"]["local/pve02"]["additionalGiB"], 30)
            self.assertEqual(report["demand"]["localGiB"], 60)
            self.assertNotIn("serial:", json.dumps(report))

    def test_host_collection_with_optional_storage_and_required_pair(self):
        sample = self.pool["inventoryEvidence"]["hosts"][0]
        with tempfile.TemporaryDirectory() as work, patch.object(
                inventory, "capture_host", return_value=sample["host"]), patch.object(
                inventory, "capture_stores", return_value=sample["stores"]) as stores, patch.object(
                inventory, "capture_media", return_value=sample["media"]):
            path = Path(work) / "host.json"
            args = ["check_inventory.py", "host", "--output", str(path), "--ceph-media", "--local-id", "local-zfs"]
            with patch.object(sys, "argv", args), self.assertRaises(SystemExit):
                inventory.main()
            self.assertFalse(path.exists())
            with patch.object(sys, "argv", [*args, "--shared-id", "vm-data"]):
                inventory.main()
            stores.assert_called_once_with(sample["host"], "local-zfs", "vm-data")
            observed = inventory.read_json(path)
            self.assertEqual(observed["media"], sample["media"])
            self.assertEqual(observed["stores"], sample["stores"])

    def test_selection_and_exact_device_roles_cannot_drift(self):
        for change in (
            lambda p, h, c: p.pop("storageQualification"),
            lambda p, h, c: p.pop("hardware"),
            lambda p, h, c: p["storageQualification"].update(ruleId=False),
            lambda p, h, c: h.pop("stores"),
            lambda p, h, c: h.pop("media"),
            lambda p, h, c: c.pop("placement"),
            lambda p, h, c: h["stores"]["local"].update(zfsPool="different/dataset"),
            lambda p, h, c: h["stores"]["local"].update(datastoreId="local"),
            lambda p, h, c: h["stores"]["local"].update(totalBytes=99 * GIB, availableBytes=90 * GIB),
            lambda p, h, c: h["stores"]["shared"].update(poolName="vm-data"),
            lambda p, h, c: h["stores"]["shared"].update(fsid=h["host"]["systemId"]),
            lambda p, h, c: h["stores"]["shared"].update(poolId=70),
            lambda p, h, c: h["media"].update(fsid=h["host"]["systemId"]),
            lambda p, h, c: h["media"]["osds"][0].update(uuid=h["host"]["systemId"]),
            lambda p, h, c: h["media"]["osds"][0]["data"].update(bytes=999 * GIB),
            lambda p, h, c: h["media"]["osds"][0].update(db=dict(mediaId="serial:pve01-2", bytes=GIB)),
            lambda p, h, c: h["media"]["osds"].pop(),
            lambda p, h, c: c["placement"].update(ruleName="new_rule"),
            lambda p, h, c: c["placement"]["pgs"].pop(),
            lambda p, h, c: c["placement"]["pgs"][0].update(up=[0, 1, 2], acting=[0, 1, 2]),
        ):
            pool = deepcopy(self.pool)
            evidence = pool["inventoryEvidence"]
            change(pool, evidence["hosts"][0], evidence["cluster"])
            with self.subTest(line=change.__code__.co_firstlineno), self.assertRaises(Rejected):
                self.assess(pool)

    def test_separate_metadata_on_shared_device_must_match_approved_extent_roles(self):
        host = self.pool["inventoryEvidence"]["hosts"][0]
        disk = dict(id="serial:metadata", bytes=80 * GIB)
        host["host"]["disks"].append(disk)
        self.pool["hardware"]["asset-1"]["disks"].append(disk)
        for osd in host["media"]["osds"]:
            osd["db"] = dict(mediaId=disk["id"], bytes=40 * GIB)
            self.pool["storageQualification"]["osds"][f"osd.{osd['id']}"]["dbMediaId"] = disk["id"]
        self.assess(self.pool)
        osd["wal"] = osd.pop("db")
        with self.assertRaisesRegex(Rejected, "changed-storage-selection"):
            self.assess(self.pool)

    def test_current_space_can_refuse_a_plan_even_with_large_design_budgets(self):
        for change in (
            lambda e: e["hosts"][1]["stores"]["local"].update(availableBytes=40 * GIB - 1),
            lambda e: e["hosts"][0]["stores"]["shared"].update(availableBytes=160 * GIB - 1),
            lambda e: e["cluster"]["placement"].update(maxAvailBytes=160 * GIB - 1),
            lambda e: e["cluster"]["placement"]["osds"][0].update(availableBytes=300 * GIB - 1),
        ):
            pool = deepcopy(self.pool)
            change(pool["inventoryEvidence"])
            with self.subTest(line=change.__code__.co_firstlineno), self.assertRaisesRegex(Rejected, "headroom"):
                self.assess(pool)
        for osd in self.pool["inventoryEvidence"]["cluster"]["placement"]["osds"]:
            osd["availableBytes"] = 450 * GIB
        with self.assertRaisesRegex(Rejected, "headroom"):
            self.assess(self.pool)
        self.pool["storage"]["vm-data"]["requireRebuildWhileDown"] = False
        reading = self.assess(self.pool)["sizing"]["inventory"]["storage"]
        self.assertEqual(reading["rebuildAbsentHosts"], 0)
        self.assertEqual(reading["budgets"]["rebuild"], dict(availableGiB=1200, additionalGiB=480, recoveryGiB=0))
        self.reviews[APP]["workloads"][0]["sizing"].pop("storageAction")
        with self.assertRaisesRegex(Rejected, "missing-storage-action"):
            self.assess(self.pool)

    def test_post_return_space_is_mandatory_while_one_host_remains_drained(self):
        from ceph_capacity import outage_storage
        from storage_qualification import assess_storage

        self.pool["topology"]["profile"] = "maintenance"
        self.pool["storage"]["vm-data"]["requireRebuildWhileDown"] = False
        evidence = self.pool["inventoryEvidence"]
        rows = {r["host"]["nodeName"]: r for r in evidence["hosts"]}
        sample = evidence["cluster"]
        reading = assess_storage(self.pool, rows, sample, self.reviews, applied=False)
        self.assertEqual(reading["rebuildAbsentHosts"], 1)
        self.assertEqual(reading["budgets"]["rebuild"], dict(availableGiB=3000, additionalGiB=480, recoveryGiB=400))
        for osd in sample["placement"]["osds"]:
            osd["availableBytes"] = 450 * GIB
        with self.assertRaisesRegex(Rejected, "insufficient-storage-headroom"):
            assess_storage(self.pool, rows, sample, self.reviews, applied=False)
        reading = assess_storage(self.pool, rows, sample, self.reviews, applied=False, design=True)
        self.assertFalse(reading["rebuildPassed"])
        self.assertEqual(reading["budgets"]["rebuild"], dict(availableGiB=900, additionalGiB=480, recoveryGiB=1100))
        project = outage_storage(self.pool, {"vm-data": 160}, 0, inventory={"storage": reading})
        returned = project({"pve01"}, rebuild_required=True)["vm-data"]
        self.assertEqual(returned["blockers"], ["insufficient-storage-headroom"])
        self.assertFalse(returned["canRebuildWhileDown"])

    def test_post_apply_free_space_is_resampled_and_only_growth_is_pending(self):
        self.pool["sizing"]["growthPercent"] = 10
        # Cover the same growth on the separate external store used by these VMs.
        self.pool["storage"]["site-bulk"]["capacityGiB"] = 700
        receipt = self.assess(self.pool)
        receipt.update(root=APP, poolSHA256=gate.hashed(gate.canonical(self.pool)))
        raw = gate.canonical(receipt)
        guests = [{k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
                  for review in self.reviews.values() for vm in review["workloads"]]
        observed = {k: self.pool[k] for k in ("limits", "voting", "storage", "cephManagers")}
        evidence = deepcopy(self.pool["inventoryEvidence"])
        for row in [*evidence["hosts"], evidence["cluster"]]:
            row["observedAt"] = seconds_ago(10)
        observed.update(appliedAt=seconds_ago(20), observedAt=seconds_ago(3), inventoryComplete=True,
                        guests=guests, receiptSHA256=gate.hashed(raw), inventoryEvidence=evidence)
        evidence["cluster"]["placement"]["maxAvailBytes"] = 16 * GIB
        result = gate.readback(observed, receipt, raw, self.pool)
        self.assertEqual(result["storage"]["budgets"]["shared"]["additionalGiB"], 16)
        self.assertEqual(result["outageCoverage"], dict(expected=5, assessed=5, refused=0, complete=True))
        # Enough space for the resident guests' growth, but no host can accept a restart.
        original = deepcopy(evidence["hosts"])
        for i, reading in enumerate(evidence["hosts"]):
            reading["stores"]["local"]["availableBytes"] = (13 if i < 2 else 10) * GIB
        with self.assertRaisesRegex(Rejected, "insufficient-observed-outage-capacity"):
            gate.readback(observed, receipt, raw, self.pool)
        evidence["hosts"] = original
        evidence["cluster"]["placement"]["maxAvailBytes"] -= 1
        with self.assertRaisesRegex(Rejected, "headroom"):
            gate.readback(observed, receipt, raw, self.pool)

    @unittest.skipUnless(sys.platform == "linux" and os.environ.get("SKYVIEW_BIN"), "Pinned native toolchain")
    def test_native_sizing_includes_local_shared_and_rebuild_budgets(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work)
            for i, (root, review) in enumerate(self.reviews.items()):
                file = path / f"review-{i}.json"
                raw = gate.canonical(review)
                file.write_bytes(raw)
                self.pool["peerPlans"][root] = dict(file=file.name, sha256=gate.hashed(raw))
            source, output = path / "pool.json", path / "sizing.json"
            source.write_bytes(gate.canonical(self.pool))
            script = Path(__file__).resolve().parents[1] / "scripts/skyview/check_sizing.py"
            result = subprocess.run([sys.executable, script, "--pool", source, "--output", output],
                                    capture_output=True, timeout=600)
            self.assertEqual(result.returncode, 0, result.stderr)
            report = inventory.read_json(output)
            self.assertTrue(report["native"]["outcomes"]["replicatedStorage"])
            self.assertEqual(len(report["sizing"]["inventory"]["storage"]["budgets"]), 6)
