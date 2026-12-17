"""Common Proxmox identity, placement and readback checks for upstream and generated tiers."""

from datetime import datetime, timezone
import re


class Rejected(ValueError):
    pass


def require(condition, reason):
    if not condition:
        raise Rejected(reason)


def name(value):
    return isinstance(value, str) and bool(value) and value == value.strip()


def valid_id(value):
    return type(value) is int and value > 0


def host_slots(binding, slot_count):
    hosts = binding["hosts"]
    require(isinstance(hosts, list) and len(hosts) == slot_count, "site-host-slot-count-mismatch")
    nodes = [host["nodeName"] for host in hosts]
    identities = [host["physicalHostId"] for host in hosts]
    for values in (nodes, identities):
        require(all(name(value) for value in values)
                and len({value.casefold() for value in values}) == slot_count, "site-host-slots-not-distinct")
    return nodes


def planned_resources(module):
    for row in module.get("resources", []):
        yield module.get("address"), row
    for child in module.get("child_modules", []):
        yield from planned_resources(child)


def known(mask, path):
    """Terraform marks unknown leaves or an entire unknown block in change.after_unknown."""
    for step in path:
        if mask is False:
            return
        require(mask is not True, "unknown-planned-network-or-identity")
        mask = mask[step] if isinstance(step, int) else mask.get(step, False)
    require(mask is False, "unknown-planned-network-or-identity")


CLAIMS = ("standalone", "redundant", "ha")


def unique_fields(pairs):
    fields = {}
    for key, value in pairs:
        require(key not in fields, "duplicate-field")
        fields[key] = value
    return fields


def timestamp(value):
    require(name(value), "missing-observation-time")
    try:
        instant = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        raise Rejected("invalid-observation-time") from None
    require(instant.utcoffset() is not None, "missing-time-zone")
    return instant


def check_freshness(record, planned_at, max_age, *, as_of=None):
    observed = timestamp(record.get("observedAt"))
    age = ((as_of or datetime.now(timezone.utc)) - observed).total_seconds()
    require(planned_at <= observed and 0 <= age <= max_age, "observation-outside-approved-window")


def check_plan(members, claim, *, group="group"):
    """Return reviewed VMID-to-node placements. Never infer a weaker claim from a short list."""
    require(claim in CLAIMS and isinstance(members, list)
            and (len(members) == 1 if claim == "standalone" else len(members) >= 2),
            "unexpected-placement-population")
    require(all(isinstance(row, dict) and valid_id(row.get("vmid")) and name(row.get("node"))
                for row in members), "unknown-planned-vm-or-node")
    planned = unique_fields((row["vmid"], row["node"]) for row in members)
    require(len({node.casefold() for node in planned.values()}) == len(planned),
            f"planned-{group}-nodes-not-distinct")
    return planned


def check_separation(receipt, vms, planned_at, max_age, group, as_of):
    hosts = receipt.get("hosts")
    require(isinstance(hosts, list) and all(isinstance(row, dict) and
            {"nodeName", "physicalHostId"} <= row.keys() for row in hosts), "missing-physical-host-map")
    nodes = host_slots(receipt, len(vms))
    assignments = {f"vm:{vmid}": vm["node"] for vmid, vm in vms.items()}
    require(set(nodes) == set(assignments.values()), f"observed-{group}-hosts-not-distinct-or-unmapped")

    ha = receipt.get("ha")
    require(isinstance(ha, dict) and ha.get("quorate") is True and ha.get("crm") == "active"
            and ha.get("fencing") == "armed", f"{group}-ha-controller-not-ready")
    check_freshness(ha, planned_at, max_age, as_of=as_of)
    resources = ha.get("resources")
    require(isinstance(resources, list) and all(isinstance(row, dict) and name(row.get("sid"))
                                                for row in resources), f"missing-{group}-ha-enrollment")
    enrolled = unique_fields((row["sid"], row) for row in resources)
    require(enrolled.keys() == assignments.keys() and all(
        enrolled[sid].get("state") == enrolled[sid].get("status") == "started"
        and enrolled[sid].get("node") == node for sid, node in assignments.items()),
        f"{group}-ha-membership-state-or-assignment-mismatch")

    # Keep every resource-affinity rule touching a selected VM, including conflicts.
    rules = ha.get("rules")
    require(isinstance(rules, list) and len(rules) == 1, f"expected-one-{group}-affinity-rule")
    rule, = rules
    require(isinstance(rule, dict) and name(rule.get("rule")) and rule.get("type") == "resource-affinity"
            and rule.get("affinity") == "negative" and rule.get("disable") is False
            and rule.get("effective") is True, f"{group}-keep-separate-not-effective")
    members = rule.get("resources")
    require(isinstance(members, list) and len(members) == len(assignments)
            and all(name(sid) for sid in members) and set(members) == assignments.keys(),
            f"{group}-keep-separate-membership-mismatch")


