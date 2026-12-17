"""Private capacity inputs and Terraform doubles for isolated integration tests."""

from copy import deepcopy
from hashlib import sha256
from datetime import datetime, timedelta, timezone
import json
from pathlib import Path


def seconds_ago(seconds):
    return (datetime.now(timezone.utc) - timedelta(seconds=seconds)).isoformat()


def selection(setup="cache", environment="prod"):
    source = Path(__file__).resolve().parents[1] / "architecture/generated/manifest.json"
    baseline = json.loads(source.read_text())["configurationAssessment"]
    claims = {"cache": "redundant", "intake": "standalone", "hosts": "ha"}
    data = {
        "setup": setup, "environment": environment, "claim": claims[setup],
        "modelSourcesSHA256": baseline["modelSourcesSHA256"],
        "hosts": [{"nodeName": "node-" + slot, "physicalHostId": "asset-" + slot} for slot in "abc"],
        "restorationPlan": {
            "approvedPlanAndSla": True, "scenario": "host-loss" if setup == "hosts" else "vm-loss",
            "affectedService": setup, "responsibleOwner": "fixture owner", "procedure": "exercise-1",
            "serviceProbe": "probe-function", "protectionProbe": "probe-capacity",
            "sla": {"revision": "test", "startEvent": "confirmed fault",
                    "serviceDeadlineSeconds": 30, "protectionDeadlineSeconds": 300},
        },
    }
    if setup == "cache":
        data.update(rule="cache-separate", members={"cache-1": 2411, "cache-2": 2412})
    if setup == "intake":
        data.update(members={"intake-1": 1321})
    if setup != "hosts":
        data["guestRequest"] = {
            "changeId": "fixture-change-1", "ownerTier": 2 if setup == "cache" else 1,
            "permitted": True, "providersReady": True, "profileAccepted": True,
            "maxObservationAgeSeconds": 120,
        }
        data["guestProfiles"] = {"linux": {
            "templateVmid": 9101, "templateNode": "node-a", "templateTitle": "rocky-template-build-1",
            "revision": "published-revision-1", "secureBoot": True, "bios": "ovmf", "machine": "q35",
            "scsiHardware": "virtio-scsi-single", "preEnrolledKeys": True, "tpmVersion": "v2.0",
        }}
        data["memberProfiles"] = {key: "linux" for key in data["members"]}
    return data


def plan_for(selected):
    inputs, modules, changes = {}, [], []
    for (key, vmid), host in zip(selected["members"].items(), selected["hosts"]):
        boot, data = (40, 200) if selected["setup"] == "intake" else (30, 250)
        inputs[key] = {"vm_id": vmid, "tpm": {"version": "v2.0"}, "storage_class": "local",
                       "disk_size_gb": boot, "nic_firewall": True, "full_clone": True,
                       "extra_disks": [{"interface": "scsi1", "size_gb": data, "storage_class": "local"}]}
        parent = 'module.vms[' + json.dumps(key) + ']'
        kind = "proxmox_virtual_environment_vm"
        resource = {"address": f"{parent}.{kind}.this", "mode": "managed", "type": kind, "name": "this",
                    "provider_name": "registry.terraform.io/bpg/proxmox"}
        values = {"vm_id": vmid, "name": "site-" + key, "node_name": host["nodeName"],
                  "started": True, "template": False,
                  "clone": [{"vm_id": 9101, "full": True, "node_name": "node-a"}],
                  "agent": [{"enabled": True}], "bios": "ovmf", "machine": "q35",
                  "scsi_hardware": "virtio-scsi-single", "boot_order": ["scsi0"],
                  "efi_disk": [{"datastore_id": "local", "type": "4m", "pre_enrolled_keys": True}],
                  "tpm_state": [{"datastore_id": "local", "version": "v2.0"}],
                  "disk": [{"interface": "scsi0", "size": boot, "datastore_id": "local"},
                           {"interface": "scsi1", "size": data, "datastore_id": "local"}],
                  "network_device": [{"bridge": "vmbr0", "vlan_id": 22, "model": "virtio", "firewall": True}],
                  "initialization": [{"datastore_id": "local", "ip_config": [{"ipv4": [{
                      "address": f"192.0.2.{10 + len(inputs)}/24", "gateway": "192.0.2.1"}]}]}]}
        modules.append({"address": parent, "resources": [{**resource, "values": values}]})
        changes.append({**resource, "change": {"actions": ["create"], "after": deepcopy(values),
                                               "after_unknown": {"network_device": [{"mac_address": True}]}}})
    return {"format_version": "1.2", "timestamp": seconds_ago(600), "complete": True, "errored": False,
            "variables": {"vm_instances": {"value": inputs}, "lxc_instances": {"value": {}},
                          "default_linux_vm_template_id": {"value": 9101},
                          "default_vm_network_zone_key": {"value": "selected"},
                          "network_zones": {"value": {"selected": {"bridge": "vmbr0", "vlan_id": 22,
                              "cidr_ipv4": "192.0.2.0/24", "gateway_ipv4": "192.0.2.1"}}},
                          "proxmox_storage_classes": {"value": {"local": {"vm_disk": "local"}}},
                          "proxmox_template_catalog": {"value": {"9101": {
                              "title": "rocky-template-build-1", "node_name": "node-a",
                              "bios": "ovmf", "machine": "q35", "scsi_hardware": "virtio-scsi-single",
                              "efi_pre_enrolled_keys": True, "tpm_state_present": False,
                              "family": "redhat", "tags": ["el10"]}}}},
            "planned_values": {"root_module": {"child_modules": modules}}, "resource_changes": changes}


