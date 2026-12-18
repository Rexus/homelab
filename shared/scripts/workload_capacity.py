"""Screen a complete VM inventory against net host budgets and placement restrictions.

The caller supplies healthy, independently identified hosts, all resident VM commitments
and their protected groups. Host and VM network/storage lists describe reachability and
requirements respectively. Resource units must agree across the whole selection.
Provider quorum, fencing, disk recovery and the actual move sequence are separate checks.
"""

from proxmox_capacity import name, require, valid_id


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
        require(voters <= members and type(quorum) is int
                and (len(voters) // 2 < quorum <= len(voters) if voters else quorum == 0),
                "invalid-group-quorum")


def _blocked(reason, **witness):
    return {"status": "blocked", "reason": reason, "witness": witness}


def _reserve(free, demand):
    return tuple(n - used for n, used in zip(free, demand))


class _LimitReached(Exception):
    pass


class _Search:
    def __init__(self, hosts, vms, groups, limit):
        self.vms = vms
        self.groups = groups
        self.limit = limit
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

        A valid placement puts at most one peer of each group on the departing host.
        All its peers stay fixed, so target exclusions stay valid throughout this search.
        """
        choices = {}
        for vm in moving:
            peers = {placement[peer] for peer in self.peers[vm]}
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

    def scenario(self, target, placement, free, *, drain=False):
        self.step()
        remaining = free.copy()
        del remaining[target]
        moving = {vm for vm, host in placement.items() if host == target}
        if not drain:
            for key in sorted(self.groups):
                group = self.groups[key]
                if len(set(group["members"]) - moving) < group["minimumSurvivors"]:
                    return _blocked("insufficient-survivors", host=target, group=key)
                if len(set(group["voters"]) - moving) < group["quorum"]:
                    return _blocked("lost-voter-quorum", host=target, group=key)
        for vm in sorted(moving):
            if not self.vms[vm]["canEvacuate" if drain else "canRestart"]:
                return _blocked("cannot-evacuate" if drain else "cannot-restart", host=target, guest=vm)

        first_failure = None
        for moves, after in self.assignments(moving, placement, remaining):
            if not drain:
                return {"status": "passed", "restartTargets": moves}
            # One evacuation must support *every* further loss. Choosing a different
            # evacuation after learning which host failed would give a false pass.
            evacuated = placement | moves
            losses = {}
            for host in sorted(after):
                case = self.scenario(host, evacuated, after)
                if case["status"] != "passed":
                    if first_failure is None:
                        first_failure = case
                    break
                losses[host] = case
            else:
                return {"status": "passed", "evacuationTargets": moves, "losses": losses}
        if first_failure:
            return _blocked("no-evacuation-retains-protection", host=target, firstFailure=first_failure)
        return _blocked("no-joint-evacuation" if drain else "no-joint-restart", host=target)


def assess_workloads(hosts, vms, groups, *, maintenance=False, search_limit=100000):
    """Verify all single losses and optionally every drain with one subsequent loss.

    Hosts and guests are keyed by identity. Members and voters are lists of guest IDs.
    An ungrouped guest still consumes resources and must be restorable. Invalid inputs
    raise Rejected. Exhausted search cannot establish an infeasible placement.
    """
    require(type(maintenance) is bool and valid_id(search_limit), "invalid-search-settings")
    _validate(hosts, vms, groups)
    search = _Search(hosts, vms, groups, search_limit)
    placement = {vm: row["host"] for vm, row in vms.items()}
    free = {node: tuple(row[k] for k in RESOURCES) for node, row in hosts.items()}
    result = {"status": "passed", "losses": {}, "drains": {}, "searchLimit": search_limit, "steps": 0}
    failure = search.baseline(placement, free)
    if failure:
        return result | failure
    for phase in (("losses", "drains") if maintenance else ("losses",)):
        for host in sorted(hosts):
            try:
                case = search.scenario(host, placement, free, drain=phase == "drains")
            except _LimitReached:
                case = {"status": "inconclusive", "reason": "search-limit", "witness": {"host": host}}
            result[phase][host] = case
            result["steps"] = search.steps
            if case["status"] != "passed" and result["status"] == "passed":
                result.update(status=case["status"], reason=case["reason"], witness={"phase": phase, **case["witness"]})
            if case["status"] == "inconclusive":
                return result
    return result
