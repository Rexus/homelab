# Variable definitions: consuming tier repository, terraform/deployments/<setup>/variables.tf
# Network entry schema: consuming tier repository, terraform/modules/environment_guests/variables.tf

# Project-owned references to existing Proxmox infrastructure, not resources.
# Configure once; every Linux deployment loads this before tier-local overrides.
# Only references used across tiers belong here; no hosts, resources, credentials, or keys.
# Guide: docs/reference/platform-inputs.md

platform = "proxmox"

# Set the default initial VM placement or LXC target; deployments can override it.
# Replace null with the existing Proxmox node name (for example pve01), unless every
# guest sets proxmox_node_name. The template source node does not select guest placement.
default_platform_node_name = null

# Existing network shared by multiple tiers. Selection and guest IPs stay tier-local.
# Tier network_zones entries override this map by network name, not by individual field.
# Optional SDN lookup: keep bridge, set sdn_lookup = true, and omit VLAN/CIDR/gateway fields.
# Contract: docs/reference/network-inputs.md#sdn-subnet-lookup
shared_network_zones = {
  application = {
    bridge       = "app"
    vlan_id      = null
    cidr_ipv4    = "10.20.20.0/24"
    gateway_ipv4 = "10.20.20.1"
  }
}

proxmox_storage_classes = {
  local = {
    # Host-local VM disks. The "local" import fallback is a separate datastore.
    vm_disk = "local-zfs"
  }
  shared = {
    # Proxmox datastore ID. Verify the Ceph backend and pool separately.
    vm_disk = "vm-data"
  }
  fast = {
    vm_disk = "nvme-change-me"
    # Omit cloud_init_drive to use vm_disk for the cloud-init disk as well.
    cloud_init_drive = "local-zfs"
  }
}
