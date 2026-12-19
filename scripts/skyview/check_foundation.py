#!/usr/bin/env python3
"""Read one Foundation handoff. No provider calls, writes or authority to deploy."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

import hcl2

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tier-0/scripts/lib"), str(ROOT / "shared/scripts")]
import template_baseline as baseline
from check_restoration import parse_json
from proxmox_capacity import Rejected, check_freshness, name, require, timestamp, valid_id


def fingerprint(raw):
    return sha256(raw).hexdigest()


def digest(value):
    return name(value) and bool(re.fullmatch("[0-9a-f]{64}", value))


def qualified_source(catalog, registry, trial, request, now):
    """Match the actual Shared selection to the protected Tier 0 approval and retained trial."""
    try:
        shared = hcl2.loads(catalog.decode("utf-8-sig"), serialization_options=hcl2.SerializationOptions(
            strip_string_quotes=True, with_comments=False))
    except Exception as error:  # HCL syntax diagnostics may contain private site values.
        raise Rejected("invalid-shared-catalog") from error
    vmid = shared.get("default_linux_vm_template_id")
    require(valid_id(vmid), "missing-linux-default")
    revision = registry["active"].get(str(vmid))
    require(revision is not None, "no-active-approval")
    row = registry["revisions"][revision]
    entry = shared["proxmox_template_catalog"].get(str(vmid))
    require(entry and baseline.consumer_hash(entry) == row["consumerSHA256"]
            and baseline.endpoint_hash(request["endpoint"]) == row["endpointSHA256"], "wrong-source")
    require(baseline.digest(trial) == row["evidenceSHA256"]
            and all(trial[key] == row[key] for key in baseline.PUBLICATION)
            and trial["observedImageSHA256"] == row["imageSHA256"]
            and trial["approvedAt"] == row["qualifiedAt"]
            and timestamp(trial["observedAt"]) <= timestamp(row["qualifiedAt"]) <= now
            and all(trial["checks"][key] is True for key in baseline.QUALIFICATION_CHECKS),
            "different-or-failed-clone-trial")
    return row


def valid_state(state):
    return (isinstance(state, dict) and name(state.get("lineage")) and digest(state.get("bindingsSHA256"))
            and type(state.get("serial")) is int and state["serial"] >= 0)


def custody(request, checks):
    """An empty working directory cannot prove a new root. Never downgrade a recovery."""
    if request["state"] == "fresh":
        require("expectedState" not in request and "originalStateRecovery" not in checks, "conflicting-fresh-root")
        backend, inventory = checks["backendAbsent"], checks["inventoryAbsent"]
        require(backend["evidenceSHA256"] != inventory["evidenceSHA256"] and
                all(type(row["matches"]) is int and row["matches"] == 0 for row in (backend, inventory)),
                "unconfirmed-absence")
        rehearsal = checks["custodyRehearsal"]
        expected = rehearsal["original"]
        require(rehearsal["isolated"] is True and valid_state(expected) and valid_state(rehearsal["restored"])
                and rehearsal["restored"] == expected, "failed-custody-rehearsal")
    else:
        require(not {"backendAbsent", "inventoryAbsent"}.intersection(checks), "conflicting-existing-root")
        expected, restored = request["expectedState"], checks["originalStateRecovery"]["restored"]
        require(valid_state(expected) and valid_state(restored) and restored == expected, "wrong-original-state")
    writer = checks["writer"]
    require(writer["authorizedHosts"] == [request["executionHost"]] and writer["otherWritersExcluded"] is True,
            "unconfirmed-exclusive-writer")


def assess(request, checks, request_hash, source, trial, now):
    for key in ("installation", "attempt", "root", "environment", "modelRevision", "implementationRevision",
                "executionHost", "workspaceId"):
        require(name(request[key]), "incomplete-scope")
    require(request["hostKind"] in ("manual-vm", "existing-linux") and request["route"] in ("connected", "offline")
            and request["state"] in ("fresh", "existing") and valid_id(request["maxAgeSeconds"])
            and digest(request["sourceSHA256"]), "unsupported-selection")
    start = timestamp(request["startedAt"])
    for key, row in checks.items():
        require(name(key) and row["requestSHA256"] == request_hash and name(row["operator"])
                and digest(row["evidenceSHA256"]) and row["result"] == "passed", "unmatched-or-failed-finding")
        check_freshness(row, start, request["maxAgeSeconds"], as_of=now)

    # BootstrapHostReady and BootstrapAccessAllowed. Every required finding was checked above.
    required = {"protectedAccess", "hostSecurity", "identity", "tools", "ssh", "apiTrust", "workspace",
                "independentAccess", "writer", "guestRestore", request["route"]}
    require(required <= checks.keys(), "missing-finding")
    require(checks["identity"]["host"] == request["executionHost"]
            and checks["identity"]["kind"] == request["hostKind"]
            and checks["workspace"]["id"] == request["workspaceId"]
            and baseline.endpoint_hash(checks["apiTrust"]["endpoint"]) == source["endpointSHA256"],
            "wrong-execution-path")
    if request["hostKind"] == "manual-vm":
        clone = checks["fullClone"]
        require(valid_id(clone["sourceVmid"]) and valid_id(clone["guestVmid"])
                and clone["guestVmid"] == checks["identity"]["vmid"] != clone["sourceVmid"]
                and clone["independentDisk"] is True, "unconfirmed-manual-clone")
    else:
        require("fullClone" not in checks, "unexpected-manual-clone")
    require(checks[request["route"]]["sourceSHA256"] == request["sourceSHA256"], "wrong-acquisition-source")

    restore = checks["guestRestore"]
    require(restore["cloneVmid"] == trial["cloneVmid"] and restore["revision"] == source["revision"]
            and restore["bootVerified"] is True and timestamp(restore["observedAt"]) >= timestamp(trial["observedAt"]),
            "unmatched-guest-restore")
    custody(request, checks)


def evaluate(paths):
    inputs = {key: path.read_bytes() for key, path in paths.items()}
    hashes = {key: fingerprint(raw) for key, raw in inputs.items()}
    request, checks, trial = (parse_json(inputs[key]) for key in ("request", "observations", "trial"))
    registry = baseline.read_registry(paths["registry"])
    now = datetime.now(timezone.utc)
    source = qualified_source(inputs["catalog"], registry, trial, request, now)
    assess(request, checks, hashes["request"], source, trial, now)
    require(all(path.read_bytes() == inputs[key] for key, path in paths.items()), "changed-input")
    return dict(status="ready", inputSHA256=hashes, **{key: request[key] for key in
                ("installation", "attempt", "root", "environment", "modelRevision", "implementationRevision")},
                **{key: source[key] for key in ("templateVmid", "revision", "imageSHA256")})


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    for key in ("request", "observations", "catalog", "registry", "trial"):
        cli.add_argument("--" + key, type=Path, required=True)
    try:
        result = evaluate(vars(cli.parse_args(argv)))
    except Rejected as error:
        result = dict(status="withheld", reason=str(error))
    except (ValueError, KeyError, TypeError, AttributeError, OSError, OverflowError, RecursionError):
        result = dict(status="withheld", reason="missing-or-invalid-input")
    print(json.dumps(result, sort_keys=True))
    return int(result["status"] != "ready")


if __name__ == "__main__":
    sys.exit(main())
