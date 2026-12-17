#!/usr/bin/env python3
"""Release the exact approved guests to their configuration play only after independent readback."""

import argparse
from datetime import datetime, timezone
from hashlib import sha256
from ipaddress import IPv4Interface
import json
from pathlib import Path

from check_capacity import GUESTS, approved_hosts, check_applied, check_selection, model, write_private
from check_restoration import parse_json, read_json
from guest_targets import check_targets
from proxmox_capacity import (Rejected, check_freshness, name, normalized_mac, provider_mac,
                              require, timestamp, unique_fields, valid_id)


def exact(observed, expected):
    """JSON booleans, integers and strings are distinct. In particular 1 cannot confirm a safeguard."""
    return json.dumps(observed, sort_keys=True) == json.dumps(expected, sort_keys=True)


def by_member(rows, members):
    require(isinstance(rows, list) and all(isinstance(row, dict) and name(row.get("inventoryName"))
                                           for row in rows), "invalid-guest-inventory")
    indexed = unique_fields((row["inventoryName"], row) for row in rows)
    require(indexed.keys() == members.keys(), "unexpected-guest-population")
    return indexed


def check_storage(expected, vm, guest, volumes, sources):
    clone = vm["clone"]
    require(clone["full"] is True and name(clone["sourceVolumeId"])
            and all(exact(clone[k], expected[k]) for k in ("templateVmid", "templateNode", "templateTitle", "revision")),
            "unqualified-template-or-linked-copy")
    sources.add(clone["sourceVolumeId"])
    disks = vm["disks"]
    require(disks.keys() == expected["disks"].keys() and guest["bootDisk"] == "scsi0"
            and guest["diskSizesGiB"].keys() == disks.keys()
            and vm["initializationDatastore"] == expected["initializationDatastore"], "disk-attachment-mismatch")
    for slot, plan in expected["disks"].items():
        disk = disks[slot]
        volume = disk["volumeId"]
        require(name(volume) and volume not in volumes and disk["backingVolumeId"] is None
                and disk["datastore"] == plan["datastore"] and valid_id(disk["sizeGiB"])
                and valid_id(guest["diskSizesGiB"][slot])
                and disk["sizeGiB"] == guest["diskSizesGiB"][slot] == plan["sizeGiB"],
                "unexpected-disk-size-volume-or-backing")
        volumes.add(volume)


def check_profile(expected, vm, guest, volumes):
    firmware = expected["firmware"]
    require(exact(vm["firmware"], firmware) and guest["bootMode"] == (
        "uefi" if firmware["bios"] == "ovmf" else "bios")
        and guest["secureBoot"] is expected["secureBoot"], "boot-profile-mismatch")
    require(expected["agentEnabled"] is True and vm["agentEnabled"] is True
            and guest["agentRunning"] is True, "agent-or-channel-unavailable")
    tpm = firmware["tpm"]
    if tpm is None:
        require(vm["tpmStateId"] is None and vm["tpmCreatedForVmid"] is None
                and guest["tpmVersion"] is None, "unexpected-tpm")
    else:
        state = vm["tpmStateId"]
        require(name(state) and state not in volumes and valid_id(vm["tpmCreatedForVmid"])
                and vm["tpmCreatedForVmid"] == vm["vmid"] and guest["tpmVersion"] == tpm["version"],
                "unconfirmed-private-tpm")
        volumes.add(state)


def check_attachment(member, vm, guest, macs, aliases):
    nic = member["guest"]["nic"]
    mac = provider_mac(vm, {
        "name": member["name"], "bridge": nic["bridge"], "vlan_id": nic["vlanId"],
        "nic_firewall": nic["firewall"], "mac": nic["mac"],
        "ipv4_address": nic["address"], "ipv4_gateway": nic["gateway"],
    })
    require(mac not in macs and normalized_mac(guest["mac"]) == mac, "duplicate-or-mismatched-guest-mac")
    macs.add(mac)
    route, = guest["defaultRoutes"]
    addresses = guest["ipv4"]
    require(name(guest["device"]) and guest["device"] == route["dev"] and route["gateway"] == nic["gateway"]
            and isinstance(addresses, list) and nic["address"] in addresses
            and len(addresses) == len(set(addresses)), "guest-attachment-or-default-route-mismatch")
    primary = IPv4Interface(nic["address"])
    for extra in set(addresses) - {nic["address"]}:
        alias = IPv4Interface(extra)
        require(alias.network == primary.network and str(alias.ip) != nic["gateway"]
                and alias.ip not in (primary.network.network_address, primary.network.broadcast_address),
                "invalid-guest-alias")
        aliases.append(extra)
    return str(primary.ip)


