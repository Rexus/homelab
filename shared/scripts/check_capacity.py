#!/usr/bin/env python3
"""Check the capacity selected for a guest root or assess private operational evidence offline."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import sys
import tempfile

from guest_plan import check_receipt_profile, planned_guest
from check_restoration import assess_restoration, parse_json, plan_ready, read_json
from proxmox_capacity import (Rejected, check_freshness, check_observation, check_plan, host_slots,
                              known, name, planned_resources, require, timestamp, unique_fields, valid_id)
from quorum import quorum_retained, voting_retained


VM = "proxmox_virtual_environment_vm"
GUESTS = ("cache", "intake")
HERE = Path(__file__).resolve().parent


def model():
    # Upstream checks the publication directly. Shared carries only its checked projection.
    if HERE.parent.name == "shared" and (HERE.parents[1] / "architecture/model").is_dir():
        sys.path.insert(0, str(HERE.parents[1] / "scripts/skyview"))
        from capacity_projection import published_model
        return published_model(HERE.parents[1])
    return read_json(HERE / "capacity-model.json")


def digest(value):
    return isinstance(value, str) and re.fullmatch("[0-9a-f]{64}", value) is not None


def approved_hosts(record):
    nodes = host_slots(record, len(record["hosts"]))
    return {node: row["physicalHostId"] for node, row in zip(nodes, record["hosts"])}


def topology_digest(selected):
    """Bind the evaluator result to the approved population and physical identities."""
    topology = selected["topology"]
    fields = {k: selected[k] for k in ("environment", "modelSourcesSHA256")}
    fields.update(profile=topology["profile"], hostCount=topology["hostCount"],
                  hosts=sorted(selected["hosts"], key=lambda host: host["nodeName"]))
    return sha256(json.dumps(fields, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def check_topology(selected, baseline, *, require_native=True):
    topology = selected["topology"]
    count, profile = topology["hostCount"], topology["profile"]
    require(profile in ("ha", "maintenance") and valid_id(count)
            and topology.keys() <= {"profile", "hostCount", "native"}, "invalid-topology")
    if not require_native:  # Input to the upstream native evaluator, never a deployment check.
        return
    floor = baseline["topologyMinimums"][profile]
    evidence = topology.get("native", {})
    require(valid_id(floor) and count == len(selected["hosts"]) >= floor
            and baseline["oneHostFailureBudget"] == 1
            and evidence.get("predicate") == "PlatformConfiguration::TopologyAllowed"
            and evidence.get("passed") is True
            and evidence.get("inputSHA256") == topology_digest(selected),
            "unverified-or-stale-topology")


def check_selection(selected, baseline, *, require_native=True):
    setup, claim = selected["setup"], selected["claim"]
    require(name(selected["environment"]) and digest(selected["modelSourcesSHA256"])
            and selected["modelSourcesSHA256"] == baseline["modelSourcesSHA256"],
            "stale-or-unidentified-selection")
    hosts = approved_hosts(selected)
    require(hosts and all(row.keys() == {"nodeName", "physicalHostId"}
                          and re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.-]*", row["nodeName"])
                          for row in selected["hosts"]),
            "invalid-eligible-hosts")
    if "topology" in selected:
        check_topology(selected, baseline, require_native=require_native)
    plan = selected["restorationPlan"]
    require(plan_ready(plan) and plan["affectedService"] == setup
            and plan["scenario"] == ("host-loss" if setup == "hosts" else "vm-loss"),
            "missing-or-mismatched-restoration-plan")
    if setup == "hosts":
        require(claim == "ha" and "members" not in selected and "rule" not in selected
                and ("topology" in selected or len(hosts) == baseline["hostCount"] >= 3)
                and baseline["oneHostFailureBudget"] == 1,
                "unexpected-host-baseline")
        return
    request = selected.get("guestRequest", {})
    require(name(request.get("changeId")) and valid_id(request.get("maxObservationAgeSeconds"))
            and valid_id(request.get("ownerTier")) and request["ownerTier"] == (2 if setup == "cache" else 1)
            and confirmed(request, "permitted", "profileAccepted", "providersReady"),
            "missing-or-unapproved-guest-request")
    members = selected["members"]
    profiles = selected.get("guestProfiles", {})
    choices = selected.get("memberProfiles", {})
    require(isinstance(choices, dict) and isinstance(profiles, dict)
            and choices.keys() == members.keys() and all(name(choice) and isinstance(profiles.get(choice), dict)
                                                         for choice in choices.values()), "missing-guest-profile")
    require(isinstance(members, dict) and all(name(k) and valid_id(v) and 100 <= v <= 999999999
                                             for k, v in members.items())
            and len(set(members.values())) == len(members) <= len(hosts), "invalid-member-selection")
    if setup == "intake":
        require(set(members) == {"intake-1"} and claim == "standalone", "unexpected-publication-selection")
    else:
        require(setup == "cache" and claim in ("standalone", "redundant"), "unexpected-cache-claim")
    if claim == "standalone":
        require(len(members) == 1 and "rule" not in selected, "unexpected-standalone-selection")
    else:
        require(len(members) >= 2 and re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", selected.get("rule", "")),
                "missing-protected-group")


def guest_identity(values):
    clone, = values["clone"]
    require(valid_id(values["vm_id"]) and name(values["name"]) and name(values["node_name"])
            and values["template"] is False and values["started"] is True
            and clone["full"] is True and valid_id(clone["vm_id"]), "invalid-vm-or-full-clone")
    return values["vm_id"], values["name"], values["node_name"], clone["vm_id"]


def managed(records):
    for row in records:
        if row["mode"] == "data":
            continue
        require(row["mode"] == "managed" and row["type"] == VM and row["name"] == "this"
                and row["provider_name"] == "registry.terraform.io/bpg/proxmox",
                "unexpected-resource-or-provider")
        yield row["address"], row


def guest_plan(plan, selected):
    require(re.fullmatch(r"1\.\d+", plan["format_version"]) and plan["complete"] is True
            and plan["errored"] is False and not plan.get("deferred_changes")
            and timestamp(plan["timestamp"]) <= datetime.now(timezone.utc), "unsupported-or-incomplete-plan")
    variables = plan["variables"]
    inputs, expected = variables["vm_instances"]["value"], selected["members"]
    require(inputs.keys() == expected.keys() and variables["lxc_instances"]["value"] == {},
            "unexpected-input-population")
    final = list(planned_resources(plan["planned_values"]["root_module"]))
    parents = unique_fields((row["address"], parent) for parent, row in final if row["mode"] == "managed")
    resources = unique_fields(managed(row for _, row in final))
    changes = unique_fields(managed(plan["resource_changes"]))
    require(resources.keys() == changes.keys() and len(resources) == len(expected), "incomplete-resource-set")
    members = []
    for key, vmid in sorted(expected.items()):
        module = "module.vms[" + json.dumps(key, ensure_ascii=False) + "]"
        address = module + "." + VM + ".this"
        require(parents.get(address) == module, "unexpected-module-or-resource-address")
        change = changes[address]
        delta = change["change"]
        require(not change.get("previous_address") and not change.get("deposed") and delta.get("importing") is None
                and delta["actions"] in (["create"], ["update"], ["no-op"]), "unsafe-member-change")
        for path in (("vm_id",), ("name",), ("node_name",), ("template",), ("started",),
                     ("clone", 0, "vm_id"), ("clone", 0, "full")):
            known(delta["after_unknown"], path)
        identity = guest_identity(resources[address]["values"])
        actual, guest, node, source = identity
        require(identity == guest_identity(delta["after"]) and valid_id(inputs[key]["vm_id"])
                and actual == vmid == inputs[key]["vm_id"] and source not in expected.values()
                and inputs[key].get("full_clone", True) is True, "inconsistent-guest-plan")
        if delta["actions"] != ["create"]:
            before = delta["before"]
            require(before["vm_id"] == vmid and before["name"] == guest and before["template"] is False,
                    "changed-guest-identity")
        profile = selected["guestProfiles"][selected["memberProfiles"][key]]
        detail = planned_guest(resources[address]["values"], delta, variables, key, profile, resources=final)
        require(selected["setup"] != "intake" or "scsi1" in detail["disks"], "missing-publication-workspace")
        members.append({"key": key, "vmid": vmid, "name": guest, "node": node, "guest": detail})
    return members


def receipt(selected, members, planned_at, plan_sha, binding_sha):
    require(digest(plan_sha) and timestamp(planned_at) <= datetime.now(timezone.utc), "invalid-plan-identity")
    nodes = check_plan(members, selected["claim"])
    require(unique_fields((m["key"], m["vmid"]) for m in members) == selected["members"]
            and all(name(m["name"]) for m in members)
            and len({m["name"].casefold() for m in members}) == len(members)
            and set(nodes.values()) <= approved_hosts(selected).keys(), "unexpected-plan-members-or-placement")
    addresses = [m["guest"]["nic"]["address"].split("/")[0] for m in members]
    require(len(set(addresses)) == len(members), "duplicate-guest-ip")
    hashes = {"planSHA256": plan_sha, "bindingSHA256": binding_sha}
    groups = {}
    if selected["claim"] == "redundant":
        groups[selected["rule"]] = {"members": selected["members"], "hosts": selected["hosts"], **hashes}
    return {**{k: selected[k] for k in ("setup", "environment", "claim", "modelSourcesSHA256")},
            **hashes, "plannedAt": planned_at, "members": members, "proxmox_ha_protection": groups,
            "changeId": selected["guestRequest"]["changeId"], "ownerTier": selected["guestRequest"]["ownerTier"]}


def write_private(path, data, *inputs):
    require(all(path.resolve() != source.resolve() for source in inputs), "unsafe-output-path")
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as out:
        temporary = Path(out.name)
        try:
            print(json.dumps(data, sort_keys=True, indent=2), file=out)
            out.close()
            os.replace(temporary, path)
        finally:
            temporary.unlink(missing_ok=True)


def applied(args):
    report = read_json(args.report)
    require(digest(report["planSHA256"]) and digest(report["bindingSHA256"]), "invalid-plan-receipt")
    now = datetime.now(timezone.utc)
    if args.check:
        record = read_json(args.check)
        instant = timestamp(record.pop("appliedAt"))
        require(record == report and timestamp(report["plannedAt"]) <= instant <= now, "superseded-apply")
    else:
        require(timestamp(report["plannedAt"]) <= now, "future-plan")
        write_private(args.output, {**report, "appliedAt": now.isoformat()}, args.report)
    return {"applyReceipt": "matched" if args.check else "recorded"}


def confirmed(data, *fields):
    return all(data.get(field) is True for field in fields)


def host_state(sample, hosts, voting=None):
    rows = unique_fields((row["nodeName"], row) for row in sample["hosts"])
    require(rows.keys() == hosts.keys() and all(type(row.get("online")) is bool for row in rows.values()),
            "incomplete-host-inventory")
    online = {key for key, row in rows.items() if row["online"]}
    remaining = len(online)
    if voting is None:
        # The original host-only selection assumes one vote per approved host.
        quorate = quorum_retained(len(hosts), len(hosts) // 2 + 1, remaining)
    else:
        quorate = voting_retained(voting, hosts, online=online, external_reachable=sample.get("externalVotes", {}))
    service = quorate and confirmed(
        sample, "quorate", "writerSafe", "storageAvailable", "networkAvailable", "affectedServicesVerified")
    qualified = (service and remaining == len(hosts) and confirmed(
        sample, "fencingConfirmed", "placementVerified", "storageHealthy", "capacityVerified")
        and all(confirmed(row, "caughtUp") and row.get("releasedForPlacement", True) is True
                for row in rows.values()))
    return remaining, service, qualified


def pool_requalified(sample, selected, binding, age, as_of, *, selection_path, baseline,
                     receipt, observation, incident_start):
    """Re-evaluate the exact reviewed deployment and its provider evidence at the sample boundary."""
    if not receipt or not observation:
        return False
    from check_workload import verify_readback
    from hardware_sizing import policy
    try:
        if not voting_retained(
                selected["voting"], approved_hosts(selected), losses=policy(selected)["unavailable"],
                online={host["nodeName"] for host in sample["hosts"] if host["online"]},
                external_reachable=sample.get("externalVotes", {})):
            return False
        saved, observed = receipt.read_bytes(), observation.read_bytes()
        if (sample.get("poolReceiptSHA256") != sha256(saved).hexdigest()
                or sample.get("poolObservationSHA256") != sha256(observed).hexdigest()):
            return False
        proof = verify_readback(selection_path, saved, observed, baseline, as_of=as_of)
        check_freshness(proof, timestamp(proof["appliedAt"]), min(age, selected["maxAgeSeconds"]), as_of=as_of)
        instant = timestamp(proof["observedAt"])
        if "hardware" in selected:
            # A new outer record cannot refresh older per-host or Ceph observations.
            earliest = timestamp(incident_start) if incident_start is not None else timestamp(proof["appliedAt"])
            check_freshness({"observedAt": proof["inventoryObservedFrom"]}, earliest,
                            min(age, selected["maxAgeSeconds"]), as_of=as_of)
        return (proof["status"] == "matched" and proof["poolSHA256"] == binding
                and proof["modelSourcesSHA256"] == selected["modelSourcesSHA256"]
                and proof["topologySHA256"] == topology_digest(selected)
                and proof["receiptSHA256"] == sample["poolReceiptSHA256"]
                and proof["observationSHA256"] == sample["poolObservationSHA256"]
                and instant <= timestamp(sample["observedAt"])
                and (incident_start is None or instant >= timestamp(incident_start)))
    except (OSError, KeyError, TypeError, ValueError, IndexError, AttributeError, OverflowError, RecursionError):
        # An absent, stale or conflicting pool proof cannot erase independent survivor evidence.
        return False


def has_ceph(selected):
    return any(store.get("kind") == "ceph" for store in selected.get("storage", {}).values())


def first_host_returned(sample, selected, incident, pool=None):
    """The failed host must be usable again. Other hosts or services may still be recovering."""
    hosts = approved_hosts(selected)
    failed = incident["failedHosts"]
    returned = incident["firstHost"]["nodeName"]
    if (not isinstance(failed, list) or not all(name(node) for node in failed)
            or len(failed) != len(set(failed)) or not set(failed) <= hosts.keys() or returned not in failed):
        return False
    rows = {host["nodeName"]: host for host in sample["hosts"]}
    online = {key for key, row in rows.items() if row["online"] and row.get("releasedForPlacement", True) is True}
    # Keep every other failed host out of the vote and storage sets at the first return.
    online.difference_update(set(failed) - {returned})
    if "maintenanceTarget" in incident:
        # A planned absence is neither a failed host nor a source of restored quorum.
        target = incident["maintenanceTarget"]
        if (selected["topology"]["profile"] != "maintenance" or not name(target)
                or target not in hosts or target in failed or rows[target].get("releasedForPlacement") is not False):
            return False
        online.discard(target)
    if not (confirmed(rows[returned], "online", "caughtUp", "releasedForPlacement")
            and confirmed(sample, "quorate", "writerSafe", "fencingConfirmed", "networkAvailable", "storageAvailable")
            and voting_retained(selected["voting"], hosts, online=online,
                                external_reachable=sample.get("externalVotes", {}))):
        return False
    if has_ceph(selected):
        from check_workload import verify_receipt
        from outage_analysis import verify_return_capacity
        if not pool or not pool["receipt"]:
            return False
        raw = pool["receipt"].read_bytes()
        if sample.get("poolReceiptSHA256") != sha256(raw).hexdigest():
            return False
        _, review = verify_receipt(pool["selection_path"], raw, pool["baseline"], as_of=timestamp(sample["observedAt"]))
        return verify_return_capacity(selected, sample, incident, online, review)
    return True


def first_host_verdict(plan, incident, qualified):
    """Apply the shared SLA clock, scope and prior-miss rules to a separate repair milestone."""
    deadline = plan["sla"].get("firstHostDeadlineSeconds")
    if not valid_id(deadline) or deadline > plan["sla"]["protectionDeadlineSeconds"]:
        return "open"
    # Reuse the non-service milestone evaluator without changing the full protection verdict.
    target = dict(plan, protectionProbe="first-host-return",
                  sla=dict(plan["sla"], protectionDeadlineSeconds=deadline))
    record = dict(incident, protection=incident.get("firstHost"))
    return assess_restoration(target, record, protection_qualified=qualified)["protectionVerdict"]


def management_continuity(sample, selected, incident):
    """True for a covered interval, False for a confirmed break, None for incomplete evidence."""
    from ceph_capacity import manager_hosts
    managers = manager_hosts(selected, approved_hosts(selected))
    readings = sample["cephManagement"]
    start, end = incident["startedAt"], incident["observedAt"]
    if timestamp(start) >= timestamp(end):
        return None
    # A recovered daemon or one still held for maintenance cannot witness the outage.
    online = {h["nodeName"] for h in sample["hosts"] if h["online"] and h.get("releasedForPlacement", True) is True}
    online.difference_update(incident["failedHosts"])
    online.discard(incident.get("maintenanceTarget"))
    covered = readings.keys() == managers.keys()
    for domain, hosts in managers.items():
        row = readings.get(domain)
        if not isinstance(row, dict) or row.get("since") != start or row.get("through") != end:
            covered = False
            continue
        if any(row.get(key) is False for key in ("available", "probePassed", "uninterrupted")):
            return False
        if not (row.get("activeHost") in hosts and row["activeHost"] in online
                and confirmed(row, "available", "probePassed", "uninterrupted")
                and type(row.get("missedSamples")) is int and row["missedSamples"] == 0):
            covered = False
    return True if covered else None


def management_verdict(plan, incident, continuity):
    """Use the incident's SLA scope with zero permitted management interruption."""
    target = dict(plan, serviceProbe="ceph-management-continuity", sla=dict(plan["sla"], serviceDeadlineSeconds=0))
    milestone = incident.get("management")
    if not isinstance(milestone, dict):
        return "open"
    if continuity is False or milestone.get("continuous") is False:
        milestone = dict(milestone, priorMiss=True)
    return assess_restoration(target, dict(incident, service=milestone),
                              service_qualified=continuity is True)["serviceVerdict"]


