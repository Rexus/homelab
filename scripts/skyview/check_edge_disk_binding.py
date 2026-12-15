import argparse
from ipaddress import IPv4Address, IPv4Network
import json
import os
from pathlib import Path
import re
from types import SimpleNamespace

import hcl2
import yaml
from jinja2 import StrictUndefined, TemplateError
from jinja2.sandbox import SandboxedEnvironment

ROOT = Path(__file__).resolve().parents[2]
RUNNER_REPORT = ROOT / ".tmp/skyview/runner-network.json"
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


def runner_address(ansible, group_vars, inventory):
    """Resolve the starter's inventory expression with only the inputs it consumes."""
    hosts = inventory or ansible / "inventory/hosts.yml.example"
    values = group_vars or ansible / "group_vars/infrastructure_runner.yml.example"
    tree = yaml.safe_load(hosts.read_text(encoding="utf-8-sig"))["all"]
    group = tree["children"]["infrastructure_runner"]
    if "iac-1" not in group["hosts"]:
        raise ValueError("The infrastructure_runner inventory group must include iac-1.")
    setup = yaml.safe_load(values.read_text(encoding="utf-8-sig"))
    ips = setup["platform_host_ips"]
    address = ips["iac-1"]
    if address == "dhcp":
        return None
    guest = IPv4Address(str(address))
    variables = {**tree.get("vars", {}), **group.get("vars", {}), **(group["hosts"]["iac-1"] or {}), **setup}
    template = SandboxedEnvironment(undefined=StrictUndefined).from_string(variables["ansible_host"])
    target = template.render(inventory_hostname="iac-1", platform_host_ips=ips).strip()
    if target != str(guest):
        raise ValueError("The iac-1 Ansible target differs from its platform_host_ips address.")
    return guest


def check_runner_wiring(environment, guests, resource):
    if (environment["source"] != "../../modules/environment_guests" or guests["source"] != "../../modules/vm"
            or environment["network_zones"] != "${merge(var.shared_network_zones, var.network_zones)}"
            or environment["ansible_inventory_path"] != "${var.ansible_inventory_path}"
            or environment["ansible_group_vars_paths"] != "${var.ansible_group_vars_paths}"):
        raise ValueError("The runner resolver must receive tier network overrides and Ansible inputs.")
    nic, = resource["network_device"]
    for field in ("bridge", "vlan_id"):
        if (guests[field] != "${each.value." + field + "}"
                or nic[field] != "${var." + field + "}"):
            raise ValueError(f"The runner's Proxmox NIC must receive its resolved {field}.")
    initialization, = resource["initialization"]
    config, = initialization["ip_config"]
    ipv4, = config["ipv4"]
    for field in ("address", "gateway"):
        if (guests["ipv4_" + field] != "${each.value.ipv4_" + field + "}"
                or ipv4[field] != "${var.ipv4_" + field + "}"):
            raise ValueError(f"The runner's cloud-init must receive its resolved IPv4 {field}.")


def check_native_network_key(key):
    """Compare the starter with both the guest reference and its shared provider."""
    from selected_configurations import assess_selected

    if not isinstance(key, str) or not re.fullmatch(r"[a-zA-Z0-9_-]+", key):
        raise ValueError("Expected a literal network key in the infrastructure-runner starter.")
    guest = ("HomelabDeliveryReferenceConfigurations::'Build execution boundaries'."
             "'iac-1 / trusted runner option'.'Host management network'")
    network = "PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management'"
    literal = json.dumps(key)
    options = SimpleNamespace(
        skyview=os.environ["SKYVIEW_BIN"], toolchain=os.environ["SKYVIEW_SYSML_HOME"],
        adapter=os.environ["SKYVIEW_NATIVE_ADAPTER"], report=RUNNER_REPORT,
        native_checks={"runnerNetworkKey": f"{guest}.inputKey == {literal}",
                       "hostManagementKey": f"{network}.inputKey == {literal}"},
    )
    result = assess_selected(options)
    if result["status"] != "passed":
        raise ValueError(f"Native runner network check failed for {key}. See {options.report}.")


def check_runner_management(terraform, key, network_inputs, group_vars, inventory):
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
    guest = runner_address(terraform.parent / "ansible", group_vars, inventory)
    if lookup:
        if any(entry.get(field) is not None for field in ("cidr_ipv4", "gateway_ipv4")):
            raise ValueError("An SDN lookup must omit the explicit subnet and gateway.")
        print(f"Checked iac-1 management: SDN VNet {bridge}. Address checks deferred to the resolved plan.")
        return
    network = IPv4Network(entry["cidr_ipv4"])
    if guest is None:
        print(f"Checked iac-1 management: {bridge}, subnet {network}. DHCP lease and routing deferred.")
        return
    if not entry.get("gateway_ipv4"):
        raise ValueError("The static iac-1 reference needs a management gateway.")
    gateway = IPv4Address(str(entry["gateway_ipv4"]))
    if gateway not in network:
        raise ValueError("The host management gateway must be inside its configured subnet.")
    if guest not in network or guest == gateway:
        raise ValueError("The iac-1 address must be inside the management subnet and distinct from its gateway.")
    if network.prefixlen < 31 and {guest, gateway} & {network.network_address, network.broadcast_address}:
        raise ValueError("The iac-1 address and gateway must be usable host addresses.")
    tag = f"VLAN {vlan}" if vlan is not None else "no guest VLAN tag"
    print(f"Checked iac-1 management: {bridge}, {tag}, subnet {network}, gateway {gateway}, "
          f"Ansible target {guest}, expected guest address {guest}/{network.prefixlen}.")


def check(profile="edge", starter=None, network_inputs=None, group_vars=None, inventory=None, native=False):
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
        check_runner_wiring(environment, guests, resource)
        key = members["iac-1"]["network_zone_key"]
        if native:
            check_native_network_key(key)
        check_runner_management(terraform, key, network_inputs, group_vars, inventory)


def main():
    parser = argparse.ArgumentParser(description="Check the repository IaC fields bound to guest disks and networking.")
    parser.add_argument("--profile", choices=TIERS, default="edge")
    parser.add_argument("--starter", type=Path, help="Override the starter for an isolated comparison control.")
    parser.add_argument("--network-inputs", type=Path, help="Override the network file for an isolated comparison control.")
    parser.add_argument("--group-vars", type=Path, help="Use an isolated infrastructure_runner group variables file.")
    parser.add_argument("--inventory", type=Path, help="Use an isolated runner inventory.")
    parser.add_argument("--native", action="store_true", help="Evaluate the runner and provider keys in SysML.")
    args = parser.parse_args()
    if args.native and args.profile != "infrastructure-runner":
        parser.error("--native requires --profile infrastructure-runner.")
    try:
        check(args.profile, args.starter, args.network_inputs, args.group_vars, args.inventory, args.native)
    except (OSError, KeyError, TypeError, ValueError, yaml.YAMLError, TemplateError) as error:
        parser.exit(1, f"FAIL: {error}\n")


if __name__ == "__main__":
    main()
