#!/usr/bin/env python3
"""Check the public ca-1 starter slice of HL-VC-TRUST-ISSUER-READINESS offline."""

import argparse
import json
import os
from pathlib import Path
import sys
from types import SimpleNamespace

import yaml
from jinja2 import TemplateError

from check_edge_disk_binding import (
    NETWORK_PLAN, REPORTS, ROOT, check_address, check_linux_clone_wiring, check_wiring,
    guest_address, hcl_block, network_settings, prepared_vnet, read_hcl, select_network,
)

sys.path.insert(0, str(ROOT / "shared/scripts"))
from guest_plan import expected_linux_storage
from guest_sizes import resolve_size
from proxmox_capacity import require, valid_id


def example(path):
    return yaml.safe_load(path.read_text(encoding="utf-8-sig"))


def check_module(terraform, deployment, declarations):
    """Follow the foundation root through the same guest modules as the other Linux starters."""
    root = read_hcl(deployment / "main.tf")
    environment = hcl_block(root, "module", "environment")
    guests = hcl_block(root, "module", "vms")
    module = terraform / "modules/vm"
    vm = read_hcl(module / "main.tf")
    defaults = read_hcl(module / "variables.tf")
    resource = hcl_block(vm, "resource", "proxmox_virtual_environment_vm", "this")
    check_wiring(environment, guests, resource, "issuer")
    check_linux_clone_wiring(terraform, declarations, environment, guests, resource)
    require(environment["vm_instances"] == "${var.vm_instances}"
            and guests["for_each"] == "${module.environment.vm_instances}"
            and guests["storage_class_datastores"] == "${var.proxmox_storage_classes}"
            and "datastore_id" not in guests
            and hcl_block(defaults, "variable", "datastore_id")["default"] is None,
            "Disconnected foundation VM or disk input.")
    for key in ("size", "cores", "memory", "storage_class", "disk_size_gb", "extra_disks",
                "initialization_datastore_id", "tpm", "template_tpm_state_present"):
        require(guests[key] == "${each.value." + key + "}", f"Disconnected foundation {key}.")
    cpu, = resource["cpu"]
    memory, = resource["memory"]
    require(hcl_block(vm, "locals", "size_profiles") ==
            '${jsondecode(file("${path.module}/../../../../shared/config/guest-sizes.json")).vm}'
            and hcl_block(vm, "locals", "selected_size") == "${local.size_profiles[var.size]}"
            and cpu["cores"] == "${local.resolved_cores}" and cpu["sockets"] == "${var.sockets}"
            and memory["dedicated"] == "${local.resolved_memory}", "Disconnected Shared guest profile.")
    for key in ("cores", "memory"):
        require(hcl_block(vm, "locals", "resolved_" + key) ==
                "${coalesce(var." + key + ", local.selected_size." + key + ")}", f"Disconnected profile {key}.")
    boot, = resource["disk"]
    extra = hcl_block(resource, "dynamic", "disk")
    data, = extra["content"]
    require(hcl_block(vm, "locals", "selected_storage") ==
            "${lookup(var.storage_class_datastores, var.storage_class, null)}"
            and hcl_block(vm, "locals", "resolved_datastore_id") ==
            '${(var.datastore_id != null && var.datastore_id != "" ? var.datastore_id : local.selected_storage.vm_disk)}'
            and boot["interface"] == "scsi0" and boot["datastore_id"] == "${local.resolved_datastore_id}"
            and boot["size"] == "${local.resolved_disk_size_gb}"
            and hcl_block(vm, "locals", "resolved_disk_size_gb") == "${var.disk_size_gb}"
            and extra["for_each"] == "${local.resolved_extra_disks}"
            and hcl_block(vm, "locals", "resolved_extra_disks").startswith(
                '${[for disk in var.extra_disks : {interface = disk.interface, size_gb = disk.size_gb, '
                'datastore_id = disk.datastore_id != null && disk.datastore_id != "" ? disk.datastore_id : '
                '(disk.storage_class == null || disk.storage_class == "" ? local.resolved_datastore_id : '
                'try(var.storage_class_datastores[disk.storage_class].vm_disk, null)),')
            and data["interface"] == "${disk.value.interface}" and data["size"] == "${disk.value.size_gb}"
            and data["datastore_id"] == "${disk.value.datastore_id}", "Disconnected issuer boot or data disk.")
    agent, = resource["agent"]
    require(agent["enabled"] == "${var.qemu_agent}" and guests.get(
        "qemu_agent", hcl_block(defaults, "variable", "qemu_agent")["default"]) is True,
        "The issuer needs the QEMU agent channel.")
    initialization, = resource["initialization"]
    require(initialization["datastore_id"] == "${local.resolved_initialization_datastore_id}"
            and hcl_block(vm, "locals", "resolved_initialization_datastore_id") ==
            "${coalesce(var.initialization_datastore_id, try(local.selected_storage.cloud_init_drive, null), "
            "local.resolved_datastore_id)}", "Disconnected cloud-init datastore.")
    tpm = hcl_block(resource, "dynamic", "tpm_state")
    state, = tpm["content"]
    require(tpm["for_each"] == "${var.tpm == null ? [] : [var.tpm]}"
            and state["version"] == "${tpm_state.value.version}"
            and state["datastore_id"] == "${coalesce(tpm_state.value.datastore_id, local.resolved_datastore_id)}"
            and 'version = optional(string, "v2.0")' in hcl_block(declarations, "variable", "vm_instances")["type"],
            "The issuer needs a fresh TPM 2.0.")
    return guests.get("sockets", hcl_block(defaults, "variable", "sockets")["default"])


