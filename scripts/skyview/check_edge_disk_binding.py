import argparse
from ipaddress import IPv4Address, IPv4Network
from pathlib import Path

import hcl2

ROOT = Path(__file__).resolve().parents[2]
TIERS = {"edge": "tier-2", "infrastructure-runner": "tier-0"}


def read_hcl(path):
    with path.open(encoding="utf-8-sig") as source:
        return hcl2.load(source, serialization_options=hcl2.SerializationOptions(
            strip_string_quotes=True, with_comments=False
        ))


def hcl_block(document, kind, *labels):
    def find(blocks, label):
        matches = [block[label] for block in blocks if label in block]
        if len(matches) != 1:
            raise ValueError(f"Expected one HCL {kind} block member {label}")
        return matches[0]

    contents = document[kind]
    for label in labels:
        contents = find(contents, label) if isinstance(contents, list) else contents[label]
    return contents


def check_runner_management(terraform, instance, guests, resource, network_inputs=None):
    key = instance["network_zone_key"]
    if key != "management":
        raise ValueError("The iac-1 reference must select its Host management network.")
    entry = read_hcl(network_inputs or terraform / "common.tfvars.example")["network_zones"][key]
    bridge = entry["bridge"]
    vlan = entry.get("vlan_id")
    lookup = entry.get("sdn_lookup", False)
    if not isinstance(bridge, str) or not bridge.strip():
        raise ValueError("Host management must select an existing bridge or a prepared SDN VNet.")
    if vlan is not None and (type(vlan) is not int or not 1 <= vlan <= 4094):
        raise ValueError("A guest VLAN tag must be an integer from 1 through 4094.")
    if lookup and vlan is not None:
        raise ValueError("An SDN lookup attachment must omit the guest VLAN tag.")
    if not lookup:
        network = IPv4Network(entry["cidr_ipv4"])
        gateway = IPv4Address(entry["gateway_ipv4"])
        if gateway not in network:
            raise ValueError("The host management gateway must be inside its configured subnet.")
    nic, = resource["network_device"]
    for field in ("bridge", "vlan_id"):
        if (guests[field] != "${each.value." + field + "}"
                or nic[field] != "${var." + field + "}"):
            raise ValueError(f"The runner's Proxmox NIC must receive its resolved {field}.")
    if lookup:
        print(f"Checked iac-1 management: SDN VNet {bridge}, subnet and gateway from Proxmox lookup.")
    elif vlan is None:
        print(f"Checked iac-1 management: {bridge} with no guest VLAN tag, subnet {network}, gateway {gateway}.")
    else:
        print(f"Checked iac-1 management: bridge {bridge}, VLAN {vlan}, subnet {network}, gateway {gateway}.")


def check(profile="edge", starter=None, network_inputs=None):
    terraform = ROOT / TIERS[profile] / "terraform"
    deployment = terraform / "deployments" / profile
    instances = read_hcl(starter or deployment / "terraform.tfvars.example")["vm_instances"]
    members = {key: value for key, value in instances.items() if not key.startswith("__")}
    if not members:
        raise ValueError(f"The {profile} starter must contain VM examples.")
    for name, value in members.items():
        size = value["disk_size_gb"]
        if type(size) is not int or size < 1:
            raise ValueError(f"{name}.disk_size_gb must be a positive integer in GiB.")

    main = read_hcl(deployment / "main.tf")
    environment = hcl_block(main, "module", "environment")
    guests = hcl_block(main, "module", "vms")
    vm = read_hcl(terraform / "modules/vm/main.tf")
    resource = hcl_block(vm, "resource", "proxmox_virtual_environment_vm", "this")
    boot_disks = [disk for disk in resource["disk"] if disk["interface"] == "scsi0"]
    locals_ = hcl_block(vm, "locals", "resolved_disk_size_gb")
    if (environment["vm_instances"] != "${var.vm_instances}"
            or guests["for_each"] != "${module.environment.vm_instances}"
            or guests["disk_size_gb"] != "${each.value.disk_size_gb}"
            or locals_ != "${var.disk_size_gb}"
            or len(boot_disks) != 1 or boot_disks[0]["size"] != "${local.resolved_disk_size_gb}"):
        raise ValueError(f"The {profile} boot capacity must reach the Proxmox scsi0 argument.")
    print(f"Checked {len(members)} {profile} starter VM input(s) and their Proxmox scsi0 argument.")
    if profile == "infrastructure-runner":
        check_runner_management(terraform, members["iac-1"], guests, resource, network_inputs)


def main():
    parser = argparse.ArgumentParser(description="Check the repository IaC fields bound to guest disks and networking.")
    parser.add_argument("--profile", choices=TIERS, default="edge")
    parser.add_argument("--starter", type=Path, help="Override the starter for an isolated comparison control.")
    parser.add_argument("--network-inputs", type=Path, help="Override the network file for an isolated comparison control.")
    args = parser.parse_args()
    try:
        check(args.profile, args.starter, args.network_inputs)
    except (OSError, KeyError, TypeError, ValueError) as error:
        parser.exit(1, f"FAIL: {error}\n")


if __name__ == "__main__":
    main()
