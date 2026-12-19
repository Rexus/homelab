"""Synthetic replicated storage, loss, rebalancing and refusal cases."""

from copy import deepcopy
from itertools import combinations, product
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from ceph_capacity import GIB, logical_capacity, assess_ceph, manager_hosts, outage_storage
from proxmox_capacity import Rejected
from storage_qualification import assess_storage


def ceph_store(hosts: list[str], size=3, min_size=2, *, osds_per_host=1):
    return {
        "kind": "ceph", "qualified": True, "size": size, "minSize": min_size, "failureDomain": "host",
        "monitorDomain": "ceph", "requireRebuildWhileDown": False,
        "osds": [dict(id=f"osd.{i * osds_per_host + disk}", host=node, mediaId=f"media-{node}-{disk}",
                      rawGiB=1000, reservedGiB=100)
                 for i, node in enumerate(hosts) for disk in range(osds_per_host)],
        "fabric": {h: dict(hostFabric=True, qualified=True, publicVlan=21, clusterVlan=22) for h in hosts},
    }


def cluster(nodes, osds_per_host, *, size=3):
    return {
        "hosts": [dict(nodeName=h, physicalHostId=f"asset-{h}") for h in nodes],
        "limits": {h: dict(storage=["rbd"]) for h in nodes},
        "storage": {"rbd": ceph_store(nodes, size=size, osds_per_host=osds_per_host)},
        "voting": {"ceph": dict(nodes=nodes, quorum=len(nodes) // 2 + 1, externalVote=False)},
        "cephManagers": {"ceph": nodes[:2]},
    }


def selection(count=3):
    return cluster([f"h{i}" for i in range(count)], osds_per_host=1)


class CephCapacity(unittest.TestCase):
    def test_selected_four_host_product_covers_one_loss_but_not_drain_plus_loss(self):
        pool = cluster(["pve01", "pve02", "pve03", "pve04"], osds_per_host=2)
        report = assess_ceph(pool, "rbd", 1200, 1, 20)
        self.assertEqual((report["storageHosts"], report["osdCount"]), (4, 8))
        self.assertEqual((report["monitorCount"], report["monitorQuorum"], report["survivingMonitors"]),
                         (4, 3, 3))
        self.assertEqual(report["managerHosts"], ["pve01", "pve02"])
        self.assertEqual(report["survivingManagers"], 1)
        self.assertTrue(report["managerCoverageRetained"])
        self.assertEqual((report["survivingHosts"], report["survivingCopies"]), (3, 2))
        self.assertEqual(report["rebuildLogicalGiB"], 1440)
        self.assertTrue(report["canRebuildWhileDown"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-copies"):
            assess_ceph(pool, "rbd", 1200, 2, 20)
        # A fourth copy alone cannot also replace the two lost monitor votes.
        pool["storage"]["rbd"]["size"] = 4
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-monitor-quorum"):
            assess_ceph(pool, "rbd", 1200, 2, 20)

    def test_baseline_separates_degraded_io_from_restoring_full_replication(self):
        pool = selection()
        original = deepcopy(pool)
        report = assess_ceph(pool, "rbd", 600, 1, 20)
        self.assertEqual(pool, original)
        self.assertEqual(report, {
            "logicalGiB": 600, "growthGiB": 120, "requiredGiB": 720,
            "size": 3, "minSize": 2, "headroomPercent": 20,
            "osdCount": 3, "storageHosts": 3, "rawGiB": 3000, "reservedGiB": 300,
            "usableGiB": 2160, "logicalCapacityGiB": 720,
            "survivingHosts": 2, "survivingCopies": 2, "survivingUsableGiB": 1440,
            "survivingLogicalGiB": 720, "rebuildLogicalGiB": 0, "canRebuildWhileDown": False,
            "requireRebuildWhileDown": False, "rebuildAbsentHosts": 0, "rebuildCapacityGiB": 720,
            "monitorCount": 3, "survivingMonitors": 2, "monitorQuorum": 2,
            "managerHosts": ["h0", "h1"], "managerCount": 2, "survivingManagers": 1,
            "managerCoverageRetained": True,
        })
        pool["storage"]["rbd"]["requireRebuildWhileDown"] = True
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 600, 1, 20)

    def test_return_restores_one_domain_but_keeps_the_maintenance_target_excluded(self):
        pool = selection(5)
        store = pool["storage"]["rbd"]
        store["size"] = 4
        pool["cephManagers"]["ceph"] = ["h2", "h0", "h1"]
        report = assess_ceph(pool, "rbd", 720, 2, 0)
        self.assertEqual(report["managerHosts"], ["h0", "h1", "h2"])
        self.assertEqual(report["survivingManagers"], 1)
        self.assertEqual((report["survivingHosts"], report["survivingCopies"]), (3, 2))
        self.assertEqual((report["rebuildLogicalGiB"], report["canRebuildWhileDown"]), (0, False))
        self.assertEqual((report["rebuildAbsentHosts"], report["rebuildCapacityGiB"]), (1, 720))
        # Healthy capacity is 900 GiB. Three survivors preserve I/O at 721 GiB,
        # but the fourth host returning cannot restore four copies at that demand.
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 721, 2, 0)
        store["requireRebuildWhileDown"] = True
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 720, 2, 0)
        store.update(requireRebuildWhileDown=False, osds=store["osds"][:4])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 0, 2, 0)

    def test_more_than_one_failure_credits_only_the_first_return(self):
        pool = selection(7)
        pool["storage"]["rbd"]["size"] = 5
        report = assess_ceph(pool, "rbd", 720, 3, 0)
        self.assertEqual((report["survivingHosts"], report["rebuildAbsentHosts"]), (4, 2))
        self.assertEqual(report["rebuildCapacityGiB"], 720)
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 721, 3, 0)

    def test_unequal_domains_limit_rebuild_even_if_aggregate_raw_space_is_sufficient(self):
        pool = selection(4)
        backing = pool["storage"]["rbd"]
        for osd, raw in zip(backing["osds"], [1000, 550, 550, 325]):
            osd["rawGiB"] = raw
        report = assess_ceph(pool, "rbd", 181, 1, 0)
        self.assertEqual(report["logicalCapacityGiB"], 450)
        self.assertEqual(report["survivingUsableGiB"], 900)
        self.assertEqual(report["survivingLogicalGiB"], 450)
        self.assertEqual(report["rebuildLogicalGiB"], 180)
        self.assertFalse(report["canRebuildWhileDown"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-capacity"):
            assess_ceph(pool, "rbd", 451, 1, 0)
        backing["requireRebuildWhileDown"] = True
        self.assertTrue(assess_ceph(pool, "rbd", 180, 1, 0)["canRebuildWhileDown"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 181, 1, 0)

    def test_charge_growth_once_and_round_only_after_combining_devices_on_each_host(self):
        pool = selection()
        store = pool["storage"]["rbd"]
        store["headroomPercent"] = 25
        store["osds"][0]["rawGiB"] = 102
        store["osds"].append(dict(id="osd.3", host="h0", mediaId="second", rawGiB=3, reservedGiB=0))
        report = assess_ceph(pool, "rbd", 2, 1, 1)
        self.assertEqual(report["osdCount"], 4)
        self.assertEqual(report["storageHosts"], 3)
        self.assertEqual(report["growthGiB"], 1)
        self.assertEqual(report["requiredGiB"], 3)
        self.assertEqual(report["logicalCapacityGiB"], 3)
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-capacity"):
            assess_ceph(pool, "rbd", 3, 1, 1)

    def test_a_drain_plus_failure_needs_independent_copy_and_monitor_margins(self):
        pool = selection(7)
        backing = pool["storage"]["rbd"]
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-copies"):
            assess_ceph(pool, "rbd", 100, 2, 0)
        backing["size"] = 4
        backing["monitorDomain"] = "monitors"
        pool["cephManagers"] = {"monitors": ["h6", "h2"]}
        pool["voting"] = {"monitors": dict(nodes=["h0", "h1", "h2"], quorum=2, externalVote=False)}
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-monitor-quorum"):
            assess_ceph(pool, "rbd", 100, 2, 0)
        pool["voting"]["monitors"].update(nodes=["h0", "h1", "h2", "h3", "h4"], quorum=3)
        report = assess_ceph(pool, "rbd", 100, 2, 0)
        self.assertEqual((report["monitorCount"], report["survivingMonitors"]), (5, 3))
        self.assertEqual(report["managerHosts"], ["h2", "h6"])
        self.assertEqual(report["survivingManagers"], 0)
        self.assertFalse(report["managerCoverageRetained"])
        self.assertEqual((report["survivingHosts"], report["survivingCopies"]), (5, 2))
        self.assertTrue(report["canRebuildWhileDown"])
        backing["minSize"] = 3
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-copies"):
            assess_ceph(pool, "rbd", 100, 2, 0)

    def test_media_and_osd_identities_are_unique_across_stores_and_hosts(self):
        for field in ("mediaId", "id"):
            pool = selection()
            devices = pool["storage"]["rbd"]["osds"]
            original = deepcopy(devices)
            devices[1][field] = devices[0][field].upper()
            with self.assertRaisesRegex(Rejected, "duplicate-ceph-device"):
                assess_ceph(pool, "rbd", 50, 1, 0)
            pool["storage"]["rbd"]["osds"] = original
            other = deepcopy(pool["storage"]["rbd"])
            for device in other["osds"]:
                for key in ("mediaId", "id"):
                    if key != field:
                        device[key] = "second-" + device[key]
            pool["storage"]["other"] = other
            with self.assertRaisesRegex(Rejected, "duplicate-ceph-device"):
                assess_ceph(pool, "rbd", 50, 1, 0)

    def test_osd_count_cannot_replace_physical_domains(self):
        pool = selection()
        pool["storage"]["rbd"]["osds"][0]["host"] = "h1"
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-hosts"):
            assess_ceph(pool, "rbd", 100, 1, 0)
        pool["hosts"][1]["physicalHostId"] = pool["hosts"][0]["physicalHostId"]
        with self.assertRaisesRegex(Rejected, "site-host-slots-not-distinct"):
            assess_ceph(pool, "rbd", 100, 1, 0)

    def test_disjoint_pools_do_not_borrow_each_others_space(self):
        pool = selection()
        second = deepcopy(pool["storage"]["rbd"])
        for osd in second["osds"]:
            osd.update(id="other-" + osd["id"], mediaId="other-" + osd["mediaId"], rawGiB=2000)
        pool["storage"]["second"] = second
        for row in pool["limits"].values():
            row["storage"].append("second")
        self.assertEqual(assess_ceph(pool, "second", 800, 1, 0)["rawGiB"], 6000)
        self.assertEqual(assess_ceph(pool, "second", 800, 1, 0)["managerHosts"], ["h0", "h1"])
        self.assertEqual(assess_ceph(pool, "rbd", 50, 1, 0)["managerHosts"], ["h0", "h1"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-capacity"):
            assess_ceph(pool, "rbd", 800, 1, 0)

    def test_distinct_manager_hosts_are_required_for_each_cluster(self):
        for members in ([], ["h1"], ["h0", "h0"], ["h1", "unknown"], ["h0", "h1", "h0"],
                        ["h0", None], ["h1", []], "h1", {"active": "h1", "standby": "h0"}):
            pool = selection()
            pool["cephManagers"]["ceph"] = members
            with self.subTest(members=members), self.assertRaisesRegex(Rejected, "invalid-ceph-manager-hosts"):
                assess_ceph(pool, "rbd", 50, 1, 0)
        pool = selection()
        del pool["cephManagers"]
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-manager-domains"):
            assess_ceph(pool, "rbd", 50, 1, 0)
        pool["cephManagers"] = {"ceph": ["h0", "h1"], "other": ["h1", "h2"]}
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-manager-domains"):
            assess_ceph(pool, "rbd", 50, 1, 0)
        pool["storage"] = {}
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-manager-domains"):
            manager_hosts(pool, pool["limits"])
        del pool["cephManagers"]
        self.assertEqual(manager_hosts(pool, pool["limits"]), {})

    def test_manager_placement_is_independent_of_monitor_and_osd_placement(self):
        pool = selection(5)
        pool["voting"]["ceph"].update(nodes=["h0", "h1", "h2"], quorum=2)
        pool["cephManagers"]["ceph"] = ["h4", "h3"]
        store = pool["storage"]["rbd"]
        store["osds"] = store["osds"][:3]
        for host in ("h3", "h4"):
            pool["limits"][host]["storage"] = []
        report = assess_ceph(pool, "rbd", 50, 0, 0)
        self.assertEqual((report["managerHosts"], report["survivingManagers"]), (["h3", "h4"], 2))
        self.assertEqual((report["monitorCount"], report["osdCount"]), (3, 3))
        pool["cephManagers"]["ceph"].reverse()
        self.assertEqual(assess_ceph(pool, "rbd", 50, 0, 0), report)
        del store["fabric"]["h4"]
        with self.assertRaisesRegex(Rejected, "missing-ceph-fabric"):
            assess_ceph(pool, "rbd", 50, 1, 0)

    def test_monitor_group_rejects_external_votes_unknown_hosts_and_relaxed_quorum(self):
        for change in (dict(externalVote=True, externalVoteQualified=True), dict(quorum=1),
                       dict(nodes=["h0", "h1", "h1"]), dict(nodes=["h0", "h1", "unknown"])):
            pool = selection()
            pool["voting"]["ceph"].update(change)
            with self.subTest(change=change), self.assertRaises(Rejected):
                assess_ceph(pool, "rbd", 100, 1, 0)

    def test_qualify_site_host_fabric_including_clients_outside_the_storage_population(self):
        pool = selection(5)
        backing = pool["storage"]["rbd"]
        backing["osds"] = backing["osds"][:3]
        pool["voting"]["ceph"].update(nodes=["h1", "h2", "h3"], quorum=2)
        for path in backing["fabric"].values():
            path.update(publicVlan=301, clusterVlan=302)
        self.assertEqual(assess_ceph(pool, "rbd", 50, 1, 0)["storageHosts"], 3)
        for node in ("h0", "h3", "h4"):
            path = backing["fabric"].pop(node)
            with self.assertRaisesRegex(Rejected, "missing-ceph-fabric"):
                assess_ceph(pool, "rbd", 50, 1, 0)
            backing["fabric"][node] = path
        for change in (dict(hostFabric=False), dict(qualified=False), dict(publicVlan=302), dict(clusterVlan=0),
                       dict(publicVlan=4095), dict(publicVlan=303), dict(guestVnet="ceph")):
            broken = deepcopy(pool)
            broken["storage"]["rbd"]["fabric"]["h0"].update(change)
            with self.subTest(change=change), self.assertRaises(Rejected):
                assess_ceph(broken, "rbd", 50, 1, 0)

    def test_reject_ambiguous_units_and_malformed_settings(self):
        for demand in ((True, 1, 0), (0, -1, 0), (1, 1, 1.5), (-1, 1, 1)):
            with self.subTest(demand=demand), self.assertRaisesRegex(Rejected, "invalid-ceph-demand"):
                assess_ceph(selection(), "rbd", *demand)
        for fields in (dict(qualified=False), dict(size=1), dict(minSize=1), dict(minSize=4), dict(size=True),
                       dict(headroomPct=40), dict(capacityGiB=10000),
                       dict(failureDomain="osd"), dict(headroomPercent=100), dict(requireRebuildWhileDown=1)):
            pool = selection()
            pool["storage"]["rbd"].update(fields)
            with self.subTest(fields=fields), self.assertRaises(Rejected):
                assess_ceph(pool, "rbd", 100, 1, 0)
        for fields in (dict(rawGiB=True), dict(reservedGiB=-1), dict(reservedGiB=1000), dict(host="unknown")):
            pool = selection()
            pool["storage"]["rbd"]["osds"][0].update(fields)
            with self.subTest(fields=fields), self.assertRaises(Rejected):
                assess_ceph(pool, "rbd", 100, 1, 0)

    def test_capacity_bound_matches_enumerating_small_replica_placements(self):
        for budgets in product(range(4), repeat=4):
            for copies in (2, 3, 4):
                possible = {budgets}
                logical = 0
                while possible:
                    next_states = set()
                    for remaining in possible:
                        for targets in combinations(range(4), copies):
                            if all(remaining[i] for i in targets):
                                next_states.add(tuple(value - (i in targets) for i, value in enumerate(remaining)))
                    logical += bool(next_states)
                    possible = next_states
                self.assertEqual(logical_capacity(sorted(budgets, reverse=True), copies), logical)


class OutageStorage(unittest.TestCase):
    def test_rebuild_check_on_return_is_distinct_from_immediate_replica_availability(self):
        pool = selection(5)
        pool["storage"]["rbd"]["size"] = 4
        project = outage_storage(pool, {"rbd": 721}, 0)
        outage = project({"h0", "h1"})["rbd"]
        self.assertTrue(outage["passed"])
        self.assertFalse(outage["canRebuildWhileDown"])
        returned = project({"h0"}, rebuild_required=True)["rbd"]
        self.assertEqual(returned["blockers"], ["insufficient-ceph-rebuild-capacity"])
        self.assertFalse(returned["requireRebuildWhileDown"])
        self.assertTrue(returned["rebuildRequired"])
        self.assertFalse(project({"h0"})["rbd"]["rebuildRequired"])
        with self.assertRaisesRegex(Rejected, "invalid-rebuild-override"):
            project({"h0"}, rebuild_required=1)

    def test_selected_product_separates_monitor_copy_and_manager_margins(self):
        pool = cluster(["pve01", "pve02", "pve03", "pve04"], 2)
        project = outage_storage(pool, {"rbd": 1200}, 20)
        for drain in pool["limits"]:
            single = project({drain})["rbd"]
            self.assertTrue(single["passed"])
            self.assertEqual((single["survivingMonitors"], single["survivingCopies"]), (3, 2))
            self.assertEqual((single["requiredGiB"], single["rebuildLogicalGiB"]), (1440, 1440))
            for failed in pool["limits"].keys() - {drain}:
                lost = frozenset((drain, failed))
                row = project(lost)["rbd"]
                self.assertFalse(row["passed"])
                self.assertEqual(row["blockers"], ["insufficient-ceph-monitor-quorum", "insufficient-ceph-copies"])
                self.assertEqual((row["survivingMonitors"], row["monitorQuorum"]), (2, 3))
                self.assertEqual((row["survivingCopies"], row["minSize"], row["capacityCopies"]), (1, 2, 2))
                self.assertEqual(row["survivingManagers"], len({"pve01", "pve02"} - lost))
                self.assertNotIn("pgCount", row)
        with self.assertRaisesRegex(Rejected, "invalid-ceph-outage"):
            project({"pve05"})

    def test_exact_membership_uses_storage_hosts_and_voters_independently(self):
        pool = selection(7)
        backing = pool["storage"]["rbd"]
        backing.update(size=4, osds=backing["osds"][:5])
        pool["voting"]["ceph"].update(nodes=["h0", "h1", "h2", "h5", "h6"], quorum=3)
        pool["storage"]["external"] = {"kind": "external"}
        project = outage_storage(pool, {"rbd": 300}, 0)
        self.assertEqual(set(project(set())), {"rbd"})
        for outage, monitors, copies, managers in (({"h0", "h1"}, 3, 2, 0), ({"h3", "h4"}, 5, 2, 2),
                                                   ({"h5", "h6"}, 3, 4, 2)):
            row = project(outage)["rbd"]
            self.assertTrue(row["passed"])
            self.assertEqual((row["survivingMonitors"], row["survivingCopies"], row["survivingManagers"]),
                             (monitors, copies, managers))
        empty = project(set(pool["limits"]))["rbd"]
        self.assertEqual((empty["survivingCopies"], empty["survivingLogicalGiB"]), (0, 0))
        self.assertFalse(empty["passed"])

    def test_unequal_host_capacity_refuses_only_the_affected_outages(self):
        pool = selection(4)
        backing = pool["storage"]["rbd"]
        backing["requireRebuildWhileDown"] = True
        for osd, raw in zip(backing["osds"], [1000, 550, 550, 325]):
            osd["rawGiB"] = raw
        project = outage_storage(pool, {"rbd": 181}, 0)
        self.assertEqual(project({"h0"})["rbd"]["blockers"], ["insufficient-ceph-rebuild-capacity"])
        self.assertEqual(project({"h3"})["rbd"]["rebuildLogicalGiB"], 360)
        self.assertTrue(project({"h3"})["rbd"]["passed"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-rebuild-capacity"):
            assess_ceph(pool, "rbd", 181, 1, 0)

    def observed(self):
        # The integration fixture in turn uses this module's reusable host selection.
        from test_storage_qualification import qualified
        _, pool, reviews = qualified()
        evidence = pool["inventoryEvidence"]
        rows = {r["host"]["nodeName"]: r for r in evidence["hosts"]}
        sample = evidence["cluster"]

        def measure(**kwargs):
            return assess_storage(pool, rows, sample, reviews, applied=False, **kwargs)

        return pool, sample["placement"], measure

    def test_observed_pg_counts_and_host_bytes_follow_exact_absences(self):
        pool, placement, measure = self.observed()
        for osd in placement["osds"]:
            if osd["id"] in (0, 1):
                osd["availableBytes"] = (700 + osd["id"] * 100) * GIB - 1
        inventory = {"storage": measure()}
        self.assertTrue(inventory["storage"]["rebuildPassed"])
        project = outage_storage(pool, {"vm-data": 160}, 0, inventory=inventory)
        first = project({"pve01"})["vm-data"]
        self.assertEqual((first["lostRawGiB"], first["survivingFreeRawGiB"], first["additionalRawGiB"]),
                         (501, 3000, 480))
        self.assertEqual((first["impactedPGs"], first["belowMinSizePGs"], first["minimumObservedCopies"]),
                         (12, 0, 2))
        other = project({"pve03"})["vm-data"]
        self.assertEqual((other["lostRawGiB"], other["survivingFreeRawGiB"]), (400, 2898))
        interrupted = project({"pve01", "pve02"})["vm-data"]
        self.assertEqual((interrupted["pgCount"], interrupted["impactedPGs"], interrupted["belowMinSizePGs"],
                          interrupted["minimumObservedCopies"]), (16, 16, 8, 1))
        self.assertIn("pg-below-min-size", interrupted["blockers"])
        with self.assertRaisesRegex(Rejected, "missing-observed-storage"):
            outage_storage(pool, {"vm-data": 160}, 0)

    def test_favorable_pg_map_cannot_relax_minimum_guarantee(self):
        pool, placement, measure = self.observed()
        for pg in placement["pgs"]:
            pg.update(up=[2, 4, 6], acting=[2, 4, 6])
        project = outage_storage(pool, {"vm-data": 160}, 0, inventory={"storage": measure()})
        row = project({"pve01", "pve02"})["vm-data"]
        self.assertEqual((row["minimumObservedCopies"], row["belowMinSizePGs"], row["survivingCopies"]), (2, 0, 1))
        self.assertIn("insufficient-ceph-copies", row["blockers"])

    def test_design_preserves_failed_rebuild_screen_and_normal_admission_refuses(self):
        pool, placement, measure = self.observed()
        pool["topology"]["profile"] = "maintenance"
        with self.assertRaisesRegex(Rejected, "insufficient-rebuild-domains"):
            measure()
        with self.assertRaisesRegex(Rejected, "invalid-storage-assessment-mode"):
            measure(design=1)
        report = measure(design=True)
        self.assertFalse(report["rebuildPassed"])
        self.assertEqual(report["budgets"]["rebuild"]["availableGiB"], 2000)
        pool["topology"]["profile"] = "ha"
        for osd in placement["osds"]:
            osd["availableBytes"] = 450 * GIB
        with self.assertRaisesRegex(Rejected, "insufficient-storage-headroom"):
            measure()
        report = measure(design=True)
        self.assertFalse(report["rebuildPassed"])
        project = outage_storage(pool, {"vm-data": 160}, 0, inventory={"storage": report})
        row = project({"pve01"})["vm-data"]
        self.assertEqual(row["blockers"], ["insufficient-storage-headroom"])
        self.assertFalse(row["canRebuildWhileDown"])
        placement["maxAvailBytes"] = 159 * GIB
        with self.assertRaisesRegex(Rejected, "insufficient-storage-headroom"):
            measure(design=True)

