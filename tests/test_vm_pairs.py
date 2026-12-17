"""Synthetic placement checks across groups and failures, independent of site inventory."""

from collections import Counter
from contextlib import redirect_stdout
from copy import deepcopy
from itertools import combinations, product
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/skyview"))
import check_vm_pairs as check

MANIFEST = ROOT / "architecture/generated/manifest.json"


class VmPairs(unittest.TestCase):
    def run_example(self, *args, expected=0):
        output = io.StringIO()
        with redirect_stdout(output):
            code = check.main(list(args))
        self.assertEqual(code, expected, output.getvalue())
        return json.loads(output.getvalue())

    def test_selected_hosts_balance_three_pairs_and_restore_after_each_loss(self):
        report = self.run_example("--selection", str(MANIFEST), "--pairs", "3", "--slots-per-host", "3")
        hosts = sorted(report["load"])
        self.assertEqual(len(hosts), 3)
        self.assertEqual(report["load"], dict.fromkeys(hosts, 2))
        self.assertEqual({frozenset(pair) for pair in report["pairs"].values()},
                         set(map(frozenset, combinations(hosts, 2))))
        self.assertEqual(report["losses"].keys(), report["load"].keys())
        for lost, case in report["losses"].items():
            self.assertEqual(sorted(case["survivors"].values()), [1, 1, 2])
            self.assertEqual(sorted(case["restartTargets"].values()), sorted(set(hosts) - {lost}))
            for group, target in case["restartTargets"].items():
                self.assertIn(lost, report["pairs"][group])
                self.assertNotIn(target, report["pairs"][group])

    def test_even_and_odd_populations_balance_every_prefix_and_repeat_all_combinations(self):
        for size in range(2, 13):
            hosts = [str(n) for n in range(size)]
            load = Counter(dict.fromkeys(hosts, 0))
            uses = Counter(dict.fromkeys(combinations(hosts, 2), 0))
            for pair in check.balanced_pairs(hosts, 2 * len(uses) + 1).values():
                load.update(pair)
                edge = tuple(sorted(pair, key=int))
                self.assertIn(edge, uses)
                uses[edge] += 1
                self.assertLessEqual(max(load.values()) - min(load.values()), 1)
                self.assertLessEqual(max(uses.values()) - min(uses.values()), 1)

    def test_five_hosts_can_restore_six_pairs_with_three_slots_each(self):
        report = self.run_example("--hosts", "5", "--pairs", "6", "--slots-per-host", "3")
        self.assertEqual(sorted(report["load"].values()), [2, 2, 2, 3, 3])
        for lost, case in report["losses"].items():
            after = Counter(report["load"])
            del after[lost]
            after.update(case["restartTargets"].values())
            self.assertEqual(sorted(after.values()), [3] * 4)

    def test_selected_maintenance_uses_its_own_host_pool(self):
        report = self.run_example("--selection", str(MANIFEST), "--maintenance",
                                  "--pairs", "3", "--slots-per-host", "3")
        self.assertEqual(sorted(report["maintenance"]["drains"]), ["pve01", "pve02", "pve03", "pve04"])
        self.assertTrue(report["maintenance"]["canMaintainHA"])

    def test_three_is_ha_but_cannot_drain_and_keep_ha(self):
        report = self.run_example("--hosts", "3", "--pairs", "3", "--slots-per-host", "3",
                                  "--maintenance", expected=1)
        self.assertTrue(report["survivesEveryLoss"] and report["canRestoreEveryPair"])
        self.assertFalse(report["maintenance"]["canMaintainHA"])
        self.assertEqual(report["maintenance"]["reason"], "fewer-than-three-hosts-after-drain")

    def test_maintenance_leaves_all_other_hosts_available_and_peers_separate(self):
        for size in (4, 5, 10, 100):
            with self.subTest(size=size):
                report = self.run_example("--hosts", str(size), "--pairs", "3", "--slots-per-host", "3",
                                          "--maintenance")
                maintenance = report["maintenance"]
                self.assertEqual(maintenance["healthyHosts"], size)
                self.assertTrue(maintenance["canMaintainHA"])
                self.assertEqual(maintenance["drains"].keys(), report["slots"].keys())
                for drained, case in maintenance["drains"].items():
                    self.assertEqual(case["remainingHosts"], size - 1)
                    self.assertEqual(case["blockedLosses"], [])
                    moves = case["evacuationTargets"]
                    self.assertEqual(set(moves), {g for g, pair in report["pairs"].items() if drained in pair})
                    for group, target in moves.items():
                        self.assertIn(target, report["slots"])
                        self.assertNotIn(target, report["pairs"][group])
                    for host, count in Counter(moves.values()).items():
                        self.assertLessEqual(report["load"][host] + count, report["slots"][host])

    def test_existing_unavailability_blocks_start_even_in_a_larger_population(self):
        args = ["--hosts", "5", "--pairs", "3", "--slots-per-host", "3", "--maintenance", "--unavailable"]
        report = self.run_example(*args, "host-1", expected=1)
        self.assertEqual(report["maintenance"]["healthyHosts"], 4)
        self.assertEqual(report["maintenance"]["unavailable"], ["host-1"])
        self.assertEqual(report["maintenance"]["drains"], {})
        self.assertEqual(report["maintenance"]["reason"], "pre-existing-unavailability")
        self.assertEqual(self.run_example(*args, "unknown", expected=1)["reason"], "unknown-unavailable-host")

    def test_drain_can_fit_without_room_to_restore_after_a_further_loss(self):
        report = self.run_example("--hosts", "4", "--pairs", "3", "--slots-per-host", "2",
                                  "--maintenance", expected=1)
        self.assertTrue(report["canRestoreEveryPair"])
        self.assertFalse(report["maintenance"]["canMaintainHA"])
        for drained, case in report["maintenance"]["drains"].items():
            self.assertIsNotNone(case["evacuationTargets"])
            self.assertEqual(set(case["blockedLosses"]), report["slots"].keys() - {drained})

    def test_drain_and_follow_up_loss_obey_group_eligibility(self):
        pairs = {"one": ("a", "b")}
        slots = dict.fromkeys("abcde", 3)
        blocked = check.assess(pairs, slots, {"one": set("ab")}, maintenance=True)["maintenance"]
        self.assertIsNone(blocked["drains"]["a"]["evacuationTargets"])
        self.assertFalse(blocked["canMaintainHA"])
        limited = check.assess(pairs, slots, {"one": set("abc")}, maintenance=True)["maintenance"]
        self.assertEqual(limited["drains"]["a"]["evacuationTargets"], {"one": "c"})
        self.assertEqual(limited["drains"]["a"]["blockedLosses"], ["b", "c"])
        self.assertEqual(limited["drains"]["d"]["blockedLosses"], [])
        self.assertFalse(limited["canMaintainHA"])

    def test_try_an_alternate_drain_when_first_match_would_prevent_a_restart(self):
        pairs = {"one": ("a", "b"), "two": ("e", "c"), "three": ("d", "a")}
        slots = {"a": 3, "b": 2, "c": 2, "d": 4, "e": 3}
        eligible = {"one": set("abce"), "two": set("bcde"), "three": set("abcde")}
        report = check.assess(pairs, slots, eligible, maintenance=True)
        self.assertEqual(report["losses"]["d"]["restartTargets"], {"three": "b"})
        drain = report["maintenance"]["drains"]["d"]
        self.assertEqual(drain["evacuationTargets"], {"three": "c"})
        self.assertEqual(drain["blockedLosses"], [])
        with patch.object(check, "MAX_EVACUATION_ASSIGNMENTS", 1):
            limited = check.assess(pairs, slots, eligible, maintenance=True)["maintenance"]
            self.assertFalse(limited["canMaintainHA"])
            self.assertEqual(limited["drains"]["d"]["reason"], "evacuation-search-limit")

    def test_survival_without_room_to_restart_is_a_distinct_result(self):
        for hosts, pairs, slots in ((3, 3, 2), (2, 1, 4)):
            report = self.run_example("--hosts", str(hosts), "--pairs", str(pairs),
                                      "--slots-per-host", str(slots), expected=1)
            self.assertTrue(report["survivesEveryLoss"])
            self.assertFalse(report["canRestoreEveryPair"])
            self.assertTrue(all(case["restartTargets"] is None for case in report["losses"].values()))

    def test_equal_load_can_hide_repeated_pairings(self):
        report = check.assess({"1": ("a", "b"), "2": ("a", "b"), "3": ("c", "d"), "4": ("c", "d")},
                              dict.fromkeys("abcd", 3))
        self.assertEqual(set(report["load"].values()), {2})
        self.assertFalse(report["balanced"])
        self.assertTrue(report["survivesEveryLoss"])
        self.assertTrue(report["canRestoreEveryPair"])

    def test_eligible_slots_must_fit_all_lost_members_together(self):
        pairs = {"flexible": ("a", "b"), "restricted": ("a", "b")}
        capacities = {"a": 2, "b": 2, "c": 1, "d": 1}
        eligible = {"flexible": {"a", "b", "c", "d"}, "restricted": {"a", "b", "c"}}
        report = check.assess(pairs, capacities, eligible)
        self.assertEqual(report["losses"]["a"]["restartTargets"], {"flexible": "d", "restricted": "c"})
        eligible["flexible"].remove("d")
        blocked = check.assess(pairs, capacities, eligible)
        self.assertTrue(blocked["survivesEveryLoss"])
        self.assertIsNone(blocked["losses"]["a"]["restartTargets"])
        self.assertFalse(blocked["canRestoreEveryPair"])

    def test_simultaneous_matching_agrees_with_exhaustive_small_assignments(self):
        hosts = "abc"
        choices = [group for count in range(4) for group in combinations(hosts, count)]
        for options in product(choices, repeat=3):
            eligible = dict(zip("123", options))
            for limits in product(range(3), repeat=3):
                spare = dict(zip(hosts, limits))
                feasible = any(all(lineup.count(h) <= spare[h] for h in hosts) for lineup in product(*options))
                targets = check.restart_targets(eligible.keys(), eligible, spare)
                self.assertEqual(targets is not None, feasible, (eligible, spare))
                if targets is not None:
                    self.assertEqual(targets.keys(), eligible.keys())
                    self.assertTrue(all(host in eligible[group] for group, host in targets.items()))
                    self.assertTrue(all(n <= spare[h] for h, n in Counter(targets.values()).items()))

    def test_colocation_unknown_hosts_and_initial_overcommit_are_rejected(self):
        for pair in (("a", "a"), ("a", "unknown"), ("a",)):
            with self.subTest(pair=pair), self.assertRaises(check.Rejected):
                check.assess({"one": pair}, {"a": 2, "b": 2})
        for hosts, pairs, slots in ((1, 1, 2), (3, 0, 3), (3, 3, 1), (3, 3, 0)):
            self.run_example("--hosts", str(hosts), "--pairs", str(pairs),
                             "--slots-per-host", str(slots), expected=1)

    def test_refuse_stale_failed_or_non_bijective_selections(self):
        original = json.loads(MANIFEST.read_bytes())
        # Isolate each mutation from concurrent edits. The positive CLI test checks current sources.
        sources = original["configurationAssessment"]["sourceHashes"]
        reasons = {"stale": "native-selection-stale", "failed": "native-selection-not-passed",
                   "incomplete": "site-host-slot-count-mismatch", "shared": "site-host-slots-not-distinct",
                   "population": "native-capacity-obligations-not-passed",
                   "count": "unchecked-host-population"}
        with tempfile.TemporaryDirectory() as work, patch.object(check, "current_model_sources", return_value=sources):
            path = Path(work) / "manifest.json"
            for maintenance, (defect, reason) in product((False, True), reasons.items()):
                manifest = deepcopy(original)
                selection = manifest["configurationAssessment"]
                placement = selection["placementConsistency"]
                mapping = placement["maintenanceRuntimePhysicalHosts" if maintenance else "runtimePhysicalHosts"]
                first, second = list(mapping)[:2]
                if defect == "stale":
                    selection["modelSourcesSHA256"] = "stale"
                elif defect == "failed":
                    selection["status"] = "failed"
                elif defect == "incomplete":
                    del mapping[first]
                elif defect == "shared":
                    mapping[first] = mapping[second]
                elif defect == "population":
                    key = "maintenanceHostPopulation" if maintenance else "hostHaPopulation"
                    selection["nativeOutcomes"][key] = False
                elif maintenance:
                    selection["selectedParameters"]["maintenance.hostCount"] = [len(mapping) + 1]
                    reason = "unchecked-maintenance-population"
                else:
                    selection["selectedParameters"]["hostCount"] = [len(mapping) + 1]
                path.write_text(json.dumps(manifest), encoding="utf-8")
                with self.subTest(defect=defect, maintenance=maintenance):
                    with self.assertRaisesRegex(check.Rejected, reason):
                        check.selected_hosts(path, maintenance=maintenance)
