"""Compare an isolated audit exercise with the published selection. No network or site changes."""
import argparse
import json
from pathlib import Path
import sys
import time

import check_sensitive_operations as coverage
from check_sensitive_operations import contract, parse_json, require


ATTEMPTS = {"direct-write", "alternate-release", "wrong-producer", "conflicting-replay"}
STAMPS = {"observedAt", "evidenceSHA256"}
PHASE = STAMPS | {"owner", "planSHA256", "serviceBudgetSeconds", "protectionBudgetSeconds",
                  "startedAt", "serviceAt", "protectedAt", "available", "restored", "history"}
RECOVERY = {
    "lost": ["ownerCommit", "independentCommit", "replyLost", "quorumLost", "lookupRefused"],
    "held": ["quorumLost", "ownerCommit", "writeRefused"],
}


def fingerprint(document):
    return contract.digest(contract.canonical(document))


def members(names):
    require(isinstance(names, list) and len(names) == len(set(names)))
    return set(names)


def unique(rows, *keys):
    require(isinstance(rows, list))
    indexed = {tuple(row[key] for key in keys): row for row in rows}
    require(len(indexed) == len(rows))
    return indexed


def observed(row, earliest, latest):
    at = row["observedAt"]
    require(type(at) is int and earliest <= at <= latest and contract.identity(row["evidenceSHA256"]))


def refused(attempts, paths, earliest, now):
    findings = unique(attempts, "kind", "path", "attempt")
    require(set(findings) == {(*path, attempt) for path in paths for attempt in ATTEMPTS})
    for row in findings.values():
        observed(row, earliest, now)
        require(set(row) == STAMPS | {"kind", "path", "attempt", "decision", "mutations",
                                      "acceptances", "releases"} and row["decision"] == "refused")
        require(all(type(row[k]) is int and row[k] == 0 for k in ("mutations", "acceptances", "releases")))


def restore(phase, start, now, voters):
    """Check service return and requalification independently against owner-supplied budgets."""
    require(isinstance(phase["owner"], str) and phase["owner"].strip() and contract.identity(phase["planSHA256"]))
    require(all(type(phase[k]) is int and phase[k] > 0 for k in
                ("startedAt", "serviceAt", "protectedAt", "serviceBudgetSeconds", "protectionBudgetSeconds")))
    began, service, protected = phase["startedAt"], phase["serviceAt"], phase["protectedAt"]
    require(start <= began <= service <= protected <= now and members(phase["restored"]) == voters)
    require(service - began <= phase["serviceBudgetSeconds"]
            and protected - began <= phase["protectionBudgetSeconds"])
    observed(phase, protected, now)


def history(phase, retained):
    """Each owner event, operation index and receipt must survive every subsequent rejoin."""
    rows = unique(phase["history"], "operationIdentity")
    require(set(rows) == {(op,) for op in retained})
    for op, receipt in retained.items():
        row = rows[op,]
        index = receipt["contentIdentity"] + ":" + receipt["receiptIdentity"]
        require(row == dict(receipt, operationIndex=index, eventIndex=index))


def recovered(row, operation, scenario, scope, phase, used):
    observed(row, phase["serviceAt"], phase["protectedAt"])
    require(set(row) == STAMPS | {"kind", "path", "terminal", "receipt", "order", "mutations",
                                  "releases", "successWhilePending", "effectVerified", "witnessVerified",
                                  "liveResponseVerified", "denialMaintained", "priorReceiptIdentity"})
    coverage.compare_receipt(row, operation, scope, used)
    require(row["order"] == RECOVERY[scenario] + ["quorumRestored", "receiptVerified", "evidenceOnly"])
    require(row["successWhilePending"] is False and type(row["mutations"]) is int and row["mutations"] == 1
            and type(row["releases"]) is int and row["releases"] == 0)
    require(all(row[k] is True for k in ("effectVerified", "witnessVerified", "liveResponseVerified")))
    require(row["denialMaintained"] is (True if operation["withdrawal"] else None))
    prior = row["receipt"]["receiptIdentity"] if scenario == "lost" else None
    require(row["priorReceiptIdentity"] == prior)


