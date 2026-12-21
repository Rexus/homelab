"""Check example or explicitly selected guest inputs without contacting a provider."""

import argparse
from ipaddress import IPv4Address, IPv4Interface, IPv4Network
import json
import os
from pathlib import Path
import re
from types import SimpleNamespace
from typing import NamedTuple

import hcl2
import yaml
from jinja2 import StrictUndefined, TemplateError
from jinja2.sandbox import SandboxedEnvironment

ROOT = Path(__file__).resolve().parents[2]
REPORTS = ROOT / ".tmp/skyview"
TIERS = {"edge": "tier-2", "infrastructure-runner": "tier-0", "cache": "tier-2", "intake": "tier-1"}

# Stable guest identities in these three selected references. Other deployments need
# their own selection before a different host population can be assessed.
GROUPS = {
    "infrastructure-runner": ("infrastructure_runner", {"iac-1"}),
    "cache": ("cache", {"cache-1", "cache-2"}),
    "intake": ("software_intake", {"intake-1"}),
}
NETWORK_PLAN = "PlatformNetworkArchitecture::'Platform network plan'."


class CacheSelection(NamedTuple):
    keys: frozenset[str]
    redundant: bool
    reference: bool


def cache_selection(keys=None, mode=None):
    """Keep the review independent of the Terraform and Ansible populations under test."""
    if keys is None and mode is None:
        return CacheSelection(frozenset(GROUPS["cache"][1]), True, True)
    if not keys or isinstance(keys, str) or any(not isinstance(key, str) or not key.strip() for key in keys):
        raise ValueError("Supply the reviewed inventory keys for an alternative cache selection.")
    if len(set(keys)) != len(keys):
        raise ValueError("Reviewed cache keys must be distinct.")
    if mode == "single":
        if len(keys) != 1:
            raise ValueError("Single mode selects exactly one cache VM.")
    elif mode not in (None, "redundant") or len(keys) < 2:
        raise ValueError("Redundant mode requires at least two cache VMs.")
    return CacheSelection(frozenset(keys), mode != "single", False)


def add_cache_arguments(parser):
    parser.add_argument("--cache-keys", nargs="+", help="Reviewed inventory keys. Omit for the selected example pair.")
    parser.add_argument("--cache-mode", choices=("single", "redundant"),
                        help="Use single for one VM with a VIP and no takeover. Defaults to redundant.")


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


def native_network_checks(profile, key, vnet=None):
    """Match the actual Terraform selector against the guest reference and owning provider."""
    if not isinstance(key, str) or not re.fullmatch(r"[a-zA-Z0-9_-]+", key):
        raise ValueError(f"Expected a literal network key for {profile}.")
    if profile == "infrastructure-runner":
        guest = ("HomelabDeliveryReferenceConfigurations::'Build execution boundaries'."
                 "'iac-1 / trusted runner option'.'VM administration'")
        provider = NETWORK_PLAN + "'Control'.'VM administration'"
        names = ("runnerNetworkKey", "vmAdministrationBinding")
    elif profile == "cache":
        guest = "SoftwareIntakeProductArchitecture::referenceExample.'External edge'"
        provider = NETWORK_PLAN + "'Edge / DMZ'.'External edge'"
        names = ("cacheNetworkKey", "externalEdgeBinding")
    elif profile == "intake":
        guest = "SoftwareIntakeProductArchitecture::'Verified publication reference'.'intake-1'.'Delivery edge'"
        provider = NETWORK_PLAN + "'Edge / DMZ'.'Delivery edge'"
        names = ("intakeNetworkKey", "deliveryEdgeBinding")
    else:
        raise ValueError(f"No native network binding for {profile}.")
    checks = {name: f"{owner}.inputKey == {json.dumps(key)}" for name, owner in zip(names, (guest, provider))}
    if vnet is not None:
        checks[names[1]] += f" and {provider}.vnetName == {json.dumps(vnet)}"
    return checks


def cache_checks(selection):
    owner = "SoftwareIntakeProductArchitecture::"
    count = len(selection.keys)
    redundant = json.dumps(selection.redundant)
    checks = {"cacheDeploymentAllowed": f"HomelabRecoveryRequirements::VmDeploymentAllowed({count}, {redundant})"}
    if selection.reference:
        checks["cacheReferenceCount"] = f"{owner}referenceExample.memberCount == {count}"
        checks["cacheReferenceRedundancy"] = f"{owner}referenceExample.requireVmRedundancy == {redundant}"
    return checks


