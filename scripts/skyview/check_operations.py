"""Reconcile one private commissioning or operations exercise. No network or provider writes."""

import argparse
from datetime import datetime, timedelta, timezone
from hashlib import file_digest, sha256
import json
from pathlib import Path
import re
import runpy
import sys

SHARED = Path(__file__).resolve().parents[2] / "shared/scripts"
sys.path.insert(0, str(SHARED))
from check_restoration import parse_json
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, valid_id


def fingerprint(data):
    return sha256(data).hexdigest()


def digest(value):
    return name(value) and bool(re.fullmatch("[0-9a-f]{64}", value))


def unchanged(path, expected):
    with path.open("rb") as stream:
        return file_digest(stream, "sha256").hexdigest() == expected


def confirmed(row, *fields):
    return all(row.get(field) is True for field in fields)


def workflow_id(value):
    require(valid_id(value) or name(value), "missing-workflow")
    return str(value)


def reconcile_markers(plan, observed, markers, received, restored):
    """Match the same generated run to the selected source, original export and isolated restore."""
    drill = runpy.run_path(str(SHARED / "log-evidence.py"))
    records, _, manifests = drill["read_records"]([markers])
    require(name(plan["markerRun"]) and records and all(
        run == plan["markerRun"] and source == plan["source"] for run, source, _ in records
    ) and manifests[0]["sha256"] == plan["markersSHA256"], "wrong-marker-batch")
    require(not received.samefile(restored), "restore-reuses-original")
    results = {}
    for key, path in (("received", received), ("restored", restored)):
        report, status = drill["verify"](argparse.Namespace(expected=[markers], observed=[path], message_field=None))
        require(status == 0 and report["expected_files"] == manifests
                and report["observed_files"][0]["sha256"] == observed[key + "SHA256"], key + "-mismatch")
        results[key] = {"unique": report["observed_unique"],
                        "duplicates": sum(row["extra_copies"] for row in report["duplicates"])}
    return results


def logging(plan, observed, files):
    # The native OpenXPKI workflow receipt is a request identity, never an audit receipt.
    raw = files["workflow"].read_bytes()
    receipt = parse_json(raw)
    review = observed["review"]
    workflow = workflow_id(receipt["workflow_id"])
    require(digest(plan["requestSHA256"]) and plan["requestSHA256"] == receipt["request_sha256"]
            and plan["generation"] == observed["generation"] and name(plan["generation"])
            and observed["workflowSHA256"] == fingerprint(raw)
            and workflow == workflow_id(review["workflowId"])
            and name(review["approver"]) and name(plan["requester"])
            and review["approver"] != plan["requester"] and confirmed(review, "approved", "authorityVerified"),
            "unmatched-issuer-review")
    prior = plan["prior"]
    if prior is not None:
        require(name(prior["generation"]) and prior["generation"] != plan["generation"]
                and workflow_id(prior["workflowId"]) != workflow, "reused-renewal")
    require(type(plan["auditRequired"]) is bool, "classification-unknown")
    require(not plan["auditRequired"], "independent-control-receipt-required")
    leaf = observed["issuedLeafSHA256"]
    require(observed["state"] == "SUCCESS" and digest(leaf)
            and leaf == observed["installedLeafSHA256"] == observed["observedLeafSHA256"]
            and observed["authenticatedStream"] == plan["source"]
            and name(plan["receiver"]) and observed["receiver"] == plan["receiver"]
            and confirmed(observed, "durableIssuerState", "earlyEvidenceRetained", "installationPermitted",
                          "peerAndScopeVerified", "originalRetained", "isolatedRestore"),
            "unconfirmed-producer")
    findings = reconcile_markers(plan, observed, files["markers"], files["received"], files["restored"])
    for key in ("workflow", "markers", "received", "restored"):
        expected = plan if key == "markers" else observed
        require(unchanged(files[key], expected[key + "SHA256"]), "changed-input")
    return findings


def response(plan, observed, detected, end):
    """Require the named recipient and one incident through delivery, acknowledgment and recovery."""
    require(name(plan["recipient"]) and observed["recipient"] == plan["recipient"]
            and observed["incident"] == plan["incident"] and name(plan["incident"])
            and observed["priorMiss"] is False, "wrong-recipient-incident-or-prior-miss")
    delivered, acknowledged, restored = (timestamp(observed[k]) for k in
                                         ("deliveredAt", "acknowledgedAt", "recoveredAt"))
    require(detected <= delivered <= acknowledged <= restored <= end, "unconfirmed-response-order")
    require(valid_id(plan["deadlineSeconds"]) and restored - detected <= timedelta(seconds=plan["deadlineSeconds"]),
            "late-recovery")
    return restored


