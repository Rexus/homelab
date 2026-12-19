"""Use the same VM profiles as the tier VM module and the Talos deployment roots."""

from pathlib import Path

from check_restoration import read_json
from proxmox_capacity import Rejected, name, require, valid_id


CATALOG = Path(__file__).resolve().parents[1] / "config/guest-sizes.json"


def vm_sizes():
    """Read the VM section once per assessment, including in generated Shared repositories."""
    try:
        profiles = read_json(CATALOG)["vm"]
    except (OSError, KeyError, TypeError, ValueError):
        raise Rejected("missing-or-invalid-vm-size-catalog") from None
    require(isinstance(profiles, dict) and profiles and all(
        name(key) and isinstance(row, dict) and valid_id(row.get("cores")) and valid_id(row.get("memory"))
        for key, row in profiles.items()), "invalid-vm-size-profile")
    return profiles


def resolve_size(size, *, cores=None, memory_mib=None, sizes=None, talos=False):
    """Resolve cores per socket and dedicated MiB. Only Talos supports a raw hardware choice."""
    sizes = vm_sizes() if sizes is None else sizes
    require(name(size) or (talos and size is None), "invalid-vm-size-key")
    profile = sizes.get(size)
    if profile is None:
        require(talos and cores is not None and memory_mib is not None, "unknown-vm-size")
    if cores is None:
        cores = profile["cores"]
    if memory_mib is None:
        memory_mib = profile["memory"]
    require(valid_id(cores) and valid_id(memory_mib), "invalid-vm-size-override")
    if talos:
        require(cores >= 2 and memory_mib >= 4096, "below-talos-size-minimum")
    return cores, memory_mib


def checked_sizing(request, defaults, hardware, sizes, *, talos):
    """Reconcile the selected IaC inputs against final hardware without inferring a profile."""
    size, source = request.get("size"), "member"
    if size is None and not talos:
        size, source = defaults.get("size"), "cache-default"
    if size is None or (not talos and size == ""):
        size, source = ("medium" if talos else "small"), "module-default"
    cores, memory = resolve_size(size, cores=request.get("cores"), memory_mib=request.get("memory"),
                                 sizes=sizes, talos=talos)
    if size not in sizes:
        # Talos accepts both values explicitly, even with no matching profile.
        size, source = None, "explicit"
    overrides = {field: request[key] for key, field in (("cores", "cores"), ("memory", "memoryMiB"))
                 if request.get(key) is not None}
    actual_cores, sockets = hardware["cpu"]
    require((actual_cores, hardware["memoryMiB"]) == (cores, memory), "planned-vm-size-mismatch")

    boot = request.get("disk_size_gb")
    if talos and boot is None:
        boot = 40
    require(valid_id(boot) and (not talos or boot >= 32), "invalid-vm-boot-size")
    extra = [] if talos else request.get("extra_disks")
    if extra is None:  # An explicit empty list suppresses cache defaults.
        extra = defaults.get("extra_disks") or []
    require(isinstance(extra, list), "invalid-vm-data-disks")
    data = {}
    for disk in extra:
        port, size_gib = disk["interface"], disk["size_gb"]
        require(name(port) and port != "scsi0" and port not in data and valid_id(size_gib),
                "invalid-vm-data-disk")
        data[port] = size_gib
    actual = {port: gib for port, (_, gib) in hardware["disks"].items()}
    require(actual == {"scsi0": boot, **data}, "planned-vm-disk-size-mismatch")
    return {"size": size, "source": source, "overrides": overrides, "sockets": sockets,
            "bootGiB": boot, "dataGiB": data}