def assess_networks(selections, cache=None, *, reference_vnets=None):
    from selected_configurations import assess_selected

    checks = {}
    for profile, key in selections.items():
        vnet = reference_vnets[profile] if reference_vnets is not None else None
        checks.update(native_network_checks(profile, key, vnet))
    if "cache" in selections:
        checks.update(cache_checks(cache or cache_selection()))
    profile = next(iter(selections)) if len(selections) == 1 else None
    title = "runner" if profile == "infrastructure-runner" else profile
    report = REPORTS / (f"{title}-network.json" if title else "guest-networks.json")
    if cache and not cache.reference:
        report = REPORTS / "cache-alternative-network.json"
    options = SimpleNamespace(
        skyview=os.environ["SKYVIEW_BIN"], toolchain=os.environ["SKYVIEW_SYSML_HOME"],
        adapter=os.environ["SKYVIEW_NATIVE_ADAPTER"], report=report, native_checks=checks,
    )
    result = assess_selected(options)
    if result["status"] != "passed" or any(result["nativeOutcomes"].get(name) is not True for name in checks):
        raise ValueError(f"Native guest network check failed. See {report}.")


def check_wiring(environment, guests, resource, profile):
    if (environment["source"] != "../../modules/environment_guests" or guests["source"] != "../../modules/vm"
            or environment["network_zones"] != "${merge(var.shared_network_zones, var.network_zones)}"
            or environment["default_vm_network_zone_key"] != "${var.default_vm_network_zone_key}"
            or environment["ansible_inventory_path"] != "${var.ansible_inventory_path}"
            or environment["ansible_group_vars_paths"] != "${var.ansible_group_vars_paths}"):
        raise ValueError(f"The {profile} resolver must receive tier network overrides and Ansible inputs.")
    nic, = resource["network_device"]
    if nic["model"] != "virtio":
        raise ValueError(f"The {profile} reference requires a VirtIO NIC.")
    initialization, = resource["initialization"]
    config, = initialization["ip_config"]
    ipv4, = config["ipv4"]
    for field, argument in (
        ("name", resource["name"]), ("vm_id", resource["vm_id"]),
        ("bridge", nic["bridge"]), ("vlan_id", nic["vlan_id"]), ("nic_firewall", nic["firewall"]),
        ("ipv4_address", ipv4["address"]), ("ipv4_gateway", ipv4["gateway"]),
    ):
        if guests[field] != "${each.value." + field + "}" or argument != "${var." + field + "}":
            raise ValueError(f"The {profile} VM must receive its resolved {field}.")


def guest_address(tree, group, name, setup):
    """Render the inherited inventory target using the setup inputs passed by deploy.sh."""
    ips = setup["platform_host_ips"]
    if ips[name] == "dhcp":
        return None
    guest = IPv4Address(str(ips[name]))
    variables = {**tree.get("vars", {}), **group.get("vars", {}), **(group["hosts"][name] or {}), **setup}
    template = SandboxedEnvironment(undefined=StrictUndefined).from_string(variables["ansible_host"])
    target = template.render(inventory_hostname=name, platform_host_ips=ips).strip()
    if target != str(guest):
        raise ValueError(f"The {name} Ansible target differs from its platform_host_ips address.")
    return guest


def vm_name(name, setup):
    prefix = setup.get("platform_hostname_prefix", "").strip()
    suffix = setup.get("platform_hostname_suffix", "").strip()
    if suffix:
        name = re.sub(r"-([0-9]+)$", lambda match: f"-{suffix}-{match[1]}", name)
    return f"{prefix}-{name}" if prefix else name


def prepared_vnet(entry):
    if entry.get("vlan_id") is not None:
        raise ValueError("A prepared SDN VNet attachment must omit the guest VLAN tag.")
    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]{1,7}", entry["bridge"]):
        raise ValueError("Select a prepared SDN VNet ID.")
    return entry["bridge"]


def network_settings(entry):
    bridge, vlan = entry["bridge"], entry.get("vlan_id")
    lookup = entry.get("sdn_lookup", False)
    if not isinstance(bridge, str) or not bridge.strip() or type(lookup) is not bool:
        raise ValueError("Select an existing bridge or a prepared SDN VNet with a boolean lookup flag.")
    if vlan is not None and (type(vlan) is not int or not 1 <= vlan <= 4094):
        raise ValueError("A guest VLAN tag must be an integer from 1 through 4094.")
    if lookup:
        prepared_vnet(entry)
        if any(entry.get(field) is not None for field in ("cidr_ipv4", "gateway_ipv4")):
            raise ValueError("An SDN lookup must omit the explicit subnet and gateway.")
        return None, None
    network = IPv4Network(entry["cidr_ipv4"])
    gateway = IPv4Address(str(entry["gateway_ipv4"])) if entry.get("gateway_ipv4") else None
    if gateway is not None and gateway not in network:
        raise ValueError("The gateway must be inside its configured subnet.")
    return network, gateway