def guest_state(sample, selected, report, since, age, as_of):
    hosts = approved_hosts(sample)
    expected = {m["vmid"]: m["name"] for m in report["members"]}
    guests = unique_fields((row["vmid"], row) for row in sample["proxmox"])
    require(guests.keys() <= expected.keys() and all(
        valid_id(vmid) and row["type"] == "qemu" and row["template"] is False
        and row["name"] == expected[vmid] and row["status"] in ("running", "stopped")
        and row["node"] in hosts for vmid, row in guests.items()),
        "unrecognized-provider-identity-or-placement")
    running = {vmid: vm for vmid, vm in guests.items() if vm["status"] == "running"}
    if selected["setup"] == "cache":
        owners = [vmid for vmid, vm in running.items() if vm.get("vipOwner") is True]
        service = (len(owners) == 1 and all(type(vm.get("vipOwner")) is bool for vm in guests.values())
                   and sum(vm["vipOwner"] for vm in guests.values()) == 1
                   and confirmed(sample, "sameVip", "coldRetrieval", "denial", "noBypass"))
        safeguards = (all(confirmed(vm, "policyChecked") for vm in running.values())
                      and (selected["claim"] == "standalone"
                           or all(confirmed(vm, "takeoverReady") for vm in running.values())))
    else:
        service = bool(running) and confirmed(sample, "workspaceMounted", "authorizedWriter",
                                              "freshPublication", "readerVerified", "invalidRefused")
        safeguards = confirmed(sample, "independentRecovery")
    qualified = (running.keys() == expected.keys() and safeguards and confirmed(sample, "recoveryInputsVerified")
                 and all(confirmed(vm, "independentDisk", "networkVerified", "storageHealthy")
                         for vm in running.values()))
    if qualified:
        try:
            check_observation(sample, report["members"], selected["claim"], report["planSHA256"],
                              report["bindingSHA256"], since, age, as_of=as_of)
            if selected["claim"] == "redundant":
                ha = sample["ha"]
                qualified = (ha["rules"][0]["rule"] == selected["rule"]
                             and timestamp(ha["observedAt"]) <= timestamp(sample["observedAt"]))
        except (Rejected, KeyError, TypeError, AttributeError):
            # Service probes remain useful even if the group has lost its protection.
            qualified = False
    return len(running), service, qualified


