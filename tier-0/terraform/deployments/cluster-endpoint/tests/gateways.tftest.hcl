mock_provider "proxmox" {}

variables {
  ansible_inventory_path = "../../../ansible/inventory/hosts.yml.example"
  ansible_group_vars_paths = [
    "../../../ansible/group_vars/all.yml.example",
    "../../../ansible/group_vars/cluster_endpoint.yml.example",
  ]
  proxmox_api_url              = "https://pve.invalid:8006/"
  proxmox_api_token_id         = "test@pve!offline"
  proxmox_api_token_secret     = "disposable-fixture"
  default_linux_vm_template_id = 9100
  proxmox_template_catalog = {
    "9100" = { title = "approved-linux", family = "alma", node_name = "pve-image", tags = ["linux"] }
  }
  proxmox_storage_classes = { shared = { vm_disk = "vm-data" } }
  network_zones = {
    management = { bridge = "admin", cidr_ipv4 = "10.10.14.0/24", gateway_ipv4 = "10.10.14.1" }
  }
  vm_instances = {
    api-gw-1 = { proxmox_node_name = "pve01", vm_id = 270, disk_size_gb = 20 }
    api-gw-2 = { proxmox_node_name = "pve02", vm_id = 271, disk_size_gb = 20 }
  }
}

run "independent_gateway_pair" {
  command = plan

  assert {
    condition = (
      length(module.vms) == 2 &&
      module.vms["api-gw-1"].node_name == "pve01" &&
      module.vms["api-gw-2"].node_name == "pve02" &&
      module.environment.vm_instances["api-gw-1"].ipv4_address == "10.10.14.60/24" &&
      module.environment.vm_instances["api-gw-2"].ipv4_address == "10.10.14.61/24" &&
      alltrue([for vm in module.environment.vm_instances :
        vm.storage_class == "shared" && vm.bridge == "admin" && vm.vlan_id == null && vm.ipv4_gateway == "10.10.14.1"
      ]) &&
      module.environment.vm_instances["api-gw-1"].template_node_name == "pve-image"
    )
    error_message = "The two native VMs must retain shared storage, placement, addresses and untagged admin VNet attachment."
  }
}

run "explicit_tagged_bridge_override" {
  command = plan
  variables {
    network_zones = {
      management = { bridge = "vmbr0", vlan_id = 14, cidr_ipv4 = "10.10.14.0/24", gateway_ipv4 = "10.10.14.1" }
    }
  }
  assert {
    condition     = alltrue([for vm in module.environment.vm_instances : vm.bridge == "vmbr0" && vm.vlan_id == 14])
    error_message = "An explicit direct bridge selection must retain its NIC VLAN tag."
  }
}

run "reject_shared_physical_host" {
  command = plan
  variables {
    vm_instances = {
      api-gw-1 = { proxmox_node_name = "pve01", vm_id = 270, disk_size_gb = 20 }
      api-gw-2 = { proxmox_node_name = "pve01", vm_id = 271, disk_size_gb = 20 }
    }
  }
  expect_failures = [var.vm_instances]
}

run "reject_unowned_inventory_host" {
  command = plan
  variables {
    vm_instances = {
      api-gw-1 = { proxmox_node_name = "pve01", vm_id = 270, disk_size_gb = 20 }
      idm-1    = { proxmox_node_name = "pve02", vm_id = 271, disk_size_gb = 20 }
    }
    ansible_group_vars_paths = [
      "../../../ansible/group_vars/all.yml.example",
      "tests/fixtures/mixed-group-vars.yml",
    ]
  }
  expect_failures = [terraform_data.gateway_contract]
}
