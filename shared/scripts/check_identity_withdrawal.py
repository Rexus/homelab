#!/usr/bin/env python3
"""Compare independently reviewed identity paths with the newest private owner evidence.

The controller authenticates both records and preserves previous misses. This checker
does not contact providers, validate evidence references or authorize a change.
"""

import argparse
from datetime import datetime, timedelta, timezone
import hashlib
import json
from pathlib import Path
import sys

if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_restoration as recovery


DOMAINS = {"directory", "local", "federation", "issuer", "listener", "elevation", "consumer"}
LOSSES = {"keyLoss", "deviceLoss", "authorityLoss"}
REASONS = LOSSES | {"grantWithdrawal", "departure"}


def name(value):
    return isinstance(value, str) and bool(value.strip()) and value == value.strip()


def count(value):
    return type(value) is int and value >= 0


def require(condition):
    if not condition:
        raise ValueError("invalid withdrawal record")


def record(value):
    return value if isinstance(value, dict) else {}


def verdict(results):
    return "missed" if "missed" in results else ("met" if results and all(
        result == "met" for result in results) else "open")


def current(when, start, now, max_age):
    return bool(when and start <= when <= now and now - when <= timedelta(seconds=max_age))


def check_scope(plan, now):
    require(isinstance(plan, dict) and plan.get("approved") is True)
    require(all(name(plan.get(key)) for key in ("case", "subject", "permission", "inventoryRef")))
    require(plan["reason"] in REASONS and count(plan["maxAgeSeconds"]))
    start = recovery._instant(plan["decisionAt"])
    require(start and start <= now)
    domains = set()
    require(isinstance(plan["paths"], dict) and plan["paths"])
    for path, window in plan["paths"].items():
        require(name(path) and isinstance(window, dict) and window.get("approved") is True)
        require(window["domain"] in DOMAINS and count(window["limitSeconds"]))
        domains.add(window["domain"])
        require(all(name(window.get(key)) for key in ("owner", "revision", "authority")))
        require(type(window["priorMiss"]) is bool)
        for key in ("credentials", "sessions"):
            ids = window[key]
            require(isinstance(ids, list) and all(map(name, ids)) and len(set(ids)) == len(ids))
    exclusions = plan["excluded"]
    if plan["reason"] == "keyLoss":
        require(any(window["credentials"] for window in plan["paths"].values()))
    require(isinstance(exclusions, dict) and set(exclusions) == DOMAINS - domains)
    require(all(name(entry) for entry in exclusions.values()))
    return start


def assess_path(window, finding, start, now, age):
    """HL-IDENTITY-PATH-VERDICT. A missing observation cannot prove continued use."""
    limit = window["limitSeconds"]
    deadline = start + timedelta(seconds=limit)
    result = {"closed": False, "verdict": "missed" if window["priorMiss"] else "open",
              "deadline": deadline.isoformat(), "escalate": True}
    row = record(finding)
    if not (all(row.get(key) == window[key] for key in ("owner", "revision", "authority"))
            and name(row.get("evidenceRef"))):
        return result
    if row.get("priorMiss") is True:
        result["verdict"] = "missed"
    elif row.get("priorMiss", False) is not False:
        return result
    observed = recovery._instant(row.get("observedAt"))
    if not (observed and start <= observed <= now):
        return result
    fresh = current(observed, start, now, age)
    if row.get("stillOutstanding") is True:
        if observed > deadline:
            result["verdict"] = "missed"
        return result
    if row.get("stillOutstanding") is not False:
        return result
    if row.get("grantRemoved") is not True or row.get("freshDenied") is not True:
        return result
    for inventory, effect in (("credentials", "credentialsDenied"), ("sessions", "sessionsClosed")):
        values = row.get(effect)
        if not (isinstance(values, dict) and set(values) == set(window[inventory])
                and all(v is True for v in values.values())):
            return result
    confirmed = recovery._instant(row.get("verifiedAt"))
    if not (confirmed and start <= confirmed <= observed):
        return result
    result.update(closed=fresh, verifiedAt=confirmed.isoformat())
    if confirmed > deadline:
        result["verdict"] = "missed"
    elif fresh and result["verdict"] != "missed":
        result["verdict"] = "met"
    result["escalate"] = result["verdict"] != "met"
    return result