def assess_sample(raw, selected, binding, report, age, *, as_of=None, pool=None):
    sample = parse_json(raw)
    since = timestamp(report["appliedAt"]) if report else datetime.min.replace(tzinfo=timezone.utc)
    check_freshness(sample, since, age, as_of=as_of)
    require(sample["bindingSHA256"] == binding and confirmed(sample, "inventoryComplete")
            and approved_hosts(sample).items() <= approved_hosts(selected).items(), "unmatched-physical-inventory")
    if report:
        require(sample["planSHA256"] == report["planSHA256"], "wrong-plan-observation")
        remaining, service, protection = guest_state(sample, selected, report, since, age, as_of)
    elif "topology" in selected:
        remaining, service, protection = host_state(sample, approved_hosts(selected), selected.get("voting") or {})
        protection = protection and pool is not None and pool_requalified(
            sample, selected, binding, age, as_of, **pool)
    else:
        remaining, service, protection = host_state(sample, approved_hosts(selected))
    result = {"remaining": remaining, "serviceQualified": service, "protectionQualified": protection,
              "repairPrerequisitesMet": confirmed(sample, "recoveryAuthorized", "safePathConfirmed"),
              "observationSHA256": sha256(raw).hexdigest(), "observedAt": sample["observedAt"]}
    if not report and "topology" in selected and protection:
        result.update(poolReceiptSHA256=sample["poolReceiptSHA256"],
                      poolObservationSHA256=sample["poolObservationSHA256"])
    return result