def assess(baseline, authority, observations, exercise, now, max_age):
    selected, revision, group = baseline
    used = set(), set(), set()
    normal = coverage.assess(selected, revision, authority, observations, now, max_age, used=used)
    require(normal["scopeComparison"] == "matched")
    require(set(exercise) == {"selectionSHA256", "authoritySHA256", "observationsSHA256",
                              "bypass", "singleLoss", "quorumLoss"})
    require(exercise["selectionSHA256"] == revision and exercise["authoritySHA256"] == fingerprint(authority)
            and exercise["observationsSHA256"] == fingerprint(observations))
    scope = authority["scope"]
    voters, quorum = members(group["voters"]), group["quorum"]
    operations = {op["kind"]: op for op in selected.values()}
    paths = unique(observations["paths"], "kind", "path")
    retained = {}
    for (kind, path), row in paths.items():
        disabled = path in operations[kind]["requiredBlockedPaths"]
        require(row["result"] == ("blocked" if disabled else "acknowledged"))
        if not disabled:
            record = row["receipt"]
            retained[record["operationIdentity"]] = record
    refused(exercise["bypass"], paths, now - max_age, now)

    # The complete normal set precedes each loss. Do not select only the successful trials.
    start = max(row["observedAt"] for row in paths.values())
    singles = unique(exercise["singleLoss"], "excluded")
    require(set(singles) == {(v,) for v in voters})
    for phase in exercise["singleLoss"]:
        require(set(phase) == PHASE | {"excluded", "writes"})
        restore(phase, start, now, voters)
        available = members(phase["available"])
        require(available == voters - {phase["excluded"]} and len(available) >= quorum)
        writes = unique(phase["writes"], "kind")
        require(set(writes) == {(kind,) for kind in operations})
        for (kind,), row in writes.items():
            observed(row, phase["serviceAt"], phase["protectedAt"])
            require(coverage.compare_path(row, operations[kind], scope, now, max_age, used))
            record = row["receipt"]
            retained[record["operationIdentity"]] = record
        history(phase, retained)
        start = phase["observedAt"]

    phase = exercise["quorumLoss"]
    require(set(phase) == PHASE | {"returned", *RECOVERY})
    restore(phase, start, now, voters)
    minority, returned = members(phase["available"]), members(phase["returned"])
    require(minority < returned <= voters and len(minority) < quorum <= len(returned))
    for scenario in RECOVERY:
        cases = unique(phase[scenario], "kind")
        require(set(cases) == {(kind,) for kind in operations})
        for (kind,), row in cases.items():
            recovered(row, operations[kind], scenario, scope, phase, used)
            record = row["receipt"]
            retained[record["operationIdentity"]] = record
    history(phase, retained)
    return dict(selectionSHA256=revision, continuityComparison="matched", operations=len(selected),
                paths=len(paths), bypassAttempts=len(exercise["bypass"]), singleLosses=len(singles),
                recovered=len(operations) * len(RECOVERY), retainedReceipts=len(retained),
                runtimeQualification="unassessed", ownerAcceptance="unassessed")


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    for name in ("authority", "observations", "exercise"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--max-age-seconds", type=int, required=True)
    args = parser.parse_args()
    try:
        sources = [parse_json(p.read_bytes()) for p in (args.authority, args.observations, args.exercise)]
        report = assess(coverage.baseline(), *sources, int(time.time()), args.max_age_seconds)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError, OverflowError):
        report = dict(continuityComparison="open", runtimeQualification="unassessed",
                      ownerAcceptance="unassessed", reason="missing-stale-or-conflicting-input")
    print(json.dumps(report, sort_keys=True))
    return int(report["continuityComparison"] != "matched")


if __name__ == "__main__":
    sys.exit(main())
