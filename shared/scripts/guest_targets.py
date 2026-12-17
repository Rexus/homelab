"""Verify the configuration play's effective Ansible group and IPv4 destinations offline."""

from ipaddress import IPv4Address
import os
from pathlib import Path
import subprocess

from check_restoration import parse_json
from proxmox_capacity import Rejected, name, require


GROUPS = {"cache": "cache", "intake": "software_intake"}

# ansible-inventory reports the inherited formula without rendering it. Only its
# static branch is supported here. Never evaluate arbitrary inventory expressions.
INHERITED_HOST = """{{
  platform_fqdn | default(inventory_hostname)
  if (platform_host_ips | default({})).get(inventory_hostname) == 'dhcp'
  else (platform_host_ips | default({})).get(inventory_hostname, inventory_hostname)
}}"""
SSH_OVERRIDES = ("ssh_host", "ssh_port", "ssh_executable", "ssh_args", "ssh_common_args", "ssh_extra_args")


def _inventory(inventory, variables, playbook_dir):
    command = ["ansible-inventory", "-i", str(inventory), "--list", "--playbook-dir", str(playbook_dir)]
    for path in variables:
        command.extend(["-e", "@" + str(path)])
    try:
        # Match the deployment's ordered extra vars and vault configuration. Both
        # streams can contain credentials. Never write them to logs or receipts.
        completed = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True,
                                   timeout=60, check=True)
        document = parse_json(completed.stdout)
    except (OSError, ValueError, subprocess.SubprocessError):
        raise Rejected("ansible-inventory-unavailable-or-invalid") from None
    require(isinstance(document, dict) and isinstance(document.get("_meta"), dict)
            and isinstance(document["_meta"].get("hostvars"), dict), "missing-ansible-hostvars")
    return document


def _members(document, group):
    pending, visited, members = [group], set(), set()
    while pending:
        key = pending.pop()
        if key in visited:
            continue
        visited.add(key)
        row = document.get(key)
        require(isinstance(row, dict) and key not in document["_meta"]["hostvars"],
                "unknown-or-ambiguous-ansible-group")
        hosts, children = row.get("hosts", []), row.get("children", [])
        require(all(isinstance(items, list) and all(map(name, items)) for items in (hosts, children)),
                "invalid-ansible-group")
        members.update(hosts)
        pending.extend(children)
    return members


def check_targets(setup, inventory, variables, targets, *, vip=None):
    """Run in the owning ansible directory with the same config and inputs as deploy.sh."""
    require(setup in GROUPS and targets and all(name(k) and name(v) for k, v in targets.items()),
            "missing-guest-targets")
    try:
        addresses = {IPv4Address(ip) for ip in targets.values()}
    except ValueError:
        raise Rejected("invalid-guest-target-address") from None
    require(len(addresses) == len(targets), "duplicate-guest-target-address")
    require(not any(os.environ.get("ANSIBLE_" + key.upper()) for key in SSH_OVERRIDES)
            and os.environ.get("ANSIBLE_TRANSPORT", "ssh") in ("ssh", "ansible.builtin.ssh"),
            "unsupported-ansible-transport-override")
    # The compatibility entry points import the deployment plays. Check both
    # locations when the parent directory has additional variable sources.
    playbooks = Path.cwd() / "playbooks"
    directories = [playbooks / "deployment"]
    if any((playbooks / source).exists() for source in ("host_vars", "group_vars")):
        directories.append(playbooks)
    for directory in directories:
        document = _inventory(inventory, variables, directory)
        group = GROUPS[setup]
        require(_members(document, group) == targets.keys(), "ansible-guest-membership-mismatch")
        for key, ip in targets.items():
            host = document["_meta"]["hostvars"].get(key)
            require(isinstance(host, dict) and host.get("inventory_hostname", key) == key
                    and isinstance(host.get("platform_host_ips"), dict)
                    and host["platform_host_ips"].get(key) == ip
                    and host.get("ansible_host") in (ip, INHERITED_HOST), "ansible-guest-address-mismatch")
            require(host.get("ansible_connection", "ssh") in ("ssh", "ansible.builtin.ssh")
                    and not any("ansible_" + field in host for field in SSH_OVERRIDES),
                    "unsupported-ansible-connection-override")
            if vip is not None:
                require(setup == "cache" and host.get("cache_proxy_vip_cidr") == vip
                        and host.get("cache_keepalived_vip_cidr", vip) in (vip, "{{ cache_proxy_vip_cidr }}"),
                        "unapproved-cache-vip")
            if setup == "cache" and host.get("cache_keepalived_group", group) != group:
                peers = host["cache_keepalived_group"]
                require(name(peers) and _members(document, peers) == targets.keys(),
                        "ansible-cache-peer-mismatch")
