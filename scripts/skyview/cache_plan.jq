# Preserve Terraform addresses, unknown markers and selected clone and network fields only.
# The result still contains site identities and must stay private.
def keep($keys):
  with_entries(select(.key as $k | $keys | index($k)));

def blocks(f):
  if type == "array" then map(if type == "object" then f else . end) else . end;

def clone_fields:
  if has("clone") then .clone |= blocks(keep(["vm_id","node_name","full"])) else . end;

def vm:
  if type == "object" then
    keep(["vm_id","name","node_name","template","started","clone","network_device","initialization"])
    | clone_fields
    | if has("network_device") then
        .network_device |= blocks(keep(["model","bridge","vlan_id","firewall","disconnected","enabled","trunks","mac_address"]))
      else . end
    | if has("initialization") then
        .initialization |= blocks(keep(["ip_config"])
          | if has("ip_config") then .ip_config |= blocks(keep(["ipv4"])
            | if has("ipv4") then .ipv4 |= blocks(keep(["address","gateway"])) else . end)
            else . end)
      else . end
  else . end;

def resource:
  {address, mode, type, name, provider_name};

def planned_module:
  {address, resources: [.resources[]? | resource + {values: (
    if .mode == "managed" and .type == "proxmox_virtual_environment_vm" then .values | vm
    elif .mode == "data" and .type == "external" and .name == "sdn_network" then
      {query: (.values.query | keep(["vnet"])), result: (.values.result | keep(["cidr_ipv4","gateway_ipv4"]))}
    else {} end)}], child_modules: [.child_modules[]? | planned_module]};

{format_version, timestamp, complete, errored,
 deferred_changes: ((.deferred_changes // []) | length > 0),
 variables: {
   vm_instances: {value: (.variables.vm_instances.value
     | map_values(keep(["vm_id","network_zone_key","template_vm_id","full_clone"])))},
   cache_vm_defaults: {value: {full_clone: .variables.cache_vm_defaults.value.full_clone}},
   default_linux_vm_template_id: {value: .variables.default_linux_vm_template_id.value},
   default_vm_network_zone_key: {value: .variables.default_vm_network_zone_key.value},
   lxc_instances: {value: (.variables.lxc_instances.value | map_values({}))}},
 planned_values: {root_module: (.planned_values.root_module | planned_module)},
 resource_changes: [.resource_changes[] | resource + {change: (
   if .mode == "managed" and .type == "proxmox_virtual_environment_vm" then
     .change | {actions, importing: (.importing != null), before: (.before | if type == "object" then
       keep(["vm_id","name","template","clone"]) | clone_fields else null end),
       after: (.after | vm), after_unknown: (.after_unknown | vm)}
   else {} end)}]}