def check_address(name, guest, key, network, gateway):
    if guest is None or network is None:
        return
    if gateway is None:
        raise ValueError(f"The static {name} reference needs a {key} gateway.")
    if guest not in network or guest == gateway:
        raise ValueError(f"The {name} address must be inside the {key} subnet and distinct from its gateway.")
    if network.prefixlen < 31 and {guest, gateway} & {network.network_address, network.broadcast_address}:
        raise ValueError(f"The {name} address and gateway must be usable host addresses.")


def cache_listener(setup, addresses, key, network, gateway):
    if setup.get("cache_keepalived_enabled") is not True or setup["cache_keepalived_group"] != "cache":
        raise ValueError("The selected cache must advertise its VIP through the cache group.")
    if None in addresses:
        raise ValueError("All cache members require static guest addresses.")
    base, step = setup["cache_keepalived_priority_base"], setup["cache_keepalived_priority_step"]
    if (type(base) is not int or type(step) is not int or step < 1
            or not 1 <= base - (len(addresses) - 1) * step <= base <= 254):
        raise ValueError("Every cache member must have a distinct priority from 1 through 254.")
    vrid = setup["cache_keepalived_virtual_router_id"]
    if type(vrid) is not int or not 1 <= vrid <= 255:
        raise ValueError("The cache virtual router ID must be an integer from 1 through 255.")
    cidr = setup["cache_proxy_vip_cidr"]
    if not isinstance(cidr, str) or not re.fullmatch(r"[0-9.]+/[1-9][0-9]?", cidr):
        raise ValueError("The cache VIP needs an explicit IPv4 prefix.")
    vip = IPv4Interface(cidr)
    check_address("cache VIP", vip.ip, key, network, gateway)
    if vip.ip in addresses:
        raise ValueError("The cache VIP must be distinct from every guest address.")
    port = setup["cache_proxy_port"]
    if type(port) is not int or not 1 <= port <= 65535:
        raise ValueError("The cache proxy port must be an integer from 1 through 65535.")
    templates = SandboxedEnvironment(undefined=StrictUndefined)
    templates.filters["regex_replace"] = lambda value, pattern, replacement: re.sub(pattern, replacement, value)
    for field, expected in (("cache_keepalived_vip_cidr", cidr), ("cache_proxy_vip", str(vip.ip)),
                            ("cache_squid_http_port", port)):
        value = templates.from_string(str(setup[field])).render(
            cache_proxy_vip_cidr=cidr, cache_proxy_port=port)
        if value.strip() != str(expected):
            raise ValueError(f"{field} differs from the selected cache listener.")
    return {"cache_proxy_vip_cidr": cidr, "cache_proxy_port": port, "cache_keepalived_enabled": True}


def select_network(profile, members, variables, declarations):
    # A tier zone replaces the entire Shared entry, including omitted optional fields.
    zones = {**variables.get("shared_network_zones", {}), **variables.get("network_zones", {})}
    default = hcl_block(declarations, "variable", "default_vm_network_zone_key")["default"]
    default = variables.get("default_vm_network_zone_key", default)
    keys = {vm.get("network_zone_key") or default for vm in members.values()}
    if len(keys) != 1:
        raise ValueError(f"The {profile} guests must select the same network.")
    key, = keys
    if key not in zones:
        raise ValueError(f"The {profile} network selector has no Shared or tier definition.")
    return key, zones[key]


