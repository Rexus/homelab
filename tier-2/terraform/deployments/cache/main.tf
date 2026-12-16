# Review architecture impact from the upstream kit checkout:
# Model: architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml
locals {
  effective_default_platform_node_name = try(coalesce(
    var.default_platform_node_name,
    var.default_proxmox_node_name,
  ), null)

  # Apply only the cache defaults the member leaves unset. Explicit lists replace the whole list.
  cache_vm_instances = {
    for key, vm in var.vm_instances : key => merge(vm, {
      for field, value in var.cache_vm_defaults : field => value if vm[field] == null
    })
  }
}

# Tier-local modules own inventory and resources; shared supplies platform/image references.
# The deploy helper loads shared/config/platform.tfvars; local network entries replace shared ones.
# Input ownership and precedence: docs/reference/platform-inputs.md
module "environment" {
  source = "../../modules/environment_guests"

  network_zones                = merge(var.shared_network_zones, var.network_zones)
  default_platform_node_name   = local.effective_default_platform_node_name
  default_vm_template_id       = var.default_linux_vm_template_id
  proxmox_template_catalog     = var.proxmox_template_catalog
  linux_vm_template_catalog    = var.linux_vm_template_catalog
  default_vm_network_zone_key  = var.default_vm_network_zone_key
  default_lxc_network_zone_key = var.default_lxc_network_zone_key
  ansible_inventory_path       = var.ansible_inventory_path
  ansible_group_vars_paths     = var.ansible_group_vars_paths
  vm_instances                 = local.cache_vm_instances
  lxc_instances                = var.lxc_instances
}

module "vms" {
  for_each = module.environment.vm_instances
  source   = "../../modules/vm"

  name                        = each.value.name
  node_name                   = each.value.node_name
  vm_id                       = each.value.vm_id
  template_vm_id              = each.value.template_vm_id
  template_node_name          = each.value.template_node_name
  full_clone                  = each.value.full_clone
  firmware                    = each.value.firmware
  tpm                         = each.value.tpm
  template_tpm_state_present  = each.value.template_tpm_state_present
  initialization_datastore_id = each.value.initialization_datastore_id
  nic_firewall                = each.value.nic_firewall
  started                     = each.value.started
  template                    = each.value.template
  stop_on_destroy             = each.value.stop_on_destroy
  storage_class               = each.value.storage_class
  storage_class_datastores    = var.proxmox_storage_classes
  bridge                      = each.value.bridge
  vlan_id                     = each.value.vlan_id
  size                        = each.value.size
  cores                       = each.value.cores
  memory                      = each.value.memory
  disk_size_gb                = each.value.disk_size_gb
  extra_disks                 = each.value.extra_disks
  ipv4_address                = each.value.ipv4_address
  ipv4_gateway                = each.value.ipv4_gateway
  ssh_public_keys             = var.ssh_public_keys
  ssh_public_key_files        = var.ssh_public_key_files
  tags                        = each.value.tags
}

module "lxcs" {
  for_each = module.environment.lxc_instances
  source   = "../../modules/lxc"

  name                     = each.value.name
  node_name                = each.value.node_name
  vm_id                    = each.value.vm_id
  template_file_id         = each.value.template_file_id
  storage_class            = each.value.storage_class
  storage_class_datastores = var.proxmox_storage_classes
  bridge                   = each.value.bridge
  vlan_id                  = each.value.vlan_id
  size                     = each.value.size
  disk_size_gb             = each.value.disk_size_gb
  ipv4_address             = each.value.ipv4_address
  ipv4_gateway             = each.value.ipv4_gateway
  tags                     = each.value.tags
}
