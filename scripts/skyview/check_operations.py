"""Reconcile one private commissioning or operations exercise. No network or provider writes."""

import argparse
from datetime import datetime, timedelta, timezone
from hashlib import file_digest, sha256
from ipaddress import IPv4Address
import json
from pathlib import Path
import re
import runpy
import sys

SHARED = Path(__file__).resolve().parents[2] / "shared/scripts"
sys.path.insert(0, str(SHARED))
from check_restoration import assess_restoration, parse_json, plan_ready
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


def record_from(files, observed, key):
    raw = files[key].read_bytes()
    require(fingerprint(raw) == observed.get(key + "SHA256"), key + "-digest-mismatch")
    return parse_json(raw)


def workflow_id(value):
    require(valid_id(value) or name(value), "missing-workflow")
    return str(value)


def reconcile_markers(plan, observed, markers, received, restored):
    """Match the same generated run to the selected source, original export and isolated restore."""
    require(not markers.samefile(received) and not markers.samefile(restored), "export-reuses-manifest")
    require(not received.samefile(restored), "restore-reuses-original")
    drill = runpy.run_path(str(SHARED / "log-evidence.py"))
    records, _, manifests = drill["read_records"]([markers])
    require(name(plan["markerRun"]) and records and all(
        run == plan["markerRun"] and source == plan["source"] for run, source, _ in records
    ) and manifests[0]["sha256"] == plan["markersSHA256"], "wrong-marker-batch")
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


def handoff(plan, observed, files, start, end):
    """Reconcile both retained issuer streams to the first protected journal event."""
    metadata = ("event", "journal", "audit")
    require(all(not files[key].samefile(path) for key in metadata
                for other, path in files.items() if key != other), "reused-handoff-record")
    identities = [plan.get(k) for k in ("issuer", "source", "auditStream", "receiver")]
    require(all(name(value) for value in identities)
            and len({value.casefold() for value in identities}) == len(identities)
            and observed.get("issuer") == plan["issuer"]
            and observed.get("auditStream") == plan["auditStream"], "wrong-handoff-scope")
    require(plan.get("auditRequired") is False
            and observed.get("auditRequired", False) is False, "independent-control-receipt-unverified")
    first_use = timestamp(plan.get("firstUseAt"))
    require(first_use == timestamp(observed.get("firstUseAt"))
            and confirmed(observed, "clocksVerified", "firstRetained"), "unconfirmed-first-use")

    def evidence(key):
        record = record_from(files, observed, key)
        require(isinstance(record, dict) and record.get("issuer") == plan["issuer"], "wrong-issuer")
        require(record.get("attempt") == plan["attempt"], "wrong-handoff-attempt")
        return record

    # Marker creation is a separate drill and does not timestamp protected intake.
    event = evidence("event")
    received_at = timestamp(event.get("receivedAt"))
    require(name(plan.get("firstEventId"))
            and event.get("eventId") == plan["firstEventId"] == observed.get("firstEventId")
            and event.get("source") == plan["source"] and event.get("receiver") == plan["receiver"]
            and received_at == timestamp(observed.get("firstProtectedAt"))
            and start <= first_use <= received_at <= end, "wrong-first-protected-event")
    # A security file stream can contain only the OS audit log. Its name cannot
    # identify the input selected by the installed issuer's audit appender.
    for key, stream, origin in (("journal", plan["source"], "os-journal"),
                                ("audit", plan["auditStream"], "openxpki-audit")):
        record = evidence(key)
        require(record.get("origin") == origin and record.get("source") == stream
                and timestamp(record.get("coveredFrom")) <= first_use
                and received_at <= timestamp(record.get("coveredThrough")) <= end
                and confirmed(record, "attested", "readable", "gapFree", "holdPreserved"),
                key + "-coverage-unproven")

    findings = logging(plan, observed, files)
    for key in metadata:
        require(unchanged(files[key], observed[key + "SHA256"]), "changed-input")
    return {**findings, "earlyRanges": "matched", "firstProtectedEvent": "matched"}


def producer_binding(plan, observed, catalogue):
    """Match one installed forwarder input to its server-owned TLS namespace."""
    stream, source = plan["stream"], plan["source"]
    require(name(plan["producer"]) and observed["producer"] == plan["producer"]
            and name(plan["origin"]) and observed["origin"] == plan["origin"]
            and observed["stream"] == stream and stream["name"] == source
            and re.fullmatch(r"[a-z][a-z0-9_-]{0,62}", source)
            and stream["kind"] in ("security", "application"), "wrong-producer-stream")
    if plan["origin"] == "os-journal":
        require(stream["input"] == "journal" and stream["kind"] == "security"
                and "files" not in stream and "originFile" not in observed, "wrong-journal-input")
    else:
        paths = stream.get("files")
        require(stream["input"] == "files" and isinstance(paths, list)
                and all(name(p) and Path(p).is_absolute() and ".." not in Path(p).parts for p in paths)
                and observed["originFile"] == plan["originFile"] in paths,
                "wrong-file-input")
        if plan["origin"] == "openxpki-audit":
            require(stream["kind"] == "security" and Path(plan["originFile"]) != Path("/var/log/audit/audit.log"),
                    "wrong-issuer-appender")
    # Match the combined workflow's exact client subject. A UDP entry cannot qualify.
    require(type(catalogue["schema"]) is int and catalogue["schema"] == 1
            and type(plan["tier"]) is int and plan["tier"] in (0, 1, 2)
            and name(plan["address"]) and str(IPv4Address(plan["address"])) == plan["address"]
            and isinstance(catalogue["tls_sources"], list) and isinstance(catalogue["legacy_udp_sources"], list)
            and all(row["name"].casefold() != source for row in catalogue["legacy_udp_sources"]),
            "wrong-producer-catalogue")
    found = [row for row in catalogue["tls_sources"] if row["name"].casefold() == source]
    require(len(found) == 1 and found[0]["name"] == source and found[0]["kind"] == stream["kind"]
            and type(found[0]["tier"]) is int and found[0]["tier"] == plan["tier"]
            and found[0]["address"] == plan["address"] and found[0]["tls_dn"] == "CN=" + source,
            "wrong-producer-binding")