def independent(plan, observed, start, end):
    """Evaluate one agreed window. A lost heartbeat cannot diagnose a failed producer."""
    detected = timestamp(observed["detectedAt"])
    require(start <= detected <= end and confirmed(observed, "tierOneUnavailable", "ssoUnavailable",
            "independentRoute", "clocksVerified", "workingTargetCheck"), "unqualified-independent-path")
    def overdue(watch):
        latest = timestamp(observed[watch + "LastAt"])
        window = plan[watch + "WindowSeconds"]
        require(start <= latest <= detected and valid_id(window), "invalid-progress-baseline")
        return detected - latest > timedelta(seconds=window)

    require(name(plan["detector"]) and observed["detector"] == plan["detector"]
            and plan["detector"] != plan["source"], "wrong-detector")
    # Once the heartbeat is overdue, source progress may be unavailable.
    # Never use that missing observation as evidence of a source failure.
    fault = "detector" if overdue("detector") else "source"
    require((fault == "detector" or overdue("source")) and plan["fault"] == observed["notice"] == fault,
            "unjustified-notice")
    restored = response(plan, observed, detected, end)
    require(detected < timestamp(observed["progressResumedAt"]) <= restored, "missing-renewed-progress")
    return {"notice": fault}


def workload(plan, observed, start, end):
    require(type(plan["notify"]) is bool and name(plan["signal"]) and name(plan["scope"])
            and observed["scope"] == plan["scope"] and plan["signal"] == observed["signal"]
            and confirmed(observed, "scopedQuery", "crossScopeDenied", "replayVerified"),
            "unconfirmed-workload-visibility")
    if plan["notify"]:
        detected = timestamp(observed["detectedAt"])
        require(start <= detected <= end, "outside-exercise")
        response(plan, observed, detected, end)
    return {"notification": "checked" if plan["notify"] else "unassessed"}


def evaluate(plan_path, observation_path, files):
    raw = plan_path.read_bytes()
    evidence = observation_path.read_bytes()
    plan, observed = parse_json(raw), parse_json(evidence)
    require(name(plan["attempt"]) and name(plan["owner"]) and name(plan["source"])
            and plan["approved"] is True and valid_id(plan["maxAgeSeconds"])
            and observed["planSHA256"] == fingerprint(raw) and observed["source"] == plan["source"]
            and digest(observed["evidenceSHA256"]), "unbound-observation")
    start = timestamp(plan["startedAt"])
    end = timestamp(observed["observedAt"])
    kind = plan["kind"]
    if kind == "logging":
        findings = logging(plan, observed, files)
    else:
        require(not files and kind in ("independent", "workload"), "wrong-assessment-scope")
        findings = (independent if kind == "independent" else workload)(plan, observed, start, end)
    check_freshness(observed, start, plan["maxAgeSeconds"], as_of=datetime.now(timezone.utc))
    require(raw == plan_path.read_bytes() and evidence == observation_path.read_bytes(), "changed-input")
    return {"status": "matched", "kind": kind, "planSHA256": fingerprint(raw),
            "observationSHA256": fingerprint(evidence), "findings": findings,
            "controlWriteAcceptance": "unassessed", "siteAcceptance": "unassessed"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", type=Path, required=True)
    parser.add_argument("--observation", type=Path, required=True)
    for field in ("workflow", "markers", "received", "restored"):
        parser.add_argument("--" + field, type=Path, help="Required for the infrastructure issuer logging case")
    args = vars(parser.parse_args())
    try:
        result = evaluate(args.pop("plan"), args.pop("observation"), {k: v for k, v in args.items() if v})
    except Rejected as error:
        result = {"status": "withheld", "reason": str(error)}
    except (OSError, KeyError, ValueError, TypeError, AttributeError, IndexError, OverflowError, RecursionError):
        result = {"status": "withheld", "reason": "missing-or-invalid-evidence"}
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "matched")


if __name__ == "__main__":
    sys.exit(main())