def check_applied(selected, binding, report):
    expected = receipt(selected, report["members"], report["plannedAt"], report["planSHA256"], binding)
    require(report == {**expected, "appliedAt": report["appliedAt"]}
            and timestamp(report["plannedAt"]) <= timestamp(report["appliedAt"]), "wrong-apply-receipt")
    for member in report["members"]:
        profile = selected["memberProfiles"][member["key"]]
        check_receipt_profile(member["guest"], selected["guestProfiles"][profile])


def observe(args, selected, binding, baseline):
    require(valid_id(args.max_observation_age), "missing-observation-lifetime")
    report = None
    if selected["setup"] in GUESTS:
        require(args.receipt, "missing-applied-receipt")
        report = read_json(args.receipt)
        check_applied(selected, binding, report)
    else:
        require(not args.receipt, "unexpected-guest-receipt")
    incident = read_json(args.incident) if args.incident else None
    current_pool = first_pool = None
    current = (getattr(args, "pool_receipt", None), getattr(args, "pool_observation", None))
    first = (getattr(args, "protection_pool_receipt", None), getattr(args, "protection_pool_observation", None))
    first_host = getattr(args, "first_host_observation", None)
    management = getattr(args, "management_observation", None)
    sized = selected["setup"] == "hosts" and "topology" in selected and "sizing" in selected
    ceph = sized and has_ceph(selected)
    require(not management or (ceph and args.incident), "unexpected-management-evidence")
    require(not first_host or (sized and args.incident), "unexpected-first-host-evidence")
    if selected["setup"] == "hosts" and "topology" in selected:
        require(not any(first) or args.incident, "missing-incident")
        current_pool = dict(selection_path=args.selection, baseline=baseline,
                            receipt=current[0], observation=current[1],
                            incident_start=incident.get("startedAt") if incident else None)
        first_pool = dict(current_pool, receipt=first[0], observation=first[1]) if any(first) else current_pool
    else:
        require(not any(current + first), "unexpected-pool-evidence")
    raw = args.observation.read_bytes()
    result = assess_sample(raw, selected, binding, report, args.max_observation_age, pool=current_pool)
    result["accepted"] = result["serviceQualified"] and result["protectionQualified"]
    count = len(selected["members"] if report else selected["hosts"])
    result.update(selectedClaim=selected["claim"], selectedCount=count, bindingSHA256=binding,
                  sla={"verdict": "not-assessed"})
    result["protectionState"] = ("qualified" if result["protectionQualified"] else
                                 "degraded" if result["remaining"] < count else "unconfirmed")
    if report:
        result["planSHA256"] = report["planSHA256"]
    if args.incident:
        current_event = parse_json(raw).get("startEventIdentity")

        def qualifies(kind, path):
            # A later healthy readback cannot establish an earlier first return.
            try:
                evidence = path.read_bytes() if path else raw
                sample = parse_json(evidence)
                milestone = incident[kind]
                # Continuity starts at the fault. The interval probe is read at the current observation.
                captured = incident["observedAt"] if kind == "management" else milestone["verifiedAt"]
                if kind == "service" and milestone.get("continuous") is True:
                    # A lost sole guest has no surviving path. A full, repaired set proves no continuity.
                    if (selected["claim"] == "standalone"
                            or timestamp(milestone["verifiedAt"]) != timestamp(incident["startedAt"])):
                        return False
                if (current_event != incident["startEventIdentity"]
                        or incident["observedAt"] != result["observedAt"]
                        or sample["startEventIdentity"] != incident["startEventIdentity"]
                        or sample["observedAt"] != captured
                        or milestone["evidenceRef"] != sha256(evidence).hexdigest()):
                    return None
                # Check the retained sample at its own capture time. The current sample must be fresh.
                checked = assess_sample(evidence, selected, binding, report, args.max_observation_age,
                                        as_of=timestamp(captured),
                                        pool=first_pool if kind == "protection" else None)
                if kind == "firstHost":
                    return first_host_returned(sample, selected, incident, first_pool)
                if kind == "management":
                    check_freshness(sample, timestamp(incident["startedAt"]), selected["maxAgeSeconds"])
                    return management_continuity(sample, selected, incident)
                if kind == "service" and milestone.get("continuous") is True and checked["remaining"] >= count:
                    return False
                return checked[kind + "Qualified"]
            except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError, OverflowError):
                return None

        result["sla"] = assess_restoration(
            selected["restorationPlan"], incident,
            service_qualified=qualifies("service", args.service_observation),
            protection_qualified=qualifies("protection", args.protection_observation))
        if sized:
            sla = result["sla"]
            first_result = first_host_verdict(selected["restorationPlan"], incident, qualifies("firstHost", first_host))
            sla["firstHostVerdict"] = first_result
            if first_result == "missed":
                sla["verdict"] = "missed"
            elif sla["verdict"] == "met" and (first_result != "met" or
                    timestamp(incident["firstHost"]["verifiedAt"]) > timestamp(incident["protection"]["verifiedAt"])):
                sla["verdict"] = "open"
            if ceph:
                status = management_verdict(selected["restorationPlan"], incident, qualifies("management", management))
                sla["managementVerdict"] = status
                if status == "missed" or sla["verdict"] == "met":
                    sla["verdict"] = status
        elif selected["setup"] == "hosts" and "maintenanceTarget" in incident and result["sla"]["verdict"] == "met":
            # The original host-only selection has no interrupted-maintenance scope.
            result["sla"]["verdict"] = "open"
        result["accepted"] &= result["sla"]["verdict"] == "met"
    else:
        require(not (args.service_observation or args.protection_observation), "missing-incident")
    return result


