#!/usr/bin/env python3
"""Screen a private failure plan and its two SLA milestones without contacting a provider.

The CLI can check readiness and identify misses. Only the integrated caller can qualify
the service and capacity readbacks needed for a positive result. Retain the first
confirmed times, evidence references and any prior misses in the incident record.
"""

import argparse
from datetime import datetime, timedelta, timezone
import json
import math
from pathlib import Path
import re


def _unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate JSON field")
        result[key] = value
    return result


def _finite(value):
    number = float(value)
    if not math.isfinite(number):
        raise ValueError("nonfinite JSON value")
    return number


def read_json(path):
    """Reject ambiguous inputs before interpreting approval or evidence."""
    return parse_json(Path(path).read_bytes())


def parse_json(raw):
    try:
        return json.loads(raw, object_pairs_hook=_unique_object,
                          parse_constant=_finite, parse_float=_finite)
    except RecursionError:
        raise ValueError("excessive JSON nesting") from None


def _name(value):
    return isinstance(value, str) and bool(value) and value == value.strip()


def _approved_scope(plan):
    return (isinstance(plan, dict) and plan.get("approvedPlanAndSla") is True
            and all(_name(plan.get(k)) for k in ("scenario", "affectedService", "responsibleOwner", "procedure"))
            and isinstance(plan.get("sla"), dict)
            and all(_name(plan["sla"].get(k)) for k in ("revision", "startEvent")))


def _target(plan, milestone):
    deadline = plan["sla"].get(milestone + "DeadlineSeconds")
    return type(deadline) is int and deadline >= 0 and _name(plan.get(milestone + "Probe"))


def plan_ready(plan):
    """HL-SLA-PLAN-READY requires both targets before accepting the selected coverage."""
    return _approved_scope(plan) and _target(plan, "service") and _target(plan, "protection")


def _instant(value):
    # Reject missing offsets, normalized invalid offsets and silently truncated precision.
    if not isinstance(value, str) or not re.fullmatch(
            r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)",
            value, re.ASCII):
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def _late(start, end, deadline):
    # Never round a late result down to the inclusive deadline.
    return (end - start) // timedelta(microseconds=1) > deadline * 1_000_000


def milestone_matches(plan, incident, kind):
    """Match one probe to the approved plan and selected event before using its evidence."""
    row = incident.get(kind)
    return (_target(plan, kind) and isinstance(row, dict) and _name(row.get("evidenceRef"))
            and _name(incident.get("startEventIdentity"))
            and row.get("startEventIdentity") == incident["startEventIdentity"]
            and row.get("affectedService") == plan["affectedService"]
            and row.get("slaRevision") == plan["sla"]["revision"]
            and row.get("probe") == plan[kind + "Probe"])


def _milestone(plan, incident, kind, start, observed, qualified):
    """HL-SLA-MILESTONE-VERDICT after checking the native evidence scope."""
    if not milestone_matches(plan, incident, kind):
        return "open"

    row = incident[kind]
    if row.get("priorMiss") is True:
        return "missed"
    if observed is None:
        return "open"
    deadline = plan["sla"][kind + "DeadlineSeconds"]
    verified, outstanding = row.get("verified"), row.get("stillOutstanding")
    if verified is False and outstanding is True and row.get("verifiedAt") is None:
        return "missed" if _late(start, observed, deadline) else "open"
    if verified is not True or outstanding is not False:
        return "open"
    completed = _instant(row.get("verifiedAt"))
    if completed is None or not start <= completed <= observed:
        return "open"
    if _late(start, completed, deadline):
        return "missed"
    if kind == "service" and completed == start and row.get("continuous") is not True:
        return "open"
    return "met" if qualified is True and row.get("priorMiss") is False else "open"


def assess_restoration(plan, incident, *, service_qualified=False, protection_qualified=False, now=None):
    """Assess one service and failure. Qualification comes from independent checks.

    A missing result cannot hide a known miss on the other milestone. No input here
    authorizes a repair, changes a claim or certifies the underlying probes.
    """
    service = protection = "open"
    if (_approved_scope(plan) and isinstance(incident, dict) and _name(incident.get("startEventIdentity"))
            and incident.get("scenario") == plan["scenario"]
            and incident.get("affectedService") == plan["affectedService"]
            and incident.get("startEvent") == plan["sla"]["startEvent"]):
        if now is None:
            now = datetime.now(timezone.utc)
        start = _instant(incident.get("startedAt"))
        observed = _instant(incident.get("observedAt"))
        if not (isinstance(now, datetime) and now.utcoffset() is not None
                and start and observed and start <= observed <= now):
            observed = None
        service = _milestone(plan, incident, "service", start, observed, service_qualified)
        protection = _milestone(plan, incident, "protection", start, observed, protection_qualified)

    verdict = "open"
    if "missed" in (service, protection):
        verdict = "missed"
    elif service == protection == "met":
        verdict = "met"
    return {"serviceVerdict": service, "protectionVerdict": protection, "verdict": verdict}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", type=Path, required=True, help="Approved restoration plan and SLA")
    parser.add_argument("--incident", type=Path, help="Screen a single service record for misses")
    args = parser.parse_args(argv)
    try:
        plan = read_json(args.plan)
        report = {"planReady": plan_ready(plan)}
        if args.incident:
            report.update(assess_restoration(plan, read_json(args.incident)))
    except (OSError, ValueError):
        report = {"reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps(report, sort_keys=True))
    if args.incident:
        return int(report.get("verdict") != "met")
    return int(report.get("planReady") is not True)


if __name__ == "__main__":
    raise SystemExit(main())