def compare(selected, report, evidence, previous=None):
    """Check all guests before releasing any of the play's targets. No service or HA decision."""
    request = selected["guestRequest"]
    fields = ("setup", "environment", "planSHA256", "bindingSHA256", "appliedAt", "changeId", "ownerTier")
    require(all(exact(evidence[field], report[field]) for field in fields), "different-guest-operation")
    since = timestamp(report["appliedAt"])
    if previous is not None and previous["appliedAt"] == report["appliedAt"]:
        require(previous["planSHA256"] == report["planSHA256"]
                and previous["bindingSHA256"] == report["bindingSHA256"], "wrong-prior-handoff")
        since = max(since, timestamp(previous["releasedAt"]))
    hosts = approved_hosts(selected)
    members = unique_fields((m["key"], m) for m in report["members"])
    providers = by_member(evidence["proxmox"], members)
    guests = by_member(evidence["guests"], members)
    macs, volumes, sources, targets, aliases = set(), set(), set(), {}, []
    for key, member in members.items():
        vm, guest = providers[key], guests[key]
        for row in (vm, guest):
            require(row["changeId"] == request["changeId"] and valid_id(row["vmid"])
                    and row["vmid"] == member["vmid"], "wrong-guest-or-change")
            check_freshness(row, since, request["maxObservationAgeSeconds"])
            require(timestamp(row["observedAt"]) > since, "new-guest-observations-required")
        require(vm["type"] == "qemu" and vm["template"] is False and vm["status"] == "running"
                and vm["name"] == guest["hostname"] == member["name"], "identity-or-running-state-mismatch")
        require(vm["node"] == member["node"] and vm["physicalHostId"] == hosts[member["node"]],
                "guest-placement-mismatch")
        check_storage(member["guest"], vm, guest, volumes, sources)
        check_profile(member["guest"], vm, guest, volumes)
        targets[key] = check_attachment(member, vm, guest, macs, aliases)
    require(not aliases or (selected["setup"] == "cache" and len(aliases) == 1
            and str(IPv4Interface(aliases[0]).ip) not in targets.values()), "unexpected-guest-alias")
    require(volumes.isdisjoint(sources), "guest-reuses-template-volume")
    return targets, aliases[0] if aliases else None


def release(args):
    selection_raw = args.selection.read_bytes()
    selected = parse_json(selection_raw)
    require(selected["setup"] == args.setup and selected["environment"] == args.environment,
            "wrong-setup-or-environment")
    check_selection(selected, model())
    applied_raw = args.receipt.read_bytes()
    report = parse_json(applied_raw)
    check_applied(selected, sha256(selection_raw).hexdigest(), report)
    previous = read_json(args.previous) if args.previous else None
    raw = args.evidence.read_bytes()
    evidence = parse_json(raw)
    require(evidence["appliedSHA256"] == sha256(applied_raw).hexdigest(), "different-apply-receipt")
    targets, vip = compare(selected, report, evidence, previous)
    check_targets(args.setup, args.inventory, args.vars, targets, vip=vip)
    # Inventory resolution can take time. Neither evidence nor the approved inputs may change or expire.
    require(selection_raw == args.selection.read_bytes() and applied_raw == args.receipt.read_bytes()
            and raw == args.evidence.read_bytes(), "changed-guest-inputs")
    for row in evidence["proxmox"] + evidence["guests"]:
        check_freshness(row, timestamp(report["appliedAt"]), selected["guestRequest"]["maxObservationAgeSeconds"])
    result = {k: report[k] for k in ("setup", "environment", "modelSourcesSHA256", "planSHA256",
                                     "bindingSHA256", "changeId", "ownerTier", "appliedAt")}
    result.update(releasedAt=datetime.now(timezone.utc).isoformat(), appliedSHA256=evidence["appliedSHA256"],
                  evidenceSHA256=sha256(raw).hexdigest(), releasedMembers=selected["members"])
    inputs = [args.selection, args.receipt, args.evidence, args.inventory, *args.vars]
    if args.previous:
        inputs.append(args.previous)
    require(not args.output.exists(), "preserve-prior-handoff")
    write_private(args.output, result, *inputs)
    return len(targets)


def main(argv=None):
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--setup", required=True, choices=GUESTS)
    cli.add_argument("--environment", required=True)
    for field in ("selection", "receipt", "evidence", "inventory", "output"):
        cli.add_argument("--" + field, type=Path, required=True)
    cli.add_argument("--vars", type=Path, action="append", default=[])
    cli.add_argument("--previous", type=Path)
    try:
        count = release(cli.parse_args(argv))
    except Rejected as error:
        print(json.dumps({"released": False, "reason": str(error)}))
        return 1
    except (OSError, ValueError, TypeError, KeyError, IndexError, AttributeError, OverflowError, RecursionError):
        print(json.dumps({"released": False, "reason": "missing-invalid-or-unreadable-guest-input"}))
        return 1
    print(json.dumps({"released": True, "memberCount": count}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
