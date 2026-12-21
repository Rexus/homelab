"""Compare private review observations with the published, native operation selection.

This is an offline consistency check. It cannot issue, authenticate or restore a receipt.
"""
import argparse
import json
from pathlib import Path
import re
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tier-0/ansible/roles/audit_receipt/files"), str(ROOT / "shared/scripts")]
import audit_receipt as contract
from check_restoration import parse_json
from workflow import normalized


def require(test):
    if not test:
        raise ValueError("unverified operation coverage")


def baseline(root=ROOT):
    manifest = parse_json((root / "architecture/generated/manifest.json").read_bytes())
    require(manifest["nativeValidation"]["status"] == "passed"
            and manifest["configurationAssessment"]["status"] == "passed")
    sources = manifest["sources"]
    model = root / "architecture/model"
    require(set(sources) == {p.relative_to(root).as_posix() for pattern in ("*.sysml", "*.kerml")
                             for p in model.rglob(pattern)})
    for path, digest in sources.items():
        require(contract.digest(normalized(root / path)) == digest)
    from workflow import NATIVE_PROBES
    for key in ("sensitiveOperationAssessment", "auditContinuityAssessment", "independentReceiptAssessment",
                "issuerReceiptAssessment", "targetReceiptAssessment", "withdrawalReceiptAssessment"):
        name, cases, _ = NATIVE_PROBES[key]
        probe = root / "tests/fixtures" / (name + ".sysml")
        require(manifest[key]["status"] == "passed" and manifest[key]["casesChecked"] == cases
                and contract.digest(normalized(probe)) == manifest[key]["fixtureSHA256"])
    authority = manifest["configurationAssessment"]["receiptAuthority"]
    voters, count, quorum = (authority[key] for key in ("voters", "voterCount", "quorum"))
    require(type(count) is int and type(quorum) is int and count // 2 < quorum < count
            and isinstance(voters, list) and len(set(voters)) == len(voters) == count
            and all(isinstance(name, str) and name.strip() for name in voters))
    selected = manifest["sensitiveOperations"]
    require(selected and len({row["kind"] for row in selected.values()}) == len(selected))
    require({row["owner"] for row in selected.values()} == {"HL-OP-ISSUER", "HL-OP-ACCESS"})
    for row in selected.values():
        routes, blocked = row["ingressPaths"], row["requiredBlockedPaths"]
        require(isinstance(routes, list) and isinstance(blocked, list) and type(row["withdrawal"]) is bool
                and len(set(routes)) == len(routes) and len(set(blocked)) == len(blocked)
                and set(blocked) < set(routes) and all(isinstance(p, str) and p.strip() for p in routes))
    revision = contract.digest(contract.canonical(dict(sources=sources, operations=selected, authority=authority)))
    return selected, revision, authority


def selection(root=ROOT):
    return baseline(root)[:2]


def grants(authority):
    # Compare every authorized certificate with the selected producer's exact rights.
    # Certificate rotation may temporarily use two different pins for the same rights.
    permissions = {}
    require(set(authority) == {"scope", "producers"} and authority["producers"]
            and re.fullmatch("[a-z0-9][a-z0-9-]{0,62}", authority["scope"]))
    for pin, grant in authority["producers"].items():
        require(contract.identity(pin) and set(grant) == {"identity", "kinds"} and grant["kinds"])
        producer = grant["identity"]
        require(isinstance(producer, str) and producer.strip() and isinstance(grant["kinds"], dict))
        require(permissions.setdefault(producer, grant["kinds"]) == grant["kinds"])
    return permissions


