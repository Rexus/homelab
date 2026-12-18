"""Offline evidence for combined guest placement, including drains and further losses."""

from copy import deepcopy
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