def check_linux_clone_wiring(terraform, declarations, environment, guests, resource):
    """Follow the actual clone ID, distinct from the optional template tag alias."""
    for argument, variable in (("default_vm_template_id", "default_linux_vm_template_id"),
                               ("proxmox_template_catalog", "proxmox_template_catalog"),
                               ("linux_vm_template_catalog", "linux_vm_template_catalog")):
        if environment[argument] != "${var." + variable + "}":
            raise ValueError("Linux template inputs must reach the guest resolver.")
    resolver = terraform / "modules/environment_guests"
    catalog = read_hcl(resolver / "template-catalog.tf")
    if (hcl_block(catalog, "locals", "resolved_vm_template_ids") !=
            "${{for key, vm in var.vm_instances : key => coalesce(try(vm.template_vm_id, null), "
            "var.default_vm_template_id, 0)}}"
            or hcl_block(catalog, "locals", "template_metadata") !=
            "${merge(var.proxmox_template_catalog, var.linux_vm_template_catalog)}"):
        raise ValueError("The guest resolver must select the per-VM or default clone source.")
    resolved = hcl_block(read_hcl(resolver / "main.tf"), "locals", "resolved_vm_instances")
    output = hcl_block(read_hcl(resolver / "outputs.tf"), "output", "vm_instances")
    if (output["value"] != "${local.resolved_vm_instances}"
            or "full_clone = optional(bool, true)" not in hcl_block(declarations, "variable", "vm_instances")["type"]):
        raise ValueError("The deployment root must default to full clones and consume the resolved population.")
    clone, = resource["clone"]
    for field, expression, target in (
        ("template_vm_id", "local.resolved_vm_template_ids[key]", "vm_id"),
        ("template_node_name", "try(local.template_metadata[tostring(local.resolved_vm_template_ids[key])].node_name, null)",
         "node_name"),
        ("full_clone", "vm.full_clone", "full"),
    ):
        if (f", {field} = {expression}," not in resolved
                or guests[field] != "${each.value." + field + "}" or clone[target] != "${var." + field + "}"):
            raise ValueError(f"The Linux VM must receive its resolved {field} at clone.{target}.")


def cache_clone_inputs(vm, variables, initialized):
    # optional(bool, true) substitutes true for both omitted and explicitly null values.
    if vm.get("full_clone") is not None and vm["full_clone"] is not True:
        raise ValueError("Each cache member requires a full clone.")
    source = vm.get("template_vm_id")
    if source is None:
        source = variables.get("default_linux_vm_template_id")
    if source is None and not initialized:
        return {"full_clone": True, "template_vm_id": None, "template_node_name": None}
    if type(source) is not int or source <= 0:
        raise ValueError("Select a positive Linux template VMID for every cache member.")
    entry = variables.get("proxmox_template_catalog", {}).get(str(source))
    if not entry or not entry.get("family") or entry["family"] in ("windows", "talos", "other"):
        raise ValueError("The selected cache clone source needs a Linux catalog entry.")
    tpm_present = entry.get("tpm_state_present")
    if tpm_present is True or (vm.get("tpm") is not None and tpm_present is not False):
        raise ValueError("The cache template must be TPM-free before provisioning a fresh guest TPM.")
    metadata = variables.get("linux_vm_template_catalog", {}).get(str(source), entry)
    node = metadata.get("node_name")
    if node is not None and (not isinstance(node, str) or not node.strip()):
        raise ValueError("The cache template node must be a nonempty name or null for local cloning.")
    return {"full_clone": True, "template_vm_id": source, "template_node_name": node}