def check_observation(receipt, members, claim, plan_sha, binding_sha, planned_at, max_age, *, group="group", as_of=None):
    planned = check_plan(members, claim, group=group)
    require(isinstance(receipt, dict) and name(plan_sha) and name(binding_sha)
            and receipt.get("planSHA256") == plan_sha and receipt.get("bindingSHA256") == binding_sha,
            "observation-plan-or-binding-mismatch")
    require(valid_id(max_age), "observation-needs-age-window")
    check_freshness(receipt, planned_at, max_age, as_of=as_of)
    rows = receipt.get("proxmox")
    require(isinstance(rows, list) and all(isinstance(row, dict) and valid_id(row.get("vmid"))
            and row.get("type") == "qemu" and row.get("template") is False
            and row.get("status") == "running" and name(row.get("node")) for row in rows),
            "provider-identity-or-state")
    vms = unique_fields((row["vmid"], row) for row in rows)
    require(vms.keys() == planned.keys(), "observation-population-mismatch")
    if claim != "standalone":
        check_separation(receipt, vms, planned_at, max_age, group, as_of)
    return {"runningGuests": len(vms), "separation": "not-applicable" if claim == "standalone" else "observed",
            "differentNodeFromPlan": sum(vm["node"] != planned[vmid] for vmid, vm in vms.items())}


def check_nic(nic, bridge, vlan_id, firewall):
    """BPG 0.112 emits zero for untagged networks and null for an unset disconnect flag."""
    vlan = nic.get("vlan_id")
    require(vlan is None or type(vlan) is int and 0 <= vlan <= 4094, "invalid-vlan")
    require(name(nic["bridge"]) and nic["bridge"] == bridge and nic["model"] == "virtio"
            and (vlan or None) == vlan_id and type(nic["firewall"]) is bool
            and nic["firewall"] is firewall and nic.get("enabled", True) is True
            and (nic.get("disconnected") is None or nic["disconnected"] is False) and not nic.get("trunks"),
            "planned-nic-mismatch")
    return vlan or None


def normalized_mac(value):
    mac = value.lower()
    require(re.fullmatch(r"[0-9a-f][02468ace](:[0-9a-f]{2}){5}", mac) and mac != "00:00:00:00:00:00",
            "invalid-nic-mac")
    return mac


def provider_mac(vm, expected):
    require(vm["name"] == expected["name"], "provider-identity-or-state")
    require(set(vm["network"]) == {"net0"}, "unexpected-provider-nics")
    nic = unique_fields(field.split("=", 1) for field in vm["network"]["net0"].split(","))
    tag = expected["vlan_id"]
    require(nic["bridge"] == expected["bridge"] and nic.get("tag") == (str(tag) if tag is not None else None)
            and nic.get("firewall", "0") == str(int(expected["nic_firewall"]))
            and nic.get("link_down", "0") == "0" and not nic.get("trunks"), "provider-nic-mismatch")
    ip = unique_fields(field.split("=", 1) for field in vm["ipconfig0"].split(","))
    require(ip["ip"] == expected["ipv4_address"] and ip["gw"] == expected["ipv4_gateway"],
            "provider-cloud-init-mismatch")
    mac = normalized_mac(nic["virtio"])
    require(expected["mac"] in (None, mac), "provider-planned-mac-mismatch")
    return mac