def check_clone(vm, variables, recipe):
    source = vm["template_vm_id"]
    require(valid_id(source) and valid_id(vm["vm_id"]) and source != vm["vm_id"]
            and (vm.get("template") is None or vm["template"] is False)
            and (vm.get("full_clone") is None or vm["full_clone"] is True),
            "ca-1 requires a distinct full clone.")
    builds = [build for build in recipe["templates"].values() if build["vm_id"] == source]
    require(len(builds) == 1, "The issuer clone must select a unique Tier 0 template recipe.")
    build = {**recipe["all"], **builds[0]}
    require(build["family"] == build["distribution"] == "debian"
            and Path(build["image_path"]).name.startswith("debian-12-generic-amd64-")
            and build["disk_size_gb"] <= vm["disk_size_gb"], "Expected the Debian 12 amd64 issuer recipe.")
    tpm = vm.get("tpm")
    require(isinstance(tpm, dict) and tpm.get("version", "v2.0") == "v2.0", "Missing issuer TPM 2.0.")
    # The upstream catalog can be empty. An example image path never establishes promotion.
    entry = variables["proxmox_template_catalog"].get(str(source))
    if entry is not None:
        require(entry["family"] == "debian" and entry["tpm_state_present"] is False,
                "The Shared clone source must be Debian and TPM-free.")