def check(profile="edge", starter=None, network_inputs=None, group_vars=None, inventory=None, native=False, *,
          tier_root=None, shared_inputs=None, initialized=False, cache=None):
    """Check one tier root. Never read project-local inputs unless explicitly requested."""
    if cache is not None and profile != "cache":
        raise ValueError("A cache selection requires the cache profile.")
    if initialized and (tier_root is None or shared_inputs is None):
        raise ValueError("Initialized checks require explicit tier and Shared inputs.")
    if tier_root is not None and shared_inputs is None:
        raise ValueError("A generated tier needs its corresponding Shared inputs.")
    tier = tier_root or ROOT / TIERS[profile]
    suffix = "" if initialized else ".example"
    terraform = tier / "terraform"
    deployment = terraform / "deployments" / profile
    inputs = read_hcl(starter or deployment / ("terraform.tfvars" + suffix))
    members = inputs["vm_instances"]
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
    # Cache hardware defaults may fill omitted fields only. Guest identities,
    # disk_size_gb, network and firewall inputs still belong to each member.
    vm_source = "${var.vm_instances}"
    if profile == "cache" and environment["vm_instances"] == "${local.cache_vm_instances}":
        vm_source = "${local.cache_vm_instances}"
        if hcl_block(main, "locals", "cache_vm_instances") != (
                "${{for key, vm in var.vm_instances : key => merge(vm, {for field, value in "
                "var.cache_vm_defaults : field => value if vm[field] == null})}}"):
            raise ValueError("Cache defaults must preserve the complete keyed VM population and overrides.")
    if (environment["vm_instances"] != vm_source
            or guests["for_each"] != "${module.environment.vm_instances}"
            or guests["disk_size_gb"] != "${each.value.disk_size_gb}"
            or locals_ != "${var.disk_size_gb}"
            or len(boot_disks) != 1 or boot_disks[0]["size"] != "${local.resolved_disk_size_gb}"):
        raise ValueError(f"The {profile} boot capacity must reach the Proxmox scsi0 argument.")
    if profile == "edge":
        if native:
            raise ValueError("Edge currently checks only its boot disks.")
        print(f"Checked {len(members)} edge starter VM input(s) and their Proxmox scsi0 argument.")
        return {}

    check_wiring(environment, guests, resource, profile)
    group_name, expected = GROUPS[profile]
    if profile == "cache":
        cache = cache or cache_selection()
        expected = cache.keys
    # deploy.sh layers whole Terraform variables in this order.
    platform = shared_inputs or ROOT / "shared/config/platform.tfvars"
    shared = read_hcl(platform)
    if profile == "cache":
        catalog = platform.parent.parent / "templates/proxmox-catalog.tfvars"
        if catalog.is_file():
            shared.update(read_hcl(catalog))
    common = read_hcl(network_inputs or terraform / ("common.tfvars" + suffix))
    variables = {**shared, **common, **inputs}
    if profile == "cache" and variables.get("cache_vm_defaults"):
        defaults = variables["cache_vm_defaults"]
        if defaults.get("full_clone") is not None and defaults["full_clone"] is not True:
            raise ValueError("Cache defaults cannot select linked clones.")
        if vm_source != "${local.cache_vm_instances}" or set(defaults) - {
                "size", "storage_class", "extra_disks", "tags", "full_clone"}:
            raise ValueError("Unsupported or disconnected cache VM defaults.")
    if set(members) != expected or variables.get("lxc_instances"):
        raise ValueError(f"Expected only the selected {profile} VMs: {sorted(expected)}.")
    vm_ids = [vm["vm_id"] for vm in members.values() if vm.get("vm_id") is not None]
    if any(type(value) is not int for value in vm_ids) or len(vm_ids) != len(set(vm_ids)):
        raise ValueError(f"Explicit {profile} VM IDs must be distinct integers.")
    declarations = read_hcl(deployment / "variables.tf")
    if profile == "cache":
        check_linux_clone_wiring(terraform, declarations, environment, guests, resource)
        variables.setdefault("default_linux_vm_template_id",
                             hcl_block(declarations, "variable", "default_linux_vm_template_id")["default"])
    key, entry = select_network(profile, members, variables, declarations)
    network, gateway = network_settings(entry)
    # Only public starters select this product's VNet IDs. Site inputs can use a
    # different VNet or a direct bridge, checked against their own plan and inventory.
    reference_vnets = None
    if not initialized and starter is None and network_inputs is None and shared_inputs is None:
        reference_vnets = {profile: prepared_vnet(entry)}
    ansible = tier / "ansible"
    hosts = inventory or ansible / "inventory" / ("hosts.yml" + suffix)
    tree = yaml.safe_load(hosts.read_text(encoding="utf-8-sig"))["all"]
    group = tree["children"][group_name]
    if set(group["hosts"]) != expected or group.get("children"):
        raise ValueError(f"The {group_name} inventory group differs from the selected VMs.")
    folder = ansible / "group_vars"
    setup_file = group_vars or folder / (profile.replace("-", "_") + ".yml" + suffix)
    setup = {}
    for path in (folder / ("all.yml" + suffix), setup_file):
        setup.update(yaml.safe_load(path.read_text(encoding="utf-8-sig")) or {})
    if profile == "cache" and set(setup["platform_host_ips"]) != expected:
        raise ValueError("The cache setup addresses differ from the selected VMs.")
    addresses = {name: guest_address(tree, group, name, setup) for name in members}
    static = [ip for ip in addresses.values() if ip is not None]
    if len(static) != len(set(static)):
        raise ValueError(f"The {profile} guests need distinct static addresses.")
    listener = cache_listener(setup, addresses.values(), key, network, gateway) if profile == "cache" else {}
    firewall = re.search(r"\bnic_firewall = optional\(bool, (true|false)\)",
                         hcl_block(declarations, "variable", "vm_instances")["type"])
    if not firewall:
        raise ValueError("Unable to resolve the deployment's NIC firewall default.")
    result = {}
    for name, guest in addresses.items():
        check_address(name, guest, key, network, gateway)
        address = "dhcp" if guest is None else f"{guest}/{network.prefixlen}" if network else None
        vm = members[name]
        clone = cache_clone_inputs(vm, variables, initialized) if profile == "cache" else {}
        if clone and clone["template_vm_id"] in vm_ids:
            raise ValueError("A cache template VMID cannot also identify a cache guest.")
        nic_firewall = vm.get("nic_firewall")
        if nic_firewall is not None and type(nic_firewall) is not bool:
            raise ValueError(f"{name}.nic_firewall must be boolean.")
        result[name] = {
            "name": vm_name(name, setup), "vm_id": vm.get("vm_id"), "disk_size_gb": vm["disk_size_gb"],
            "network_zone_key": key, "bridge": entry["bridge"], "vlan_id": entry.get("vlan_id"),
            "nic_firewall": firewall[1] == "true" if nic_firewall is None else nic_firewall,
            "sdn_lookup": network is None, "ip": str(guest) if guest is not None else None,
            "ipv4_address": address, "ipv4_gateway": str(gateway) if gateway and guest is not None else None,
            **listener, **clone,
        }
        if network is None:
            print(f"{name}: SDN address checks deferred to the resolved plan.")
        if guest is None:
            print(f"{name}: DHCP lease and routing deferred.")
        elif network is not None and not initialized:
            print(f"{name}: Ansible target {guest}, expected guest address {address}, gateway {gateway}.")
    if native:
        assess_networks({profile: key}, cache, reference_vnets=reference_vnets)
    if cache:
        if any(guest["template_vm_id"] is None for guest in result.values()):
            print("Full-clone wiring checked. Template selection deferred to initialized inputs.")
        else:
            print("Full-clone inputs checked. Existing disk independence needs separate evidence.")
        print("VM redundancy requested. Failover remains unverified." if cache.redundant
              else "Single cache VM with one VIP. No takeover capability.")
    print(f"Checked {len(members)} {profile} VM input(s), scsi0, NIC and cloud-init bindings.")
    return result


