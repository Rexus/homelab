"""Tier 0 template qualification. Keep this registry beside protected state.

The publisher and delegated consumer hold the same lock through their mutations.
Checksums detect inconsistent records. Write access to the private Tier 0 directory
is the authority boundary, not a checksum or an identity supplied in JSON.
"""

import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import sys
import tempfile


QUALIFICATION_CHECKS = (
    "approvedArtifact", "sourceDiskVerified", "templatePolicy", "fullClone",
    "independentBootDisk", "bootSecurity", "guestManagement", "initialization",
    "network", "rollbackReady",
)
IDENTITY = ("templateVmid", "templateNode", "templateTitle", "imageSHA256", "candidateSHA256",
            "endpointSHA256", "consumerSHA256")
PUBLICATION = (*IDENTITY, "planSHA256", "publishedAt")


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                     allow_nan=False).encode()).hexdigest()


def endpoint_hash(endpoint):
    _require(isinstance(endpoint, str) and re.fullmatch(r"https://[^/\s@?#]+/?", endpoint),
             "Missing or invalid HTTPS provider endpoint.")
    return hashlib.sha256(endpoint.rstrip("/").encode()).hexdigest()


def consumer_hash(entry):
    """Compare only the published fields, excluding catalog-local annotations."""
    names = ("title", "node_name", "family", "tags", "bios", "machine",
             "scsi_hardware", "efi_pre_enrolled_keys", "tpm_state_present")
    _require(isinstance(entry, dict) and all(_text(entry.get(key)) for key in ("title", "node_name", "family"))
             and isinstance(entry.get("tags"), list) and all(_text(tag) for tag in entry["tags"]),
             "Incomplete template reference.")
    return digest({name: entry.get(name) for name in names})


def _require(condition, message):
    if not condition:
        raise ValueError(message)


def _unique(items):
    result = {}
    for key, value in items:
        _require(key not in result, "Duplicate field in template record.")
        result[key] = value
    return result


def _load(path):
    try:
        value = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_unique)
    except (OSError, ValueError) as error:
        raise ValueError("Missing or unreadable template record.") from error
    _require(isinstance(value, dict), "Expected a template record.")
    return value


def _text(value):
    return isinstance(value, str) and value.strip() and value == value.strip()


def _sha(value):
    return isinstance(value, str) and re.fullmatch("[0-9a-f]{64}", value)


def _time(value):
    _require(_text(value), "Missing template decision time.")
    result = datetime.fromisoformat(value.replace("Z", "+00:00"))
    _require(result.tzinfo is not None, "Template decision time needs a timezone.")
    return result


def _revision(row):
    return digest({name: row[name] for name in (*IDENTITY, "profileRevision", "evidenceSHA256")})


def _validate_source(row):
    _require(isinstance(row, dict) and type(row.get("templateVmid")) is int
             and row["templateVmid"] >= 100 and _text(row.get("templateNode"))
             and _text(row.get("templateTitle"))
             and all(_sha(row.get(field)) for field in PUBLICATION if field.endswith("SHA256")),
             "Incomplete template source identity.")
    _time(row.get("publishedAt"))