def run(args):
    if args.command == "applied":
        return applied(args)
    raw = args.selection.read_bytes()
    selected, binding = parse_json(raw), sha256(raw).hexdigest()
    baseline = model()
    check_selection(selected, baseline)
    if args.command == "plan":
        require(selected["setup"] == args.setup and selected["environment"] == args.environment,
                "wrong-setup-or-environment")
        plan = parse_json(sys.stdin.buffer.read())
        members = guest_plan(plan, selected)
        require(args.plan_file.is_file() and args.plan_file.stat().st_size, "missing-plan-file")
        plan_sha = sha256(args.plan_file.read_bytes()).hexdigest()
        result = receipt(selected, members, plan["timestamp"], plan_sha, binding)
        write_private(args.output, result, args.selection, args.plan_file)
        return {"plan": "passed", "claim": selected["claim"], "memberCount": len(members),
                "planSHA256": plan_sha, "bindingSHA256": binding}
    return observe(args, selected, binding, baseline)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    plan = commands.add_parser("plan", help="Read the complete terraform show -json on stdin")
    plan.add_argument("--selection", required=True, type=Path)
    plan.add_argument("--setup", required=True, choices=GUESTS)
    plan.add_argument("--environment", required=True)
    plan.add_argument("--plan-file", required=True, type=Path)
    plan.add_argument("--output", required=True, type=Path)
    apply = commands.add_parser("applied", help="Record a successful apply or match it on a retry")
    apply.add_argument("--report", required=True, type=Path)
    target = apply.add_mutually_exclusive_group(required=True)
    target.add_argument("--output", type=Path)
    target.add_argument("--check", type=Path)
    evidence = commands.add_parser("observe", help="Check fresh provider and service evidence")
    evidence.add_argument("--selection", required=True, type=Path)
    evidence.add_argument("--receipt", type=Path, help="Applied guest receipt, omitted for hosts")
    evidence.add_argument("--pool-receipt", type=Path, help="Applied pool review for the explicit host topology")
    evidence.add_argument("--pool-observation", type=Path, help="Post-apply provider evidence for that review")
    evidence.add_argument("--protection-pool-receipt", type=Path, help="Retained review at first protection return")
    evidence.add_argument("--protection-pool-observation", type=Path, help="Readback at first protection return")
    evidence.add_argument("--first-host-observation", type=Path, help="Retained sample at first failed host return")
    evidence.add_argument("--management-observation", type=Path, help="Ceph continuity through the current sample")
    evidence.add_argument("--observation", required=True, type=Path)
    evidence.add_argument("--max-observation-age", required=True, type=int, help="Approved lifetime in seconds")
    evidence.add_argument("--incident", type=Path, help="Service and protection milestones plus first return for a sized host pool")
    for milestone in ("service", "protection"):
        evidence.add_argument(f"--{milestone}-observation", type=Path, help="Retained first verified sample")
    try:
        result = run(cli.parse_args(argv))
    except Rejected as error:
        result = {"accepted": False, "reason": str(error)}
    except (OSError, ValueError, TypeError, KeyError, IndexError, AttributeError, OverflowError, RecursionError):
        # A Terraform error can include protected fields. Never echo input data.
        result = {"accepted": False, "reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps(result, sort_keys=True))
    return int(not result.get("accepted", True))


if __name__ == "__main__":
    raise SystemExit(main())
