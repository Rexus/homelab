#!/usr/bin/env python3
"""Tier 0 capacity writer. The only caller-controlled input is one JSON request on stdin."""

import argparse
from copy import deepcopy
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import pwd
import re
import stat
import subprocess
import sys
from urllib.parse import urlsplit

TIER0 = Path(__file__).resolve().parents[1]
PREFIX = TIER0.name.removesuffix("tier-0")
SHARED = TIER0.with_name(PREFIX + "shared")
PROTECTION = TIER0 / ".terraform/protection"
REGISTRY = PROTECTION / "template-baselines.json"
OWNERS = {"cache": 2, "intake": 1}
PROVIDER = ("PROXMOX_API_URL", "PROXMOX_API_TOKEN_ID", "PROXMOX_API_TOKEN_SECRET")
MAX_BYTES = 256 * 1024

sys.path[:0] = [str(TIER0 / "scripts/lib"), str(SHARED / "scripts")]
from check_capacity import check_selection, confirmed, digest, guest_plan, model, receipt, write_private
from check_restoration import parse_json, read_json
from proxmox_capacity import known, name, planned_resources, require, timestamp, unique_fields, valid_id
from template_baseline import consumer_hash, endpoint_hash, read_registry, registry_lock


def sha(raw):
    return sha256(raw).hexdigest()


def private(path):
    info = path.lstat()
    require(path == path.resolve() and stat.S_ISREG(info.st_mode) and info.st_uid == os.geteuid()
            and not info.st_mode & 0o077, "unsafe-authority-input")
    return path.read_bytes()


def fingerprint(paths, root):
    files = {}
    for path in paths:
        for entry in [path, *path.rglob("*")]:
            if set(entry.relative_to(path).parts) & {".git", ".terraform", "__pycache__"}:
                continue
            require(not entry.is_symlink() and entry == entry.resolve(), "untrusted-workspace-link")
            if entry.is_file() and entry.suffix != ".pyc":
                files[str(entry.relative_to(root))] = sha(entry.read_bytes())
    return sha(json.dumps(files, sort_keys=True).encode())


def check_sizes(members, quota, available):
    totals = {"members": len(members), "cores": 0, "memoryMiB": 0, "diskGiB": 0}
    for size in members.values():
        require(size.keys() == {"cores", "memoryMiB", "disksGiB", "baseline"} and digest(size["baseline"])
                and "scsi0" in size["disksGiB"]
                and all(valid_id(v) for v in (size["cores"], size["memoryMiB"], *size["disksGiB"].values())),
                "invalid-capacity-request")
        totals["cores"] += size["cores"]
        totals["memoryMiB"] += size["memoryMiB"]
        totals["diskGiB"] += sum(size["disksGiB"].values())
    for limit in (quota, available):
        require(all(valid_id(limit[k]) and v <= limit[k] for k, v in totals.items()), "insufficient-capacity")


def project(inputs, members, selected):
    # Keep every non-sizing value, including names and device keys, under protected ownership.
    require(inputs["vm_instances"].keys() == members.keys(), "unexpected-projection-scope")
    keys = inputs["ssh_public_keys"]
    require(isinstance(keys, list) and keys and all(name(k) for k in keys) and len(set(keys)) == len(keys)
            and inputs.get("ssh_public_key_files", []) == [], "unbound-key-files")
    inputs["ssh_public_key_files"] = []
    for key, vm in inputs["vm_instances"].items():
        size = members[key]
        disks = size["disksGiB"]
        extras = vm.get("extra_disks")
        if extras is None:
            extras = deepcopy(inputs.get("cache_vm_defaults", {}).get("extra_disks") or [])
        require(vm["vm_id"] == selected["members"][key] and len(extras) + 1 == len(disks)
                and {"scsi0", *(d["interface"] for d in extras)} == disks.keys(), "unapproved-device-or-id")
        vm.update(cores=size["cores"], memory=size["memoryMiB"], disk_size_gb=disks["scsi0"], extra_disks=extras)
        for disk in extras:
            disk["size_gb"] = disks[disk["interface"]]
    return inputs


def dimensions(values):
    cpu, = values["cpu"]
    memory, = values["memory"]
    disks = unique_fields((d["interface"], d["size"]) for d in values["disk"])
    require(valid_id(cpu["sockets"]) and cpu["sockets"] == 1
            and all(valid_id(n) for n in (cpu["cores"], memory["dedicated"], *disks.values())),
            "unresolved-dimensions")
    return {"cores": cpu["cores"], "memoryMiB": memory["dedicated"], "disksGiB": disks}


