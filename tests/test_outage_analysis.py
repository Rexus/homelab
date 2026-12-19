"""Offline witnesses for maintenance, exact failure domains and recovery planning."""

from pathlib import Path
from unittest.mock import patch
import os
import subprocess
import sys
import tempfile
import unittest

from test_storage_qualification import GIB, qualified
from test_workload_pool import approve, fixture
from test_ceph_capacity import cluster
from check_capacity import topology_digest
import check_workload as gate
import check_inventory
from check_restoration import read_json
from outage_analysis import assess_outages, cases
from proxmox_capacity import Rejected


def four_host_maintenance():
    baseline, pool, reviews = qualified()
    pool["topology"]["profile"] = "maintenance"
    approve(pool)
    for row in [*reviews.values(), pool["inventoryEvidence"]]:
        row["topologySHA256"] = topology_digest(pool)
    return baseline, pool, reviews


class OutageAnalysis(unittest.TestCase):
    def test_four_hosts_show_every_refusal_even_when_aggregate_quorum_fails(self):
        baseline, pool, reviews = four_host_maintenance()
        with self.assertRaises(Rejected):
            gate.assess_pool(pool, reviews, baseline)
        report = gate.assess_pool(pool, reviews, baseline, design=True)["assessment"]
        self.assertEqual(report["status"], "blocked")
        self.assertEqual(report["aggregateFailure"], "insufficient-host-quorum")
        self.assertEqual(report["coverage"], dict(expected=21, assessed=21, refused=12, complete=True))
        self.assertEqual(report["restoration"]["verdict"], "not-assessed")
        self.assertEqual(report["restoration"]["deadlinesSeconds"]["firstHost"], 180)
        for target, drain in report["drains"].items():
            self.assertEqual(drain["status"], "blocked")
            self.assertEqual(drain["drainStatus"], "passed")
            self.assertNotIn("recovery", drain)
            self.assertEqual(drain["voting"]["ceph"]["availableVotes"], 3)
            self.assertEqual(set(drain["losses"]), pool["limits"].keys() - {target})
            for failed, case in drain["losses"].items():
                self.assertEqual(case["status"], "blocked")
                self.assertEqual(case["recovery"], dict(maintenanceTarget=target, failedHosts=[failed],
                                                         requalifyHosts=3))
                self.assertFalse(case["voting"]["cluster"]["retained"])
                self.assertEqual(case["voting"]["ceph"]["availableVotes"], 2)
                self.assertIn("insufficient-ceph-monitor-quorum", case["blockers"])
                self.assertIn("insufficient-ceph-copies", case["blockers"])
                self.assertIn("insufficient-ceph-rebuild-capacity", case["blockers"])
                self.assertEqual(case["storage"]["vm-data"]["belowMinSizePGs"], 8)
        self.assertEqual(report["drains"]["pve01"]["losses"]["pve02"]["storage"]["vm-data"]["survivingManagers"], 0)
        self.assertTrue(all(case["status"] == "passed" for case in report["losses"].values()))

    def test_design_binding_keeps_rebuild_refusal_without_qualifying_a_plan_or_readback(self):
        baseline, pool, _ = four_host_maintenance()
        evidence = pool.pop("inventoryEvidence")
        with tempfile.TemporaryDirectory() as work, patch.object(check_inventory, "model", return_value=baseline):
            folder = Path(work)
            source, cluster_file, output = (folder / f for f in ("pool.json", "cluster.json", "bound.json"))
            source.write_bytes(gate.canonical(pool))
            cluster_file.write_bytes(gate.canonical(evidence["cluster"]))
            args = ["check_inventory.py", "bind", "--pool", str(source), "--cluster", str(cluster_file),
                    "--output", str(output)]
            for row in evidence["hosts"]:
                path = folder / (row["host"]["nodeName"] + ".json")
                path.write_bytes(gate.canonical(row))
                args.extend(["--host", str(path)])
            for extra in ([], ["--design", "--observation", str(source)]):
                with patch.object(sys, "argv", args + extra), self.assertRaises(SystemExit):
                    check_inventory.main()
                self.assertFalse(output.exists())
            with patch.object(sys, "argv", args + ["--design"]):
                check_inventory.main()
            bound = read_json(output)
            self.assertFalse(check_inventory.assess_inventory(bound, design=True)["storage"]["rebuildPassed"])
            with self.assertRaisesRegex(Rejected, "insufficient-rebuild-domains"):
                check_inventory.assess_inventory(bound)

    def test_five_host_maintenance_requires_independent_storage_coverage(self):
        baseline, pool, reviews, _ = fixture(5, node_store="vm-data")
        selected = cluster(list(pool["limits"]), 2, size=4)
        pool["storage"]["vm-data"] = selected["storage"]["rbd"]
        pool["storage"]["vm-data"]["poolName"] = "guests"
        pool["voting"].update(selected["voting"])
        pool["cephManagers"] = selected["cephManagers"]
        pool["cephManagers"]["ceph"].append("pve03")
        report = gate.assess_pool(pool, reviews, baseline)["assessment"]
        self.assertEqual(report["coverage"], dict(expected=31, assessed=31, refused=0, complete=True))
        for target, failed, case in cases(report):
            self.assertEqual(case["status"], "passed")
            self.assertEqual(case["remainingHosts"], 5 - len(failed) - int(target is not None))
        pool["storage"]["vm-data"]["size"] = 3
        report = gate.assess_pool(pool, reviews, baseline, design=True)["assessment"]
        self.assertEqual(report["coverage"]["refused"], 20)
        case = report["drains"]["pve01"]["losses"]["pve02"]
        self.assertTrue(case["voting"]["cluster"]["retained"])
        self.assertEqual(case["workloadStatus"], "passed")
        self.assertEqual(case["blockers"], ["insufficient-ceph-copies"])
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-copies"):
            gate.assess_pool(pool, reviews, baseline)

    def test_nonvoters_and_external_vote_do_not_change_other_domains(self):
        baseline, pool, reviews, _ = fixture(4, cluster=False)
        pool["voting"]["cluster"].update(externalVote=True, externalVoteQualified=True)
        pool["voting"]["control"] = dict(nodes=["pve01", "pve02", "pve03"], quorum=2, externalVote=False)
        report = gate.assess_pool(pool, reviews, baseline, design=True)["assessment"]
        self.assertEqual(report["coverage"]["refused"], 6)
        drain = report["drains"]["pve01"]
        self.assertEqual(drain["drainStatus"], "passed")
        self.assertEqual(drain["status"], "blocked")
        same = drain["losses"]["pve02"]["voting"]
        self.assertTrue(same["cluster"]["externalVoteCounted"])
        self.assertTrue(same["cluster"]["retained"])
        self.assertFalse(same["control"]["retained"])
        self.assertTrue(drain["losses"]["pve04"]["voting"]["control"]["retained"])

    def test_multiple_failures_exclude_the_drain_and_keep_plan_authority_separate(self):
        baseline, pool, reviews, _ = fixture(7, cluster=False)
        pool["restorationPlan"]["sla"]["requiredHostLosses"] = 2
        pool["groups"] = {}
        report = gate.assess_pool(pool, reviews, baseline)["assessment"]
        self.assertEqual(report["coverage"]["expected"], 1 + 7 + 21 + 7 * (1 + 6 + 15))
        for target, failed, case in cases(report):
            if not failed:
                self.assertNotIn("recovery", case)
                continue
            self.assertNotIn(target, failed)
            self.assertEqual(case["recovery"]["failedHosts"], list(failed))
            self.assertEqual(case["recovery"]["requalifyHosts"], 6 if target else 7)
        pool["restorationPlan"]["approvedPlanAndSla"] = False
        with self.assertRaisesRegex(Rejected, "restoration-plan"):
            gate.assess_pool(pool, reviews, baseline, design=True)

    def test_unavailable_evacuation_or_truncated_search_cannot_produce_a_complete_pass(self):
        baseline, pool, reviews, _ = fixture(5, cluster=False)
        policy = gate.hardware_sizing.policy(pool)
        hosts = gate.host_limits(pool, policy)
        vms, groups, totals = gate.workload_inputs(pool, reviews, topology_digest(pool))
        truncated = assess_outages(pool, hosts, vms, groups, totals, policy, None, search_limit=1)
        self.assertEqual(truncated["status"], "inconclusive")
        self.assertFalse(truncated["coverage"]["complete"])
        pool["workloads"]["301"]["canEvacuate"] = False
        report = gate.assess_pool(pool, reviews, baseline, design=True)["assessment"]
        self.assertFalse(report["coverage"]["complete"])
        self.assertNotIn("losses", report["drains"]["pve01"])
        self.assertEqual(report["drains"]["pve01"]["reason"], "cannot-evacuate")

    def test_local_restart_targets_need_real_spare_space_after_pending_work(self):
        baseline, pool, reviews = qualified()
        for i, reading in enumerate(pool["inventoryEvidence"]["hosts"]):
            reading["stores"]["local"]["availableBytes"] = (40 if i == 1 else 10) * GIB
        result = gate.assess_pool(pool, reviews, baseline, design=True)
        self.assertEqual(result["assessment"]["losses"]["pve01"]["reason"], "no-joint-restart")
        self.assertEqual(result["netBudgets"]["pve03"]["localGiB"], 0)
        self.assertEqual(result["netBudgets"]["pve02"]["localGiB"], 30)
        with self.assertRaisesRegex(Rejected, "no-joint-restart"):
            gate.assess_pool(pool, reviews, baseline)

    @unittest.skipUnless(sys.platform == "linux" and os.environ.get("SKYVIEW_BIN"), "Pinned native toolchain")
    def test_private_cli_preserves_native_and_per_case_refusals(self):
        _, pool, reviews = four_host_maintenance()
        with tempfile.TemporaryDirectory() as work:
            path = Path(work)
            for index, (root, review) in enumerate(reviews.items()):
                file = path / f"review-{index}.json"
                raw = gate.canonical(review)
                file.write_bytes(raw)
                pool["peerPlans"][root] = dict(file=file.name, sha256=gate.hashed(raw))
            source, output = path / "pool.json", path / "report.json"
            source.write_bytes(gate.canonical(pool))
            script = Path(__file__).resolve().parents[1] / "scripts/skyview/check_sizing.py"
            run = subprocess.run([sys.executable, script, "--pool", source, "--output", output],
                                 capture_output=True, timeout=600)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn(b"design-blocked-see-private-report", run.stderr)
            report = read_json(output)
            self.assertEqual(report["status"], "blocked")
            self.assertEqual(report["assessment"]["coverage"]["refused"], 12)
            self.assertIs(report["native"]["outcomes"]["survivors"], False)
            self.assertIs(report["native"]["outcomes"]["replicatedStorage"], False)
