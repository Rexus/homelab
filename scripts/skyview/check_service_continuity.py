"""Reconcile private per-path findings for a selected lower-tier service population offline."""
import argparse
from datetime import datetime, timezone
from graphlib import CycleError, TopologicalSorter
from hashlib import sha256
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "shared/scripts"))
from check_operations import digest
from check_restoration import assess_restoration, parse_json, plan_ready
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, valid_id

PHASES = ("use", "startup", "change", "recovery")
MANIFEST = ROOT / "architecture/generated/manifest.json"


def dependencies(values):
    require(isinstance(values, list) and all(name(v) for v in values)
            and len(set(values)) == len(values), "ambiguous-prerequisites")
    return set(values)


def prerequisite_graph(review):
    """Expand mandatory prerequisites per path, including cross-phase prerequisites."""
    tiers, services, paths = (review[k] for k in ("tiers", "services", "paths"))
    require(all(isinstance(x, dict) and x for x in (tiers, services, paths)), "incomplete-population")
    require(all(name(k) and "/" not in k and type(t) is int and t in (0, 1, 2)
                for k, t in tiers.items()), "invalid-tier")
    for service, plan in services.items():
        require(tiers[service] in (0, 1) and plan_ready(plan) and plan["affectedService"] == service
                and name(plan["startEventIdentity"]),
                "unbound-service-or-plan")
    require(len({plan["scenario"] for plan in services.values()}) == 1, "mixed-scenarios")
    pending = [f"{s}/{phase}" for s in services for phase in PHASES]
    graph = {}
    while pending:
        key = pending.pop()
        if key in graph:
            continue
        subject, phase = key.split("/")
        require(phase in PHASES and key in paths and name(paths[key]["probe"]), "missing-path")
        graph[key] = dependencies(paths[key]["requires"])
        for target in graph[key]:
            provider, _ = target.split("/")
            require(tiers[provider] <= tiers[subject], "higher-tier-prerequisite")
            pending.append(target)
    require(graph.keys() == paths.keys() and set(tiers) == {p.split("/")[0] for p in graph},
            "unreachable-review-input")
    try:
        # Edges mean "must already be available", not ordinary bidirectional traffic.
        return tuple(TopologicalSorter(graph).static_order())
    except CycleError:
        raise Rejected("circular-prerequisite") from None


def verify_recovery(plan, incident, approved, end):
    started = timestamp(incident["startedAt"])
    require(plan["startEventIdentity"] == incident["startEventIdentity"]
            and approved <= started <= timestamp(incident["observedAt"]) <= end,
            "wrong-incident-window")
    # Match the two independent probe findings before asking the existing SLA evaluator
    # to compare their times. A milestone declaring itself verified is insufficient.
    def matched(kind):
        finding = incident["findings"][kind]
        row = incident[kind]
        return (finding["outcome"] == "passed" and digest(finding["evidenceSHA256"])
                and finding["evidenceSHA256"] == row["evidenceRef"]
                and all(finding[k] == row[k] for k in
                        ("affectedService", "probe", "startEventIdentity", "slaRevision", "verifiedAt")))

    require(incident["service"]["evidenceRef"] != incident["protection"]["evidenceRef"],
            "reused-milestone-finding")
    result = assess_restoration(plan, incident, service_qualified=matched("service"),
                                protection_qualified=matched("protection"), now=end)
    require(result["verdict"] == "met", "restoration-" + result["verdict"])
    return started


def evaluate(review_path, observations_path):
    files = (review_path, observations_path, MANIFEST)
    raw, observed, manifest = inputs = tuple(p.read_bytes() for p in files)
    review, data = parse_json(raw), parse_json(observed)
    require(review["approved"] is True and data["stillCurrent"] is True
            and review["manifestSHA256"] == sha256(manifest.replace(b"\r\n", b"\n")).hexdigest()
            and data["reviewSHA256"] == sha256(raw).hexdigest()
            and all(name(review[k]) and review[k] == data[k] for k in ("attempt", "iacRevision"))
            and valid_id(review["maxAgeSeconds"]), "unbound-review")
    approved, end = timestamp(review["approvedAt"]), timestamp(data["observedAt"])
    now = datetime.now(timezone.utc)
    check_freshness(data, approved, review["maxAgeSeconds"], as_of=now)
    order = prerequisite_graph(review)
    require(data["paths"].keys() == review["paths"].keys()
            and data["incidents"].keys() == review["services"].keys(), "different-population")
    for key in order:
        expected, actual = review["paths"][key], data["paths"][key]
        check_freshness(actual, approved, review["maxAgeSeconds"], as_of=now)
        require(timestamp(actual["observedAt"]) <= end and actual["outcome"] == "passed"
                and actual["path"] == key and actual["attempt"] == review["attempt"]
                and type(actual["tier"]) is int and actual["tier"] == review["tiers"][key.split("/")[0]]
                and actual["probe"] == expected["probe"] and digest(actual["evidenceSHA256"])
                and dependencies(actual["requires"]) == set(expected["requires"]), "unconfirmed-path")
    events = {}
    for service, plan in review["services"].items():
        incident = data["incidents"][service]
        check_freshness(incident, approved, review["maxAgeSeconds"], as_of=now)
        started = verify_recovery(plan, incident, approved, end)
        origin = (incident["startEvent"], started)
        require(events.setdefault(plan["startEventIdentity"], origin) == origin, "conflicting-event-origin")
        require(timestamp(data["paths"][f"{service}/recovery"]["observedAt"]) >= started,
                "recovery-before-incident")
    require(inputs == tuple(p.read_bytes() for p in files), "changed-input")
    return dict(status="matched", servicesChecked=len(review["services"]), pathsChecked=len(order),
                reviewSHA256=data["reviewSHA256"], observationsSHA256=sha256(observed).hexdigest(),
                siteAcceptance="unassessed", ownerValidation="unassessed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path, required=True)
    parser.add_argument("--observations", type=Path, required=True)
    args = parser.parse_args()
    try:
        result = evaluate(args.review, args.observations)
    except Rejected as error:
        result = {"status": "withheld", "reason": str(error)}
    except (OSError, KeyError, TypeError, AttributeError, ValueError, OverflowError, RecursionError):
        result = {"status": "withheld", "reason": "missing-or-invalid-record"}
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "matched")


if __name__ == "__main__":
    sys.exit(main())
