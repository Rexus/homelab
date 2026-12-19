"""Synthetic plan to combined-pool decision and provider readback. No site or Terraform required."""

from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from capacity_fixture import plan_for, seconds_ago, selection
from test_ceph_capacity import cluster as ceph_cluster
from test_workload_plan import linux_plan, talos_plan

import check_workload as gate
from check_capacity import check_selection, topology_digest
from proxmox_capacity import Rejected


APP, K8S = "tier-2/example", "tier-0/kubernetes"
SCRIPT = Path(gate.__file__)


def approve(pool):
    pool["topology"]["native"] = dict(predicate="PlatformConfiguration::TopologyAllowed",
                                      inputSHA256=topology_digest(pool), passed=True)


def fixture(n=5, *, profile="maintenance", cluster=True, node_store="ceph"):
    pool = selection("hosts")
    baseline = dict(modelSourcesSHA256=pool["modelSourcesSHA256"], hostCount=3,
                    cephGuestDatastore=dict(datastoreId="vm-data"),
                    oneHostFailureBudget=1, topologyMinimums={"ha": 3, "maintenance": 4})
    hosts = {f"pve{i:02}": f"asset-{i}" for i in range(1, n + 1)}
    storage = {k: dict(kind="external", qualified=True, capacityGiB=600, reservedGiB=60)
               for k in ("site-bulk", "init", "efi", "tpm")}
    storage["local"] = dict(kind="local", qualified=True, recoveryVerified=True)
    storage[node_store] = dict(kind="shared", qualified=True, replicaHosts=list(hosts),
                               minimumOnline=2, capacityGiB=200, reservedGiB=40)
    limits = {node: dict(physicalHostId=asset, online=True, pathsVerified=True,
                         capacity=dict(physicalCores=18, memoryMiB=34816, localGiB=100),
                         reserved=dict(physicalCores=2, memoryMiB=2048, localGiB=10),
                         storage=list(storage), networks=["admin", "ctrl", "vmbr0:22"])
              for node, asset in hosts.items()}
    pool.update(exclusiveChange=True, hosts=[dict(nodeName=node, physicalHostId=asset) for node, asset in hosts.items()],
                topology=dict(profile=profile, hostCount=n), inventoryComplete=True,
                observedAt=seconds_ago(5), maxAgeSeconds=1200, limits=limits,
                voting=dict(cluster=dict(nodes=list(hosts), quorum=n // 2 + 1, externalVote=False)),
                storage=storage, workloads={}, peerPlans={},
                groups=dict(pair=dict(members=["301", "302"], minimumSurvivors=1, voters=[], quorum=0)))
    pool["sizing"] = dict(minimumOnlineHosts=2, growthPercent=0, cpuTargetPercent=100,
                          cpuRatioCapPercent=100)
    pool["restorationPlan"]["sla"].update(requiredHostLosses=1, firstHostDeadlineSeconds=180)
    approve(pool)
    plans = {APP: linux_plan()}
    if cluster:
        plans[K8S] = talos_plan(node_store)
        plans[K8S]["timestamp"] = seconds_ago(180)
    reviews = {}
    for key, plan in plans.items():
        review = gate.demand(plan, key, "prod", "d" * 64, pool, baseline)
        for vm in review["workloads"]:
            pool["workloads"][str(vm["vmid"])] = dict(root=key, address=vm["address"],
                                                       eligibleHosts=list(hosts), canEvacuate=True, canRestart=True)
        reviews[key] = review
    return baseline, pool, reviews, plans


class Pool(unittest.TestCase):
    def setUp(self):
        self.baseline, self.pool, self.reviews, self.plans = fixture()

    def assess(self):
        return gate.assess_pool(self.pool, self.reviews, self.baseline)

    def select_ceph(self, *, size=3, osds_per_host=1, store="ceph"):
        ceph = ceph_cluster(list(self.pool["limits"]), osds_per_host, size=size)
        self.pool["voting"].update(ceph["voting"])
        self.pool["cephManagers"] = ceph["cephManagers"]
        self.pool["storage"][store] = ceph["storage"]["rbd"]

    def test_absent_or_incomplete_published_storage_selection_cannot_skip_qualification(self):
        del self.baseline["cephGuestDatastore"]
        with self.assertRaisesRegex(Rejected, "invalid-ceph-guest-datastore-selection"):
            self.assess()
        for selection in (None, {}, {"poolName": "example-pool"}, {"datastoreId": ""}):
            self.baseline["cephGuestDatastore"] = selection
            with self.subTest(selection=selection), self.assertRaisesRegex(Rejected, "invalid-ceph-guest-datastore-selection"):
                self.assess()

    def test_default_boot_on_the_reference_datastore_requires_the_selected_ceph_pool(self):
        self.baseline, self.pool, self.reviews, plans = fixture(4, profile="ha", node_store="vm-data")
        plan = plans[APP]
        plan["variables"]["proxmox_storage_classes"]["value"]["shared"] = {"vm_disk": "vm-data"}
        del plan["variables"]["vm_instances"]["value"]["app-2"]["storage_class"]
        for vm in (plan["planned_values"]["root_module"]["child_modules"][1]["resources"][0]["values"],
                   plan["resource_changes"][1]["change"]["after"]):
            vm["disk"][0]["datastore_id"] = "vm-data"
            vm["efi_disk"][0]["datastore_id"] = "vm-data"
            vm["tpm_state"][0]["datastore_id"] = "vm-data"
        self.reviews[APP] = gate.demand(plan, APP, "prod", "d" * 64, self.pool, self.baseline)
        # A datastore ID or a generic replicated-storage claim cannot establish the Ceph mapping.
        self.pool["storage"]["vm-data"]["capacityGiB"] = 1000
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-guest-datastore"):
            self.assess()
        self.select_ceph(osds_per_host=2, store="vm-data")
        backing = self.pool["storage"]["vm-data"]
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-guest-datastore"):
            self.assess()
        backing["poolName"] = ""
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-guest-datastore"):
            self.assess()
        backing["poolName"] = "example-pool"
        receipt = self.assess()
        report = receipt["sizing"]["ceph"]["vm-data"]
        # One defaulted Linux VM and four Talos VMs share the same RBD pool.
        self.assertEqual((report["poolName"], report["logicalGiB"], report["osdCount"]), ("example-pool", 30 + 4 * 40, 8))
        self.assertEqual(receipt["sizing"]["demand"]["localGiB"], 30)
        receipt.update(root=APP, poolSHA256=gate.hashed(gate.canonical(self.pool)))
        raw = gate.canonical(receipt)
        observed = deepcopy(self.provider_sample(raw))
        observed["cephManagers"] = self.pool["cephManagers"]
        observed["cephManagement"] = {"ceph": dict(activeHost="pve01", standbyHosts=["pve02"],
                                                  available=True, probePassed=True)}
        self.assertEqual(gate.readback(observed, receipt, raw, self.pool)["status"], "matched")
        observed["storage"]["vm-data"]["poolName"] = "other"
        with self.assertRaisesRegex(Rejected, "changed-provider-capacity"):
            gate.readback(observed, receipt, raw, self.pool)

    def test_ceph_manager_assignment_requires_a_matching_store(self):
        self.pool["cephManagers"] = {"ceph": ["pve01", "pve02"]}
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-manager-domains"):
            self.assess()

    def test_four_host_ceph_manager_pair_must_match_provider_membership(self):
        self.baseline, self.pool, self.reviews, _ = fixture(4, profile="ha")
        self.select_ceph(osds_per_host=2)
        receipt = self.assess()
        receipt.update(root=APP, poolSHA256=gate.hashed(gate.canonical(self.pool)))
        raw = gate.canonical(receipt)
        report = receipt["sizing"]["ceph"]["ceph"]
        self.assertEqual((report["osdCount"], report["survivingMonitors"], report["survivingManagers"]),
                         (8, 3, 1))
        observed = self.provider_sample(raw)
        with self.assertRaisesRegex(Rejected, "unmatched-ceph-manager-domains"):
            gate.readback(observed, receipt, raw, self.pool)
        observed["cephManagers"] = {"ceph": ["pve02", "pve01"]}
        with self.assertRaisesRegex(Rejected, "missing-ceph-manager-roles"):
            gate.readback(observed, receipt, raw, self.pool)
        status = dict(activeHost="pve02", standbyHosts=["pve01"], available=True, probePassed=True)
        observed["cephManagement"] = {"ceph": status}
        self.assertEqual(gate.readback(observed, receipt, raw, self.pool)["status"], "matched")
        for failed in (dict(standbyHosts=[]), dict(standbyHosts=["pve02"]), dict(available=False),
                       dict(activeHost="pve04"), dict(probePassed=False)):
            observed["cephManagement"]["ceph"] = status | failed
            with self.assertRaisesRegex(Rejected, "unconfirmed-ceph-management"):
                gate.readback(observed, receipt, raw, self.pool)
        observed["cephManagement"]["ceph"] = status
        observed["cephManagers"] = {"ceph": ["pve01", "pve03"]}
        with self.assertRaisesRegex(Rejected, "changed-ceph-manager-placement"):
            gate.readback(observed, receipt, raw, self.pool)

    def test_ceph_backing_is_checked_on_the_same_plan_as_compute(self):
        self.select_ceph()
        with self.assertRaisesRegex(Rejected, "insufficient-ceph-copies"):
            self.assess()
        self.pool["storage"]["ceph"]["size"] = 4
        with self.assertRaisesRegex(Rejected, "lost-ceph-management"):
            self.assess()
        self.pool["cephManagers"]["ceph"].append("pve03")
        sizing = self.assess()["sizing"]
        ceph = sizing["ceph"]["ceph"]
        self.assertEqual((ceph["logicalGiB"], ceph["survivingCopies"]), (160, 2))
        self.assertTrue(ceph["managerCoverageRetained"])
        self.assertFalse(ceph["canRebuildWhileDown"])
        self.assertEqual(sizing["demand"]["diskGiB"], 760)
        self.assertEqual(sizing["demand"]["vcpu"], 24)
        self.assertEqual(sizing["demand"]["memoryMiB"], 40960)

    def test_sla_increases_loss_budget_without_waiving_service_survival(self):
        self.baseline, self.pool, self.reviews, _ = fixture(5, profile="ha", cluster=False)
        self.pool["restorationPlan"]["sla"]["requiredHostLosses"] = 2
        with self.assertRaises(Rejected):
            self.assess()  # A pair cannot guarantee an immediate survivor after two losses.
        self.pool["groups"] = {}
        self.assertEqual(len(self.assess()["assessment"]["multipleLosses"]), 10)

    def test_profile_drift_and_missing_cpu_evidence_block_approval(self):
        self.pool["sizing"].update(cpuPeakPercent=40, cpuTargetPercent=80, cpuRatioCapPercent=200)
        with self.assertRaisesRegex(Rejected, "missing-cpu-evidence"):
            self.assess()
        self.pool["sizing"]["cpuEvidence"] = "workload-test-revision-1"
        self.assertEqual(self.assess()["netBudgets"]["pve01"]["cpu"], 32)
        self.reviews[APP]["workloads"][0]["sizing"]["size"] = "tiny"
        with self.assertRaises(Rejected):
            self.assess()

    def test_design_keeps_hardware_floors_when_placement_fails(self):
        for row in self.pool["limits"].values():
            row["capacity"]["memoryMiB"] = 8192
        report = gate.assess_pool(self.pool, self.reviews, self.baseline, design=True)
        self.assertNotEqual(report["assessment"]["status"], "passed")
        self.assertEqual(report["sizing"]["minimumNet"]["memoryMiB"], 40960)
        self.assertEqual(report["sizing"]["worstSurvivingNet"]["memoryMiB"], 18432)
        with self.assertRaises(Rejected):
            self.assess()

    @unittest.skipUnless(sys.platform == "linux" and all(os.environ.get(key) for key in
                         ("SKYVIEW_BIN", "SKYVIEW_SYSML_HOME", "SKYVIEW_NATIVE_ADAPTER")),
                         "Requires the pinned native evaluator")
    def test_native_sizing_cli_evaluates_all_reviews_and_replica_floor(self):
        self.select_ceph(size=4)
        self.pool["cephManagers"]["ceph"].append("pve03")
        with tempfile.TemporaryDirectory() as work:
            path = Path(work)
            for index, (root, review) in enumerate(self.reviews.items()):
                file = path / f"review-{index}.json"
                raw = gate.canonical(review)
                file.write_bytes(raw)
                self.pool["peerPlans"][root] = dict(file=file.name, sha256=gate.hashed(raw))
            design = path / "design.json"
            design.write_bytes(gate.canonical(self.pool))
            output = path / "sizing.json"
            script = SCRIPT.parents[2] / "scripts/skyview/check_sizing.py"
            run = subprocess.run([sys.executable, script, "--pool", design, "--output", output],
                                 capture_output=True, timeout=600)
            self.assertEqual(run.returncode, 0, (run.stderr, output.read_text()[:300] if output.exists() else ""))
            summary = json.loads(output.read_bytes())
            self.assertEqual(summary["status"], "passed")
            self.assertEqual(summary["poolSHA256"], gate.hashed(design.read_bytes()))
            self.assertEqual(summary["sizing"]["demand"]["vcpu"], 24)
            self.assertEqual(summary["native"]["outcomes"], {key: True for key in (
                "survivors", "guestCpu", "guestRam", "localDisks", "sum_vcpu", "sum_memoryMiB",
                "sum_diskGiB", "replicatedStorage")})
            self.assertEqual(output.stat().st_mode & 0o077, 0)

    def test_independent_host_guest_and_voter_populations(self):
        result = self.assess()
        self.assertEqual(result["sharedGiB"]["ceph"], 160)
        self.assertEqual(result["sharedGiB"]["site-bulk"], 540)
        self.assertEqual(result["netBudgets"]["pve01"]["cpu"], 16)
        assessment = result["assessment"]
        self.assertEqual(len(assessment["losses"]), 5)
        self.assertEqual(sum(len(d["losses"]) for d in assessment["drains"].values()), 20)
        self.assertEqual(assessment["status"], "passed")
        self.baseline, self.pool, self.reviews, _ = fixture(3, profile="ha", cluster=False)
        self.assertEqual(self.assess()["assessment"]["drains"], {})

    def test_four_requires_actual_quorum_and_placement_after_two_losses(self):
        self.baseline, self.pool, self.reviews, _ = fixture(4, cluster=False)
        with self.assertRaisesRegex(Rejected, "insufficient-host-quorum"):
            self.assess()
        group = self.pool["voting"]["cluster"]
        group.update(externalVote=True, externalVoteQualified=False)
        with self.assertRaisesRegex(Rejected, "unqualified-external-vote"):
            self.assess()
        group["externalVoteQualified"] = True
        self.assertEqual(self.assess()["assessment"]["status"], "passed")
        self.baseline, self.pool, self.reviews, _ = fixture(4)
        self.pool["voting"]["cluster"].update(externalVote=True, externalVoteQualified=True)
        with self.assertRaisesRegex(Rejected, "no-evacuation-retains-protection"):
            self.assess()

    def test_legacy_baseline_and_alternate_sites_cannot_silently_substitute(self):
        check_selection(selection("hosts"), self.baseline)
        for n in (4, 5, 10, 100):
            _, pool, _, _ = fixture(n, cluster=False)
            check_selection(pool, self.baseline)
            pool["hosts"].reverse()
            check_selection(pool, self.baseline)
            for k, v in (("hostCount", n + 1), ("profile", "ha"), ("native", {})):
                altered = deepcopy(pool)
                altered["topology"][k] = v
                with self.assertRaises(Rejected):
                    check_selection(altered, self.baseline)
            del pool["topology"]
            with self.assertRaises(Rejected):
                check_selection(pool, self.baseline)
        for n, profile in ((2, "ha"), (3, "maintenance")):
            pool = deepcopy(self.pool)
            pool["hosts"] = pool["hosts"][:n]
            pool.update(topology=dict(profile=profile, hostCount=n))
            approve(pool)
            with self.assertRaises(Rejected):
                check_selection(pool, self.baseline)

    def test_stale_missing_duplicate_and_conflicting_evidence_blocks_admission(self):
        for path, value in (
            (["exclusiveChange"], False), (["inventoryComplete"], False), (["observedAt"], seconds_ago(3000)),
            (["limits", "pve03", "online"], False), (["limits", "pve04", "physicalHostId"], "other"),
            (["limits", "pve05", "pathsVerified"], False), (["limits", "pve01", "networks"], ["admin"]),
            (["limits", "pve01", "reserved", "physicalCores"], 7),
            (["limits", "pve01", "reserved", "localGiB"], 71),
            (["limits", "pve01", "reserved", "memoryMiB"], 18000),
            (["storage", "site-bulk", "reservedGiB"], 61), (["storage", "ceph", "minimumOnline"], 4),
            (["storage", "ceph", "replicaHosts"], ["pve01"] * 5),
            (["storage", "local", "recoveryVerified"], False), (["storage", "tpm", "qualified"], False),
            (["workloads", "101", "address"], "wrong"), (["voting", "cluster", "quorum"], 2),
            (["voting", "cluster", "nodes"], ["pve01", "pve02", "pve03"]),
            (["workloads", "302", "canRestart"], False), (["workloads", "302", "canEvacuate"], False),
        ):
            with self.subTest(path=path):
                bad = deepcopy(self.pool)
                target = bad
                for field in path[:-1]:
                    target = target[field]
                target[path[-1]] = value
                with self.assertRaises(Rejected):
                    gate.assess_pool(bad, self.reviews, self.baseline)
        for update in ("root", "duplicate", "omission", "placement", "age", "mixed", "unknown"):
            rows = deepcopy(self.reviews)
            guests = rows[K8S]["workloads"]
            if update == "root":
                del rows[K8S]
            elif update == "duplicate":
                guests[0]["vmid"] = 301
            elif update == "omission":
                guests.pop()
            elif update == "placement":
                guests[1]["node"] = guests[0]["node"]
            elif update == "age":
                rows[APP]["plannedAt"] = seconds_ago(1800)
            elif update == "mixed":
                rows[APP]["topologySHA256"] = "e" * 64
            else:
                guests[0]["voter"] = None
            with self.subTest(update=update), self.assertRaises(Rejected):
                gate.assess_pool(self.pool, rows, self.baseline)

    def test_a_pair_and_cluster_that_fit_apart_can_still_overload_a_destination(self):
        self.pool["limits"]["pve01"]["capacity"]["physicalCores"] = 10
        for key in (APP, K8S):
            reduced = deepcopy(self.pool)
            reduced["workloads"] = {k: v for k, v in self.pool["workloads"].items() if v["root"] == key}
            if key == K8S:
                reduced["groups"] = {}
            self.assertEqual(gate.assess_pool(reduced, {key: self.reviews[key]}, self.baseline)
                             ["assessment"]["status"], "passed")
        with self.assertRaisesRegex(Rejected, "initial-overcommit"):
            self.assess()

    def test_enrolled_guest_claim_is_mandatory_and_drives_separation(self):
        selected = selection("cache")
        selected["hosts"] = self.pool["hosts"]
        plan = plan_for(selected)
        for i, module in enumerate(plan["planned_values"]["root_module"]["child_modules"]):
            vm = module["resources"][0]
            vm["values"].update(cpu=[dict(cores=2, sockets=1)], memory=[dict(dedicated=2048)])
            plan["resource_changes"][i]["change"]["after"] = deepcopy(vm["values"])
        root = "tier-2/cache"
        args = plan, root, "prod", "d" * 64, self.pool, self.baseline
        with self.assertRaisesRegex(Rejected, "missing-protected-selection"):
            gate.demand(*args)
        review = gate.demand(*args, selected)
        self.pool.update(groups={}, workloads={})
        for row in review["workloads"]:
            self.pool["workloads"][str(row["vmid"])] = dict(root=root, address=row["address"],
                canEvacuate=True, canRestart=True, eligibleHosts=list(self.pool["limits"]))
        for limit in self.pool["limits"].values():
            limit["capacity"]["localGiB"] = 1024
        self.reviews = {root: review}
        self.assess()
        review["workloads"][1]["node"] = "pve01"
        with self.assertRaisesRegex(Rejected, "initial-peers-colocated"):
            self.assess()
        del review["separate"]
        with self.assertRaisesRegex(Rejected, "missing-protected-selection"):
            self.assess()
        selected["members"] = dict(zip(selected["members"], reversed(list(selected["members"].values()))))
        with self.assertRaisesRegex(Rejected, "inconsistent-guest-pool-selection"):
            gate.demand(*args, selected)

    def test_reject_ambiguous_local_capacity(self):
        self.pool["storage"]["other"] = self.pool["storage"]["local"]
        self.pool["limits"]["pve01"]["storage"].append("other")
        with self.assertRaisesRegex(Rejected, "multiple-local-capacity-domains"):
            self.assess()

    def provider_sample(self, raw):
        guests = [{k: v for k, v in vm.items() if k not in ("address", "sizing")} | {"running": True}
                  for review in json.loads(raw)["reviews"].values() for vm in review["workloads"]]
        observed = {k: self.pool[k] for k in ("limits", "voting", "storage")}
        observed.update(receiptSHA256=gate.hashed(raw), observedAt=seconds_ago(0), appliedAt=seconds_ago(4),
                        guests=guests, inventoryComplete=True)
        return observed

    def test_cli_export_join_verify_and_readback(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            pool, binary, peer, report = (path / n for n in ("pool.json", "binary", "tier0.json", "receipt"))
            pool.write_bytes(gate.canonical(self.pool))
            binary.write_bytes(b"fixture")
            def invoke(mode, key, output, *, ok=True):
                args = [sys.executable, SCRIPT, mode, "--pool", pool, "--output", output]
                if mode == "observe":
                    args += ["--receipt", report, "--observation", path / "observed"]
                else:
                    args += ["--root", key, "--environment", "prod", "--plan-file", binary]
                result = subprocess.run(args, input=gate.canonical(self.plans[key]), capture_output=True)
                self.assertEqual(result.returncode == 0, ok, result.stderr)
                self.assertNotIn(b"unrelated-secret", result.stderr + result.stdout)
            invoke("export", K8S, peer)
            self.pool["peerPlans"][K8S] = dict(file=peer.name, sha256=gate.hashed(peer.read_bytes()))
            pool.write_bytes(gate.canonical(self.pool))
            invoke("plan", APP, report)
            invoke("verify", APP, report)
            raw = report.read_bytes()
            self.assertNotIn(b"unrelated-secret", raw)
            self.assertEqual(report.stat().st_mode & 0o077, 0)
            observed = self.provider_sample(raw)
            (path / "observed").write_bytes(gate.canonical(observed))
            invoke("observe", APP, path / "match")
            observed["guests"][0]["node"] = "pve05"
            (path / "observed").write_bytes(gate.canonical(observed))
            invoke("observe", APP, path / "match", ok=False)
            binary.write_bytes(b"different")
            invoke("verify", APP, report, ok=False)
            binary.write_bytes(b"fixture")
            peer.write_bytes(peer.read_bytes() + b"\n")
            invoke("verify", APP, report, ok=False)
            self.assertEqual(report.read_bytes(), raw)


if __name__ == "__main__":
    unittest.main()
