"""Screen a complete VM inventory against net host budgets and placement restrictions.

The caller supplies healthy, independently identified hosts, all resident VM commitments
and their protected groups. Host and VM network/storage lists describe reachability and
requirements respectively. Resource units must agree across the whole selection.
Provider quorum, fencing, disk recovery and the actual move sequence are separate checks.
"""

from itertools import combinations

from proxmox_capacity import name, require, valid_id
from quorum import quorum_retained


RESOURCES = ("cpu", "memoryMiB", "localGiB")
CAPABILITIES = ("networks", "storage")
HOST_FIELDS = set(RESOURCES + CAPABILITIES)
VM_FIELDS = HOST_FIELDS | {"host", "eligibleHosts", "canEvacuate", "canRestart"}
GROUP_FIELDS = {"members", "minimumSurvivors", "voters", "quorum"}


def _identifiers(values):
    return all(name(v) for v in values) and len({v.casefold() for v in values}) == len(values)


def _inventory(records, fields, kind):
    require(isinstance(records, dict) and _identifiers(records), f"invalid-{kind}-identities")
    for row in records.values():
        require(isinstance(row, dict) and row.keys() == fields, f"invalid-{kind}-fields")


def _ids(values, field):
    require(isinstance(values, list) and _identifiers(values), f"invalid-{field}")
    return set(values)


def _validate(hosts, vms, groups):
    _inventory(hosts, HOST_FIELDS, "host")
    _inventory(vms, VM_FIELDS, "vm")
    _inventory(groups, GROUP_FIELDS, "group")
    require(hosts and vms, "empty-inventory")
    for records in (hosts, vms):
        for row in records.values():
            require(all(type(row[k]) is int and row[k] >= 0 for k in RESOURCES), "invalid-resource-budget")
            for key in CAPABILITIES:
                _ids(row[key], key)
    for vm in vms.values():
        require(vm["cpu"] and vm["memoryMiB"], "missing-vm-demand")
        require(name(vm["host"]) and vm["host"] in hosts and vm["eligibleHosts"]
                and _ids(vm["eligibleHosts"], "eligible-hosts") <= hosts.keys(), "unknown-vm-host")
        require(type(vm["canEvacuate"]) is bool and type(vm["canRestart"]) is bool, "unknown-vm-mobility")
    for group in groups.values():
        members = _ids(group["members"], "group-members")
        voters = _ids(group["voters"], "group-voters")
        minimum, quorum = group["minimumSurvivors"], group["quorum"]
        require(members <= vms.keys() and valid_id(minimum) and minimum <= len(members), "invalid-group-membership")
        require(voters <= members and (quorum_retained(len(voters), quorum, len(voters))
                                       if voters else type(quorum) is int and quorum == 0),
                "invalid-group-quorum")


def _blocked(reason, **witness):
    return {"status": "blocked", "reason": reason, "witness": witness}


def _reserve(free, demand):
    return tuple(n - used for n, used in zip(free, demand))


def _outages(hosts, budget):
    """Visit smaller simultaneous losses first without materializing the power set."""
    ordered = sorted(hosts)
    for size in range(1, min(len(ordered), budget) + 1):
        yield from combinations(ordered, size)


def _witness(outage):
    return {"host": outage[0]} if len(outage) == 1 else {"hosts": list(outage)}


def _loss_report(budget):
    report = {"losses": {}}
    if budget > 1:
        report.update(failureBudget=budget, multipleLosses=[])
    return report


def _record_loss(report, outage, case):
    if len(outage) == 1:
        report["losses"][outage[0]] = case
    else:
        report["multipleLosses"].append({"hosts": list(outage), **case})


class _LimitReached(Exception):
    pass