def guest_evidence(applied, *, revision="published-revision-1", change_id="fixture-change-1"):
    """Independent synthetic provider and guest observations, captured after successful apply."""
    evidence = {k: applied[k] for k in ("setup", "environment", "bindingSHA256", "planSHA256", "appliedAt")}
    evidence["appliedSHA256"] = sha256((json.dumps(applied, sort_keys=True, indent=2) + "\n").encode()).hexdigest()
    evidence.update(changeId=change_id, ownerTier=2 if applied["setup"] == "cache" else 1,
                    proxmox=[], guests=[])
    for i, member in enumerate(applied["members"], 1):
        key, vmid, node = member["key"], member["vmid"], member["node"]
        identity = dict(changeId=evidence["changeId"], inventoryName=key, vmid=vmid,
                        observedAt=seconds_ago(0))
        mac = f"02:00:00:00:00:{i:02x}"
        address = f"192.0.2.{10 + i}/24"
        boot, data = (40, 200) if applied["setup"] == "intake" else (30, 250)
        disks = {f"scsi{n}": dict(datastore="local", sizeGiB=size, volumeId=f"vm-{vmid}-disk-{n}",
                                  backingVolumeId=None) for n, size in enumerate((boot, data))}
        provider = dict(identity, name="site-" + key, type="qemu", template=False, status="running",
                        node=node, physicalHostId=node.replace("node-", "asset-"), agentEnabled=True,
                        network={"net0": f"virtio={mac},bridge=vmbr0,tag=22,firewall=1"},
                        ipconfig0=f"ip={address},gw=192.0.2.1",
                        clone=dict(templateVmid=9101, templateNode="node-a", templateTitle="rocky-template-build-1",
                                   revision=revision, full=True, sourceVolumeId="vm-9101-disk-0"),
                        disks=disks, initializationDatastore="local",
                        firmware=dict(bios="ovmf", machine="q35", scsiHardware="virtio-scsi-single",
                                      efi=dict(datastore="local", type="4m", preEnrolledKeys=True),
                                      tpm=dict(datastore="local", version="v2.0")),
                        tpmStateId=f"vm-{vmid}-tpm", tpmCreatedForVmid=vmid)
        guest = dict(identity, hostname="site-" + key, mac=mac, device="ens18", ipv4=[address],
                     defaultRoutes=[dict(dev="ens18", gateway="192.0.2.1")], agentRunning=True,
                     bootDisk="scsi0", diskSizesGiB={"scsi0": boot, "scsi1": data},
                     bootMode="uefi", secureBoot=True, tpmVersion="v2.0")
        evidence["proxmox"].append(provider)
        evidence["guests"].append(guest)
    return evidence


def install_guest_tools(directory, setup, addresses):
    """Simulate only Ansible. Require the workspace lock and release before guest configuration."""
    group = "cache" if setup == "cache" else "software_intake"
    targets = directory / "targets.json"
    targets.write_text(json.dumps({
        group: {"hosts": list(addresses)},
        "_meta": {"hostvars": {key: {"ansible_host": ip, "platform_host_ips": addresses}
                               for key, ip in addresses.items()}},
    }))
    for tool in ("ansible-playbook", "ansible-inventory"):
        command = directory / tool
        command.write_text("""#!/usr/bin/env python3
import fcntl, json, os, pathlib, sys
if any(arg.endswith('/control-node.yml') for arg in sys.argv):
    sys.exit(0)
tool = pathlib.Path(sys.argv[0]).name
with open(os.environ['TEST_GUEST_LOG'], 'a') as output:
    output.write(json.dumps([tool, *sys.argv[1:]]) + '\\n')
if not any('/maintenance/' in arg for arg in sys.argv):
    fd = os.open(os.environ['TEST_LOCK_PATH'], os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        pass
    else:
        sys.exit('Released the protection lock before configuration finished')
    if tool == 'ansible-playbook':
        assert (pathlib.Path(os.environ['TEST_LOCK_PATH']) / 'handoff.json').is_file()
if tool == 'ansible-inventory':
    assert '--list' in sys.argv and pathlib.Path.cwd().name == 'ansible'
    print(pathlib.Path(os.environ['TEST_TARGETS']).read_text())
else:
    sys.exit(int(os.environ.get('TEST_CONFIGURATION_EXIT', '0')))
""")
        command.chmod(0o755)
    return targets, directory / "guest-calls.jsonl"
