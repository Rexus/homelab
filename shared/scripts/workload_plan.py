"""Read only final VM identity and demand from one complete Terraform guest or Talos plan."""

import json
import re

from guest_plan import expected_linux_storage
from guest_sizes import checked_sizing, vm_sizes
from proxmox_capacity import (Rejected, check_nic, known, name, planned_resources, require,
                              unique_fields, valid_id)


VM = "proxmox_virtual_environment_vm"
PROVIDER = "registry.terraform.io/bpg/proxmox"
TALOS_AUXILIARIES = {
    ("terraform_data", "configuration"),
    ("talos_machine_secrets", "cluster"),
    ("talos_machine_configuration_apply", "node"),
    ("talos_machine_bootstrap", "cluster"),
    ("talos_cluster_kubeconfig", "cluster"),
    ("proxmox_virtual_environment_file", "secure_boot_iso"),
}


def _machines(records, talos):
    """Keep resource addresses intact. Provider-computed outputs and secrets are out of scope."""
    seen = set()
    for row in records:
        if row["mode"] == "data":
            continue
        require(row["mode"] == "managed", "unsupported-workload-resource-mode")
        require(name(row["address"]) and row["address"] not in seen, "duplicate-workload-resource")
        seen.add(row["address"])
        kind = row["type"], row["name"]
        if row["type"] != VM:
            require(kind in TALOS_AUXILIARIES if talos else kind == ("terraform_data", "gateway_contract"),
                    "unexpected-workload-resource")
            continue
        require(row["provider_name"] == PROVIDER and row["name"] == ("node" if talos else "this"),
                "unexpected-workload-vm-or-provider")
        yield row["address"], row


def _known_list(values, mask, block, *fields):
    rows = values.get(block, [])
    unknown = mask.get(block, False) if mask is not False else False
    require(isinstance(rows, list) and (unknown is False or
            isinstance(unknown, list) and len(unknown) == len(rows)), "unknown-workload-device-set")
    for index in range(len(rows)):
        for field in fields:
            known(mask, (block, index, field))
    return rows


def _hardware(values, mask, talos):
    """Compare individual devices before summing. Omit unrelated unknowns such as assigned MACs."""
    for field in ("vm_id", "name", "node_name", "template"):
        known(mask, (field,))
    require(valid_id(values["vm_id"]) and name(values["name"]) and name(values["node_name"])
            and values["template"] is False, "invalid-workload-vm-identity")
    cpu, = _known_list(values, mask, "cpu", "cores", "sockets")
    memory, = _known_list(values, mask, "memory", "dedicated", "floating")
    # Talos leaves sockets at the BPG 0.112 default. An unknown value never gets that default.
    sockets = cpu.get("sockets", 1) if talos else cpu["sockets"]
    require(all(valid_id(x) for x in (cpu["cores"], sockets, memory["dedicated"]))
            and type(memory.get("floating", 0)) is int and memory.get("floating", 0) == 0,
            "invalid-workload-cpu-or-memory")

    disks = unique_fields((disk["interface"], (disk["datastore_id"], disk["size"]))
                          for disk in _known_list(values, mask, "disk", "interface", "datastore_id", "size"))
    require("scsi0" in disks and all(name(port) and name(store) and valid_id(size)
            for port, (store, size) in disks.items()), "invalid-workload-disks")
    auxiliary = {}
    for block in ("efi_disk", "tpm_state", "initialization"):
        rows = _known_list(values, mask, block, "datastore_id")
        if rows:
            device, = rows
            require(name(device["datastore_id"]), "invalid-workload-storage")
            auxiliary[block] = device["datastore_id"]
    drives = _known_list(values, mask, "cdrom", "file_id")
    if drives:
        drive, = drives
        if drive["file_id"] != "none":
            store, _, media = drive["file_id"].partition(":")
            require(name(store) and name(media), "unknown-workload-install-media")
            auxiliary["cdrom"] = store

    networks = []
    for nic in _known_list(values, mask, "network_device", "bridge", "vlan_id", "model",
                           "firewall", "enabled", "disconnected", "trunks"):
        bridge = nic["bridge"]
        vlan = check_nic(nic, bridge, nic.get("vlan_id") or None, nic["firewall"])
        require(":" not in bridge, "invalid-workload-bridge")
        networks.append(f"{bridge}:{vlan}" if vlan else bridge)
    require(networks, "missing-workload-network")

    role = tier = None
    if talos:
        tags = _known_list(values, mask, "tags")
        require(all(name(tag) for tag in tags) and "talos" in tags, "unknown-talos-workload-role")
        for index in range(len(tags)):
            known(mask, ("tags", index))
        role, = set(tags).intersection(("worker", "controlplane"))
        tier, = set(tags).intersection(("tier-0", "tier-1", "tier-2"))
    return {"vmid": values["vm_id"], "name": values["name"], "node": values["node_name"],
            "cpu": (cpu["cores"], sockets), "memoryMiB": memory["dedicated"],
            "disks": disks, "auxiliary": auxiliary, "networks": networks, "role": role, "tier": tier}


def _talos_roles(plan, keys):
    # The nodes output carries the inventory role. Check both JSON projections when available.
    final = plan["planned_values"].get("outputs", {}).get("nodes", {}).get("value")
    change = plan.get("output_changes", {}).get("nodes", {})
    after = change.get("after")
    output = final if final is not None else after
    require(isinstance(output, dict) and output.keys() == keys
            and (not change or after.keys() == keys), "incomplete-talos-node-output")
    for key in keys:
        for field in ("vm_id", "node_name", "role"):
            known(change.get("after_unknown", False), (key, field))
            if after is not None:
                require(after[key][field] == output[key][field], "conflicting-talos-node-output")
    return output