def check_delta(change, size):
    for path in (("cpu", 0, "cores"), ("cpu", 0, "sockets"), ("memory", 0, "dedicated")):
        known(change["after_unknown"], path)
    after = change["after"]
    require(dict(dimensions(after), baseline=size["baseline"]) == size, "plan-differs-from-request")
    if change["actions"] == ["create"]:
        return
    before = deepcopy(change["before"])
    old = dimensions(before)
    require(old["disksGiB"].keys() == size["disksGiB"].keys()
            and old["cores"] <= size["cores"] and old["memoryMiB"] <= size["memoryMiB"]
            and all(n <= size["disksGiB"][k] for k, n in old["disksGiB"].items()), "shrink-refused")
    before["cpu"][0]["cores"] = size["cores"]
    before["memory"][0]["dedicated"] = size["memoryMiB"]
    for disk in before["disk"]:
        disk["size"] = size["disksGiB"][disk["interface"]]
    require(before == after, "unrelated-change")


class Writer:
    def __init__(self, setup, environment):
        require(setup in OWNERS and re.fullmatch("[A-Za-z0-9-]+", environment), "bad-scope")
        self.setup, self.environment = setup, environment
        scope = Path(setup) / environment
        self.tier = TIER0.with_name(PREFIX + "tier-" + str(OWNERS[setup]))
        self.root = self.tier / "terraform/deployments" / setup
        self.authority = PROTECTION / "delegation" / scope
        self.protection = self.tier / ".terraform/protection" / scope
        self.state = self.tier / ".terraform/state" / scope / "terraform.tfstate"
        self.selection = self.protection / "selection.json"
        self.inputs = self.root / "terraform.tfvars.json"
        for path in (self.authority, self.state, self.protection, self.tier / ".terraform/plans",
                     self.tier / ".terraform/data" / scope, REGISTRY):
            require(path == path.resolve(), "unexpected-workspace-link")

    def snapshot(self):
        require(self.inputs.is_file() and (self.root / ".terraform.lock.hcl").is_file()
                and self.selection.is_file(), "missing-reviewed-input")
        files = [self.selection, self.tier / ".deployment-setups", self.tier / "scripts",
                 self.tier / "terraform/modules", self.root, self.tier / "ansible", TIER0 / "scripts",
                 *(SHARED / folder for folder in ("ansible", "scripts", "config", "templates"))]
        # Include common and environment-wide variable files outside the selected root.
        files.extend((self.tier / "terraform").glob("*.tfvars*"))
        previous = self.protection / "applied.json"
        require(not previous.exists() or (self.state.is_file() and self.state.stat().st_size > 0),
                "missing-prior-state")
        base = [sha(private(previous)) if previous.exists() else None,
                sha(self.state.read_bytes()) if self.state.is_file() else None]
        return {"configurationRevision": fingerprint(files, TIER0.parent),
                "acceptedBaseRevision": sha(json.dumps(base).encode()) if any(base) else "initial"}

    def admit(self, raw):
        require(0 < len(raw) <= MAX_BYTES, "invalid-request-size")
        req = parse_json(raw)
        require(req.keys() == {"project", "setup", "environment", "requesterIdentity", "changeId",
                               "acceptedBaseRevision", "configurationRevision", "securityProfileRevision", "members"},
                "unexpected-request-fields")
        self.ticket = sha(raw)
        self.run = self.authority / "runs" / self.ticket
        self.plan = self.tier / ".terraform/plans" / ("delegated-" + self.ticket + ".tfplan")
        self.projection = self.run / "capacity.tfvars.json"
        self.report = Path(str(self.plan) + ".capacity.json")
        require(self.run == self.run.resolve() and self.plan == self.plan.resolve(), "unexpected-run-link")
        rules = private(self.authority / "policy.json")
        grant = private(self.authority / "decision.json")
        policy, decision = parse_json(rules), parse_json(grant)
        now = datetime.now(timezone.utc)
        require(confirmed(decision, "authenticated", "granted", "scopePermitted",
                          "protectedBaselinePolicyRespected", "writerAuthorized")
                and timestamp(decision["validFrom"]) <= now < timestamp(decision["expiresAt"])
                and decision["requestSHA256"] == self.ticket and decision["policySHA256"] == sha(rules)
                and name(req["requesterIdentity"]) and isinstance(policy["requesters"], list)
                and decision["authenticatedRequester"] == req["requesterIdentity"] in policy["requesters"]
                and req["setup"] == policy["setup"] == self.setup
                and req["environment"] == policy["environment"] == self.environment
                and policy["executionIdentity"] == pwd.getpwuid(os.geteuid()).pw_name
                and all(name(req[k]) and req[k] == policy[k] for k in ("project", "securityProfileRevision")),
                "authorization-denied")
        self.env = {key: os.environ[key] for key in ("PATH", "HOME", *PROVIDER)}
        self.env["PYTHONDONTWRITEBYTECODE"] = "1"
        self.env["CONTROL_NODE_COLLECTIONS_MODE"] = "check"
        url = urlsplit(policy["providerUrl"])
        require(url.scheme == "https" and url.hostname and not url.username
                and policy["providerUrl"] == self.env[PROVIDER[0]]
                and policy["providerTokenId"] == self.env[PROVIDER[1]]
                and all(name(self.env[key]) for key in PROVIDER), "unexpected-provider")
        snapshot = self.snapshot()
        require(policy["configurationRevision"] == req["configurationRevision"]
                and all(req[k] == value for k, value in snapshot.items()), "stale-base-or-code")
        selected = read_json(self.selection)
        check_selection(selected, model())
        require(req["members"].keys() == selected["members"].keys()
                and selected["setup"] == self.setup and selected["environment"] == self.environment
                and selected["guestRequest"]["changeId"] == req["changeId"], "unapproved-owner-or-slots")
        # A re-serialized request has a new byte digest but still represents the same change.
        self.operation = self.authority / "attempts" / sha(req["changeId"].encode())
        require(self.operation == self.operation.resolve() and not self.operation.exists(), "used-change-id")
        self.authorization = {"policy": policy, "decision": decision}
        check_sizes(req["members"], policy["quota"], decision["availableAfterReserve"])
        registry = read_registry(REGISTRY)
        for key, size in req["members"].items():
            profile = selected["guestProfiles"][selected["memberProfiles"][key]]
            row = registry["revisions"][size["baseline"]]
            require(row["endpointSHA256"] == endpoint_hash(policy["providerUrl"])
                    and row["profileRevision"] == req["securityProfileRevision"]
                    and all(row[k] == profile[k] for k in ("templateVmid", "templateNode", "templateTitle", "revision")),
                    "unqualified-origin")
        self.binding = dict(snapshot, requestSHA256=self.ticket, policySHA256=sha(rules),
                            decisionSHA256=sha(grant), registrySHA256=registry["registrySHA256"])
        self.policy, self.selected, self.members, self.active = policy, selected, req["members"], registry["active"]
        self.revisions = registry["revisions"]
        self.inputs_json = project(read_json(self.inputs), self.members, selected)

    def check_member(self, member, change, variables):
        key, guest = member["key"], member["guest"]
        requested = self.members[key]
        check_delta(change, requested)
        attachment = {"bridge": guest["nic"]["bridge"], "vlanId": guest["nic"]["vlanId"]}
        require(isinstance(self.policy["attachments"], list) and attachment in self.policy["attachments"],
                "network-outside-policy")
        stores = {d["datastore"] for d in guest["disks"].values()} | {guest["initializationDatastore"]}
        stores.update(device["datastore"] for device in (guest["firmware"]["efi"], guest["firmware"]["tpm"])
                      if device)
        require(isinstance(self.policy["datastores"], list) and stores <= set(self.policy["datastores"]),
                "storage-outside-policy")
        if change["actions"] == ["create"]:
            previous = self.protection / "applied.json"
            if previous.exists():
                require(all(old["key"] != key and old["vmid"] != member["vmid"]
                            for old in read_json(previous)["members"]), "implicit-replacement")
            account, = change["after"]["initialization"][0]["user_account"]
            require(account["username"] == "automation" and account.get("password") in (None, "")
                    and account["keys"] == self.inputs_json["ssh_public_keys"]
                    and variables["ssh_public_keys"]["value"] == account["keys"]
                    and variables["ssh_public_key_files"]["value"] == [], "unexpected-guest-access")
            vmid = str(guest["templateVmid"])
            catalog = variables["proxmox_template_catalog"]["value"][vmid]
            require(self.active.get(vmid) == requested["baseline"]
                    and self.revisions[requested["baseline"]]["consumerSHA256"] == consumer_hash(catalog),
                    "inactive-or-different-template")
        else:
            # VMID alone cannot distinguish approvals after in-place template replacement.
            prior = read_json(self.protection / "applied.json")
            origin, = (m for m in prior["members"] if m["key"] == key)
            require(prior["setup"] == self.setup and prior["environment"] == self.environment
                    and origin["vmid"] == member["vmid"] and origin["name"] == member["name"]
                    and origin["guest"]["revision"] == requested["baseline"], "changed-origin")

    def reviewed(self):
        require(private(self.run / "empty.env") == b"" and parse_json(private(self.projection)) == self.inputs_json,
                "changed-input")
        plan_hash = sha(self.plan.read_bytes())
        work = self.tier / ".terraform/data" / self.setup / self.environment
        raw = subprocess.run(["terraform", "show", "-json", self.plan], cwd=self.root,
                             env=dict(self.env, TF_DATA_DIR=str(work)), stdin=subprocess.DEVNULL,
                             capture_output=True, check=True).stdout
        plan = parse_json(raw)
        variables = plan["variables"]
        require(not plan.get("resource_drift") and all(variables[k.lower()]["value"] == self.env[k]
                                                       for k in PROVIDER), "drift-or-credential-mismatch")
        members = guest_plan(plan, self.selected)
        expected = receipt(self.selected, members, plan["timestamp"], plan_hash, sha(self.selection.read_bytes()))
        require(read_json(self.report) == expected and sha(self.plan.read_bytes()) == plan_hash,
                "capacity-review-mismatch")
        changes = {r["change"]["after"]["vm_id"]: r["change"] for r in plan["resource_changes"]
                   if r["mode"] == "managed"}
        final = planned_resources(plan["planned_values"]["root_module"])
        planned = unique_fields((row["values"]["vm_id"], dimensions(row["values"])) for _, row in final
                                if row["mode"] == "managed")
        for member in members:
            change = changes[member["vmid"]]
            require(planned[member["vmid"]] == dimensions(change["after"]), "inconsistent-planned-capacity")
            self.check_member(member, change, variables)
        return dict(self.binding, planSHA256=plan_hash, reportSHA256=sha(self.report.read_bytes()),
                    projectionSHA256=sha(self.projection.read_bytes()))

    def deploy(self, action):
        command = ["bash", SHARED / "scripts/deploy.sh", self.setup, "--terraform-only",
                   "--var-file", self.projection, "--env-file", self.run / "empty.env", "--plan-file", self.plan]
        if self.environment != "prod":
            command.extend(["--env", self.environment])
        if action == "plan":
            command.append("--plan-only")
        subprocess.run(command, cwd=self.tier, env=dict(self.env, HOMELAB_DELEGATED_REQUEST=self.ticket),
                       stdin=subprocess.DEVNULL, capture_output=True, check=True)

    def verify(self, plan):
        # Called by deploy.sh with the tier workspace locked. The parent still holds registry_lock.
        ticket = os.environ["HOMELAB_DELEGATED_REQUEST"]
        require(digest(ticket), "missing-protected-context")
        self.admit(private(self.authority / "runs" / ticket / "request.json"))
        require(self.ticket == ticket and self.plan == plan, "unexpected-plan")
        reviewed = self.reviewed()
        require(reviewed == parse_json(private(self.run / "review.json")), "changed-plan-or-approval")
        self.admit(private(self.run / "request.json"))
        require(all(reviewed[k] == value for k, value in self.binding.items()), "expired-review")
        # A partial write requires an operator to reconcile and issue a new request.
        self.operation.parent.mkdir(mode=0o700, exist_ok=True)
        with self.operation.open("x") as record:
            record.write(self.ticket + "\n")
        (self.run / "attempted").touch(exist_ok=False)

    def execute(self, action, raw):
        self.admit(raw)
        if action == "plan":
            self.run.mkdir(parents=True, mode=0o700)
            (self.run / "request.json").write_bytes(raw)
            (self.run / "empty.env").touch()
            write_private(self.run / "authorization.json", self.authorization)
            write_private(self.projection, self.inputs_json)
            self.deploy(action)
            reviewed = self.reviewed()
            self.admit(raw)
            require(all(reviewed[k] == value for k, value in self.binding.items()), "changed-during-review")
            write_private(self.run / "review.json", reviewed)
        else:
            require(private(self.run / "request.json") == raw and not (self.run / "attempted").exists()
                    and self.reviewed() == parse_json(private(self.run / "review.json")), "unapproved-apply")
            self.deploy(action)
            observed = read_json(self.protection / "applied.json")
            instant = timestamp(observed.pop("appliedAt"))
            require((self.run / "attempted").is_file() and observed == read_json(self.report)
                    and timestamp(observed["plannedAt"]) <= instant <= datetime.now(timezone.utc), "unconfirmed-write")
            write_private(self.run / "completed.json", dict(self.binding, planSHA256=observed["planSHA256"],
                                                            appliedAt=instant.isoformat()))
        return {"requestSHA256": self.ticket, "status": "planned" if action == "plan" else "applied"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("snapshot", "plan", "apply", "verify"))
    parser.add_argument("--setup", choices=OWNERS, required=True)
    parser.add_argument("--environment", required=True)
    parser.add_argument("--plan", type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        writer = Writer(args.setup, args.environment)
        if args.action == "verify":
            writer.verify(args.plan)
            return 0
        with registry_lock(REGISTRY):
            result = (writer.snapshot() if args.action == "snapshot"
                      else writer.execute(args.action, sys.stdin.buffer.read(MAX_BYTES + 1)))
        print(json.dumps(result, sort_keys=True))
        return 0
    except (ValueError, KeyError, TypeError, IndexError, AttributeError, OSError, subprocess.SubprocessError,
            RecursionError, OverflowError):
        # Never forward Terraform output, local paths, command arguments or private evidence to a requester.
        print('{"status":"refused"}', file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
