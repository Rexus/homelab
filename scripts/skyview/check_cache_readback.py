"""Compare the Stage 1 cache plan and independent post-apply observations offline."""

import argparse
from contextlib import redirect_stderr, redirect_stdout
from datetime import datetime, timezone
import io
from ipaddress import IPv4Address, IPv4Interface, IPv4Network
import json
from pathlib import Path
import re

import check_edge_disk_binding as binding
from check_control_plan import Rejected, current_model_sources, name, require, sha, valid_id


VM = "proxmox_virtual_environment_vm"
PROVIDER = "registry.terraform.io/bpg/proxmox"


def unique_fields(pairs):
    fields = {}
    for key, value in pairs:
        require(key not in fields, "duplicate-field")
        fields[key] = value
    return fields


def timestamp(value):
    instant = datetime.fromisoformat(value.replace("Z", "+00:00"))
    require(instant.utcoffset() is not None, "missing-time-zone")
    return instant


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


def normalized_mac(value):
    mac = value.lower()
    require(re.fullmatch(r"[0-9a-f][02468ace](:[0-9a-f]{2}){5}", mac) and mac != "00:00:00:00:00:00",
            "invalid-nic-mac")
    return mac


def full_clone_source(values):
    clones = values.get("clone")
    require(isinstance(clones, list) and len(clones) == 1, "expected-one-clone-block")
    clone, = clones
    require(isinstance(clone, dict) and clone.get("full") is True and valid_id(clone.get("vm_id")),
            "planned-clone-mismatch")
    return clone["vm_id"], clone.get("node_name")


def retains_prior_source(change, final, expected, guest_ids):
    """Only an existing VM can retain an unchanged, lifecycle-ignored creation record."""
    source = full_clone_source(final)
    require(source == full_clone_source(change["after"]), "inconsistent-planned-clone")
    if source == (expected["template_vm_id"], expected["template_node_name"]):
        return False
    source_id, source_node = source
    before = change.get("before")
    require(change["actions"] in (["no-op"], ["update"]) and isinstance(before, dict)
            and change.get("importing") in (None, False)
            and valid_id(before.get("vm_id")) and before["vm_id"] == expected["vm_id"]
            and before.get("name") == expected["name"] and before.get("template") is False
            and source_id != expected["template_vm_id"] and source_id not in guest_ids
            and name(source_node) and full_clone_source(before) == source, "unverified-prior-clone")
    return True


def check_vm(values, expected):
    require(valid_id(values["vm_id"]) and values["vm_id"] == expected["vm_id"]
            and values["name"] == expected["name"] and name(values["node_name"])
            and values["template"] is False and values["started"] is True, "planned-guest-identity-or-state")
    nic, = values["network_device"]
    require(nic["model"] == "virtio" and nic["bridge"] == expected["bridge"]
            and nic.get("vlan_id") == expected["vlan_id"] and nic["firewall"] is expected["nic_firewall"]
            and nic.get("disconnected", False) is False and nic.get("enabled", True) is True
            and not nic.get("trunks"), "planned-nic-mismatch")
    initialization, = values["initialization"]
    config, = initialization["ip_config"]
    ipv4, = config["ipv4"]
    require(ipv4["address"] == expected["ipv4_address"] and ipv4["gateway"] == expected["ipv4_gateway"],
            "planned-cloud-init-mismatch")
    # A provider-assigned MAC may only become known after creation.
    return values["node_name"], normalized_mac(nic["mac_address"]) if nic.get("mac_address") else None


def static_network(expected, resources):
    """Complete an SDN lookup from this plan only. Never query Proxmox here."""
    require(expected["ip"] is not None and expected["cache_keepalived_enabled"] is True,
            "requires-static-addresses-and-keepalived")
    result = expected.copy()
    if result["sdn_lookup"]:
        address = 'module.environment.data.external.sdn_network[' + json.dumps(result["network_zone_key"]) + ']'
        matches = [row["values"] for module, row in resources if module == "module.environment"
                   and row["mode"] == "data" and row["type"] == "external" and row["address"] == address]
        require(len(matches) == 1 and matches[0]["query"]["vnet"] == result["bridge"], "missing-sdn-lookup")
        lookup = matches[0]["result"]
        network = IPv4Network(lookup["cidr_ipv4"])
        result["ipv4_address"] = f'{result["ip"]}/{network.prefixlen}'
        result["ipv4_gateway"] = lookup["gateway_ipv4"]
    else:
        network = IPv4Interface(result["ipv4_address"]).network
    addresses = {IPv4Address(result["ip"]), IPv4Address(result["ipv4_gateway"])}
    vip = IPv4Interface(result["cache_proxy_vip_cidr"])
    addresses.add(vip.ip)
    require(len(addresses) == 3 and all(ip in network for ip in addresses)
            and not addresses.intersection((network.network_address, network.broadcast_address)),
            "invalid-member-gateway-or-vip")
    return result


