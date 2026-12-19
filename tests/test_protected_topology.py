"""Compare outage coverage at fixed guest demand, replica I/O floor and restoration SLA."""

import unittest

from capacity_fixture import plan_for, seconds_ago
from test_ceph_capacity import cluster
from test_workload_pool import APP, fixture
import check_workload as gate
from outage_analysis import cases
from proxmox_capacity import Rejected


def candidate(host_count, copies, *, manager_count=3, rebuild_while_down=True):
    """Keep the same three protected VM pairs on every candidate's first three hosts."""
    baseline, pool, _, _ = fixture(host_count, cluster=False, node_store="vm-data")
    nodes = list(pool["limits"])
    providers = cluster(nodes, 2, size=copies)
    pool["voting"].update(providers["voting"])
    pool["cephManagers"] = providers["cephManagers"]
    pool["cephManagers"]["ceph"] = nodes[:manager_count]
    store = providers["storage"]["rbd"]
    store.update(poolName="fixture-guests", requireRebuildWhileDown=rebuild_while_down, headroomPercent=20)
    pool["storage"]["vm-data"] = store
    pool["sizing"]["growthPercent"] = 10

    # Pair placements 1/2, 3/1 and 2/3 keep the initial demand identical as the pool grows.
    members = {f"guest-{i}": 300 + i for i in range(1, 7)}
    plan = plan_for(dict(setup="example", members=members, hosts=pool["hosts"][:3] * 2))
    # A matrix runs several full native evaluations. Date this synthetic plan at creation.
    plan["timestamp"] = seconds_ago(0)
    variables = plan["variables"]
    variables["proxmox_storage_classes"]["value"] = {"shared": {"vm_disk": "vm-data"}}
    variables["proxmox_template_catalog"]["value"]["9101"]["node_name"] = nodes[0]
    variables["network_zones"]["value"]["selected"].update(bridge="admin", vlan_id=None)
    for request in variables["vm_instances"]["value"].values():
        request.update(size="medium", storage_class="shared")
        request["extra_disks"][0].update(storage_class="shared", size_gb=100)
    for module, change in zip(plan["planned_values"]["root_module"]["child_modules"], plan["resource_changes"]):
        for vm in (module["resources"][0]["values"], change["change"]["after"]):
            vm.update(cpu=[dict(cores=2, sockets=1)], memory=[dict(dedicated=4096)])
            vm["clone"][0]["node_name"] = nodes[0]
            vm["network_device"][0].update(bridge="admin", vlan_id=None)
            vm["disk"][1]["size"] = 100
            for block in ("disk", "efi_disk", "initialization", "tpm_state"):
                for device in vm[block]:
                    device["datastore_id"] = "vm-data"
    review = gate.demand(plan, APP, pool["environment"], gate.hashed(gate.canonical(plan)), pool, baseline)
    pool["workloads"] = {str(vm["vmid"]): dict(root=APP, address=vm["address"], eligibleHosts=nodes,
                                               canEvacuate=True, canRestart=True)
                         for vm in review["workloads"]}
    ids = sorted(pool["workloads"])
    pool["groups"] = {f"pair-{i // 2 + 1}": dict(members=ids[i:i + 2], minimumSurvivors=1, voters=[], quorum=0)
                      for i in range(0, len(ids), 2)}
    return baseline, pool, {APP: review}


