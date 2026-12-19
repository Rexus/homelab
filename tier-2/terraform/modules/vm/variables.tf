variable "name" {
  description = "VM name."
  type        = string
}

variable "node_name" {
  description = "Initial Proxmox node. Later placement is managed by Proxmox, not Terraform."
  type        = string
}

variable "vm_id" {
  description = "Optional target Proxmox VM ID. Null lets Proxmox allocate one."
  type        = number
  default     = null
  nullable    = true
}

variable "template_vm_id" {
  description = "Source template VM ID for creation; changing it does not rebuild an existing VM."
  type        = number
}

variable "template_node_name" {
  description = "Source template node for cross-node cloning. Null uses the initial target node."
  type        = string
  default     = null
}

variable "full_clone" {
  description = "Create an independent full clone. Changing this input cannot convert an existing linked disk."
  type        = bool
  default     = true

  validation {
    condition     = var.full_clone == true
    error_message = "A template-derived VM must own its boot disk. Omit full_clone or select true. Migrate existing linked disks separately."
  }
}

variable "firmware" {
  description = "Creation-only BIOS/machine/controller/EFI profile from the template or a complete VM override; existing VM boot hardware is preserved."
  type = object({
    bios                  = optional(string, "seabios")
    machine               = optional(string)
    scsi_hardware         = optional(string, "virtio-scsi-single")
    efi_pre_enrolled_keys = optional(bool, false)
  })
  default = null

  validation {
    condition = var.firmware == null ? true : (
      contains(["seabios", "ovmf"], var.firmware.bios) &&
      contains(["virtio-scsi-single", "virtio-scsi-pci", "lsi", "lsi53c810", "megasas", "pvscsi"], var.firmware.scsi_hardware)
    )
    error_message = "Select seabios/ovmf and a supported Proxmox SCSI controller to match the template."
  }
}

variable "tpm" {
  description = "Creation-only, fresh per-VM TPM 2.0 state. Null omits it; existing/adopted TPM state is preserved."
  type = object({
    version      = optional(string, "v2.0")
    datastore_id = optional(string)
  })
  default = null

  validation {
    condition = var.tpm == null ? true : (
      var.tpm.version == "v2.0" &&
      (var.tpm.datastore_id == null ? true : can(regex("^[A-Za-z][A-Za-z0-9._-]*$", var.tpm.datastore_id)))
    )
    error_message = "tpm supports version v2.0 only; omit datastore_id to inherit VM-image storage or select a non-empty Proxmox datastore ID."
  }
}

variable "template_tpm_state_present" {
  description = "Applied clone-source catalog evidence: true rejects identity cloning; false permits a fresh per-VM TPM; null is legacy/unverified."
  type        = bool
  default     = null
}

variable "storage_class" {
  description = "Logical storage class such as local, shared, or fast."
  type        = string
  default     = "shared"

  validation {
    condition     = contains(["local", "shared", "fast"], var.storage_class)
    error_message = "storage_class must be one of: local, shared, fast."
  }
}

variable "datastore_id" {
  description = "Optional datastore override for the VM disk."
  type        = string
  default     = null
  nullable    = true
}

variable "initialization_datastore_id" {
  description = "Optional datastore override for cloud-init initialization media."
  type        = string
  default     = null
  nullable    = true
}

variable "bridge" {
  description = "Network bridge."
  type        = string
}

variable "vlan_id" {
  description = "Optional VLAN ID on the selected bridge."
  type        = number
  default     = null
  nullable    = true
}

variable "nic_firewall" {
  description = "Participate in Proxmox NIC firewall policy; this does not install firewall rules."
  type        = bool
  default     = true
}

variable "storage_class_datastores" {
  description = "Mapping of storage classes to Proxmox datastore IDs."
  type = map(object({
    vm_disk          = string
    cloud_init_drive = optional(string)
  }))
  default = {
    local = {
      vm_disk = "local-zfs"
    }
    shared = {
      vm_disk = "vm-data"
    }
    fast = {
      vm_disk = "nvme"
    }
  }
}

variable "size" {
  description = "Logical VM size profile. Use -mem variants for memory-heavy workloads."
  type        = string
  default     = "small"

  validation {
    condition = contains([
      "tiny",
      "tiny-mem",
      "small",
      "small-mem",
      "medium",
      "medium-mem",
      "large",
      "large-mem",
      "xl",
      "xl-mem",
    ], var.size)
    error_message = "size must be a supported VM size profile."
  }
}

variable "cores" {
  description = "Optional CPU override. Null uses the selected size profile."
  type        = number
  default     = null
  nullable    = true
}

variable "sockets" {
  description = "Number of CPU sockets."
  type        = number
  default     = 1
}

variable "memory" {
  description = "Optional memory override in MB. Null uses the selected size profile."
  type        = number
  default     = null
  nullable    = true
}

variable "disk_size_gb" {
  description = "Disk size in GB for this deployment."
  type        = number
}

variable "extra_disks" {
  description = "Optional extra data disks attached to the VM."
  type = list(object({
    interface     = string
    size_gb       = number
    storage_class = optional(string)
    datastore_id  = optional(string)
    iothread      = optional(bool)
    discard       = optional(string)
    ssd           = optional(bool)
  }))
  default = []
}

variable "started" {
  description = "Whether the VM should be started."
  type        = bool
  default     = true
}

variable "template" {
  description = "Whether the VM should be converted to a Proxmox template."
  type        = bool
  default     = false
}

variable "stop_on_destroy" {
  description = "Whether to stop the VM instead of graceful shutdown on destroy."
  type        = bool
  default     = null
  nullable    = true
}

variable "qemu_agent" {
  description = "Enable QEMU guest agent."
  type        = bool
  default     = true
}

variable "ci_username" {
  description = "Cloud-init username."
  type        = string
  default     = "automation"
}

variable "ci_password" {
  description = "Optional cloud-init password. Prefer SSH keys."
  type        = string
  default     = null
  nullable    = true
  sensitive   = true
}

variable "ssh_public_key_files" {
  description = "Local public-key files; read at plan time without copying key material into repository inputs."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for path in var.ssh_public_key_files : can(regex(
        "^(ssh-|ecdsa-|sk-)[^ ]+ [A-Za-z0-9+/]+=*( [^\\r\\n]*)?$",
        trimspace(file(pathexpand(path))),
      ))
    ])
    error_message = "Every SSH public-key path must name a readable, single-line OpenSSH public key. Private keys are forbidden."
  }
}

variable "ssh_public_keys" {
  description = "SSH public keys for the cloud-init user."
  type        = list(string)
  default     = []
}

variable "ipv4_address" {
  description = "IPv4 address in CIDR form or dhcp."
  type        = string
  default     = "dhcp"
}

variable "ipv4_gateway" {
  description = "IPv4 gateway when using a static address."
  type        = string
  default     = null
  nullable    = true
}

variable "tags" {
  description = "Tags applied to the VM."
  type        = list(string)
  default     = []
}
