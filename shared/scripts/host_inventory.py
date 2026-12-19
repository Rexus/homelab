"""Read a private hardware inventory on the physical Proxmox node itself."""

import json
from pathlib import Path
import re
import socket
import subprocess
from uuid import UUID

from proxmox_capacity import Rejected, name, require, unique_fields, valid_id


SYS = Path("/sys")
MEMINFO = Path("/proc/meminfo")


def _system_id(value):
    require(name(value), "missing-system-uuid")
    try:
        identity = UUID(value)
    except ValueError:
        raise Rejected("invalid-system-uuid") from None
    require(str(identity) == value and len(set(identity.hex)) > 1 and value not in {
        "03000200-0400-0500-0006-000700080009", "00020003-0004-0005-0006-000700080009",
    }, "invalid-system-uuid")


def _disk_id(value):
    require(name(value) and value.isprintable(), "invalid-disk-identity")
    kind, _, key = value.partition(":")
    require(kind in ("wwn", "serial") and name(key)
            and key.casefold() not in ("unknown", "none", "n/a", "to be filled by o.e.m.")
            and not re.fullmatch(r"(?:0x)?(?:0+|f+)", key, re.IGNORECASE), "invalid-disk-identity")


def validate_node_name(node):
    require(name(node) and re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?", node),
            "invalid-node-name")


def validate_host(row):
    """Apply the same checks to a new capture and to a retained private observation."""
    require(isinstance(row, dict) and row.keys() == {
        "nodeName", "systemId", "physicalCores", "memoryMiB", "disks", "nics"
    }, "invalid-host-inventory")
    validate_node_name(row["nodeName"])
    _system_id(row["systemId"])
    require(valid_id(row["physicalCores"]) and valid_id(row["memoryMiB"]), "invalid-host-capacity")
    disks, nics = row["disks"], row["nics"]
    require(isinstance(disks, list) and disks and isinstance(nics, list) and nics,
            "missing-host-devices")
    identities = set()
    for disk in disks:
        require(isinstance(disk, dict) and disk.keys() == {"id", "bytes"} and valid_id(disk["bytes"]),
                "invalid-physical-disk")
        _disk_id(disk["id"])
        key = disk["id"].casefold()
        require(key not in identities, "duplicate-physical-disk")
        identities.add(key)
    names, macs = set(), set()
    for nic in nics:
        require(isinstance(nic, dict) and nic.keys() == {"name", "mac"} and name(nic["name"])
                and re.fullmatch(r"[a-zA-Z0-9_.-]{1,15}", nic["name"])
                and nic["name"] not in (".", "..", "lo"), "invalid-physical-nic")
        mac = nic["mac"]
        require(name(mac) and re.fullmatch(r"[0-9a-f]{2}(?::[0-9a-f]{2}){5}", mac)
                and int(mac[:2], 16) % 2 == 0 and mac != "00:00:00:00:00:00", "invalid-physical-mac")
        require(nic["name"] not in names and mac not in macs, "duplicate-physical-nic")
        names.add(nic["name"])
        macs.add(mac)
    return row


