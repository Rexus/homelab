"""Explore independent redundant VM pairs and every single-host loss offline.

Each VM costs one slot. Surviving VMs stay put. Restart targets assume the original
guest can use all of its resources on any eligible host after safe fencing. This is a
placement feasibility check, with no scheduler, service health or site evidence.
Maintenance first evacuates one healthy host, then checks each further loss while
that host is unavailable. The scenarios are independent, with full recovery between them.
"""

import argparse
from collections import Counter, deque
from itertools import product
import json
from math import comb
from pathlib import Path

from capacity_projection import checked_host_population
from check_control_plan import HERE, checked_selection, current_model_sources, read_json
from proxmox_capacity import Rejected, host_slots, name, require, unique_fields, valid_id

MAX_EVACUATION_ASSIGNMENTS = 1024


def selected_hosts(path, *, maintenance=False):
    """Use the current published runtime-to-server bijection as the failure domains."""
    manifest = json.loads(path.read_bytes(), object_pairs_hook=unique_fields)
    require("configurationAssessment" in manifest, "expected-publication-manifest")
    selection = checked_selection(manifest, current_model_sources(), read_json(HERE / "toolchain.lock.json"))
    count, _ = checked_host_population(selection)
    placement = selection["placementConsistency"]
    if maintenance:
        sizes = placement["collectionSizes"]
        count, = selection["selectedParameters"]["maintenance.hostCount"]
        require(selection["nativeOutcomes"].get("maintenanceHostPopulation") is True
                and valid_id(count) and count == sizes["maintenancePhysical"] == sizes["maintenanceRuntime"],
                "unchecked-maintenance-population")
        mapping = placement["maintenanceRuntimePhysicalHosts"]
    else:
        mapping = placement["runtimePhysicalHosts"]
    hosts = [{"nodeName": runtime.rsplit("::", 1)[-1], "physicalHostId": server.rsplit("::", 1)[-1]}
             for runtime, server in sorted(mapping.items())]
    return host_slots({"hosts": hosts}, count)