def assess_loss(service_id, plan, incident, reason, closed_at, now, age):
    """The recovery clock may start before authorization to withdraw a credential."""
    if not (name(service_id) and recovery.plan_ready(plan) and plan["affectedService"] == service_id
            and plan["scenario"] == reason
            and name(plan.get("startEventIdentity")) and recovery._instant(plan.get("startedAt"))):
        return {"serviceVerdict": "open", "protectionVerdict": "open", "verdict": "open"}
    row = record(incident)
    if any(row.get(k) != plan[k] for k in ("startEventIdentity", "startedAt")):
        row = {}
    observed = recovery._instant(row.get("observedAt"))
    start = recovery._instant(plan["startedAt"])
    fresh = current(observed, start, now, age)
    checks = record(row.get("checks"))
    ready = fresh and checks.get("independentlyAuthorized") is True
    if reason == "authorityLoss":
        ready = ready and all(checks.get(k) is True for k in (
            "federationUnavailable", "originalAuthority", "independentCredential",
            "directAccess", "normalEndpointAccess", "federationRestored"))
        protected = checks.get("protectionRestored") is True
    else:
        ready = ready and checks.get("replacementVerified") is True
        protected = (checks.get("currentSpareSeparatelyEnrolled") is True
                     and checks.get("spareIndependentlyHeld") is True)
    service_row = record(row.get("service"))
    service = recovery._instant(service_row.get("verifiedAt"))
    protection = recovery._instant(record(row.get("protection")).get("verifiedAt"))
    protected = bool(ready and protected and checks.get("oldAccessDenied") is True
                     and closed_at and protection and service
                     and start <= service <= protection and protection >= closed_at
                     and (service > start or service_row.get("continuous") is True)
                     and recovery.milestone_matches(plan, row, "service")
                     and service_row.get("verified") is True and service_row.get("stillOutstanding") is False)
    return recovery.assess_restoration(plan, row, service_qualified=ready,
                                       protection_qualified=protected, now=now)


def assess(plan_bytes, evidence, *, now=None):
    now = now or datetime.now(timezone.utc)
    plan = recovery.parse_json(plan_bytes)
    start = check_scope(plan, now)
    digest = hashlib.sha256(plan_bytes).hexdigest()
    valid = (isinstance(evidence, dict) and evidence.get("planSha256") == digest
             and all(evidence.get(k) == plan[k] for k in ("case", "subject", "permission")))
    evidence = evidence if valid else {}
    age = plan["maxAgeSeconds"]
    rows = record(evidence.get("paths"))
    paths = {key: assess_path(window, rows.get(key), start, now, age)
             for key, window in plan["paths"].items()}
    reason = plan["reason"]
    controls = record(evidence.get("controls"))
    control_time = recovery._instant(controls.get("observedAt"))
    covered = bool(set(paths) == set(rows) and controls.get("unrelatedAccessVerified") is True
                   and name(controls.get("evidenceRef"))
                   and current(control_time, start, now, age)
                   and all(control_time >= recovery._instant(path["verifiedAt"])
                           for path in paths.values() if path["closed"]))
    if reason == "grantWithdrawal":
        covered &= (controls.get("selectedAccessPreserved") is True
                    and controls.get("allPersonalAccessRemoved") is False)
    if reason == "departure":
        covered &= (controls.get("allPersonalAccessRemoved") is True
                    and controls.get("selectedAccessPreserved") is False)
    closed = covered and all(path["closed"] for path in paths.values())
    closed_at = max(recovery._instant(path["verifiedAt"]) for path in paths.values()) if closed else None
    withdrawal = verdict([path["verdict"] for path in paths.values()] + ["met" if closed else "open"])
    # A missing recovery plan blocks acceptance without hiding a proven withdrawal miss.
    plans = record(plan.get("restorations"))
    incidents = record(evidence.get("restorations"))
    losses = {key: assess_loss(key, policy, incidents.get(key), reason, closed_at, now, age)
              for key, policy in plans.items()}
    complete = bool(isinstance(plan.get("restorations"), dict)
                    and (plans or reason not in LOSSES)
                    and isinstance(evidence.get("restorations"), dict) and set(losses) == set(incidents))
    outcome = verdict([withdrawal, "met" if complete else "open"] + [r["verdict"] for r in losses.values()])
    return {"planSha256": digest, "caseMatched": valid, "coverageVerified": covered,
            "withdrawalVerdict": withdrawal, "observedClosed": closed,
            "paths": paths, "restorations": losses, "verdict": outcome, "escalate": outcome != "met"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    args = parser.parse_args()
    try:
        report = assess(args.plan.read_bytes(), recovery.read_json(args.evidence))
    except (OSError, ValueError, TypeError, KeyError, OverflowError):
        report = {"verdict": "open", "escalate": True, "reason": "missing-or-invalid-record"}
    print(json.dumps(report, sort_keys=True))
    return int(report["verdict"] != "met")


if __name__ == "__main__":
    raise SystemExit(main())