def read_command(*argv):
    """Run a collector's fixed argument vector without interactive input or diagnostic output."""
    try:
        output = subprocess.run(argv, check=True, timeout=30, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                env={"LC_ALL": "C", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin"}).stdout
        require(len(output) <= 16 * 1024 * 1024, "inventory-response-too-large")
        return output.decode("utf-8")
    except (OSError, UnicodeError, subprocess.SubprocessError):
        raise Rejected("inventory-command-unavailable") from None


def _physical_cores():
    # SMT siblings share a core, and different sockets can reuse a core number.
    output = read_command("/usr/bin/lscpu", "--online", "--physical", "--parse=CPU,SOCKET,CORE")
    cores, threads = set(), set()
    for line in output.splitlines():
        if line.startswith("#"):
            continue
        require(re.fullmatch(r"[0-9]+,[0-9]+,[0-9]+", line), "unknown-cpu-topology")
        cpu, package, core = map(int, line.split(","))
        require(cpu not in threads, "duplicate-logical-cpu")
        threads.add(cpu)
        cores.add((package, core))
    require(cores, "missing-online-cores")
    return len(cores)


def _memory_mib():
    # Kernel-usable memory is a conservative budget. MemAvailable varies with current load.
    totals = [line for line in MEMINFO.read_text(encoding="ascii").splitlines() if line.startswith("MemTotal:")]
    require(len(totals) == 1 and re.fullmatch(r"MemTotal:\s+[0-9]+\s+kB", totals[0]), "invalid-memtotal")
    return int(totals[0].split()[1]) // 1024


def _local_disk(kernel, transport):
    require(transport is None or name(transport), "invalid-disk-transport")
    if transport in ("iscsi", "fc", "fcoe", "rdma", "tcp"):
        return False
    device = (SYS / "block" / kernel / "device").resolve(strict=True)
    if kernel.startswith("nvme"):
        # A local NVMe namespace can live under a virtual multipath subsystem.
        paths = [device] if (device / "transport").is_file() else [
            path for path in device.iterdir() if re.fullmatch(r"nvme[0-9]+", path.name)]
        require(paths, "missing-nvme-controller")
        transports = {(path / "transport").read_text(encoding="ascii").strip() for path in paths}
        require(transports <= {"pcie", "fc", "rdma", "tcp", "loop"}, "unknown-nvme-transport")
        return transports == {"pcie"}
    return "virtual" not in device.parts and not any(re.fullmatch(r"virtio[0-9]+", p) for p in device.parts)


def disk_identity(device):
    """Use one local-disk filter and WWN/serial choice for inventory and block ancestry."""
    require(isinstance(device, dict) and name(device.get("type")) and name(device.get("kname")),
            "invalid-block-device")
    # A mapped RBD image can have TYPE=disk. Admit only direct host disk families.
    kernel = device["kname"]
    if device["type"] != "disk" or not re.fullmatch(r"sd[a-z]+|nvme[0-9]+n[0-9]+|mmcblk[0-9]+", kernel):
        return None
    if not _local_disk(kernel, device["tran"]):
        return None
    wwn = device["wwn"]
    if wwn is None or wwn == "":
        serial = device["serial"]
        require(name(serial), "missing-disk-identity")
        return "serial:" + serial
    require(name(wwn), "invalid-disk-identity")
    return "wwn:" + wwn.lower()


def _physical_disks():
    output = read_command("/usr/bin/lsblk", "--json", "--bytes", "--nodeps",
                          "--output", "KNAME,TYPE,SIZE,WWN,SERIAL,TRAN")
    devices = json.loads(output, object_pairs_hook=unique_fields)["blockdevices"]
    require(isinstance(devices, list), "invalid-block-devices")
    disks, sources = [], set()
    for device in devices:
        identity = disk_identity(device)
        if identity is None:
            continue
        # Two namespaces on the same controller cannot establish two physical media.
        kernel = device["kname"]
        source = kernel.rsplit("n", 1)[0] if kernel.startswith("nvme") else kernel
        require(source not in sources, "ambiguous-physical-disk")
        sources.add(source)
        disks.append({"id": identity, "bytes": device["size"]})
    return sorted(disks, key=lambda disk: disk["id"])


def _physical_nics():
    nics = []
    for port in sorted((SYS / "class/net").iterdir()):
        device = port / "device"
        if not device.exists() or (device / "physfn").exists():
            continue
        if any(re.fullmatch(r"virtio[0-9]+", p) for p in device.resolve(strict=True).parts):
            continue
        if (port / "type").read_text(encoding="ascii").strip() != "1":
            continue
        # Bonding can give multiple member ports the same current MAC.
        permanent = port / "bonding_slave/perm_hwaddr"
        source = permanent if permanent.exists() else port / "address"
        nics.append({"name": port.name, "mac": source.read_text(encoding="ascii").strip().lower()})
    return nics


def capture_host():
    """Return one observation without writing files or consulting a desired configuration."""
    try:
        identity = (SYS / "class/dmi/id/product_uuid").read_text(encoding="ascii").strip().lower()
        return validate_host({
            "nodeName": socket.gethostname().split(".", 1)[0], "systemId": identity,
            "physicalCores": _physical_cores(), "memoryMiB": _memory_mib(),
            "disks": _physical_disks(), "nics": _physical_nics(),
        })
    except Rejected:
        raise
    except (OSError, ValueError, TypeError, KeyError):
        raise Rejected("host-inventory-unavailable") from None