def check():
    tier = ROOT / "tier-0"
    terraform, ansible = tier / "terraform", tier / "ansible"
    deployment = terraform / "deployments/foundation"
    declarations = read_hcl(deployment / "variables.tf")
    sockets = check_module(terraform, deployment, declarations)
    variables = {}
    for path in (ROOT / "shared/config/platform.tfvars", ROOT / "shared/templates/proxmox-catalog.tfvars",
                 terraform / "common.tfvars.example", deployment / "terraform.tfvars.example"):
        variables.update(read_hcl(path))
    vm = variables["vm_instances"]["ca-1"]
    check_clone(vm, variables, example(tier / "templates/proxmox.yml.example"))
    require(valid_id(sockets) and vm.get("cores") is None and vm.get("memory") is None,
            "The reference uses its Shared profile without CPU or memory overrides.")
    cores, memory = resolve_size(vm["size"])
    classes = variables["proxmox_storage_classes"]
    disks, initialization = expected_linux_storage(vm, classes, {})
    local = classes["local"]["vm_disk"]
    require(set(disks) == {"scsi0", "scsi1"} and all(d["datastore"] == local for d in disks.values())
            and vm["storage_class"] == vm["extra_disks"][0].get("storage_class") == "local"
            and not vm["extra_disks"][0].get("datastore_id"),
            "Expected local scsi0 boot and scsi1 issuer data disks.")
    require(initialization == local and (vm["tpm"].get("datastore_id") or local) == local,
            "The issuer starter keeps cloud-init and TPM state on the local datastore.")
    folder = ansible / "group_vars"
    issuer = example(folder / "issuer.yml.example")
    require(issuer["openxpki_data_device"] == "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1"
            and issuer["openxpki_data_mount"] == "/srv/openxpki", "Issuer must select scsi1 for /srv/openxpki.")
    tree = example(ansible / "inventory/hosts.yml.example")["all"]
    group = tree["children"]["issuing_ca"]
    require(set(group["hosts"]) == {"ca-1"} and not group.get("children")
            and not any(tree["children"]["root_ca"].get(k) for k in ("hosts", "children")),
            "Select ca-1 as the dedicated issuer and keep root custody offline.")
    setup = {**example(folder / "all.yml.example"), **example(folder / "foundation.yml.example")}
    address = guest_address(tree, group, "ca-1", setup)
    key, entry = select_network("issuer", {"ca-1": vm}, variables, declarations)
    network, gateway = network_settings(entry)
    require(address is not None and network is not None, "Expected a static issuer address and example subnet.")
    check_address("ca-1", address, key, network, gateway)
    return {"vmId": vm["vm_id"], "cloneSource": vm["template_vm_id"], "profile": vm["size"],
            "vCPU": cores * sockets, "memoryMiB": memory, "diskClass": vm["storage_class"],
            "disks": disks, "network": key,
            "vnet": prepared_vnet(entry), "address": f"{address}/{network.prefixlen}", "gateway": str(gateway)}


def check_native(guest):
    from selected_configurations import assess_selected

    issuer = "HomelabIssuerProductArchitecture::'Infrastructure issuer reference'."
    network = NETWORK_PLAN + "'Control'.'Cryptographic services'"
    checks = {
        "issuerSize": issuer + "'VM size profile'.key == " + json.dumps(guest["profile"]),
        "issuerNetwork": issuer + "'Cryptographic services'.inputKey == " + json.dumps(guest["network"]),
        "issuerVNet": network + ".vnetName == " + json.dumps(guest["vnet"]),
        "issuerDiskClass": issuer + "'Issuer disk class'.className == " + json.dumps(guest["diskClass"]),
        "issuerStorage": "FourHostMaintenance::localDatastoreId == " + json.dumps(guest["disks"]["scsi0"]["datastore"]),
    }
    report = REPORTS / "issuer-binding.json"
    result = assess_selected(SimpleNamespace(
        skyview=os.environ["SKYVIEW_BIN"], toolchain=os.environ["SKYVIEW_SYSML_HOME"],
        adapter=os.environ["SKYVIEW_NATIVE_ADAPTER"], report=report, native_checks=checks,
    ))
    require(result["status"] == "passed" and all(result["nativeOutcomes"].get(key) is True for key in checks),
            f"Native issuer binding failed. See {report}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native", action="store_true", help="Compare size, network and local disk inputs to SysML.")
    args = parser.parse_args()
    try:
        guest = check()
        if args.native:
            check_native(guest)
    except (OSError, KeyError, TypeError, ValueError, yaml.YAMLError, TemplateError) as error:
        parser.exit(1, f"FAIL: ca-1 starter: {error}\n")
    print("ca-1 public inputs:", json.dumps(guest, sort_keys=True))
    print("Template approval, plan, inventory, mounted volume and issuer readiness remain unverified.")


if __name__ == "__main__":
    main()
