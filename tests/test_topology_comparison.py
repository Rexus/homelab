"""Compare private designs without mixing workload, SLA or host revisions."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from copy import deepcopy
from unittest.mock import patch

from test_outage_analysis import four_host_maintenance
from test_protected_topology import candidate
import check_workload as gate
from proxmox_capacity import Rejected

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts/skyview"
sys.path.insert(0, str(SCRIPTS))
import check_sizing
from topology_comparison import comparison_scope


def design(n, copies):
    baseline, pool, reviews = candidate(n, copies)
    projected = gate.assess_pool(pool, reviews, baseline, design=True)
    return pool, projected, reviews


def save(folder, count, copies, **options):
    baseline, pool, reviews = candidate(count, copies, **options)
    prefix = f"{count}-{copies}"
    for i, (root, review) in enumerate(reviews.items()):
        file = folder / f"{prefix}-review-{i}.json"
        raw = gate.canonical(review)
        file.write_bytes(raw)
        pool["peerPlans"][root] = dict(file=file.name, sha256=gate.hashed(raw))
    path = folder / f"{prefix}.json"
    path.write_bytes(gate.canonical(pool))
    return path, baseline


class CompareTopologies(unittest.TestCase):
    def test_equal_totals_do_not_excuse_changed_identity_policy_or_host(self):
        first, plan, _ = design(4, 3)
        other, review, _ = design(5, 4)
        rows = [(None, first, plan, None), (None, other, review, None)]
        comparison_scope(rows, "vm-data")
        for owner, changes in (
            (other["restorationPlan"]["sla"], dict(firstHostDeadlineSeconds=240)),
            (other["sizing"], dict(growthPercent=0)),
            (other["groups"]["pair-1"], dict(minimumSurvivors=2)),
            (other["workloads"]["301"], dict(canRestart=False)),
            (other["storage"]["vm-data"], dict(requireRebuildWhileDown=False)),
            (other["storage"]["vm-data"], dict(minSize=3)),
            (other["storage"]["vm-data"]["osds"][0], dict(rawGiB=2000)),
            (other["limits"]["pve01"]["capacity"], dict(physicalCores=36)),
            (next(iter(review["reviews"].values()))["workloads"][0], dict(address="different")),
        ):
            with self.subTest(changes=changes), patch.dict(owner, changes), self.assertRaises(Rejected):
                comparison_scope(rows, "vm-data")
        with self.assertRaisesRegex(Rejected, "duplicate-topology-candidate"):
            comparison_scope([rows[0], rows[0]], "vm-data")

    def test_compare_all_sizes_and_report_manager_gaps_separately(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            choices = [(6, 4), (5, 4), (4, 4), (4, 3), (6, 3), (5, 3)]
            designs = [save(folder, *choice) for choice in choices]
            paths, baseline = [row[0] for row in designs], designs[0][1]
            output = folder / "result.json"
            with patch.object(check_sizing.capacity, "model", return_value=baseline), patch.object(
                    check_sizing, "native_assessment") as native:
                # Exercise the report join independently. The CLI integration below runs SysML.
                native.side_effect = lambda checks: dict(status="passed", allMaterialToolInputsUnchanged=True,
                    modelSourcesSHA256=baseline["modelSourcesSHA256"], nativeOutcomes=dict.fromkeys(checks, True))
                check_sizing.check_sizing(paths[0], output, paths[1:])
                result = json.loads(output.read_bytes())
                self.assertEqual(result["smallestPassingHostsByCopies"], {"3": None, "4": 6})
                self.assertEqual([r["coverage"]["refused"] for r in result["candidates"]], [0, 20, 20, 12, 30, 20])
                self.assertTrue(all(not r["managerGaps"] for r in result["candidates"]))
                self.assertTrue(all(d["assessment"]["restoration"]["verdict"] == "not-assessed"
                                    for d in result["designs"]))
                with self.assertRaisesRegex(Rejected, "unsafe-output-path"):
                    check_sizing.check_sizing(paths[0], folder / "5-4-review-0.json", paths[1:2])
                native.side_effect = [dict(status="failed"), native.side_effect({"survivors": True})]
                with self.assertRaisesRegex(Rejected, "design-blocked"):
                    check_sizing.check_sizing(paths[0], output, paths[1:2])
                self.assertEqual(json.loads(output.read_bytes())["smallestPassingHostsByCopies"], {})

    def test_retained_media_and_pool_identity_must_match(self):
        baseline, first, reviews = four_host_maintenance()
        projected = gate.assess_pool(first, reviews, baseline, design=True)
        other = deepcopy(first)
        other["storage"]["vm-data"]["size"] = 4
        rows = [(None, first, projected, None), (None, other, projected, None)]
        comparison_scope(rows, "vm-data")
        storage = other["storageQualification"]
        for owner, changes in (
            (storage, dict(poolId=999)),
            (storage["osds"]["osd.0"], dict(uuid="replacement")),
            (storage["localDatasets"], dict(pve01="different")),
            (other, dict(maxAgeSeconds=9999)),
        ):
            with self.subTest(changes=changes), patch.dict(owner, changes), self.assertRaises(Rejected):
                comparison_scope(rows, "vm-data")

    def test_superseded_first_candidate_cannot_be_ranked(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            first, baseline = save(folder, 5, 4)
            second, _ = save(folder, 6, 4)
            output = folder / "result.json"

            def change_during_evaluation(checks):
                first.write_bytes(first.read_bytes() + b"\n")
                return {"status": "failed"}

            with patch.object(check_sizing.capacity, "model", return_value=baseline), patch.object(
                    check_sizing, "native_assessment", side_effect=change_during_evaluation):
                with self.assertRaisesRegex(Rejected, "pool-changed"):
                    check_sizing.check_sizing(first, output, [second])
                self.assertFalse(output.exists())

    @unittest.skipUnless(sys.platform == "linux" and all(os.environ.get(key) for key in
                         ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER")),
                         "Requires the pinned native evaluator")
    def test_native_cli_rejects_missing_return_domains_and_accepts_five(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work)
            first, _ = save(folder, 4, 4, rebuild_while_down=False)
            second, _ = save(folder, 5, 4, rebuild_while_down=False)
            output = folder / "comparison.json"
            run = subprocess.run([sys.executable, SCRIPTS / "check_sizing.py", "--pool", first,
                                  "--compare-with", second, "--output", output], capture_output=True, timeout=1000)
            self.assertEqual(run.returncode, 0, run.stderr)
            report = json.loads(output.read_bytes())
            self.assertTrue(report["complete"])
            self.assertEqual(report["smallestPassingHostsByCopies"], {"4": 5})
            self.assertEqual(report["rebuildAt"], "first-host-return")
            self.assertEqual(report["managerHosts"], ["pve01", "pve02", "pve03"])
            self.assertEqual([r["native"]["outcomes"]["replicatedStorage"] for r in report["designs"]],
                             [False, True])
            self.assertIn("insufficient-rebuild-at-first-return", report["candidates"][0]["blockers"])
            self.assertEqual(report["candidates"][1]["coverage"]["assessed"], 31)
            self.assertEqual(output.stat().st_mode & 0o077, 0)