class _Search:
    def __init__(self, hosts, vms, groups, limit, failure_budget, full_report):
        self.vms = vms
        self.groups = groups
        self.limit = limit
        self.failure_budget = failure_budget
        self.full_report = full_report
        self.steps = 0
        self.demand = {vm: tuple(row[k] for k in RESOURCES) for vm, row in vms.items()}
        self.eligible = {
            vm: {h for h in row["eligibleHosts"]
                 if all(set(row[k]).issubset(hosts[h][k]) for k in CAPABILITIES)}
            for vm, row in vms.items()
        }
        self.peers = {vm: set() for vm in vms}
        for group in groups.values():
            for vm in group["members"]:
                self.peers[vm].update(set(group["members"]) - {vm})

    def step(self):
        # Charge both scenario expansion and individual search branches to the same budget.
        if self.steps >= self.limit:
            raise _LimitReached
        self.steps += 1

    def baseline(self, placement, free):
        for vm in sorted(placement):
            node = placement[vm]
            if node not in self.eligible[vm]:
                return _blocked("initial-host-ineligible", guest=vm, host=node)
            if any(placement[peer] == node for peer in self.peers[vm]):
                return _blocked("initial-peers-colocated", guest=vm, host=node)
            free[node] = _reserve(free[node], self.demand[vm])
            for resource, n in zip(RESOURCES, free[node]):
                if n < 0:
                    return _blocked("initial-overcommit", host=node, resource=resource)
        return None

    def assignments(self, moving, placement, free):
        """Enumerate simultaneous placements using iterative depth-first backtracking.

        Surviving peers exclude their current hosts. When several peers need restarting,
        each choice must also respect the targets assigned earlier in this same search.
        """
        choices = {}
        for vm in moving:
            peers = {placement[peer] for peer in self.peers[vm] if peer not in moving}
            choices[vm] = sorted((self.eligible[vm] & free.keys()) - peers)
        order = sorted(moving, key=lambda vm: (len(choices[vm]), vm))
        available = free.copy()
        targets = {}
        # Each frame remembers the remaining choices for one guest. A yielded plan
        # owns its snapshot, so a failed follow-up search cannot mutate the next one.
        if not order:
            yield {}, available
            return
        stack = [iter(choices[order[0]])]
        while stack:
            vm = order[len(stack) - 1]
            if vm in targets:
                host = targets.pop(vm)
                available[host] = tuple(n + used for n, used in zip(available[host], self.demand[vm]))
            for host in stack[-1]:
                self.step()
                if any(targets.get(peer) == host for peer in self.peers[vm]):
                    continue
                after = _reserve(available[host], self.demand[vm])
                if min(after) >= 0:
                    targets[vm] = host
                    available[host] = after
                    if len(stack) == len(order):
                        yield targets.copy(), available.copy()
                    else:
                        stack.append(iter(choices[order[len(stack)]]))
                    break
            else:
                stack.pop()

    def group_counts(self, lost=frozenset()):
        return {key: {"survivors": len(set(group["members"]) - lost),
                      "minimumSurvivors": group["minimumSurvivors"],
                      "votes": len(set(group["voters"]) - lost), "quorum": group["quorum"]}
                for key, group in sorted(self.groups.items())}

    def placement_details(self, free):
        if not self.full_report:
            return {}
        return {"groups": self.group_counts(), "remaining": self.totals(free)}

    @staticmethod
    def totals(free):
        return {key: sum(row[i] for row in free.values()) for i, key in enumerate(RESOURCES)}

    def scenario(self, outage, placement, free, *, drain=False):
        self.step()
        affected = _witness(outage)
        remaining = free.copy()
        for host in outage:
            del remaining[host]
        moving = {vm for vm, host in placement.items() if host not in remaining}
        details = {}
        if not drain:
            counts = self.group_counts(moving)
            if self.full_report:
                details["groups"] = counts
            for key, group in counts.items():
                if group["survivors"] < group["minimumSurvivors"]:
                    return _blocked("insufficient-survivors", **affected, group=key) | details
                voters = self.groups[key]["voters"]
                if voters and not quorum_retained(len(voters), group["quorum"], group["votes"]):
                    return _blocked("lost-voter-quorum", **affected, group=key) | details
        for vm in sorted(moving):
            if not self.vms[vm]["canEvacuate" if drain else "canRestart"]:
                return _blocked("cannot-evacuate" if drain else "cannot-restart", **affected, guest=vm) | details

        assignments = self.assignments(moving, placement, remaining)
        if drain:
            return self.drain(affected, placement, assignments)
        for moves, after in assignments:
            if self.full_report:
                details["remaining"] = self.totals(after)
            return {"status": "passed", "restartTargets": moves, **details}
        return _blocked("no-joint-restart", **affected) | details

    def drain(self, affected, placement, assignments):
        first_failure = None
        fallback = None
        for moves, after in assignments:
            # One evacuation must support *every* further loss. Choosing a different
            # evacuation after learning which host failed would give a false pass.
            evacuated = placement | moves
            losses = _loss_report(self.failure_budget)
            pending = _outages(after, self.failure_budget)
            for lost in pending:
                case = self.scenario(lost, evacuated, after)
                _record_loss(losses, lost, case)
                if case["status"] != "passed":
                    if first_failure is None:
                        first_failure = {k: case[k] for k in ("status", "reason", "witness")}
                        if self.full_report:
                            fallback = moves, after, losses, pending
                    break
            else:
                return {"status": "passed", "evacuationTargets": moves, **losses, **self.placement_details(after)}
        if first_failure is None:
            return _blocked("no-joint-evacuation", **affected)
        blocked = _blocked("no-evacuation-retains-protection", **affected, firstFailure=first_failure)
        if fallback:
            # Only finish the first failed assignment once all alternatives are ruled out.
            # These additional diagnostics consume the same bounded search budget.
            moves, after, losses, pending = fallback
            evacuated = placement | moves
            for lost in pending:
                _record_loss(losses, lost, self.scenario(lost, evacuated, after))
            blocked.update(evacuationTargets=moves, **losses, **self.placement_details(after))
        return blocked


