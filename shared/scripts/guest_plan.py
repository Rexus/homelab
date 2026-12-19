"""Project the material, non-credential fields of a Linux guest plan for handoff.

The approved profile identifies the actual full-clone revision and its boot policy.
The resource supplies the resolved hardware. The guest and provider must still be
observed independently before any configuration is released.
"""

from ipaddress import IPv4Address, IPv4Interface, IPv4Network
import json
import re

from proxmox_capacity import Rejected, check_nic, known, name, normalized_mac, require, unique_fields, valid_id


def _known_hardware(mask, values):
    for field in ("bios", "machine", "scsi_hardware"):
        known(mask, (field,))
    known(mask, ("boot_order", 0))
    known(mask, ("initialization", 0, "ip_config", 0, "ipv4", 0, "address"))
    known(mask, ("initialization", 0, "ip_config", 0, "ipv4", 0, "gateway"))
    for block, fields in (
        ("clone", ("vm_id", "node_name", "full")),
        ("agent", ("enabled",)),
        ("disk", ("interface", "datastore_id", "size")),
        ("efi_disk", ("datastore_id", "type", "pre_enrolled_keys")),
        ("tpm_state", ("datastore_id", "version")),
        ("initialization", ("datastore_id",)),
        ("network_device", ("bridge", "vlan_id", "model", "firewall", "enabled", "disconnected", "trunks")),
    ):
        rows = values[block]
        unknown = mask.get(block, False) if mask is not False else False
        require(isinstance(rows, list) and (unknown is False or
                isinstance(unknown, list) and len(unknown) == len(rows)), "unknown-guest-device-set")
        for index in range(len(rows)):
            for field in fields:
                known(mask, (block, index, field))


def _source(values, profile):
    clone, = values["clone"]
    require(clone["full"] is True and valid_id(clone["vm_id"]) and clone["vm_id"] == profile["templateVmid"]
            and (clone.get("node_name") or values["node_name"]) == profile["templateNode"],
            "unapproved-clone-source")


def _check_firmware(firmware, profile):
    require(firmware["bios"] == profile["bios"] in ("seabios", "ovmf")
            and name(firmware["machine"]) and firmware["machine"] == profile["machine"]
            and name(firmware["scsiHardware"]) and firmware["scsiHardware"] == profile["scsiHardware"],
            "unapproved-boot-hardware")
    efi, tpm = firmware["efi"], firmware["tpm"]
    if profile["bios"] == "ovmf":
        require(efi is not None and efi["type"] == "4m" and efi["preEnrolledKeys"] is profile["preEnrolledKeys"]
                and name(efi["datastore"]), "unapproved-efi")
    else:
        require(efi is None and profile["preEnrolledKeys"] is False, "unexpected-efi")
    if profile["tpmVersion"] is not None:
        require(tpm is not None and tpm["version"] == profile["tpmVersion"] == "v2.0"
                and name(tpm["datastore"]), "unapproved-tpm")
    else:
        require(tpm is None, "unexpected-tpm")


def _firmware(values, profile):
    require(values["boot_order"] == ["scsi0"], "unapproved-boot-hardware")
    efi, tpm = None, None
    if values["efi_disk"] != []:
        row, = values["efi_disk"]
        efi = {"datastore": row["datastore_id"], "type": row["type"], "preEnrolledKeys": row["pre_enrolled_keys"]}
    if values["tpm_state"] != []:
        row, = values["tpm_state"]
        tpm = {"datastore": row["datastore_id"], "version": row["version"]}
    firmware = {"bios": values["bios"], "machine": values["machine"], "scsiHardware": values["scsi_hardware"],
                "efi": efi, "tpm": tpm}
    _check_firmware(firmware, profile)
    return firmware