def _check_storage(request, variables, defaults, hardware, talos):
    """A datastore substitution can change protection even when disk sizes still match."""
    if talos:
        # Talos nodes select the Proxmox ID directly, independently of Linux storage classes.
        expected = {"scsi0": request["datastore_id"]}
        initialization = request["datastore_id"]
    else:
        disks, initialization = expected_linux_storage(request, variables["proxmox_storage_classes"]["value"], defaults)
        expected = {port: disk["datastore"] for port, disk in disks.items()}
    require({port: store for port, (store, _) in hardware["disks"].items()} == expected,
            "planned-disk-backing-mismatch")
    if "initialization" in hardware["auxiliary"]:
        require(hardware["auxiliary"]["initialization"] == initialization, "planned-initialization-backing-mismatch")


def _project(address, hardware):
    sizes = {}
    for store, size in hardware["disks"].values():
        sizes[store] = sizes.get(store, 0) + size
    cores, sockets = hardware["cpu"]
    row = {field: hardware[field] for field in ("vmid", "name", "node", "memoryMiB")}
    row.update(address=address, cores=cores * sockets, diskGiB=sum(sizes.values()),
               diskGiBByStorage=dict(sorted(sizes.items())),
               storage=sorted(set(sizes).union(hardware["auxiliary"].values())),
               networks=sorted(set(hardware["networks"])))
    if hardware["role"] is not None:
        row["voter"] = hardware["role"] == "controlplane"
    return row


def _read(plan, storage_actions):
    require(re.fullmatch(r"1\.\d+", plan["format_version"]) and plan["complete"] is True
            and plan["errored"] is False and not plan.get("deferred_changes"), "unsupported-or-incomplete-plan")
    variables = plan["variables"]
    root, = variables.keys() & {"nodes", "vm_instances"}
    talos = root == "nodes"
    inputs = variables[root]["value"]
    require(isinstance(inputs, dict) and inputs and all(name(k) for k in inputs)
            and variables.get("lxc_instances", {"value": {}})["value"] == {}, "invalid-workload-population")
    modules = list(planned_resources(plan["planned_values"]["root_module"]))
    parents = {row["address"]: parent for parent, row in modules if row["mode"] == "managed"}
    resources = unique_fields(_machines((row for _, row in modules), talos))
    changes = unique_fields(_machines(plan["resource_changes"], talos))
    require(resources.keys() == changes.keys() and len(resources) == len(inputs), "incomplete-workload-resources")
    output = _talos_roles(plan, inputs.keys()) if talos else None
    sizes = vm_sizes()
    defaults = variables.get("cache_vm_defaults", {"value": {}})["value"]
    tiers = set()
    result = []
    for key, request in inputs.items():
        index = "[" + json.dumps(key, ensure_ascii=False) + "]"
        module = None if talos else "module.vms" + index
        address = VM + ".node" + index if talos else module + "." + VM + ".this"
        vm, change = resources[address], changes[address]
        require(parents[address] == module and change.get("module_address", module) == module
                and vm.get("index") == change.get("index") == (key if talos else None),
                "unexpected-workload-resource-address")
        delta = change["change"]
        require(not change.get("previous_address") and not change.get("deposed") and delta.get("importing") is None
                and delta["actions"] in (["create"], ["update"], ["no-op"]), "unsafe-workload-change")
        hardware = _hardware(vm["values"], delta["after_unknown"], talos)
        require(hardware == _hardware(delta["after"], False, talos), "conflicting-workload-demand")
        require(valid_id(request["vm_id"]) and request["vm_id"] == hardware["vmid"], "workload-vmid-mismatch")
        if delta["actions"] == ["create"]:
            require(delta.get("before") is None, "unexpected-creation-state")
        else:
            before = delta["before"]
            require(valid_id(before["vm_id"]) and before["vm_id"] == hardware["vmid"]
                    and before["name"] == hardware["name"] and before["template"] is False,
                    "changed-workload-identity")
            if delta["actions"] == ["no-op"]:
                require(hardware == _hardware(before, False, talos), "conflicting-unchanged-workload")
        if talos:
            node = output[key]
            tiers.add(hardware["tier"])
            require(len(tiers) == 1 and hardware["name"] == key and hardware["role"] == node["role"]
                    and valid_id(node["vm_id"]) and hardware["vmid"] == node["vm_id"]
                    and hardware["node"] == node["node_name"]
                    and (hardware["role"] != "controlplane" or hardware["node"] == request["node_name"]),
                    "talos-workload-identity-mismatch")
        require(request.get("template") is None or request["template"] is False, "unexpected-vm-template")
        _check_storage(request, variables, defaults, hardware, talos)
        row = _project(address, hardware)
        row["sizing"] = checked_sizing(request, defaults, hardware, sizes, talos=talos)
        if storage_actions:
            row["sizing"]["storageAction"] = delta["actions"][0]
        result.append(row)
    require(len({vm["vmid"] for vm in result}) == len({vm["name"].casefold() for vm in result}) == len(result),
            "duplicate-workload-identity")
    return sorted(result, key=lambda row: row["address"])


def planned_workloads(plan, *, storage_actions=False):
    """Return sanitized final VM demand, including no-ops. Reject partial or ambiguous evidence."""
    try:
        return _read(plan, storage_actions)
    except Rejected:
        raise
    except (ValueError, KeyError, TypeError, IndexError, AttributeError, RecursionError):
        raise Rejected("incomplete-or-invalid-workload-plan") from None