def compare_receipt(row, expected, scope, used):
    require(row["kind"] == expected["kind"] and row["path"] in expected["ingressPaths"]
            and row["path"] not in expected["requiredBlockedPaths"])
    obj = row["terminal"]
    op, event = obj["operationIdentity"], obj["eventIdentity"]
    require(op != event)
    body = contract.terminal(op, event, expected["kind"], expected["decision"], obj["outcomeIdentity"])
    require(contract.canonical(obj) == body)
    receipt = row["receipt"]
    rid = receipt["receiptIdentity"]
    require(contract.identity(rid) and receipt == dict(
        operationIdentity=op, eventIdentity=event, contentIdentity=contract.digest(body),
        authenticatedProducerIdentity=expected["producer"], receiverScopeIdentity=scope, receiptIdentity=rid))
    for value, seen in zip((op, event, rid), used):
        require(value not in seen)
        seen.add(value)


def compare_path(row, expected, scope, now, max_age, used):
    require(type(row["observedAt"]) is int and 0 <= now - row["observedAt"] <= max_age
            and contract.identity(row["evidenceSHA256"]) and row["bypassDenied"] is True)
    common = {"kind", "path", "observedAt", "evidenceSHA256", "bypassDenied", "result"}
    if row["result"] == "blocked":
        require(set(row) == common)
        return False
    require(row["result"] == "acknowledged" and set(row) == common | {
        "terminal", "receipt", "effectVerified", "witnessVerified", "liveResponseVerified",
        "recoveryVerified", "releaseChecked", "replayChecked", "order"})
    require(all(row[key] is True for key in ("effectVerified", "witnessVerified", "liveResponseVerified",
                                            "recoveryVerified", "releaseChecked", "replayChecked")))
    require(row["order"] == ["ownerCommit", "independentCommit", "receiptVerified", "reportedSuccess"])
    compare_receipt(row, expected, scope, used)
    return True


def assess(selected, revision, authority, observations, now, max_age, *, used=None):
    require(type(max_age) is int and max_age > 0 and set(observations) == {"selectionSHA256", "scope", "paths"}
            and observations["selectionSHA256"] == revision and observations["scope"] == authority["scope"]
            and isinstance(observations["paths"], list))
    rows = {}
    for row in observations["paths"]:
        key = row["kind"], row["path"]
        require(all(isinstance(x, str) and x for x in key) and key not in rows)
        rows[key] = row
    permissions = grants(authority)
    rights, expected_paths, unassessed = {}, set(), []
    if used is None:
        used = set(), set(), set()
    for name, operation in selected.items():
        kind, producer = operation["kind"], operation["producer"]
        rights.setdefault(producer, {})[kind] = [operation["decision"]]
        exercised = False
        for path in operation["ingressPaths"]:
            key = kind, path
            expected_paths.add(key)
            if key in rows:
                exercised |= compare_path(rows[key], operation, observations["scope"], now, max_age, used)
        if not exercised or any((kind, p) not in rows for p in operation["ingressPaths"]):
            unassessed.append(name)
    require(set(rows) <= expected_paths)
    return dict(selectionSHA256=revision, scopeComparison="matched" if not unassessed and permissions == rights else "open",
                grantsMatched=permissions == rights, missingOrUnexercised=sorted(unassessed),
                pathsCompared=len(rows), runtimeQualification="unassessed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true", help="show the native selection without reading site material")
    parser.add_argument("--authority", type=Path)
    parser.add_argument("--observations", type=Path)
    parser.add_argument("--max-age-seconds", type=int)
    args = parser.parse_args()
    try:
        selected, revision, group = baseline()
        if args.list:
            require(args.authority is args.observations is args.max_age_seconds is None)
            print(json.dumps(dict(selectionSHA256=revision, operations=selected, receiptAuthority=group), indent=2))
            return 0
        require(args.authority and args.observations)
        authority, observations = (parse_json(p.read_bytes()) for p in (args.authority, args.observations))
        report = assess(selected, revision, authority, observations, int(time.time()), args.max_age_seconds)
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError, OverflowError):
        report = dict(scopeComparison="open", runtimeQualification="unassessed", reason="missing-stale-or-conflicting-input")
    print(json.dumps(report, sort_keys=True))
    return int(report["scopeComparison"] != "matched")


if __name__ == "__main__":
    raise SystemExit(main())