def _approved_origin(profile):
    require(valid_id(profile["templateVmid"]) and all(
        name(profile[k]) for k in ("templateNode", "templateTitle", "revision")), "unqualified-template")
    require(type(profile["secureBoot"]) is bool and type(profile["preEnrolledKeys"]) is bool
            and (not profile["secureBoot"] or profile["bios"] == "ovmf"), "invalid-boot-policy")
    return {k: profile[k] for k in ("templateVmid", "templateNode", "templateTitle", "revision", "secureBoot")}


def check_receipt_profile(guest, profile):
    """Recheck against the selected origin, independent of the observation and current catalog."""
    origin = _approved_origin(profile)
    require(guest["agentEnabled"] is True and all(
        type(guest[k]) is type(v) and guest[k] == v for k, v in origin.items()), "guest-receipt-profile-mismatch")
    _check_firmware(guest["firmware"], profile)


def _check_creation(vm, variables, profile, catalog, guest, node):
    source = vm.get("template_vm_id")
    if source is None:
        source = variables["default_linux_vm_template_id"]
    # A legacy metadata override controls the source node only. A tag alias never selects the boot profile.
    metadata = variables.get("linux_vm_template_catalog", {}).get(str(source), catalog)
    target = (vm.get("proxmox_node_name") or variables.get("default_platform_node_name")
              or variables.get("default_proxmox_node_name"))
    require(target is None or target == node, "creation-destination-mismatch")
    require(valid_id(source) and source == profile["templateVmid"]
            and (metadata.get("node_name") or node) == profile["templateNode"],
            "creation-source-mismatch")
    datastore = guest["disks"]["scsi0"]["datastore"]
    firmware = guest["firmware"]
    boot = vm.get("firmware") or catalog
    require(boot["bios"] == profile["bios"] and boot["machine"] == profile["machine"]
            and boot["scsi_hardware"] == profile["scsiHardware"]
            and (boot["bios"] != "ovmf" or boot["efi_pre_enrolled_keys"] is profile["preEnrolledKeys"])
            and (firmware["efi"] is None or firmware["efi"]["datastore"] == datastore), "creation-firmware-mismatch")
    request = vm.get("tpm")
    expected = None if request is None else {"version": request["version"],
                                              "datastore": request.get("datastore_id") or datastore}
    require(firmware["tpm"] == expected, "creation-tpm-mismatch")


def _disk(datastore, size):
    require(name(datastore) and valid_id(size), "unknown-disk-size-or-datastore")
    return {"datastore": datastore, "sizeGiB": size}


def expected_linux_storage(vm, classes, defaults):
    """Resolve the same per-disk choices for guest handoff and combined workload plans."""
    storage = vm.get("storage_class")
    if storage is None:
        storage = defaults.get("storage_class")
    selected = classes[storage or "shared"]
    boot = selected["vm_disk"]
    expected = {"scsi0": _disk(boot, vm["disk_size_gb"])}
    extras = vm.get("extra_disks")
    if extras is None:
        extras = defaults.get("extra_disks") or []
    for disk in extras:
        interface = disk["interface"]
        require(name(interface) and interface not in expected, "duplicate-or-missing-disk-interface")
        store = disk.get("datastore_id")
        if not store:
            store = classes[disk["storage_class"]]["vm_disk"] if disk.get("storage_class") else boot
        expected[interface] = _disk(store, disk["size_gb"])
    return expected, vm.get("initialization_datastore_id") or selected.get("cloud_init_drive") or boot


def _storage(vm, variables, values, init):
    expected, initialization = expected_linux_storage(
        vm, variables["proxmox_storage_classes"], variables.get("cache_vm_defaults", {}))
    disks = unique_fields((row["interface"], _disk(row["datastore_id"], row["size"])) for row in values["disk"])
    require(disks == expected, "planned-disk-backing-mismatch")
    require(init["datastore_id"] == initialization, "planned-initialization-backing-mismatch")
    return disks