def check_plan(plan, expected, cache=None):
    require(plan["format_version"].split(".")[0] == "1" and plan["complete"] is True
            and plan["errored"] is False and not plan.get("deferred_changes"), "incomplete-or-unsupported-plan")
    require(timestamp(plan["timestamp"]) <= datetime.now(timezone.utc), "future-plan")
    inputs = plan["variables"]["vm_instances"]["value"]
    defaults = plan["variables"].get("cache_vm_defaults", {}).get("value") or {}
    require(defaults.get("full_clone") is None or defaults["full_clone"] is True, "linked-clone-default")
    selection = cache or binding.cache_selection()
    require(inputs.keys() == expected.keys() == selection.keys
            and plan["variables"]["lxc_instances"]["value"] == {}, "unexpected-cache-population")
    for field in ("name", "vm_id", "ip"):
        require(len({guest[field] for guest in expected.values()}) == len(expected), "duplicate-cache-identity")
    for field in ("network_zone_key", "cache_proxy_vip_cidr", "cache_proxy_port"):
        require(len({guest[field] for guest in expected.values()}) == 1, "inconsistent-cache-listener")
    resources = list(planned_resources(plan["planned_values"]["root_module"]))
    managed = [(module, row) for module, row in resources if row["mode"] == "managed"]
    changes = [row for row in plan["resource_changes"] if row["mode"] == "managed"]
    require(len(managed) == len(changes) == len(expected), "missing-or-extra-managed-resources")
    guests = {}
    actions = {"creations": 0, "updates": 0, "unchanged": 0, "priorSourceMembers": 0}
    guest_ids = {guest["vm_id"] for guest in expected.values()}
    for key, guest in expected.items():
        network = inputs[key].get("network_zone_key") or plan["variables"]["default_vm_network_zone_key"]["value"]
        require(inputs[key]["vm_id"] == guest["vm_id"] and network == guest["network_zone_key"],
                "effective-input-mismatch")
        source = inputs[key].get("template_vm_id")
        if source is None:
            source = plan["variables"].get("default_linux_vm_template_id", {}).get("value")
        full = inputs[key].get("full_clone")
        require((full is None or full is True) and guest["full_clone"] is True
                and valid_id(source) and source not in guest_ids and source == guest["template_vm_id"],
                "effective-clone-input-mismatch")
        module = "module.vms[" + json.dumps(key) + "]"
        address = module + "." + VM + ".this"
        final, = [row for parent, row in managed if row["address"] == address and parent == module]
        planned, = [row for row in changes if row["address"] == address]
        require(all(row["type"] == VM and row["name"] == "this" and row["provider_name"] == PROVIDER
                    for row in (final, planned)), "wrong-vm-provider-or-resource")
        change = planned["change"]
        action = {("create",): "creations", ("update",): "updates", ("no-op",): "unchanged"}.get(tuple(change["actions"]))
        require(action is not None, "deletion-replacement-or-unsupported-action-needs-review")
        actions[action] += 1
        for field in ("vm_id", "name", "node_name", "template", "started"):
            known(change["after_unknown"], [field])
        for field in ("vm_id", "node_name", "full"):
            known(change["after_unknown"], ["clone", 0, field])
        for field in ("bridge", "vlan_id", "model", "firewall", "enabled", "disconnected", "trunks"):
            known(change["after_unknown"], ["network_device", 0, field])
        for field in ("address", "gateway"):
            known(change["after_unknown"], ["initialization", 0, "ip_config", 0, "ipv4", 0, field])
        selected = static_network(guest, resources)
        node, mac = check_vm(final["values"], selected)
        require((node, mac) == check_vm(change["after"], selected), "inconsistent-planned-node-or-mac")
        actions["priorSourceMembers"] += retains_prior_source(change, final["values"], selected, guest_ids)
        if mac:
            known(change["after_unknown"], ["network_device", 0, "mac_address"])
            require(all(other["mac"] != mac for other in guests.values()), "duplicate-planned-mac")
        guests[key] = {**selected, "node_name": node, "mac": mac}
    return guests, actions


def provider_mac(vm, expected):
    require(vm["name"] == expected["name"] and vm["type"] == "qemu" and vm["template"] is False
            and vm["status"] == "running" and name(vm["node"]), "provider-identity-or-state")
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