def check_producer_inputs(plan, observed, files, metadata):
    require(set(files) == {"workflow", "markers", "received", "restored", *metadata}
            and all(not files[key].samefile(path) for key in metadata
                    for other, path in files.items() if key != other), "missing-or-reused-producer-evidence")
    require(observed.get("auditRequired", False) is False, "independent-control-receipt-required")
    producer_binding(plan, observed, record_from(files, observed, "catalogue"))


def original_message(plan, event):
    message = event["message"]
    require(str(event["schema"]) == "1" and event["source"] == event["peer_cn"] == plan["source"]
            and str(event["source_tier"]) == str(plan["tier"]) and event["peer_ip"] == plan["address"]
            and event["transport"] == "tls" and isinstance(message, str) and message.strip()
            and event["raw"].endswith(" " + message)
            and plan["markerRun"] not in message and not message.startswith("logging-acceptance-"),
            "wrong-replayed-original")
    return message.encode()


def producer(plan, observed, files, start, end):
    """Reconcile one replayed original and the separate protection readback for HL-VC-PL-PRODUCER."""
    metadata = ("catalogue", "event", "protection")
    check_producer_inputs(plan, observed, files, metadata)
    require(confirmed(observed, "clocksVerified", "originVerified", "wrongPeerDenied",
                      "wrongOriginDenied", "substitutionDenied", "queuePreserved", "sourceRetained"),
            "unconfirmed-producer-exercise")
    event = record_from(files, observed, "event")
    require(fingerprint(original_message(plan, event)) == observed["originMessageSHA256"], "wrong-replayed-original")
    target, incident = plan["restorationPlan"], observed["incident"]
    require(plan_ready(target) and target["affectedService"] == plan["source"]
            and incident["startEventIdentity"] == plan["startEventIdentity"]
            and timestamp(incident["observedAt"]) == end
            and start <= timestamp(incident["startedAt"]) <= timestamp(event["reported_at"])
            < timestamp(observed["resumedAt"]) <= timestamp(event["received_at"])
            == timestamp(incident["service"]["verifiedAt"]) <= timestamp(incident["protection"]["verifiedAt"]) <= end
            and incident["service"]["evidenceRef"] == observed["eventSHA256"], "wrong-replay-interval")
    readback = record_from(files, observed, "protection")
    require(readback["attempt"] == plan["attempt"] and readback["source"] == plan["source"]
            and readback["startEventIdentity"] == plan["startEventIdentity"]
            and timestamp(readback["observedAt"]) == timestamp(incident["protection"]["verifiedAt"])
            and incident["protection"]["evidenceRef"] == observed["protectionSHA256"]
            and all(readback[k] == observed[k] for k in ("catalogueSHA256", "eventSHA256", "restoredSHA256"))
            and confirmed(readback, "replayReconciled", "gapFree", "duplicatesAccounted", "protectionRechecked"),
            "unconfirmed-producer-protection")
    findings = logging(plan, observed, files)
    verdict = assess_restoration(target, incident, service_qualified=True, protection_qualified=True)
    require(verdict["verdict"] == "met", "producer-restoration-" + verdict["verdict"])
    for key in metadata:
        require(unchanged(files[key], observed[key + "SHA256"]), "changed-input")
    return {**findings, "replayedOriginal": "matched", "producerTiming": verdict}


