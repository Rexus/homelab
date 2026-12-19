"""Offline physical sizing from effective VM hardware, loss policy and host reserves."""

from copy import deepcopy
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from hardware_sizing import budgets, policy, report
from proxmox_capacity import Rejected
from test_workload_plan import linux_plan, talos_plan
from workload_plan import planned_workloads


def inventory():
    return {
        "topology": {"hostCount": 5, "profile": "maintenance"},
        "restorationPlan": {"sla": {"requiredHostLosses": 1, "firstHostDeadlineSeconds": 180,
                                    "protectionDeadlineSeconds": 300}},
        "sizing": {"minimumOnlineHosts": 2, "growthPercent": 0, "cpuTargetPercent": 100,
                   "cpuRatioCapPercent": 100},
        "limits": {f"node-{i}": {"capacity": dict(physicalCores=18, memoryMiB=34816, localGiB=100),
                                 "reserved": dict(physicalCores=2, memoryMiB=2048, localGiB=10)}
                   for i in range(5)},
    }


class HardwareSizing(unittest.TestCase):
    def setUp(self):
        self.pool = inventory()
        self.reviews = {"guests": {"workloads": planned_workloads(linux_plan())},
                        "nodes": {"workloads": planned_workloads(talos_plan())}}
        self.vms = {str(vm["vmid"]): dict(cpu=vm["cores"], memoryMiB=vm["memoryMiB"],
                                          localGiB=vm["diskGiBByStorage"].get("local", 0))
                    for review in self.reviews.values() for vm in review["workloads"]}

    def assess(self):
        return report(self.pool, self.reviews, self.vms, policy(self.pool))

    def test_projected_commitments_include_sockets_once_and_split_local_and_shared_disks(self):
        original = deepcopy(self.pool)
        result = self.assess()
        self.assertEqual(self.pool, original)
        self.assertEqual(result["policy"], {"losses": 1, "unavailable": 2, "growthPercent": 0,
                                            "cpuPeakPercent": 100, "cpuTargetPercent": 100,
                                            "cpuRatioCapPercent": 100, "minimumOnlineHosts": 2,
                                            "firstHostDeadlineSeconds": 180})
        self.assertEqual(result["survivingHosts"], 3)
        self.assertEqual(result["bySize"], {"medium": 2, "large": 4})
        self.assertEqual(result["demand"], dict(vcpu=24, memoryMiB=40960, localGiB=60, diskGiB=760,
                                                 bootGiB=220, dataGiB=540))
        self.assertEqual(result["minimumNet"], dict(physicalCores=24, memoryMiB=40960, localGiB=60))
        # A 30 GiB boot disk must fit even though the arithmetic average is only 20 GiB.
        self.assertEqual(result["minimumNetPerHost"], dict(physicalCores=8, memoryMiB=13654, localGiB=30))
        self.assertEqual(result["minimumInstalledPerHost"], dict(physicalCores=10, memoryMiB=15702, localGiB=40))
        self.assertEqual(result["worstSurvivingNet"], dict(physicalCores=48, memoryMiB=98304, localGiB=270))

    def test_growth_applied_once_and_cpu_bounded_by_both_cap_and_peak(self):
        self.pool["sizing"].update(growthPercent=25, cpuPeakPercent=25, cpuTargetPercent=80,
                                   cpuRatioCapPercent=200, cpuEvidence="load-study-r3")
        row = self.pool["limits"]["node-0"]
        self.assertEqual(budgets(row, policy(self.pool)), dict(cpu=25, memoryMiB=26214, localGiB=72))
        self.assertEqual(self.assess()["minimumNet"], dict(physicalCores=15, memoryMiB=51200, localGiB=75))
        self.pool["sizing"].update(cpuPeakPercent=80, cpuTargetPercent=50, cpuRatioCapPercent=300)
        self.assertEqual(budgets(row, policy(self.pool)), dict(cpu=8, memoryMiB=26214, localGiB=72))
        self.assertEqual(self.assess()["minimumNet"], dict(physicalCores=48, memoryMiB=51200, localGiB=75))

    def test_each_floor_is_the_smallest_net_amount_meeting_both_inequalities(self):
        # Check inverse rounding on non-integral ratios independently of the implementation.
        self.pool["sizing"].update(cpuRatioCapPercent=173, cpuPeakPercent=67, cpuTargetPercent=78,
                                   cpuEvidence="review-4", growthPercent=13)
        for cores in range(30):
            row = self.pool["limits"]["node-0"]
            row["capacity"]["physicalCores"] = cores + 2
            limit = budgets(row, policy(self.pool))["cpu"]
            self.assertLessEqual(limit * 113, cores * 173)
            self.assertLessEqual(limit * 113 * 67, 100 * cores * 78)
            self.assertTrue((limit + 1) * 113 > cores * 173 or (limit + 1) * 113 * 67 > 100 * cores * 78)
        required = self.assess()["minimumNet"]["physicalCores"]
        self.assertGreaterEqual(required * 173, 24 * 113)
        self.assertGreaterEqual(required * 100 * 78, 24 * 113 * 67)
        self.assertTrue((required - 1) * 173 < 24 * 113 or (required - 1) * 100 * 78 < 24 * 113 * 67)

    def test_undersized_mixed_hosts_report_independent_worst_surviving_dimensions(self):
        remaining = [(2, 500, 40), (11, 70, 10), (10, 60, 30), (4, 80, 40), (5, 30, 70)]
        for index, (row, net) in enumerate(zip(self.pool["limits"].values(), remaining)):
            row["reserved"]["physicalCores"] = index
            row["capacity"] = {key: n + row["reserved"][key] for key, n in zip(row["reserved"], net)}
        result = self.assess()
        self.assertEqual(result["worstSurvivingNet"], dict(physicalCores=11, memoryMiB=160, localGiB=80))
        self.assertEqual(result["minimumInstalledPerHost"]["physicalCores"], 12)

    def test_failure_budget_and_deadline_keep_different_meanings(self):
        sla = self.pool["restorationPlan"]["sla"]
        sla.update(requiredHostLosses=2, firstHostDeadlineSeconds=300)
        self.assertEqual(self.assess()["survivingHosts"], 2)
        self.pool["sizing"]["minimumOnlineHosts"] = 3
        with self.assertRaisesRegex(Rejected, "insufficient-online-hosts"):
            self.assess()
        self.pool["topology"]["profile"] = "ha"
        self.assertEqual(self.assess()["survivingHosts"], 3)
        for change in (dict(firstHostDeadlineSeconds=301), dict(requiredHostLosses=0),
                       dict(firstHostDeadlineSeconds=False), dict(protectionDeadlineSeconds=0)):
            broken = deepcopy(self.pool)
            broken["restorationPlan"]["sla"].update(change)
            with self.subTest(change=change), self.assertRaisesRegex(Rejected, "invalid-host-restoration-sla"):
                policy(broken)

    def test_reject_unsupported_sharing_assumptions_and_invalid_units(self):
        for change in (dict(cpuPeakPercent=80), dict(cpuPeakPercent=80, cpuEvidence=" "),
                       dict(cpuPeakPercent=101), dict(cpuPeakPercent=0), dict(cpuTargetPercent=0),
                       dict(cpuTargetPercent=101), dict(cpuRatioCapPercent=99), dict(growthPercent=-1),
                       dict(minimumOnlineHosts=1), dict(growthPercent=True), dict(cpuTargetPercent=95.5)):
            broken = inventory()
            broken["sizing"].update(change)
            with self.subTest(change=change), self.assertRaises(Rejected):
                policy(broken)
        for change in (dict(physicalCores=19), dict(memoryMiB=True), dict(localGiB=-1), dict(cpu=4)):
            row = inventory()["limits"]["node-0"]
            row["reserved"].update(change)
            with self.subTest(change=change), self.assertRaisesRegex(Rejected, "invalid-capacity-or-reserve"):
                budgets(row, policy(self.pool))

    def test_direct_vm_has_no_invented_profile_and_repeated_or_mismatched_guests_fail(self):
        vm = self.reviews["nodes"]["workloads"][-1]
        vm["sizing"].update(size=None, source="explicit")
        self.assertEqual(self.assess()["bySize"], {"explicit": 1, "large": 3, "medium": 2})
        vm["sizing"]["bootGiB"] += 1
        with self.assertRaisesRegex(Rejected, "inconsistent-sizing-disks"):
            self.assess()
        vm["sizing"]["bootGiB"] -= 1
        self.reviews["nodes"]["workloads"].append(vm)
        with self.assertRaisesRegex(Rejected, "inconsistent-sizing-membership"):
            self.assess()
