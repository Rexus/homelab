variable "platform" {
  description = "Current reference platform implementation. Defaults to proxmox."
  type        = string
  default     = "proxmox"
}

variable "proxmox_api_url" {
  description = "Proxmox endpoint for bpg/proxmox, such as https://pve.example.com:8006/."
  type        = string
  default     = null
  nullable    = true
}

variable "proxmox_api_token_id" {
  description = "Proxmox API token ID. Prefer TF_VAR_proxmox_api_token_id."
  type        = string
  default     = null
  nullable    = true
  sensitive   = true
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API token secret. Prefer TF_VAR_proxmox_api_token_secret."
  type        = string
  default     = null
  nullable    = true
  sensitive   = true
}

variable "cluster_name" {
  description = "Deprecated compatibility value. Do not use for Proxmox tags."
  type        = string
  default     = null
  nullable    = true
}

variable "ansible_inventory_path" {
  description = "Ansible inventory with logical guest keys and groups."
  type        = string
  default     = "../../../ansible/inventory/hosts.yml"
}

variable "ansible_group_vars_paths" {
  description = "Ansible group vars files merged for hostname decoration and guest IPs."
  type        = list(string)
  default     = ["../../../ansible/group_vars/all.yml"]
}

variable "proxmox_storage_classes" {
  description = "Mapping of logical storage classes to Proxmox datastore IDs."
  type = map(object({
    vm_disk          = string
    cloud_init_drive = optional(string)
  }))
}

variable "default_linux_vm_template_id" {
  description = "Approved Linux template ID from the shared catalog; tier-local values override it."
  type        = number
  default     = null
}

variable "proxmox_template_catalog" {
  description = "Shared template references, type-checked by this tier's environment_guests module."
  type        = any
  default     = {}
}

variable "linux_vm_template_catalog" {
  description = "Legacy metadata override; move common references into the shared template catalog."
  type        = any
  default     = {}
}

variable "ssh_public_key_files" {
  description = "Local public-key file paths, supplied through TF_VAR_ssh_public_key_files; never private keys."
  type        = list(string)
  default     = []
}

variable "ssh_public_keys" {
  description = "Shared SSH public keys injected into VM guests."
  type        = list(string)
  default     = []
}

variable "shared_network_zones" {
  description = "Common guest-network references from shared/config/platform.tfvars; no inventory or resources."
  type = map(object({
    bridge       = string
    vlan_id      = optional(number)
    cidr_ipv4    = optional(string)
    gateway_ipv4 = optional(string)
    sdn_lookup   = optional(bool, false)
  }))
  default  = {}
  nullable = false
}

variable "network_zones" {
  description = "Tier-specific guest networks and complete per-network overrides of shared_network_zones."
  type = map(object({
    bridge       = string
    vlan_id      = optional(number)
    cidr_ipv4    = optional(string)
    gateway_ipv4 = optional(string)
    sdn_lookup   = optional(bool, false)
  }))
  default  = {}
  nullable = false
}

variable "default_platform_node_name" {
  description = "Default initial VM placement or LXC target node when a guest does not override it."
  type        = string
  default     = null
  nullable    = true
}

variable "default_proxmox_node_name" {
  description = "Deprecated. Use default_platform_node_name."
  type        = string
  default     = null
  nullable    = true
}

variable "default_vm_network_zone_key" {
  description = "Default network zone key used by VM guests."
  type        = string
  default     = "external_edge"
}

variable "default_lxc_network_zone_key" {
  description = "Default network zone key used by LXC guests."
  type        = string
  default     = "external_edge"
}

variable "cache_vm_defaults" {
  description = "Optional cache hardware and tags inherited by members with omitted or null fields."
  type = object({
    size          = optional(string)
    storage_class = optional(string)
    tags          = optional(list(string))
    # Keep this key visible to validation. Terraform discards undeclared object attributes.
    full_clone = optional(bool)
    extra_disks = optional(list(object({
      interface     = string
      size_gb       = number
      storage_class = optional(string)
      datastore_id  = optional(string)
      iothread      = optional(bool)
      discard       = optional(string)
      ssd           = optional(bool)
    })))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.cache_vm_defaults.full_clone != false
    error_message = "Cache VMs require independent full clones. Remove full_clone = false from cache_vm_defaults."
  }
}

variable "vm_instances" {
  description = "VM hardware definitions keyed by logical Ansible inventory hostname."
  type = map(object({
    proxmox_node_name = optional(string)
    vm_id             = optional(number)
    template_vm_id    = optional(number)
    full_clone        = optional(bool, true)
    firmware = optional(object({
      bios                  = optional(string, "seabios")
      machine               = optional(string)
      scsi_hardware         = optional(string, "virtio-scsi-single")
      efi_pre_enrolled_keys = optional(bool, false)
    }))
    tpm = optional(object({
      version      = optional(string, "v2.0")
      datastore_id = optional(string)
    }))
    initialization_datastore_id = optional(string)
    nic_firewall                = optional(bool, true)
    # Uses catalog tags from another template ID, useful while building templates.
    template_catalog_id = optional(number)
    # Overrides catalog tags when a VM uses a source image not in the catalog.
    template_tags = optional(list(string))
    size          = optional(string)
    cores         = optional(number)
    memory        = optional(number)
    storage_class = optional(string)
    disk_size_gb  = number
    extra_disks = optional(list(object({
      interface     = string
      size_gb       = number
      storage_class = optional(string)
      datastore_id  = optional(string)
      iothread      = optional(bool)
      discard       = optional(string)
      ssd           = optional(bool)
    })))
    network_zone_key = optional(string)
    started          = optional(bool)
    template         = optional(bool)
    stop_on_destroy  = optional(bool)
    tags             = optional(list(string))
  }))
  default = {}

  validation {
    condition     = alltrue([for vm in var.vm_instances : vm.full_clone])
    error_message = "Cache VMs require independent full clones. Omit full_clone or set it to true for every cache member."
  }
}

variable "lxc_instances" {
  description = "LXC hardware definitions keyed by logical Ansible inventory hostname."
  type = map(object({
    proxmox_node_name = optional(string)
    vm_id             = optional(number)
    template_file_id  = string
    size              = optional(string)
    storage_class     = optional(string)
    disk_size_gb      = number
    network_zone_key  = optional(string)
    tags              = optional(list(string))
  }))
  default = {}
}