def main():
    parser = argparse.ArgumentParser(description="Check guest disk and network inputs against the selected model.")
    parser.add_argument("--profile", choices=(*TIERS, "all"), default="edge")
    parser.add_argument("--starter", type=Path, help="Override the deployment tfvars file.")
    parser.add_argument("--network-inputs", type=Path, help="Override the tier common tfvars file.")
    parser.add_argument("--group-vars", type=Path, help="Override the setup group variables file.")
    parser.add_argument("--inventory", type=Path, help="Override the inventory file.")
    parser.add_argument("--tier-root", type=Path, help="Select a generated tier repository.")
    parser.add_argument("--shared-inputs", type=Path, help="Select the Shared config/platform.tfvars file.")
    parser.add_argument("--initialized", action="store_true",
                        help="Read initialized base inputs only. Environment and command-line overlays are excluded.")
    parser.add_argument("--native", action="store_true",
                        help="Evaluate network keys, starter VNet selections and cache VM eligibility in SysML.")
    add_cache_arguments(parser)
    args = parser.parse_args()
    if args.native and args.profile == "edge":
        parser.error("--native requires a network profile or all.")
    try:
        keys, mode = vars(args).pop("cache_keys"), vars(args).pop("cache_mode")
        if keys is not None or mode is not None:
            if args.profile != "cache":
                parser.error("--cache-keys and --cache-mode require --profile cache.")
            args.cache = cache_selection(keys, mode)
        if args.profile == "all":
            if any(value for name, value in vars(args).items() if name not in ("profile", "native")):
                parser.error("Use a single profile for input overrides.")
            selections, vnets = {}, {}
            for profile in TIERS:
                result = check(profile)
                if result:
                    guest = next(iter(result.values()))
                    selections[profile] = guest["network_zone_key"]
                    vnets[profile] = guest["bridge"]
            if args.native:
                assess_networks(selections, reference_vnets=vnets)
        else:
            check(**vars(args))
    except Exception as error:
        if args.initialized:
            # HCL/YAML parse errors can include the original site inputs.
            parser.exit(1, f"FAIL: invalid or unreadable initialized {args.profile} binding.\n")
        if isinstance(error, (OSError, KeyError, TypeError, ValueError, yaml.YAMLError, TemplateError)):
            parser.exit(1, f"FAIL: {error}\n")
        raise


if __name__ == "__main__":
    main()