def check_observation(receipt, guests, plan_sha, binding_sha, planned_at, max_age):
    require(receipt["planSHA256"] == plan_sha and receipt["bindingSHA256"] == binding_sha,
            "observation-plan-or-binding-mismatch")
    observed = timestamp(receipt["observedAt"])
    age = (datetime.now(timezone.utc) - observed).total_seconds()
    require(planned_at <= observed and 0 <= age <= max_age, "observation-outside-approved-window")
    vms = unique_fields((row["vmid"], row) for row in receipt["proxmox"])
    hosts = unique_fields((row["inventoryName"], row) for row in receipt["guests"])
    require(all(valid_id(vmid) for vmid in vms) and set(vms) == {g["vm_id"] for g in guests.values()}
            and hosts.keys() == guests.keys(), "observation-population-mismatch")
    owners, moved, macs = 0, 0, set()
    for key, guest in guests.items():
        vm, host = vms[guest["vm_id"]], hosts[key]
        mac = provider_mac(vm, guest)
        require(mac not in macs and host["mac"].lower() == mac, "guest-provider-mac-mismatch")
        macs.add(mac)
        moved += vm["node"] != guest["node_name"]
        route, = host["defaultRoutes"]
        require(name(host["device"]) and route["dev"] == host["device"]
                and route["gateway"] == guest["ipv4_gateway"], "guest-default-route-mismatch")
        addresses = host["ipv4"]
        vip = guest["cache_proxy_vip_cidr"]
        require(isinstance(addresses, list) and len(addresses) == len(set(addresses))
                and guest["ipv4_address"] in addresses and set(addresses) <= {guest["ipv4_address"], vip},
                "guest-address-mismatch")
        require(host["squid"] == host["keepalived"] == "active"
                and valid_id(host["squidPort"]) and host["squidPort"] == guest["cache_proxy_port"],
                "inactive-service-or-wrong-listener")
        owners += vip in addresses
    require(owners == 1, "expected-one-vip-owner")
    return {"runningGuests": len(guests), "vipOwners": owners, "differentNodeFromPlan": moved}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tier-root", required=True, type=Path, help="Initialized Tier 2 repository")
    parser.add_argument("--shared-inputs", required=True, type=Path, help="Selected Shared platform.tfvars")
    parser.add_argument("--terraform-plan", required=True, type=Path, help="Private cache plan JSON")
    parser.add_argument("--observation", type=Path, help="Normalized Proxmox and guest readback JSON")
    parser.add_argument("--max-observation-age", type=int, help="Operator-approved age in seconds")
    binding.add_cache_arguments(parser)
    args = parser.parse_args(argv)
    report = {"plan": {"status": "not-checked"}, "observation": {"status": "not-checked"}}
    stage = "binding"
    try:
        try:
            cache = binding.cache_selection(args.cache_keys, args.cache_mode)
        except ValueError as error:
            raise Rejected("invalid-cache-selection") from error
        sources = current_model_sources()
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            expected = binding.check("cache", tier_root=args.tier_root, shared_inputs=args.shared_inputs,
                                     initialized=True, native=True, cache=cache)
        require(sources == current_model_sources(), "model-changed-during-check")
        selection = {"memberCount": len(cache.keys), "requireVmRedundancy": cache.redundant,
                     "referenceExample": cache.reference}
        digest = sha(json.dumps({"model": sources, "selection": selection, "expected": expected},
                                sort_keys=True).encode())
        report[stage] = {"status": "passed", "bindingSHA256": digest, **selection}
        stage = "plan"
        raw = args.terraform_plan.read_bytes()
        plan = json.loads(raw, object_pairs_hook=unique_fields)
        guests, actions = check_plan(plan, expected, cache)
        report[stage] = {"status": "passed", "planSHA256": sha(raw), **actions}
        if args.observation or args.max_observation_age is not None:
            stage = "observation"
            require(args.observation and valid_id(args.max_observation_age), "observation-needs-age-window")
            observed = args.observation.read_bytes()
            counts = check_observation(json.loads(observed, object_pairs_hook=unique_fields), guests, sha(raw), digest,
                                       timestamp(plan["timestamp"]), args.max_observation_age)
            report[stage] = {"status": "passed", "observationSHA256": sha(observed), **counts}
    except Rejected as error:
        report[stage] = {"status": "failed", "reason": str(error)}
    except Exception:
        # Input, template and HCL parser errors can include credentials or site identifiers.
        report[stage] = {"status": "failed", "reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps(report, sort_keys=True))
    return int(report[stage]["status"] != "passed")


if __name__ == "__main__":
    raise SystemExit(main())
