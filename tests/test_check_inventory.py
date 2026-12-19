"""Private hardware selection and independent pre/post-change observations, all synthetic."""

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
from test_capacity import encoded, hashed, readback
from test_ceph_capacity import cluster
from test_workload_pool import APP, fixture
from tier_repo_test_support import TierRepositoryTestCase

import check_capacity as capacity
import check_inventory as inventory
import check_workload as gate
from proxmox_capacity import Rejected

FSID = "69ba755e-57ed-433d-b1ab-f9ff9d6149ac"


def samples(pool, age):
    readings = []
    for i, node in enumerate(pool["limits"], 1):
        readings.append(dict(observedAt=seconds_ago(age), host=dict(
            nodeName=node, systemId=f"0152531c-b9bb-4a46-8240-55bf1c4d39{i:02}",
            physicalCores=18 if i != 2 else 20, memoryMiB=35500 + i,
            disks=[{"id": f"serial:{node}-{disk}", "bytes": 1000 * inventory.GIB} for disk in range(3)],
            nics=[dict(name="eno1", mac=f"02:00:00:00:01:{i:02x}")])))
    result = dict(topologySHA256=capacity.topology_digest(pool), hosts=readings)
    if "vm-data" in pool["storage"]:
        nodes = list(pool["limits"])
        result["cluster"] = dict(observedAt=seconds_ago(age), cluster=dict(
            nodes=nodes, monitors=nodes, managers=nodes[1::-1], datastoreId="vm-data",
            fsid=FSID, poolName="guests", size=3, minSize=2,
            osds=[dict(id=i, host=nodes[i // 2]) for i in range(len(nodes) * 2)]))
    return result


def site(count=4, *, ceph=True, profile="ha"):
    baseline, pool, reviews, _ = fixture(count, profile=profile, cluster=ceph,
                                         node_store="vm-data" if ceph else "shared")
    if ceph:
        selected = cluster(list(pool["limits"]), 2)
        pool["voting"].update(selected["voting"])
        pool["cephManagers"] = selected["cephManagers"]
        store = pool["storage"]["vm-data"] = selected["storage"]["rbd"]
        store["poolName"] = "guests"
        store["clusterFsid"] = FSID
        for i, device in enumerate(store["osds"]):
            device["mediaId"] = f"serial:{device['host']}-{i % 2}"
    pool["inventoryEvidence"] = samples(pool, 40)
    proposed = inventory.draft(pool, pool["inventoryEvidence"]["hosts"])
    pool["hardware"] = proposed["hardware"]
    for node, row in pool["limits"].items():
        pool["hardware"][row["physicalHostId"]]["localMediaIds"] = [f"serial:{node}-2"]
        row["capacity"]["physicalCores"] = proposed["limits"][node]["capacity"]["physicalCores"]
    return baseline, pool, reviews


class GeneratedInventory(TierRepositoryTestCase):
    def test_private_cli_and_selected_topology_reach_shared(self):
        self.generate()
        script = self.root / "verify-shared/scripts/check_inventory.py"
        _, pool, _ = site()
        evidence = pool.pop("inventoryEvidence")
        source = self.root / "source.json"
        source.write_bytes(gate.canonical(pool))
        target = self.root / "bound.json"
        args = [sys.executable, "-S", script, "bind", "--pool", source, "--output", target]
        for i, sample in enumerate(evidence["hosts"]):
            file = self.root / f"host-{i}.json"
            file.write_bytes(gate.canonical(sample))
            args.extend(["--host", file])
        cluster_file = self.root / "cluster.json"
        cluster_file.write_bytes(gate.canonical(evidence["cluster"]))
        result = subprocess.run([*args, "--cluster", cluster_file], capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(inventory.read_json(target), dict(pool, inventoryEvidence=evidence))


class PhysicalInventory(unittest.TestCase):
    def setUp(self):
        self.baseline, self.pool, self.reviews = site()

    def assess(self, pool):
        return gate.assess_pool(pool, self.reviews, self.baseline)

    def test_selected_hardware_and_storage_are_checked_together(self):
        report = self.assess(self.pool)["sizing"]
        self.assertEqual(report["ceph"]["vm-data"]["osdCount"], 8)
        self.assertEqual(report["inventory"]["status"], "matched")
        self.assertEqual(report["inventory"]["cephDatastore"], "vm-data")
        self.assertEqual([r["onlineCores"] for r in report["inventory"]["hosts"]], [18, 20, 18, 18])
        self.assertNotIn("serial:", json.dumps(report["inventory"]))
        for count in (3, 5):
            baseline, pool, reviews = site(count, ceph=False)
            self.assertEqual(len(gate.assess_pool(pool, reviews, baseline)["sizing"]["inventory"]["hosts"]), count)

    def test_inventory_match_cannot_override_a_quorum_refusal(self):
        baseline, pool, reviews = site(profile="maintenance")
        report = gate.assess_pool(pool, reviews, baseline, design=True)
        self.assertEqual(report["sizing"]["inventory"]["status"], "matched")
        self.assertEqual(report["assessment"]["status"], "blocked")

    def test_native_inventory_uses_one_result_for_all_hosts_and_keeps_each_reading(self):
        sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts/skyview"))
        try:
            from check_sizing import sizing_checks
        finally:
            sys.path.pop(0)
        report = self.assess(self.pool)
        checks = sizing_checks(report)
        expression = checks["hostInventory"]
        self.assertEqual(expression.count("HostCapacityMatches("), 4)
        self.assertEqual(expression.count(" and "), 3)
        self.assertIn("HostCapacityMatches(20, 20, 34816, 35502)", expression)
        report["sizing"]["inventory"]["hosts"].pop()
        with self.assertRaisesRegex(Rejected, "missing-host-inventory-check"):
            sizing_checks(report)

    def test_no_partial_or_replayed_host_set_and_no_device_substitution(self):
        for change in (
            lambda p: p.pop("inventoryEvidence"), lambda p: p.pop("hardware"),
            lambda p: p["inventoryEvidence"].update(topologySHA256="0" * 64),
            lambda p: p["inventoryEvidence"]["hosts"].pop(),
            lambda p: p["inventoryEvidence"]["hosts"][0].update(observedAt=seconds_ago(1300)),
            lambda p: p["inventoryEvidence"]["hosts"][0].update(observedAt=seconds_ago(-60)),
            lambda p: p["inventoryEvidence"]["hosts"][0]["host"].update(nodeName="pve02"),
            lambda p: p["inventoryEvidence"]["hosts"][0]["host"].update(physicalCores=36),
            lambda p: p["inventoryEvidence"]["hosts"][0]["host"].update(memoryMiB=34815),
            lambda p: p["hardware"]["asset-1"].update(systemId=p["hardware"]["asset-2"]["systemId"]),
            lambda p: p["hardware"]["asset-1"]["nics"][0].update(name="eno2"),
            lambda p: p["hardware"]["asset-1"]["disks"][0].update(id="serial:other"),
            lambda p: p["hardware"]["asset-1"].update(localMediaIds=[]),
            lambda p: p["hardware"]["asset-1"].update(localMediaIds=["serial:pve01-0"]),
        ):
            pool = deepcopy(self.pool)
            change(pool)
            with self.subTest(line=change.__code__.co_firstlineno), self.assertRaises(Rejected):
                self.assess(pool)

    def test_duplicate_equipment_is_refused_even_before_approval(self):
        for key in ("systemId", "disks", "nics"):
            readings = samples(self.pool, 1)["hosts"]
            readings[1]["host"][key] = readings[0]["host"][key]
            with self.subTest(key=key), self.assertRaisesRegex(Rejected, "reused-hardware"):
                inventory.draft(self.pool, readings)

    def test_cluster_evidence_is_mandatory_and_matches_each_provider(self):
        for change in (
            lambda e: e.pop("cluster"), lambda e: e.update(observedAt=seconds_ago(1201)),
            lambda e: e["cluster"].update(datastoreId="local-zfs"),
            lambda e: e["cluster"].update(fsid="998576da-fca5-42ec-aac9-8776464a7a5a"),
            lambda e: e["cluster"].update(poolName="vm-data"),
            lambda e: e["cluster"].update(size=4), lambda e: e["cluster"].update(minSize=1),
            lambda e: e["cluster"].update(managers=["pve01", "pve03"]),
            lambda e: e["cluster"]["monitors"].pop(), lambda e: e["cluster"]["nodes"].append("pve05"),
            lambda e: e["cluster"]["osds"][0].update(host="pve02"),
        ):
            pool = deepcopy(self.pool)
            change(pool["inventoryEvidence"]["cluster"])
            with self.subTest(line=change.__code__.co_firstlineno), self.assertRaises(Rejected):
                self.assess(pool)

    def test_post_change_readback_must_reobserve_each_host_and_cluster(self):
        receipt = self.assess(self.pool)
        receipt.update(root=APP, poolSHA256=gate.hashed(gate.canonical(self.pool)))
        raw = gate.canonical(receipt)
        guests = [{k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
                  for review in self.reviews.values() for vm in review["workloads"]]
        observed = {k: self.pool[k] for k in ("limits", "voting", "storage", "cephManagers")}
        observed.update(appliedAt=seconds_ago(20), observedAt=seconds_ago(3), inventoryComplete=True,
                        guests=guests, receiptSHA256=gate.hashed(raw))
        with self.assertRaises(Rejected):
            gate.readback(observed, receipt, raw, self.pool)
        for age in (40, 21, 1):
            observed["inventoryEvidence"] = samples(self.pool, age)
            with self.subTest(age=age), self.assertRaises(Rejected):
                gate.readback(observed, receipt, raw, self.pool)
        observed["inventoryEvidence"] = samples(self.pool, 10)
        observed["inventoryEvidence"]["cluster"]["cluster"]["managers"].reverse()
        proof = gate.readback(observed, receipt, raw, self.pool)
        self.assertIn("inventoryObservedFrom", proof)
        observed["inventoryEvidence"]["hosts"][0]["host"]["nics"][0]["name"] = "replacement"
        with self.assertRaisesRegex(Rejected, "changed-host-nics"):
            gate.readback(observed, receipt, raw, self.pool)

    def test_cli_builds_only_a_private_draft_then_binds_without_setting_approval_flags(self):
        with tempfile.TemporaryDirectory() as work, patch.object(inventory, "model", return_value=self.baseline):
            directory = Path(work)
            def invoke(mode, *args):
                with patch.object(sys, "argv", ["check_inventory.py", mode, *map(str, args)]):
                    inventory.main()

            pool = self.pool
            data = pool.pop("inventoryEvidence")
            pool["inventoryComplete"] = False
            source = directory / "source.json"
            source.write_bytes(gate.canonical(pool))
            hosts = []
            for sample in data["hosts"]:
                path = directory / sample["host"]["nodeName"]
                with patch.object(inventory, "capture_host", return_value=sample["host"]):
                    invoke("host", "--output", path)
                hosts.extend(("--host", path))
            proposal, output = directory / "draft", directory / "pool"
            invoke("draft", "--selection", source, *hosts, "--output", proposal)
            proposed = inventory.read_json(proposal)
            self.assertEqual(set(proposed), {"limits", "hardware"})
            self.assertEqual(proposed["hardware"]["asset-1"]["localMediaIds"], [])
            self.assertNotIn("localGiB", proposed["limits"]["pve01"]["capacity"])
            cluster_file = directory / "cluster"
            cluster_file.write_bytes(gate.canonical(data["cluster"]))
            args = ["--pool", source, *hosts, "--cluster", cluster_file, "--output", output]
            invoke("bind", *args)
            self.assertFalse(inventory.read_json(output)["inventoryComplete"])
            self.assertEqual(source.read_bytes(), gate.canonical(pool))
            self.assertEqual(output.stat().st_mode & 0o077, 0)
            with self.assertRaises(SystemExit):
                invoke("bind", *args)

            # Binding a second time must consume fresh files for both the hosts and Ceph.
            applied = seconds_ago(0)
            post = samples(pool, 0)
            new_hosts = []
            for sample in post["hosts"]:
                path = directory / (sample["host"]["nodeName"] + "-after")
                path.write_bytes(gate.canonical(sample))
                new_hosts.extend(("--host", path))
            after = directory / "cluster-after"
            after.write_bytes(gate.canonical(post["cluster"]))
            observed = directory / "observation"
            observed.write_bytes(gate.canonical(dict(appliedAt=applied, observedAt=seconds_ago(0))))
            with self.assertRaises(SystemExit):
                invoke("bind", "--pool", output, "--observation", observed, *hosts, "--cluster", after,
                       "--output", directory / "stale")
            self.assertFalse((directory / "stale").exists())
            invoke("bind", "--pool", output, "--observation", observed, *new_hosts, "--cluster", after,
                   "--output", directory / "bound")
            self.assertEqual(inventory.read_json(directory / "bound")["inventoryEvidence"], post)

    def test_renewal_cannot_use_preincident_or_stale_hardware_in_a_fresh_record(self):
        baseline, pool, reviews = site(5, ceph=False)
        pool["observedAt"] = seconds_ago(450)
        pool["inventoryEvidence"] = samples(pool, 450)
        reviews[APP]["plannedAt"] = seconds_ago(400)
        receipt = gate.assess_pool(pool, reviews, baseline)
        receipt.update(root=APP, poolSHA256=hashed(pool))
        observed = {k: pool[k] for k in ("limits", "voting", "storage")}
        observed.update(appliedAt=seconds_ago(350), observedAt=seconds_ago(3), inventoryComplete=True,
                        receiptSHA256=hashed(receipt), guests=[
                            {k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
                            for vm in reviews[APP]["workloads"]])
        sample = readback(pool, None, age=1)
        with tempfile.TemporaryDirectory() as work:
            path = Path(work)
            (path / "pool").write_bytes(encoded(pool))
            (path / "review").write_bytes(encoded(receipt))
            for age, incident_age, expected in ((8, 30, True), (40, 30, False), (90, 150, False)):
                observed["inventoryEvidence"] = samples(pool, age)
                sample.update(poolReceiptSHA256=hashed(receipt), poolObservationSHA256=hashed(observed))
                (path / "observed").write_bytes(encoded(observed))
                with self.subTest(age=age):
                    self.assertEqual(capacity.pool_requalified(
                        sample, pool, hashed(pool), 60, None, selection_path=path / "pool",
                        baseline=baseline, receipt=path / "review", observation=path / "observed",
                        incident_start=seconds_ago(incident_age)), expected)

    @unittest.skipUnless(sys.platform == "linux" and os.environ.get("SKYVIEW_BIN"), "Pinned native toolchain")
    def test_private_sizing_checks_each_heterogeneous_host_in_native_model(self):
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
            self.assertTrue(report["native"]["outcomes"]["hostInventory"])
            self.assertEqual([r["onlineCores"] for r in report["sizing"]["inventory"]["hosts"]],
                             [18, 20, 18, 18])
