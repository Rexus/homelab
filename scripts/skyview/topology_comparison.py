"""Compare independently reviewed maintenance pools without changing the product selection."""

from check_workload import canonical, hashed
from outage_analysis import cases
from proxmox_capacity import require


def _scope(pool, projected, datastore):
    """Keep obligations and actual VM inputs fixed. Only a whole-pool set grows implicitly."""
    hosts = pool["limits"].keys()
    store = pool["storage"][datastore]
    require(projected["profile"] == "maintenance" and store["kind"] == "ceph"
            and projected["sharedGiB"][datastore] > 0, "expected-maintenance-with-replicated-vm-disks")

    def membership(nodes):
        return "all" if set(nodes) == hosts else sorted(nodes)

    voting = {}
    for key, group in pool["voting"].items():
        majority = (len(group["nodes"]) + int(group["externalVote"])) // 2 + 1
        voting[key] = dict(group, nodes=membership(group["nodes"]),
                           quorum="majority" if group["quorum"] == majority else group["quorum"])
    workloads = {key: dict(row, eligibleHosts=membership(row["eligibleHosts"]))
                 for key, row in pool["workloads"].items()}
    plans = {root: {"guests": sorted(review["workloads"], key=lambda vm: vm["vmid"]),
                    "separate": review.get("separate")}
             for root, review in projected["reviews"].items()}
    storage = dict(pool["storage"])
    storage[datastore] = {k: v for k, v in store.items() if k not in ("size", "osds", "fabric")}
    identity = {k: v for k, v in pool.get("storageQualification", {}).items()
                if k not in ("osds", "localDatasets")}
    return dict(environment=pool["environment"], model=pool["modelSourcesSHA256"],
                restoration=pool["restorationPlan"], sizing=pool["sizing"], plans=plans,
                workloads=workloads, groups=pool["groups"], voting=voting, storage=storage,
                managers={key: sorted(pair) for key, pair in pool["cephManagers"].items()},
                maxAgeSeconds=pool["maxAgeSeconds"], hardwareObserved="hardware" in pool,
                storageIdentity=identity)


def comparison_scope(designs, datastore):
    """Before native evaluation, reject policy drift or a replacement disguised as expansion."""
    sizes, selections, retained = [], {}, {}
    common = None
    for _, pool, projected, _ in designs:
        scope = canonical(_scope(pool, projected, datastore))
        require(common is None or common == scope, "different-workload-or-protection-policy")
        common = scope
        store = pool["storage"][datastore]
        hosts = set(pool["limits"])
        count = len(hosts)
        key = count, store["size"]
        require(key not in sizes, "duplicate-topology-candidate")
        sizes.append(key)
        require(selections.setdefault(count, hosts) == hosts, "different-host-selection")
        observed = pool.get("storageQualification")
        disks = {node: {} for node in hosts}
        for disk in store["osds"]:
            identity = observed["osds"][disk["id"]] if observed else None
            disks[disk["host"]][disk["id"]] = [disk, identity]
        for node, limits in pool["limits"].items():
            hardware = pool.get("hardware", {}).get(limits["physicalHostId"])
            dataset = observed["localDatasets"][node] if observed else None
            resources = canonical([limits, hardware, dataset, disks[node], store["fabric"].get(node)])
            require(retained.setdefault(node, resources) == resources, "changed-existing-host")
    ordered = sorted(selections)
    require(all(selections[a] < selections[b] for a, b in zip(ordered, ordered[1:])), "non-nested-host-pools")
    domain = store["monitorDomain"]
    return {"datastore": datastore, "commonInputsSHA256": hashed(common), "sizes": sizes,
            "managerHosts": sorted(pool["cephManagers"][domain]),
            "rebuildAt": "while-down" if store["requireRebuildWhileDown"] else "first-host-return"}


def compare(scope, results):
    """A minimum only describes the complete set of supplied candidates for one copy count."""
    rows, smallest = [], {}
    complete = True
    for (count, copies), result in zip(scope["sizes"], results, strict=True):
        report = result["assessment"]
        coverage = report.get("coverage", {})
        native = result["native"]
        outcomes = native["outcomes"].values()
        decided = (coverage.get("complete") is True and
                   (native["status"] == "passed" or
                    (report["status"] == "blocked" and False in outcomes and None not in outcomes)))
        complete &= decided
        key = str(copies)
        smallest.setdefault(key, None)
        if decided and result["status"] == "passed":
            smallest[key] = min(count, smallest[key] or count)
        blockers, manager_gaps = set(), []
        if "healthy" in report:
            for target, failed, case in cases(report):
                blockers.update(case["blockers"])
                if case["storage"][scope["datastore"]]["survivingManagers"] == 0:
                    manager_gaps.append(dict(maintenanceTarget=target, failedHosts=list(failed)))
        rows.append(dict(hosts=count, copies=copies, status=result["status"], coverage=coverage,
                         blockers=sorted(blockers), managerGaps=manager_gaps, poolSHA256=result["poolSHA256"]))
    passed = complete and any(smallest.values())
    return {"status": "passed" if passed else "blocked", "complete": complete,
            "datastore": scope["datastore"], "commonInputsSHA256": scope["commonInputsSHA256"],
            "managerHosts": scope["managerHosts"], "rebuildAt": scope["rebuildAt"],
            "smallestPassingHostsByCopies": smallest if complete else {}, "candidates": rows,
            "designs": results}
