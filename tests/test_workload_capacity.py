"""Offline evidence for combined guest placement, including drains and further losses."""

from copy import deepcopy
from itertools import combinations
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "shared/scripts"))
from proxmox_capacity import Rejected
from workload_capacity import assess_workloads


def pool(names):
    return {n: dict(cpu=4, memoryMiB=4096, localGiB=16, networks=["guest"], storage=["shared"]) for n in names}


def guest(host, eligible):
    return dict(host=host, cpu=1, memoryMiB=1024, localGiB=4, networks=["guest"], storage=["shared"],
                eligibleHosts=list(eligible), canEvacuate=True, canRestart=True)


def group(*members, minimum=1, voters=(), quorum=0):
    return dict(members=list(members), minimumSurvivors=minimum, voters=list(voters), quorum=quorum)


class WorkloadCapacity(unittest.TestCase):
    def test_explicit_one_loss_keeps_the_original_single_host_report(self):
        hosts = pool("abcd")
        vms = {"one": guest("a", hosts)}
        default = assess_workloads(hosts, vms, {}, maintenance=True)
        self.assertEqual(default, assess_workloads(hosts, vms, {}, maintenance=True, failure_budget=1))
        self.assertNotIn("multipleLosses", default)
        self.assertNotIn("multipleLosses", default["drains"]["b"])
        for invalid in (0, -1, True, 2.0, "2", None):
            with self.subTest(budget=invalid), self.assertRaisesRegex(Rejected, "invalid-failure-budget"):
                assess_workloads(hosts, vms, {}, failure_budget=invalid)

    def test_all_subsets_through_three_losses_before_and_after_each_drain(self):
        hosts = pool("abcdefgh")
        vms = {h.upper(): guest(h, hosts) for h in "abcd"}
        groups = {"service": group(*vms)}
        report = assess_workloads(hosts, vms, groups, maintenance=True, failure_budget=3)
        self.assertEqual(report["status"], "passed", report.get("witness"))
        initial = {vm: row["host"] for vm, row in vms.items()}
        self.assertEqual(report["drains"].keys(), hosts.keys())
        for drained, case in [(None, report), *report["drains"].items()]:
            active = hosts.keys() - {drained}
            after = initial | case.get("evacuationTargets", {})
            self.assertEqual(case["failureBudget"], 3)
            self.assertEqual(case["losses"].keys(), active)
            self.assertEqual([row["hosts"] for row in case["multipleLosses"]],
                             [list(c) for size in (2, 3) for c in combinations(sorted(active), size)])
            for row in case["multipleLosses"]:
                moved = row["restartTargets"]
                self.assertEqual(set(moved), {vm for vm, node in after.items() if node in row["hosts"]})
                final = after | moved
                self.assertEqual(len(set(final.values())), len(vms))
                self.assertLessEqual(set(final.values()), active - set(row["hosts"]))

    def test_simultaneous_loss_can_break_survival_or_stricter_configured_quorum(self):
        hosts = pool("abcdefg")
        vms = {node: guest(node, hosts) for node in "abcde"}
        voting = group(*vms, voters=vms, quorum=3)
        self.assertEqual(assess_workloads(hosts, vms, {"vote": voting}, failure_budget=2)["status"], "passed")
        for rule, reason in ((voting | {"quorum": 4}, "lost-voter-quorum"),
                             (group("a", "b"), "insufficient-survivors")):
            report = assess_workloads(hosts, vms, {"protected": rule}, failure_budget=2)
            self.assertTrue(all(case["status"] == "passed" for case in report["losses"].values()))
            self.assertEqual(report["reason"], reason)
            self.assertEqual(report["witness"], {"phase": "losses", "hosts": ["a", "b"], "group": "protected"})

    def test_displaced_peers_cannot_share_a_restart_target_even_with_spare_cpu(self):
        hosts = pool("abcde")
        vms = {"one": guest("a", "ade"), "two": guest("b", "bd"), "three": guest("c", hosts)}
        groups = {"peers": group(*vms)}
        report = assess_workloads(hosts, vms, groups, failure_budget=2)
        self.assertEqual(report["multipleLosses"][0]["restartTargets"], {"one": "e", "two": "d"})
        vms["one"]["eligibleHosts"].remove("e")
        blocked = assess_workloads(hosts, vms, groups, failure_budget=2)
        self.assertEqual(blocked["multipleLosses"][0]["reason"], "no-joint-restart")

    def test_two_independent_hosts_can_compete_for_the_same_last_slot(self):
        hosts = pool("abcd")
        hosts["c"]["cpu"] = 1
        vms = {"one": guest("a", "ac"), "two": guest("b", "bc")}
        report = assess_workloads(hosts, vms, {}, failure_budget=2)
        self.assertTrue(all(case["status"] == "passed" for case in report["losses"].values()))
        self.assertEqual(report["multipleLosses"][0]["reason"], "no-joint-restart")
        self.assertEqual(report["witness"]["hosts"], ["a", "b"])

    def test_drain_is_additional_to_the_unplanned_failure_budget(self):
        hosts = pool("abcde")
        vms = {node: guest(node, hosts) for node in "abc"}
        groups = {"peers": group(*vms)}
        self.assertEqual(assess_workloads(hosts, vms, groups, failure_budget=2)["status"], "passed")
        self.assertEqual(assess_workloads(hosts, vms, groups, maintenance=True)["status"], "passed")
        denied = assess_workloads(hosts, vms, groups, maintenance=True, failure_budget=2)
        self.assertEqual(denied["reason"], "no-evacuation-retains-protection")
        failure = denied["witness"]["firstFailure"]
        self.assertEqual(failure["reason"], "no-joint-restart")
        self.assertEqual(len(failure["witness"]["hosts"]), 2)
        self.assertNotIn(denied["witness"]["host"], failure["witness"]["hosts"])

    def test_large_combination_space_stops_at_the_shared_search_limit(self):
        hosts = pool([f"h{n:02}" for n in range(100)])
        report = assess_workloads(hosts, {"one": guest("h00", hosts)}, {}, failure_budget=50, search_limit=105)
        self.assertEqual(report["status"], "inconclusive")
        self.assertEqual(report["reason"], "search-limit")
        self.assertEqual(report["steps"], 105)
        self.assertEqual(len(report["losses"]), 100)
        self.assertEqual(report["multipleLosses"][-1]["status"], "inconclusive")
        self.assertEqual(report["witness"]["hosts"], report["multipleLosses"][-1]["hosts"])

    def test_one_evacuation_per_target_supports_every_follow_up_loss(self):
        hosts = pool("abcde")
        voters = ["v1", "v2", "v3"]
        vms = {vm: guest(node, hosts) for vm, node in zip(voters + ["p1", "p2", "worker"], "abcaba")}
        groups = {"votes": group(*voters, minimum=2, voters=voters, quorum=2), "pair": group("p1", "p2")}
        original = deepcopy((hosts, vms, groups))
        report = assess_workloads(hosts, vms, groups, maintenance=True)
        self.assertEqual(report["status"], "passed", report)
        self.assertEqual((hosts, vms, groups), original)
        self.assertEqual(report["losses"].keys(), hosts.keys())
        self.assertEqual(report["drains"].keys(), hosts.keys())
        initial = {vm: row["host"] for vm, row in vms.items()}
        for drained, case in report["drains"].items():
            moved = case["evacuationTargets"]
            self.assertEqual(set(moved), {vm for vm, h in initial.items() if h == drained})
            after = initial | moved
            self.assertNotIn(drained, after.values())
            self.assertEqual(case["losses"].keys(), hosts.keys() - {drained})
            for lost, loss in case["losses"].items():
                restarts = loss["restartTargets"]
                self.assertEqual(set(restarts), {vm for vm, h in after.items() if h == lost})
                final = after | restarts
                self.assertFalse(set(final.values()) & {drained, lost})
                for g in groups.values():
                    self.assertEqual(len({final[vm] for vm in g["members"]}), len(g["members"]))
                for h, budget in hosts.items():
                    for key in ("cpu", "memoryMiB", "localGiB"):
                        self.assertLessEqual(sum(vms[vm][key] for vm in vms if final[vm] == h), budget[key])

    def test_groups_that_fit_individually_compete_for_the_same_eligible_capacity(self):
        vms = {key: guest(key[0], "abc") for key in ("a1", "b1", "a2", "b2")}
        groups = {"first": group("a1", "b1"), "second": group("a2", "b2")}
        for resource, limit in (("cpu", 1), ("memoryMiB", 1024), ("localGiB", 4)):
            with self.subTest(resource=resource):
                hosts = pool("abcd")
                hosts["c"][resource] = limit
                for key, g in groups.items():
                    single = {vm: vms[vm] for vm in g["members"]}
                    self.assertEqual(assess_workloads(hosts, single, {key: g})["status"], "passed")
                report = assess_workloads(hosts, vms, groups)
                self.assertEqual(report["status"], "blocked")
                self.assertEqual(report["reason"], "no-joint-restart")
                self.assertEqual(report["witness"], {"phase": "losses", "host": "a"})
                hosts["a"][resource] = limit
                self.assertEqual(assess_workloads(hosts, vms, groups)["reason"], "initial-overcommit")

    def test_ungrouped_guest_needs_all_paths_on_one_eligible_host(self):
        hosts = pool("abcd")
        vm = guest("a", "abc")
        vm["localGiB"] = 0
        hosts["b"]["storage"] = ["unrelated"]
        hosts["c"]["networks"] = []
        hosts["d"]["localGiB"] = 0
        self.assertEqual(assess_workloads(hosts, {"vm": vm}, {})["status"], "blocked")
        vm["eligibleHosts"].append("d")
        case = assess_workloads(hosts, {"vm": vm}, {})["losses"]["a"]
        self.assertEqual(case["restartTargets"], {"vm": "d"})
        vm["host"] = "b"
        self.assertEqual(assess_workloads(hosts, {"vm": vm}, {})["reason"], "initial-host-ineligible")

    def test_restarts_do_not_count_toward_pre_restart_survival_or_quorum(self):
        hosts = pool("abcd")
        vms = {"one": guest("a", hosts), "two": guest("b", hosts)}
        for rule, reason in ((group(*vms, minimum=2), "insufficient-survivors"),
                             (group(*vms, voters=vms, quorum=2), "lost-voter-quorum")):
            result = assess_workloads(hosts, vms, {"service": rule})
            self.assertEqual(result["losses"]["a"]["reason"], reason)
            self.assertEqual(result["losses"]["c"]["status"], "passed")
        vms["two"]["host"] = "a"
        result = assess_workloads(hosts, vms, {"service": group(*vms)})
        self.assertEqual(result["reason"], "initial-peers-colocated")

    def test_maintenance_cannot_reserve_the_drained_host_for_restart(self):
        hosts = pool("abcd")
        vms = {vm: guest(node, hosts) for vm, node in zip("123", "abc")}
        groups = {"voters": group(*vms, minimum=2, voters=vms, quorum=2)}
        report = assess_workloads(hosts, vms, groups, maintenance=True)
        self.assertTrue(all(case["status"] == "passed" for case in report["losses"].values()))
        self.assertEqual(report["reason"], "no-evacuation-retains-protection")
        self.assertEqual(report["witness"]["firstFailure"]["reason"], "no-joint-restart")

    def test_evacuation_and_restart_permissions_are_independent(self):
        hosts = pool("abcd")
        vm = guest("a", hosts)
        vm["canEvacuate"] = False
        result = assess_workloads(hosts, {"one": vm}, {}, maintenance=True)
        self.assertEqual(result["losses"]["a"]["status"], "passed")
        self.assertEqual(result["drains"]["a"]["reason"], "cannot-evacuate")
        vm.update(canEvacuate=True, canRestart=False)
        result = assess_workloads(hosts, {"one": vm}, {}, maintenance=True)
        self.assertEqual(result["reason"], "cannot-restart")
        self.assertEqual(result["drains"]["a"]["witness"]["firstFailure"]["reason"], "cannot-restart")

    def test_backtrack_to_free_a_shared_slot(self):
        hosts = pool("abcd")
        hosts["b"]["cpu"] = 1
        hosts["d"]["cpu"] = 0
        vms = {"one": guest("a", "abc"), "two": guest("a", "abd")}
        result = assess_workloads(hosts, vms, {})
        self.assertEqual(result["losses"]["a"]["restartTargets"], {"one": "c", "two": "b"})
        self.assertEqual(result, assess_workloads(hosts, dict(reversed(vms.items())), {}))

    def test_first_legal_evacuation_may_block_a_later_restart(self):
        hosts = pool("abcde")
        for h, cpu in zip(hosts, (3, 2, 2, 4, 3)):
            hosts[h]["cpu"] = cpu
        vms, groups = {}, {}
        for key, members, eligible in (("1", "ab", "abce"), ("2", "ec", "bcde"), ("3", "da", "abcde")):
            groups[key] = group(*(h + key for h in members))
            vms.update({h + key: guest(h, eligible) for h in members})
        report = assess_workloads(hosts, vms, groups, maintenance=True)
        self.assertEqual(report["losses"]["d"]["restartTargets"], {"d3": "b"})
        self.assertEqual(report["drains"]["d"]["evacuationTargets"], {"d3": "c"})
        detailed = assess_workloads(hosts, vms, groups, maintenance=True, full_report=True)
        drain = detailed["drains"]["d"]
        self.assertEqual(drain["status"], "passed")
        self.assertEqual(drain["evacuationTargets"], {"d3": "c"})
        for lost, case in drain["losses"].items():
            self.assertEqual(case["restartTargets"], report["drains"]["d"]["losses"][lost]["restartTargets"])

    def test_cannot_pick_an_evacuation_after_learning_the_next_loss(self):
        hosts = pool("abcde")
        for node in hosts.values():
            node["cpu"] = 1
        # Moving x to b prevents restarting y after losing d. Moving it to c
        # prevents restarting z after losing e. A single evacuation must cover both.
        vms = {"x": guest("a", "abc"), "y": guest("d", "bd"), "z": guest("e", "ce")}
        report = assess_workloads(hosts, vms, {}, maintenance=True)
        self.assertTrue(all(case["status"] == "passed" for case in report["losses"].values()))
        self.assertEqual(report["drains"]["a"]["reason"], "no-evacuation-retains-protection")

        detailed = assess_workloads(hosts, vms, {}, maintenance=True, full_report=True)
        drain = detailed["drains"]["a"]
        self.assertEqual(detailed["status"], "blocked")
        self.assertEqual(drain["status"], "blocked")
        self.assertEqual(drain["witness"], report["drains"]["a"]["witness"])
        self.assertEqual(drain["evacuationTargets"], {"x": "b"})
        self.assertEqual(drain["losses"].keys(), set("bcde"))
        self.assertEqual(drain["losses"]["b"]["restartTargets"], {"x": "c"})
        self.assertEqual(drain["losses"]["d"]["reason"], "no-joint-restart")
        self.assertEqual(drain["losses"]["e"]["restartTargets"], {"z": "c"})

    def test_full_report_counts_groups_before_restart_and_free_resources_after_placement(self):
        hosts = pool("abcde")
        vms = {node: guest(node, hosts) for node in "abc"}
        groups = {"votes": group(*vms, minimum=2, voters=vms, quorum=2)}
        report = assess_workloads(hosts, vms, groups, maintenance=True, full_report=True)
        self.assertEqual(report["status"], "passed")
        all_voters = dict(survivors=3, minimumSurvivors=2, votes=3, quorum=2)
        self.assertEqual(report["groups"]["votes"], all_voters)
        self.assertEqual(report["remaining"], dict(cpu=17, memoryMiB=17408, localGiB=68))
        drain = report["drains"]["a"]
        self.assertEqual(drain["evacuationTargets"], {"a": "d"})
        self.assertEqual(drain["groups"]["votes"], all_voters)
        self.assertEqual(drain["remaining"], dict(cpu=13, memoryMiB=13312, localGiB=52))
        loss = drain["losses"]["d"]
        self.assertEqual(loss["groups"]["votes"], all_voters | dict(survivors=2, votes=2))
        self.assertEqual(loss["restartTargets"], {"a": "e"})
        self.assertEqual(loss["remaining"], dict(cpu=9, memoryMiB=9216, localGiB=36))
        self.assertEqual(drain["losses"]["e"]["groups"]["votes"], all_voters)

    def test_full_report_covers_multiple_losses_even_after_a_group_refusal(self):
        hosts = pool("abcde")
        vms = {node: guest(node, hosts) for node in "abc"}
        groups = {"vote": group(*vms, voters=vms, quorum=2), "workers": group("a", "b")}
        report = assess_workloads(hosts, vms, groups, maintenance=True, failure_budget=2, full_report=True)
        for node, case in report["drains"].items():
            active = sorted(hosts.keys() - {node})
            self.assertEqual(case["status"], "blocked")
            self.assertEqual(case["reason"], "no-evacuation-retains-protection")
            self.assertEqual(case["losses"].keys(), set(active))
            self.assertEqual([r["hosts"] for r in case["multipleLosses"]],
                             [list(c) for c in combinations(active, 2)])
        loss = report["drains"]["e"]["multipleLosses"][0]
        self.assertEqual(loss["reason"], "lost-voter-quorum")
        self.assertEqual(loss["groups"]["vote"], dict(survivors=1, minimumSurvivors=1, votes=1, quorum=2))
        self.assertEqual(loss["groups"]["workers"], dict(survivors=0, minimumSurvivors=1, votes=0, quorum=0))
        self.assertNotIn("remaining", loss)
        self.assertNotIn("restartTargets", loss)

    def test_unavailable_evacuation_or_exhausted_diagnostics_cannot_supply_a_placement(self):
        hosts = pool("abcd")
        guests = {node: guest(node, hosts) for node in "abc"}
        groups = {"peers": group(*guests)}
        # A single feasible evacuation fails at the first further loss. Stop before
        # the remaining diagnostic cases rather than exceeding the shared limit.
        limit = assess_workloads(hosts, guests, groups)["steps"] + 3
        result = assess_workloads(hosts, guests, groups, maintenance=True, full_report=True, search_limit=limit)
        self.assertEqual(result["status"], "inconclusive")
        self.assertEqual(result["steps"], limit)
        self.assertEqual(result["drains"]["a"]["reason"], "search-limit")
        self.assertNotIn("evacuationTargets", result["drains"]["a"])
        guests["a"]["canEvacuate"] = False
        result = assess_workloads(hosts, guests, groups, maintenance=True, full_report=True)
        self.assertEqual(result["drains"]["a"]["reason"], "cannot-evacuate")
        self.assertNotIn("evacuationTargets", result["drains"]["a"])
        self.assertNotIn("losses", result["drains"]["a"])
        with self.assertRaisesRegex(Rejected, "invalid-search-settings"):
            assess_workloads(hosts, guests, groups, full_report=1)

    def test_search_limit_is_inconclusive_and_preserves_a_known_failure(self):
        hosts = pool("abcd")
        vm = guest("a", hosts)
        result = assess_workloads(hosts, {"vm": vm}, {}, maintenance=True, search_limit=1)
        self.assertEqual(result["status"], "inconclusive")
        self.assertEqual(result["reason"], "search-limit")
        self.assertEqual(result["steps"], result["searchLimit"])
        vm["canRestart"] = False
        blocked = assess_workloads(hosts, {"vm": vm}, {}, maintenance=True, search_limit=1)
        self.assertEqual(blocked["status"], "blocked")
        self.assertEqual(blocked["reason"], "cannot-restart")

    def test_hundred_host_selection_is_bounded_and_does_not_add_a_host(self):
        hosts = pool([f"h{n}" for n in range(100)])
        guests = {"one": guest("h0", hosts), "two": guest("h1", hosts)}
        report = assess_workloads(hosts, guests, {"pair": group(*guests)}, maintenance=True)
        self.assertEqual(report["status"], "passed")
        self.assertEqual(len(report["drains"]), 100)
        self.assertTrue(all(len(drain["losses"]) == 99 for drain in report["drains"].values()))
        self.assertLess(report["steps"], report["searchLimit"])

    def test_invalid_or_partial_inventory_cannot_be_assessed(self):
        hosts = pool("abcd")
        vms = {"one": guest("a", hosts), "two": guest("b", hosts)}
        rule = group(*vms)
        for change in (dict(canRestart=None), dict(cpu=True), dict(memoryMiB=0), dict(localGiB=-1),
                       dict(eligibleHosts=["unknown"]), dict(storage=["shared", "shared"]), dict(host="z"),
                       dict(networks=[{}]), dict(typo=True)):
            with self.subTest(change=change), self.assertRaises(Rejected):
                assess_workloads(hosts, vms | {"one": vms["one"] | change}, {})
        for change in (dict(members=["one", "one"]), dict(members=["missing"]), dict(quorum=1),
                       dict(voters=["one", "two"], quorum=1), dict(voters=["missing"], quorum=1),
                       dict(quorum=False), dict(minimumSurvivors=0)):
            with self.subTest(change=change), self.assertRaises(Rejected):
                assess_workloads(hosts, vms, {"pair": rule | change})
        with self.assertRaises(Rejected):
            assess_workloads(hosts | {"A": hosts["a"]}, vms, {})
        with self.assertRaises(Rejected):
            assess_workloads(hosts, vms, {}, search_limit=0)