def correlation(plan, observed, files, start, end):
    """Reconcile one selected owner export without returning any private event fields."""
    metadata = ("catalogue", "events", "originals")
    check_producer_inputs(plan, observed, files, metadata)
    require(plan["origin"] in ("os-journal", "openxpki-audit")
            and confirmed(observed, "clocksVerified", "originVerified", "decisionsVerified", "sanitized"),
            "unconfirmed-owner-scope")

    def lines(key):
        raw = files[key].read_bytes()
        require(fingerprint(raw) == observed[key + "SHA256"], key + "-digest-mismatch")
        return raw.splitlines()

    # Bind the reviewed identities to the exact source bytes. Never identify an
    # event by the reported host, a timestamp alone or its position in a batch.
    expected = plan["expectedEvents"]
    require(isinstance(expected, list) and expected, "empty-event-selection")
    by_message, identities, kinds = {}, set(), set()
    now = datetime.now(timezone.utc)
    for row in expected:
        require(set(row) == {"eventId", "owner", "operation", "decision", "at", "messageSHA256"}
                and digest(row["eventId"]) and digest(row["messageSHA256"]) and valid_id(row["at"])
                and all(name(row[key]) for key in ("owner", "operation", "decision"))
                and row["eventId"] not in identities and row["messageSHA256"] not in by_message,
                "ambiguous-owner-event")
        occurred = datetime.fromtimestamp(row["at"], timezone.utc)
        require(start <= occurred <= end and (now - occurred).total_seconds() <= plan["maxAgeSeconds"],
                "stale-owner-event")
        identities.add(row["eventId"])
        kinds.add(row["owner"] + "." + row["operation"])
        by_message[row["messageSHA256"]] = row
    require(isinstance(plan["eventKinds"], list) and len(plan["eventKinds"]) == len(kinds)
            and set(plan["eventKinds"]) == kinds, "wrong-owner-scope")

    journal = plan["origin"] == "os-journal"
    if journal:
        adapter = runpy.run_path(str(SHARED.parent / "ansible/roles/identity_event/files/identity_event.py"))
        require("issuerReview" not in observed, "wrong-owner-scope")
    else:
        # The installed OpenXPKI appender owns its format. Require a second,
        # independently witnessed mapping rather than guessing fields in native text.
        completed = {"issue": "issued", "renew": "renewed", "revoke": "revoked"}
        review = observed["issuerReview"]
        require(isinstance(review, list) and len(review) == len(expected)
                and {row["messageSHA256"]: row for row in review} == by_message
                and all(row["owner"] == "openxpki" and row["operation"] in completed and valid_id(row["at"])
                        and row["decision"] in (completed[row["operation"]], "pending", "refused", "failed")
                        for row in review), "wrong-issuer-decision")

    pending = by_message.copy()
    for message in lines("events"):
        row = pending.pop(fingerprint(message), None)
        require(row is not None, "duplicate-or-unplanned-source-event")
        if journal:
            event = parse_json(message)
            require(adapter["validate_event"](event) and adapter["encode_event"](event).encode() == message
                    and {**event, "messageSHA256": fingerprint(message)} == row,
                    "wrong-identity-decision")
    require(not pending, "missing-source-event")

    for raw in lines("originals"):
        original = parse_json(raw)
        row = by_message.pop(fingerprint(original_message(plan, original)), None)
        require(row is not None, "duplicate-or-unplanned-original")
        require(datetime.fromtimestamp(row["at"], timezone.utc) <= timestamp(original["reported_at"])
                <= timestamp(original["received_at"]) <= end, "wrong-original-interval")
    require(not by_message, "missing-original")
    findings = logging(plan, observed, files)
    for key in metadata:
        require(unchanged(files[key], observed[key + "SHA256"]), "changed-input")
    return {**findings, "matchedEvents": len(identities),
            "issuerInterpretation": "not-applicable" if journal else "witnessed"}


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
    if kind == "handoff":
        require(set(files) == {"workflow", "markers", "received", "restored", "event", "journal", "audit"},
                "missing-handoff-evidence")
        findings = handoff(plan, observed, files, start, end)
    elif kind == "producer":
        findings = producer(plan, observed, files, start, end)
    elif kind == "correlation":
        findings = correlation(plan, observed, files, start, end)
    elif kind == "logging":
        require(set(files) == {"workflow", "markers", "received", "restored"}, "wrong-assessment-scope")
        findings = logging(plan, observed, files)
    else:
        require(not files and kind in ("independent", "workload"), "wrong-assessment-scope")
        findings = (independent if kind == "independent" else workload)(plan, observed, start, end)
    check_freshness(observed, start, plan["maxAgeSeconds"], as_of=datetime.now(timezone.utc))
    require(raw == plan_path.read_bytes() and evidence == observation_path.read_bytes(), "changed-input")
    return {"status": "matched", "kind": kind, "planSHA256": fingerprint(raw),
            "observationSHA256": fingerprint(evidence), "findings": findings,
            **({"sourceRelease": "unassessed"} if kind in ("handoff", "producer", "correlation") else {}),
            "controlWriteAcceptance": "unassessed", "siteAcceptance": "unassessed"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--plan", type=Path, required=True)
    parser.add_argument("--observation", type=Path, required=True)
    for field in ("workflow", "markers", "received", "restored"):
        parser.add_argument("--" + field, type=Path, help="Required for logging, handoff, producer and correlation")
    parser.add_argument("--event", type=Path, help="First event metadata for handoff or retained original for producer")
    parser.add_argument("--catalogue", type=Path, help="Required for producer and correlation")
    parser.add_argument("--protection", type=Path, help="Required for producer only")
    for field in ("events", "originals"):
        parser.add_argument("--" + field, type=Path, help="Required for correlation only")
    for field in ("journal", "audit"):
        parser.add_argument("--" + field, type=Path, help="Required for handoff only")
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