class ProtectedTopology(unittest.TestCase):
    def test_manager_continuity_and_capacity_at_each_first_return(self):
        for n in (4, 5, 6):
            for managers in (2, 3):
                for copies in (3, 4):
                    with self.subTest(hosts=n, managers=managers, copies=copies):
                        baseline, pool, reviews = candidate(n, copies, manager_count=managers,
                                                            rebuild_while_down=False)
                        result = gate.assess_pool(pool, reviews, baseline, design=True)
                        report = result["assessment"]
                        expected = n * (n - 1) if n < 5 or copies == 3 else (2 if managers == 2 else 0)
                        self.assertEqual(report["coverage"], dict(complete=True, expected=n*n + n + 1,
                                                                 assessed=n*n + n + 1, refused=expected))
                        if expected:
                            with self.assertRaises(Rejected):
                                gate.assess_pool(pool, reviews, baseline)
                        else:
                            self.assertEqual(gate.assess_pool(pool, reviews, baseline)["assessment"], report)
                        for target, failed, case in cases(report):
                            absent = set(failed) | ({target} if target else set())
                            lost = set(pool["cephManagers"]["ceph"]) <= absent
                            self.assertEqual("lost-ceph-management" in case["blockers"], lost)
                            if not failed:
                                continue
                            store = case["storage"]["vm-data"]
                            returned = store["firstReturns"][failed[0]]
                            self.assertEqual(returned["survivingHosts"], n - int(target is not None))
                            self.assertEqual(store["survivingCopies"], copies - len(absent))
                            if target and n == 5 and copies == 4:
                                self.assertFalse(store["canRebuildWhileDown"])
                                self.assertEqual(returned["rebuildLogicalGiB"], 1440)

    def test_first_return_cannot_credit_other_failures_or_the_drain(self):
        baseline, pool, reviews = candidate(7, 5, manager_count=4, rebuild_while_down=False)
        pool["restorationPlan"]["sla"]["requiredHostLosses"] = 2
        pool["groups"] = {}
        report = gate.assess_pool(pool, reviews, baseline)["assessment"]
        row = report["drains"]["pve01"]["multipleLosses"][0]
        store = row["storage"]["vm-data"]
        self.assertEqual(set(store["firstReturns"]), set(row["hosts"]))
        self.assertTrue(all(r["survivingHosts"] == 5 for r in store["firstReturns"].values()))
        self.assertFalse(store["canRebuildWhileDown"])
        self.assertTrue(store["passed"])

    def test_same_protected_pairs_and_sla_across_host_and_copy_counts(self):
        # Expected refusals include single absences on four hosts with four copies.
        # Even one missing host then leaves no fourth domain for the required rebuild.
        votes = {"insufficient-host-quorum", "insufficient-ceph-monitor-quorum"}
        rebuild = {"insufficient-ceph-rebuild-capacity"}
        copies_lost = {"insufficient-ceph-copies"}
        matrix = (
            # hosts, copies, refused, single absence, drain plus one failure
            (4, 3, 12, set(), votes | copies_lost | rebuild),
            (5, 3, 20, set(), copies_lost),
            (6, 3, 30, set(), copies_lost),
            (4, 4, 20, rebuild, votes | rebuild),
            (5, 4, 20, set(), rebuild),
            (6, 4, 0, set(), set()),
        )
        for n, copies, refused, single, interrupted in matrix:
            with self.subTest(hosts=n, copies=copies):
                baseline, pool, reviews = candidate(n, copies)
                self.assertTrue(all(vm["networks"] == ["admin"] for vm in reviews[APP]["workloads"]))
                result = gate.assess_pool(pool, reviews, baseline, design=True)
                self.assertEqual(result["sizing"]["demand"], dict(vcpu=12, memoryMiB=24576, localGiB=0,
                                                                diskGiB=780, bootGiB=180, dataGiB=600))
                report = result["assessment"]
                count = 1 + 2 * n + n * (n - 1)
                self.assertEqual(report["coverage"], dict(expected=count, assessed=count, refused=refused,
                                                         complete=True))
                self.assertEqual(report["restoration"]["deadlinesSeconds"],
                                 dict(service=30, firstHost=180, protection=300))
                self.assertEqual(report["restoration"]["verdict"], "not-assessed")
                self.check_cases(report, pool, copies, single, interrupted)
                if refused:
                    self.assertEqual(report["status"], "blocked")
                    self.assertIn(report["aggregateFailure"], interrupted)
                    with self.assertRaisesRegex(Rejected, report["aggregateFailure"]):
                        gate.assess_pool(pool, reviews, baseline)
                else:
                    self.assertEqual(report["status"], "passed")
                    self.assertEqual(gate.assess_pool(pool, reviews, baseline)["assessment"], report)

    def check_cases(self, report, pool, copies, single, interrupted):
        nodes = set(pool["limits"])
        self.assertEqual(nodes, report["losses"].keys())
        self.assertEqual(nodes, report["drains"].keys())
        for target, drain in report["drains"].items():
            self.assertEqual(nodes - {target}, drain["losses"].keys())
            self.assertEqual(drain["status"], "blocked" if interrupted else "passed")

        for target, failed, case in cases(report):
            absent = set(failed) | ({target} if target else set())
            remaining = len(nodes - absent)
            expected = (set(), single, interrupted)[len(absent)]
            self.assertEqual(set(case["blockers"]), expected)
            self.assertEqual(case.get("drainStatus", case["status"]), "blocked" if expected else "passed")
            self.assertEqual(case["workloadStatus"], "passed")
            self.assertEqual(case["groups"].keys(), pool["groups"].keys())
            self.assertTrue(all(g["survivors"] >= 1 for g in case["groups"].values()))
            self.assertEqual(case["voting"].keys(), {"cluster", "ceph"})
            for vote in case["voting"].values():
                self.assertEqual(vote["availableVotes"], remaining)
                self.assertEqual(vote["requiredVotes"], len(nodes) // 2 + 1)
            store = case["storage"]["vm-data"]
            self.assertEqual(store["requiredGiB"], 858)
            self.assertEqual(store["survivingCopies"], copies - len(absent))
            self.assertEqual(store["survivingManagers"], len(set(pool["cephManagers"]["ceph"]) - absent))
            self.assertEqual(store["canRebuildWhileDown"], remaining >= copies)
            if failed:
                recovery = case["recovery"]
                self.assertEqual(recovery["failedHosts"], list(failed))
                self.assertEqual(recovery.get("maintenanceTarget"), target)
                self.assertEqual(recovery["requalifyHosts"], len(nodes) - int(target is not None))

    def test_six_hosts_still_need_enough_per_host_space_for_all_four_copies(self):
        baseline, pool, reviews = candidate(6, 4)
        # With four hosts left each must hold all 858 GiB. Keep two devices per
        # host, subtract 100 GiB per device and reserve 20% of the remainder.
        for raw, net, refused in ((637, 859, 0), (636, 857, 30)):
            with self.subTest(rawGiB=raw):
                for device in pool["storage"]["vm-data"]["osds"]:
                    device["rawGiB"] = raw
                report = gate.assess_pool(pool, reviews, baseline, design=True)["assessment"]
                self.assertEqual(report["coverage"]["refused"], refused)
                case = report["drains"]["pve01"]["losses"]["pve02"]
                self.assertEqual(case["storage"]["vm-data"]["rebuildLogicalGiB"], net)
                self.assertEqual(case["blockers"], ["insufficient-ceph-rebuild-capacity"] if refused else [])