def balanced_pairs(hosts, count):
    """Rotate a round-robin draw so every host combination occurs once before reuse."""
    size = len(hosts)
    require(size >= 2 and valid_id(count), "need-two-hosts-and-at-least-one-pair")
    result = {}
    while len(result) < count:
        ring = deque(hosts[1:])
        for _ in range(size // 2 if size % 2 else size - 1):
            # Hold one host fixed and alternate ends of the rotating ring. Even
            # populations use one matching. Odd populations go around twice,
            # alternating edges of the cycle so each host is used twice.
            order = [hosts[0]]
            draw = ring.copy()
            while draw:
                order.append(draw.popleft())
                if draw:
                    order.append(draw.pop())
            for i in range(0, 2 * size if size % 2 else size, 2):
                result[f"pair-{len(result) + 1}"] = (order[i % size], order[(i + 1) % size])
                if len(result) == count:
                    return result
            ring.rotate(-1)


def restart_targets(missing, candidates, spare):
    """Match all displaced members at once. A failed search leaves no partial plan."""
    assigned = {host: [] for host in spare}
    targets = {}
    for pair in missing:
        # Find a free slot, allowing earlier proposals to move for a restricted peer.
        pending = deque([pair])
        via = {}
        free = None
        while pending and free is None:
            current = pending.popleft()
            for host in candidates[current]:
                if host in via:
                    continue
                via[host] = current
                if len(assigned[host]) < spare[host]:
                    free = host
                    break
                pending.extend(assigned[host])
        if free is None:
            return None
        while free is not None:
            current = via[free]
            old = targets.get(current)
            if old is not None:
                assigned[old].remove(current)
            assigned[free].append(current)
            targets[current] = free
            free = old
    return targets


def assess(pairs, capacities, eligible=None, *, maintenance=False, unavailable=()):
    """Check a proposed layout. Eligibility applies to both members of each pair."""
    require(maintenance or not unavailable, "unavailability-requires-maintenance-scenario")
    require(pairs and len(capacities) >= 2 and all(valid_id(n) for n in capacities.values()),
            "missing-pairs-or-invalid-slots")
    require(all(name(h) for h in capacities) and len({h.casefold() for h in capacities}) == len(capacities),
            "invalid-host-identities")
    if eligible is None:
        eligible = dict.fromkeys(pairs, capacities.keys())
    require(eligible.keys() == pairs.keys(), "incomplete-pair-eligibility")
    load = dict.fromkeys(capacities, 0)
    candidates = {}
    for group, members in pairs.items():
        require(isinstance(members, (list, tuple)) and len(members) == 2 and members[0] != members[1],
                "pair-needs-two-distinct-hosts")
        allowed = set(eligible[group])
        require(set(members) <= allowed <= capacities.keys(), "unknown-or-ineligible-host")
        for host in members:
            load[host] += 1
        # Either loss excludes both original hosts, one lost and one still running the peer.
        candidates[group] = sorted(allowed.difference(members))
    spare = {host: capacities[host] - used for host, used in load.items()}
    require(min(spare.values()) >= 0, "initial-placement-exceeds-capacity")
    frequency = Counter(frozenset(members) for members in pairs.values())
    least = min(frequency.values()) if len(frequency) == comb(len(load), 2) else 0
    losses = {}
    for lost in capacities:
        survivors = {group: sum(host != lost for host in members) for group, members in pairs.items()}
        missing = [group for group, n in survivors.items() if n == 1]
        losses[lost] = {"survivors": survivors, "restartTargets": restart_targets(missing, candidates, spare)}
    result = {
        "pairs": pairs, "load": load, "slots": capacities, "losses": losses,
        "balanced": max(load.values()) - min(load.values()) <= 1 and max(frequency.values()) - least <= 1,
        "survivesEveryLoss": all(min(case["survivors"].values()) >= 1 for case in losses.values()),
        "canRestoreEveryPair": all(case["restartTargets"] is not None for case in losses.values()),
    }
    if maintenance:
        result["maintenance"] = _assess_maintenance(result, eligible, unavailable)
    return result


def _assess_maintenance(layout, eligible, unavailable):
    """Screen a healthy pool and every independent planned drain before taking a host out."""
    hosts = layout["slots"].keys()
    unavailable = set(unavailable)
    require(unavailable <= hosts, "unknown-unavailable-host")
    healthy = len(hosts - unavailable)
    result = {"healthyHosts": healthy, "unavailable": sorted(unavailable), "canMaintainHA": False, "drains": {}}
    if unavailable:
        result["reason"] = "pre-existing-unavailability"
    elif healthy - 1 < 3:
        result["reason"] = "fewer-than-three-hosts-after-drain"
    else:
        drains = result["drains"]
        for host in hosts:
            drains[host] = _assess_drain(layout, eligible, host)
        result["canMaintainHA"] = all("reason" not in case for case in drains.values())
    return result


def _assess_drain(layout, eligible, drained):
    """Try the ordinary loss matching first. Keep peers fixed throughout the drain."""
    targets = layout["losses"][drained]["restartTargets"]
    slots = {h: n for h, n in layout["slots"].items() if h != drained}
    result = {"remainingHosts": len(slots), "evacuationTargets": targets}
    if targets is None:
        return {**result, "reason": "cannot-evacuate-together"}
    allowed = {group: set(hosts) - {drained} for group, hosts in eligible.items()}
    pairs = layout["pairs"]

    def blocked_losses(moves):
        placement = {group: tuple(moves[group] if h == drained else h for h in members)
                     for group, members in pairs.items()}
        losses = assess(placement, slots, allowed)["losses"]
        return [host for host, case in losses.items()
                if min(case["survivors"].values()) < 1 or case["restartTargets"] is None]

    result["blockedLosses"] = blocked_losses(targets)
    if not result["blockedLosses"]:
        return result

    # No choice of drain targets can compensate for insufficient total slots after
    # the largest loss or for a group with fewer than three eligible hosts left.
    result["reason"] = "cannot-restore-after-further-loss"
    if sum(slots.values()) - max(slots.values()) < 2 * len(pairs) or any(len(h) < 3 for h in allowed.values()):
        return result

    # A feasible evacuation can consume the only restart slot for a restricted peer.
    # Check alternatives, explicitly leaving large inconclusive searches unqualified.
    spare = {h: slots[h] - layout["load"][h] for h in slots}
    choices = [sorted(h for h in allowed[g].difference(pairs[g]) if spare[h]) for g in targets]
    for attempt, assignment in enumerate(product(*choices)):
        if attempt >= MAX_EVACUATION_ASSIGNMENTS:
            return {**result, "reason": "evacuation-search-limit"}
        if any(n > spare[h] for h, n in Counter(assignment).items()):
            continue
        moves = dict(zip(targets, assignment))
        if moves != targets and not blocked_losses(moves):
            return {"remainingHosts": len(slots), "evacuationTargets": moves, "blockedLosses": []}
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--selection", type=Path, help="Current native publication manifest")
    source.add_argument("--hosts", type=int, help="Number of independent synthetic hosts")
    parser.add_argument("--pairs", type=int, required=True)
    parser.add_argument("--slots-per-host", type=int, required=True, help="Assumed total equal VM slots on each host")
    parser.add_argument("--maintenance", action="store_true",
                        help="Check all one-host drains and each subsequent loss on the remaining hosts")
    parser.add_argument("--unavailable", action="append", default=[], metavar="HOST",
                        help="Simulate an existing unavailable host before maintenance (repeatable)")
    args = parser.parse_args(argv)
    result = {"scope": "synthetic-pair-placement", "status": "failed"}
    try:
        hosts = (selected_hosts(args.selection, maintenance=args.maintenance) if args.selection
                 else [f"host-{i + 1}" for i in range(args.hosts)])
        result.update(assess(balanced_pairs(hosts, args.pairs), dict.fromkeys(hosts, args.slots_per_host),
                             maintenance=args.maintenance, unavailable=args.unavailable))
        if (result["balanced"] and result["survivesEveryLoss"] and result["canRestoreEveryPair"]
                and (not args.maintenance or result["maintenance"]["canMaintainHA"])):
            result["status"] = "passed"
    except Rejected as error:
        result["reason"] = str(error)
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        result["reason"] = "missing-invalid-or-unreadable-input"
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "passed")


if __name__ == "__main__":
    raise SystemExit(main())