@contextmanager
def registry_lock(path: Path):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with path.with_suffix(".lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise ValueError("Another Tier 0 template or clone operation is running.") from error
        yield


def read_registry(path: Path) -> dict:
    """Validate all records before resolving an active or historical approval."""
    try:
        mode = path.lstat().st_mode
    except OSError as error:
        raise ValueError("Missing Tier 0 template registry.") from error
    _require(stat.S_ISREG(mode) and not mode & 0o077, "Expected a private Tier 0 registry file.")
    data = _load(path)
    _require(type(data.get("version")) is int and data["version"] == 1
             and all(isinstance(data.get(k), dict) for k in ("active", "revisions", "candidates"))
             and data.get("registrySHA256") == digest({k: v for k, v in data.items() if k != "registrySHA256"}),
             "Invalid or changed Tier 0 template registry.")
    by_id = {}
    for key, row in data["candidates"].items():
        _validate_source(row)
        vmid = str(row["templateVmid"])
        _require(_text(key) and set(row) == set(PUBLICATION) and vmid not in by_id,
                 "Ambiguous template candidate.")
        by_id[vmid] = row
    for revision, row in data["revisions"].items():
        _validate_source(row)
        _require(_text(row.get("profileRevision")) and _sha(row.get("evidenceSHA256"))
                 and _time(row.get("qualifiedAt")) >= _time(row["publishedAt"])
                 and row.get("revision") == revision == _revision(row), "Invalid template revision.")
    for vmid, revision in data["active"].items():
        _require(vmid in by_id and _sha(revision) and revision in data["revisions"]
                 and all(by_id[vmid][key] == data["revisions"][revision][key] for key in IDENTITY),
                 "Active template has no matching published source.")
    return data


def _save(path, data):
    expected = data.pop("registrySHA256", None)
    data["registrySHA256"] = digest(data)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as temp:
        target = Path(temp.name)
        try:
            json.dump(data, temp, indent=2, sort_keys=True)
            temp.flush()
            os.fsync(temp.fileno())
            read_registry(target)
            current = read_registry(path)["registrySHA256"] if os.path.lexists(path) else None
            _require(expected == current, "Template registry changed during update.")
            os.replace(target, path)
            directory = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
            try:
                os.fsync(directory)
            finally:
                os.close(directory)
        finally:
            target.unlink(missing_ok=True)


def publish(path, candidates, plan_sha256, retained=(), *, endpoint=None):
    """Record actual refreshed Terraform outputs. Only complete sources can qualify."""
    _require(_sha(plan_sha256) and isinstance(candidates, dict) and candidates,
             "Missing applied template candidates or plan digest.")
    endpoint = os.environ.get("PROXMOX_VE_ENDPOINT", "") if endpoint is None else endpoint
    data = read_registry(path) if os.path.lexists(path) else {"version": 1, "revisions": {}}
    data["candidates"], data["active"] = {}, {}
    published = datetime.now(timezone.utc).isoformat()
    seen = set()
    for key, source in candidates.items():
        _require(_text(key) and isinstance(source, dict) and type(source.get("vm_id")) is int
                 and source["vm_id"] >= 100 and source["vm_id"] not in seen,
                 "Invalid or duplicate template candidate.")
        seen.add(source["vm_id"])
        # A legacy consumer reference may still be synchronized, but never promoted.
        if not (endpoint and _sha(source.get("sha256")) and source.get("tpm_state_present") is False
                and source.get("family") not in ("other", "talos", "windows")
                and source.get("bios") in ("ovmf", "seabios") and _text(source.get("scsi_hardware"))
                and type(source.get("efi_pre_enrolled_keys")) is bool
                and (source["bios"] == "ovmf" or not source["efi_pre_enrolled_keys"])):
            print(f"{key} is ineligible for managed Linux qualification.", file=sys.stderr)
            continue
        candidate = dict(templateVmid=source["vm_id"], templateNode=source.get("node_name"),
                         templateTitle=source.get("title"), imageSHA256=source["sha256"],
                         candidateSHA256=digest(source), planSHA256=plan_sha256, publishedAt=published,
                         endpointSHA256=endpoint_hash(endpoint), consumerSHA256=consumer_hash(source))
        _validate_source(candidate)
        data["candidates"][key] = candidate
        for revision in retained:
            prior = data["revisions"].get(revision, {})
            if all(candidate[name] == prior.get(name) for name in IDENTITY):
                data["active"][str(candidate["templateVmid"])] = revision
    _save(path, data)


def qualify(path, key, evidence):
    """Consume one scoped, time-bounded Tier 0 decision for this publication."""
    data = read_registry(path)
    source = data["candidates"].get(key)
    _require(source and isinstance(evidence, dict)
             and all(evidence.get(name) == value for name, value in source.items())
             and type(evidence.get("templateVmid")) is int,
             "Qualification does not match the current published candidate.")
    _require(all(_text(evidence.get(name)) for name in ("profileRevision", "approvedBy", "changeId", "rollback"))
             and type(evidence.get("cloneVmid")) is int and evidence["cloneVmid"] >= 100
             and all(row["templateVmid"] != evidence["cloneVmid"] for row in data["candidates"].values()),
             "Need Tier 0 approval, profile, disposable clone and rollback identity.")
    _require(_time(source["publishedAt"]) <= _time(evidence.get("observedAt"))
             <= _time(evidence.get("approvedAt")) <= datetime.now(timezone.utc) < _time(evidence.get("expiresAt")),
             "Stale, future or expired qualification decision.")
    checks = evidence.get("checks")
    if not (isinstance(checks, dict) and set(checks) == set(QUALIFICATION_CHECKS)
            and all(value is True for value in checks.values())
            and evidence.get("observedImageSHA256") == source["imageSHA256"]):
        previous = data["active"].get(str(source["templateVmid"]))
        if previous and _time(evidence["observedAt"]) >= _time(data["revisions"][previous]["qualifiedAt"]):
            withdraw(path, key, previous)
            raise ValueError("Newer trial failed. Source withdrawn pending republication and qualification.")
        raise ValueError("Incomplete or failed template qualification.")
    row = dict(source, profileRevision=evidence["profileRevision"], evidenceSHA256=digest(evidence),
               qualifiedAt=evidence["approvedAt"])
    row["revision"] = _revision(row)
    previous = data["active"].get(str(row["templateVmid"]))
    if previous and previous != row["revision"]:
        _require(_time(row["qualifiedAt"]) > _time(data["revisions"][previous]["qualifiedAt"]),
                 "A newer qualification already exists.")
    data["revisions"].setdefault(row["revision"], row)
    data["active"][str(row["templateVmid"])] = row["revision"]
    _save(path, data)
    return data["revisions"][row["revision"]]


def withdraw(path, key, revision):
    """Block new clones before manual retirement. Retain the independent guest history."""
    data = read_registry(path)
    source = data["candidates"].get(key)
    _require(source and _sha(revision) and data["active"].get(str(source["templateVmid"])) == revision,
             "Withdrawal requires the active revision of the selected template.")
    del data["active"][str(source["templateVmid"])]
    del data["candidates"][key]
    _save(path, data)


def before_replacement(path, key, outputs, *, endpoint):
    """Invalidate even pending evidence before the first possible disk mutation."""
    data = read_registry(path)
    source = outputs.get("template_disk_sources", {}).get("value", {}).get(key)
    applied = outputs.get("template_candidates", {}).get("value", {}).get(key)
    _require(isinstance(source, dict) and isinstance(applied, dict)
             and type(source.get("vm_id")) is int and source["vm_id"] == applied.get("vm_id")
             and source.get("name") == applied.get("title") and source.get("node_name") == applied.get("node_name")
             and _sha(source.get("sha256")) and source["sha256"] == applied.get("sha256"),
             "Replacement needs matching applied disk and template references.")
    vmid = str(source["vm_id"])
    candidate = data["candidates"].get(key)
    _require(not candidate or (candidate["candidateSHA256"] == digest(applied)
                              and candidate["endpointSHA256"] == endpoint_hash(endpoint)),
             "Applied template changed since publication. Review and republish before replacement.")
    _require(all(k == key or str(row["templateVmid"]) != vmid for k, row in data["candidates"].items()),
             "Another template key owns this source.")
    data["active"].pop(vmid, None)
    data["candidates"].pop(key, None)
    _save(path, data)


def suspend(path, plan):
    """Fail closed across a partial apply. Resume only demonstrably unchanged sources."""
    data = read_registry(path)
    unchanged = set()
    if data["active"]:
        _require(isinstance(plan, dict) and isinstance(plan.get("resource_changes"), list),
                 "Must inspect the complete saved plan before changing approved templates.")
        drift = {change["address"] for change in plan.get("resource_drift", [])}
        for resource in plan["resource_changes"]:
            change = resource["change"]
            if resource.get("module_address") != "module.templates":
                continue
            _require("delete" not in change["actions"], "Use the reviewed template retirement path.")
            if change["actions"] == ["no-op"] and not change.get("importing") and resource["address"] not in drift:
                unchanged.add(resource["address"])
    retained = []
    for key, source in data["candidates"].items():
        revision = data["active"].get(str(source["templateVmid"]))
        if revision and all(f'module.templates.proxmox_virtual_environment_{kind}[{json.dumps(key)}]' in unchanged
                            for kind in ("file.image", "vm.template")):
            retained.append(revision)
    data["active"], data["candidates"] = {}, {}
    _save(path, data)
    return retained, data["registrySHA256"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("registry", type=Path)
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("suspend")
    publication = actions.add_parser("publish")
    publication.add_argument("candidates", type=Path)
    publication.add_argument("plan_hash")
    publication.add_argument("suspended")
    for name in ("qualify", "withdraw", "replace"):
        command = actions.add_parser(name)
        command.add_argument("key")
        if name == "withdraw":
            command.add_argument("revision")
        else:
            command.add_argument("input", type=Path)
    args = parser.parse_args()
    path = args.registry
    try:
        # proxmox-templates.sh holds the lock across Terraform, policy and the helper.
        if args.action == "suspend":
            plan = json.load(sys.stdin, object_pairs_hook=_unique)
            print(json.dumps(suspend(path, plan)))
        elif args.action == "publish":
            retained, expected = json.loads(args.suspended)
            current = read_registry(path)["registrySHA256"] if os.path.lexists(path) else None
            _require(current == expected, "Template registry changed during publication.")
            publish(path, _load(args.candidates), args.plan_hash, retained)
            print(f"Review private Tier 0 template candidates in {path} before qualification.")
        elif args.action == "withdraw":
            withdraw(path, args.key, args.revision)
            print("Template withdrawn from new delegated clones. Historical approvals retained.")
        elif args.action == "replace":
            before_replacement(path, args.key, _load(args.input), endpoint=os.environ.get("PROXMOX_VE_ENDPOINT"))
            print("Source suspended. Republish and requalify before new delegated clones.")
        else:
            row = qualify(path, args.key, _load(args.input))
            print(f"Qualified {args.key} for new delegated clones at revision {row['revision']}.")
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        parser.exit(1, f"Template baseline: {error}\n")


if __name__ == "__main__":
    main()