def _network(vm, variables, resources, values, init):
    key = vm.get("network_zone_key") or variables["default_vm_network_zone_key"]
    zones = {**variables.get("shared_network_zones", {}), **variables.get("network_zones", {})}
    zone = zones[key]
    subnet = zone
    if zone.get("sdn_lookup") is True:
        require(name(zone["bridge"]) and re.fullmatch(r"[A-Za-z][A-Za-z0-9]{1,7}", zone["bridge"])
                and all(zone.get(field) is None for field in ("vlan_id", "cidr_ipv4", "gateway_ipv4")),
                "invalid-sdn-lookup-input")
        address = "module.environment.data.external.sdn_network[" + json.dumps(key) + "]"
        lookup, = [row["values"] for module, row in resources if module == "module.environment"
                   and row["mode"] == "data" and row["type"] == "external" and row["address"] == address]
        require(lookup["query"]["vnet"] == zone["bridge"], "sdn-vnet-mismatch")
        subnet = lookup["result"]

    nic, = values["network_device"]
    vlan = check_nic(nic, zone["bridge"], zone.get("vlan_id"), vm.get("nic_firewall", True))
    config, = init["ip_config"]
    ipv4, = config["ipv4"]
    network = IPv4Network(subnet["cidr_ipv4"])
    address, gateway = IPv4Interface(ipv4["address"]), IPv4Address(ipv4["gateway"])
    require(address.network == network and str(gateway) == subnet["gateway_ipv4"] and gateway in network
            and len({address.ip, gateway, network.network_address, network.broadcast_address}) == 4,
            "planned-static-network-mismatch")
    # Proxmox can assign the address at creation. Bind the actual guest to the provider MAC at handoff.
    mac = normalized_mac(nic["mac_address"]) if nic.get("mac_address") else None
    return {"bridge": nic["bridge"], "vlanId": vlan, "firewall": nic["firewall"],
            "address": str(address), "gateway": str(gateway), "mac": mac}


def planned_guest(values, delta, variables, key, approved, *, resources=()):
    """Bind the final resolved devices to the approved revision and their owning inputs."""
    try:
        inputs = {k: v["value"] for k, v in variables.items() if k in (
            "vm_instances", "proxmox_template_catalog", "linux_vm_template_catalog", "default_linux_vm_template_id",
            "default_platform_node_name", "default_proxmox_node_name", "proxmox_storage_classes", "cache_vm_defaults",
            "default_vm_network_zone_key", "shared_network_zones", "network_zones",
        )}
        vm = inputs["vm_instances"][key]
        origin = _approved_origin(approved)
        if delta["actions"] == ["create"]:
            catalog = inputs["proxmox_template_catalog"][str(origin["templateVmid"])]
            template_tpm = catalog.get("tpm_state_present")
            require(catalog["title"] == approved["templateTitle"] and name(catalog["family"])
                    and catalog["family"] not in ("windows", "talos", "other")
                    and (template_tpm is False or (template_tpm is None and approved["tpmVersion"] is None)),
                    "unqualified-template")
        _known_hardware(delta["after_unknown"], values)

        def project(row):
            _source(row, approved)
            agent, = row["agent"]
            require(agent["enabled"] is True, "agent-channel-disabled")
            init, = row["initialization"]
            return {**origin, "firmware": _firmware(row, approved),
                    "agentEnabled": agent["enabled"], "disks": _storage(vm, inputs, row, init),
                    "initializationDatastore": init["datastore_id"],
                    "nic": _network(vm, inputs, resources, row, init)}

        guest = project(values)
        require(guest == project(delta["after"]), "guest-resource-change-mismatch")
        if guest["nic"]["mac"]:
            known(delta["after_unknown"], ("network_device", 0, "mac_address"))
        if delta["actions"] == ["create"]:
            _check_creation(vm, inputs, approved, catalog, guest, values["node_name"])
        else:
            # Publication of a successor must not re-label or replace an existing guest.
            before = delta["before"]
            _source(before, approved)
            require(_firmware(before, approved) == guest["firmware"], "changed-creation-hardware")
        return guest
    except Rejected:
        raise
    except (ValueError, KeyError, TypeError, IndexError, AttributeError):
        raise Rejected("incomplete-or-invalid-guest-plan") from None