def assess_workloads(hosts, vms, groups, *, maintenance=False, search_limit=100000, failure_budget=1,
                     full_report=False):
    """Verify every loss set up to the budget, optionally repeating after each one-host drain.

    Hosts and guests are keyed by identity. Members and voters are lists of guest IDs.
    An ungrouped guest still consumes resources and must be restorable. Invalid inputs
    raise Rejected. Exhausted search cannot establish an infeasible placement. The
    single-loss map is preserved. Larger budgets add a list of simultaneous losses.
    In a full report, count surviving groups before restart and available resources
    after placement. A blocked drain may show a feasible evacuation and its losses
    for diagnosis only. A pass still requires the same evacuation to cover all losses.
    """
    require(type(maintenance) is bool and type(full_report) is bool and valid_id(search_limit),
            "invalid-search-settings")
    require(valid_id(failure_budget), "invalid-failure-budget")
    _validate(hosts, vms, groups)
    search = _Search(hosts, vms, groups, search_limit, failure_budget, full_report)
    placement = {vm: row["host"] for vm, row in vms.items()}
    free = {node: tuple(row[k] for k in RESOURCES) for node, row in hosts.items()}
    result = {"status": "passed", **_loss_report(failure_budget), "drains": {}, "searchLimit": search_limit, "steps": 0}
    failure = search.baseline(placement, free)
    if failure:
        return result | failure
    result.update(search.placement_details(free))
    for phase in (("losses", "drains") if maintenance else ("losses",)):
        drain = phase == "drains"
        for outage in _outages(hosts, 1 if drain else failure_budget):
            try:
                case = search.scenario(outage, placement, free, drain=drain)
            except _LimitReached:
                case = {"status": "inconclusive", "reason": "search-limit", "witness": _witness(outage)}
            if drain:
                result["drains"][outage[0]] = case
            else:
                _record_loss(result, outage, case)
            result["steps"] = search.steps
            if case["status"] != "passed" and result["status"] == "passed":
                result.update(status=case["status"], reason=case["reason"], witness={"phase": phase, **case["witness"]})
            if case["status"] == "inconclusive":
                return result
    return result
