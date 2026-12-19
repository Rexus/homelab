# Platform inputs and local access

Shared holds references to existing infrastructure, not the infrastructure
resources or host inventory. Network references used across tiers are defined once;
each tier owns its specific networks, guest selections and overrides.

## Table of contents

- [Input ownership](#input-ownership)
- [Find supported settings](#find-supported-settings)
- [VM disk storage](#vm-disk-storage)
- [Initial guest placement](#initial-guest-placement)
- [Host and service domains](#host-and-service-domains)
- [Inventory and connection addresses](#inventory-and-connection-addresses)
- [Loading and overrides](#loading-and-overrides)
- [Local SSH access](#local-ssh-access)
- [OS baseline boundary](#os-baseline-boundary)
- [Existing collections](#existing-collections)

## Input ownership

| Location | Defines |
| --- | --- |
| Shared `config/platform.tfvars` | Project-owned storage, initial placement and common network references in `shared_network_zones` |
| Shared `config/guest-sizes.json` | Reusable size profiles |
| Shared `templates/proxmox-catalog.tfvars` | Published image references synchronized by Tier 0 apply; explicit default selection |
| Tier `terraform/common.tfvars` | Tier-specific `network_zones`, overrides of shared networks, and optional platform overrides |
| Tier deployment `.tfvars` | Guest hardware and resource selections |
| Tier Ansible inventory | Stable host keys and group membership |
| Tier Ansible group vars | Guest IP maps, common login/domains and service configuration |
| Local environment or secret injection | Provider access and local SSH public-key file paths |

Guest IDs follow the [VMID allocation convention](../conventions/vmid-convention.md),
with uniform categories across Tier 0/1/2 and lab/client allocation groups. Tier 0 omits
the leading zero. Template and builder IDs in `9xxx` use catalog allocations.
Tier-local inputs own reservations, which must be unique across the cluster.

The shared profile is a reference catalog, not a Terraform root. It contains
no resources, state, guest assignments, host addresses, credentials, or keys.
For example, the common `application` subnet is recorded here; `identity` and
`cryptography` remain Tier 0-specific references. Merely listing a network does
not connect a guest or authorize access to it.
Tier 0 approves infrastructure references; consumers may override permitted
values. Refresh preserves an existing project-owned profile; deleting it restores the current starter,
not the previous local choices. Recover actual site values from their independent backup before deployment.

`proxmox_storage_classes` maps VM-disk classes to existing Proxmox datastore IDs;
it does not describe an object-storage API. A datastore may use Ceph RBD or NAS
storage without supplying application buckets. Record the chosen
[storage interfaces](capabilities/06-data/README.md#storage-interfaces) separately;
object endpoints and scoped credentials belong to the consuming service inputs.

## Find supported settings

Configuration headers identify their variable definitions from the named repository root.
Read those definitions for supported fields, types, defaults and validation; edit values in the configuration file.
Generated comment pointers to the manual also start at that repository root and lead to the sibling
`<prefix>-architecture/docs/auto-docs/` directory. Source-kit comment pointers start at the upstream root.

| Configuration | Variable definitions |
| --- | --- |
| Tier 0 `templates/proxmox.yml` | [Build fields and defaults](../../tier-0/terraform/modules/proxmox_templates/variables.tf), under `images`; [catalog aliases and resolution](../../tier-0/terraform/deployments/templates/main.tf); [root inputs](../../tier-0/terraform/deployments/templates/variables.tf) |
| Tier `terraform/deployments/<setup>/terraform.tfvars` | `variables.tf` in that same deployment directory; [Linux example](../../tier-0/terraform/deployments/foundation/variables.tf), [Kubernetes example](../../tier-0/terraform/deployments/kubernetes/variables.tf) |
| Tier `terraform/common.tfvars` and Shared `config/platform.tfvars` | The consuming deployment's `variables.tf`; [Linux network entry schema](../../tier-0/terraform/modules/environment_guests/variables.tf), under `network_zones` |
| Shared `templates/proxmox-catalog.tfvars` | [Linux reference schema](../../tier-0/terraform/modules/environment_guests/variables.tf), under `proxmox_template_catalog`; [Kubernetes reference schema](../../tier-0/terraform/deployments/kubernetes/variables.tf) |

Shared has no Terraform root: its files supply values to the consuming tier.
A module-only option must be exposed by the root before it can be set in `.tfvars`.
Template YAML builds use the separate catalog mapping linked above.

All Linux guest roots retain the `environment_guests.vm_instances` contract through to their VM module.
Set these per guest in **the owning tier's `terraform/deployments/<setup>/terraform.tfvars`**:

| Field | Behavior |
| --- | --- |
| `size`, `cores`, `memory` | Shared VM profile, with optional per-field CPU/RAM overrides; memory is MiB. See [scaling and host capacity](capabilities/04-hosting/01-runtime.md#scaling-and-host-capacity) |
| `full_clone` | Omit or set to `true`. Every tier's VM module rejects linked copies. Changing an input cannot convert an existing linked disk. Preserve the source until [full-clone migration](../operations/01-hosting/templates/linked-clones.md) is verified. |
| `firmware` | Creation-only BIOS/machine/SCSI/EFI profile from the selected Shared template; optional complete creation override. Existing/imported boot hardware is preserved; see the [catalog contract](template-catalog.md#how-consumers-use-it) |
| `storage_class` | Selects [VM disk storage](#vm-disk-storage) for `scsi0`. Defaults to `shared` unless the deployment supplies another choice. |
| `tpm` | New service starters select `{}`: unique TPM 2.0, inherited VM-image storage; optional `datastore_id` override. Requires the actual source catalog's `tpm_state_present = false`. Null/omitted retains the legacy request; existing TPM state stays preserved. [Creation and maintenance](../operations/01-hosting/guest-hardening.md#guest-tpm) |
| `initialization_datastore_id` | Optional Cloud-Init media datastore override; omission uses the selected storage-class mapping |
| `nic_firewall` | `true` by default; the NIC flag is separate from installed host/cluster firewall policy |
| `extra_disks` | Additional configured interfaces, capacities and optional datastore/class overrides; service Ansible owns safe initialization and mounts |
| `started`, `template`, `stop_on_destroy` | Explicit lifecycle controls; converting a VM to a template keeps it stopped |

Capacity, disk configuration and network fields reach the resource plan. Review storage moves and
template conversion as separate changes. Clone source/node/type and the boot profile apply at creation.
The VM module preserves existing BIOS, machine, SCSI controller, EFI disk, boot order, description,
OS hint and serial ports after adoption; Proxmox owns later placement. CPU/RAM, disk attachments,
capacity and NICs remain managed. Changing the source template does not reimage an existing guest
or change its boot firmware; a boot-hardware migration requires a separate reviewed operation.

## VM disk storage

Linux VMs default to the `shared` boot-disk class. In **`<prefix>-shared/`**, edit
[`config/platform.tfvars`](../../shared/config/platform.tfvars) to match the
[commissioned datastores](../deployment/foundation/storage/README.md#choose-the-native-interface).
Each live VM disk target must accept **Disk image** (`images`) content on the eligible nodes.

| Selection | Proxmox ID | Where to verify |
| --- | --- | --- |
| `shared` class, default Linux VM boot disk | `vm-data` | `proxmox_storage_classes.shared.vm_disk` and `datastore_id` on the planned `scsi0` disk |
| `local` class, host-local disks | `local-zfs` | `proxmox_storage_classes.local.vm_disk` and the selected host's storage |
| Template import files | `cephfs` or explicit fallback `local` | Tier 0 `templates/proxmox.yml`, `all.image_datastore_id` and **Import** content on the publishing node |

For the four-host design, verify the Ceph backend of `vm-data` and record the actual
[RBD pool name](../engineering/workload-capacity.md#qualify-ceph-backing) separately.
[Talos nodes](../deployment/stage-04-kubernetes/procedures/talos-terraform.md#configure)
select `nodes.<key>.datastore_id = "vm-data"` directly. Their ISO datastore is independent.
If the site uses different IDs, update the class map, direct selections and import target as applicable.

An explicit class wins. For example, the cache setup uses `cache_vm_defaults.storage_class = "local"`
unless a member overrides it. LXC retains its `local` default. Tier 0 selects the
[template disk and uploaded source](template-publication.md) separately.

Check each disk in the [VM module](../../tier-1/terraform/modules/vm/main.tf) and the plan.

| Disk | First applicable selection |
| --- | --- |
| Boot and new EFI disk | Explicit module `datastore_id` where exposed, then the selected class's `vm_disk` |
| Extra disk | Its `datastore_id`, then its own `storage_class`, then the boot datastore |
| Cloud-Init | `initialization_datastore_id`, then class `cloud_init_drive`, then the boot datastore |
| New TPM state | `tpm.datastore_id`, then the boot datastore |

An explicit local data disk stays local even when the boot disk uses Ceph.
For an existing guest, [review the current placement](#existing-collections) before applying a change.

For an attached data disk, match the service's device input to Terraform's `extra_disks[].interface`.
The reference `scsi1` disk uses `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1`;
do not infer it from `/dev/sda` or `/dev/sdb` ordering. The guarded storage role resolves that device,
preserves existing identity checks and persists the filesystem mount by UUID.
If a local override still uses a disk letter, update that input after verifying the original volume;
refresh preserves existing private configuration and UUID pins.
For a VMID change, follow the [data-disk cutover choices](../operations/01-hosting/vmid-data-disks.md):
copied or reassigned filesystems retain their UUID pins; deliberately fresh disks receive new ones.

After preparation, the service prints its actual UUID and the optional configuration key to pin.
The mount is already persistent; saving the guard makes later runs reject a different filesystem.
The [IaC input convention](../conventions/iac-inputs.md#storage-identity-inputs) defines the
`<service>_<volume>_uuid` pattern; retain the actual public key exposed by the selected role.
Each host needs its own UUID. When using `ansible/inventory/host_vars/<host>.yml`, remove the same
key from `-e`/`--ansible-vars` files: extra variables override host variables even when the value is empty.

## Initial guest placement

Before the first Linux deployment, set **Shared's** `config/platform.tfvars` to an
existing Proxmox node name, as shown under **Datacenter**:

Edit in **`<prefix>-shared/`**.

- `config/platform.tfvars`: `default_platform_node_name`: initial destination node

```hcl
default_platform_node_name = "pve01"
```

Use the node name, not an IP address, API URL or cluster name. The template catalog's
`node_name` identifies the clone source; it does not select the destination for new guests.
Each guest can override the default with `proxmox_node_name` in its tier-owned deployment
inputs. The default may stay `null` only when every selected guest supplies an override.

This is initial placement. Later Proxmox-managed VM migration follows the
[HA placement contract](../deployment/foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable).

## Host and service domains

Edit the domains in the consuming tier's **`ansible/group_vars/all.yml`**.
Record the same selected namespaces in the architecture repository's
`platform-standards.md`.

| Input | Fresh example / default | Meaning |
| --- | --- | --- |
| `platform_internal_domain` | `internal.example.com` in fresh inputs | Standalone host namespace and stable internal service namespace |
| `platform_domain` | `corp.example.com` in fresh inputs | Directory host namespace |
| `platform_domain_role` | `standalone` when unset | Per-host role, set in inventory, `host_vars`, or an inventory group |
| `platform_host_domain` | Derived | `platform_domain` for `member` and `authority`; otherwise `platform_internal_domain`, falling back to `platform_domain` for older inputs |
| `platform_fqdn` | Derived | `platform_hostname` plus `platform_host_domain` |
| `baseline_manage_hostname` | `false` in Shared; `true` in fresh inputs | Apply `platform_fqdn` through the native hostname module and preserve it against cloud-init hostname changes where cloud-init is present |

Default internal service-host inputs derive their suffix from `platform_internal_domain`,
falling back to `platform_domain` when the internal setting is absent. They remain
independent of each backend's domain role. A stable `logs.internal.example.com`
endpoint can therefore serve independently administered or directory-enrolled receivers.
DNS records, TLS names and listener/consumer configuration follow that selected endpoint.

Set `platform_domain_role: member` for an enrolled host in its
**`ansible/inventory/host_vars/<inventory-key>.yml`** or inventory entry. Directory server and
replica groups use `authority` during commissioning. Keep the role undeclared in
`all.yml`, which deployment commands can load as extra vars with higher precedence
than inventory host vars. Selecting a role supplies naming inputs to the selected
workflow. Complete enrollment through the owning directory deployment.

Existing local inputs retain their values during refresh. With no
`platform_internal_domain`, derived names continue using `platform_domain`.
Shared leaves hostname management disabled unless the consuming configuration enables
it. For a deliberate hostname change, prepare DNS, certificate names and consumers
before setting `baseline_manage_hostname: true` and running the selected Ansible
deployment. Retain inventory keys and the SSH IP map while changing an FQDN.
Existing FreeIPA or Kerberos enrollment material blocks a baseline hostname change.
Use the directory's supported rename/re-enrollment procedure for enrolled hosts.
Fresh directory authorities can receive their intended hostname while commissioning.

Use the [DNS convention](../conventions/service-dns.md#choose-the-domain-and-scope)
to choose a registered-domain subdomain or a private `.internal` namespace and avoid
`.local` collisions with Multicast DNS. The tier examples and
[Shared baseline defaults](../../shared/ansible/roles/baseline/defaults/main.yml)
own the executable settings.

## Inventory and connection addresses

**For an existing guest, edit its address and service settings in the setup's group-vars file.**
Keep its inventory entry, such as `cache-1: {}`, and the inherited `ansible_host` formula.
Use the group-vars filename named in that setup's guide.

| Change | Edit in the owning tier |
| --- | --- |
| Existing guest IP | `ansible/group_vars/<setup>.yml`: `platform_host_ips.<inventory-key>`; retain other entries |
| Environment-specific guest IP | Selected `ansible/group_vars/<setup>.<env>.yml`: `platform_host_ips` |
| Common SSH user or domains | `ansible/group_vars/all.yml`, or the selected `all.<env>.yml` overlay |
| Service configuration | Its setup's `ansible/group_vars/<setup>.yml` |
| Add a host or select a group | `ansible/inventory/hosts.yml`: logical host keys and membership |
| Explicit host-specific exception | Existing inventory entry or `ansible/inventory/host_vars/<inventory-key>.yml` |

For example, cache addresses belong in `cache.yml`; receiver addresses belong in `syslog.yml`.
Keep the same logical key across inventory, the setup's IP map and Terraform guest inputs.
Adding a new guest requires those corresponding entries; inventory membership alone provisions no VM.
Inventory is seeded by initialization and preserved during refresh, not regenerated from Terraform state.

The inventory's inherited connection formula selects:

| Guest's `platform_host_ips` entry | SSH destination |
| --- | --- |
| An explicit IP | That address |
| `dhcp` | Generated `platform_fqdn`; independent DNS must already resolve it |
| No entry | The inventory key; the controller must resolve that name |

Existing Proxmox nodes use the `hypervisors` group's DNS formula instead:
`<inventory-key>.<platform_internal_domain>`, falling back to `platform_domain` for older inputs.
An individual `ansible_host` override takes precedence over inherited group settings.
Use it for a deliberate exception, such as a management IP outside the naming pattern.

`deploy.sh` explicitly loads common, selected setup and environment variable files.
Direct Ansible commands need the same inputs, as shown in the owning procedure; file names such as
`syslog.yml` do not imply automatic loading for a differently named inventory group.
The [host registration guide](../operations/01-hosting/README.md#2-register-the-installed-hosts)
covers existing hypervisors; the [deployment path](../deployment/README.md) owns guest setup commands.

## Loading and overrides

The shared Linux deployment helper passes variable files in this order:

1. Shared platform profile.
2. Shared template catalog.
3. Tier common inputs, then optional environment common inputs.
4. Deployment inputs, then optional environment deployment inputs.

Later assignments win. Terraform replaces a map value rather than deep-merging
it [1]. A storage override must therefore include every class that deployment uses.
Guest-level placement overrides still take precedence inside the tier's modules.

Network references use two variables so tier-specific entries do not erase the
shared catalog. Each Linux deployment passes the following to its tier-local
inventory resolver:

```hcl
network_zones = merge(var.shared_network_zones, var.network_zones)
```

The local entry wins by **network name**, replacing that complete network object [3].
For example, Tier 0 can add `identity` while inheriting `application`; Tier 2 can
replace `application` with a dedicated lab subnet. Include the complete attachment
when overriding it. No per-field or cross-file deep merge is performed.
See [network inputs](network-inputs.md) for the fields and override example.

The template publisher loads the shared platform profile (or `--platform-file PATH`)
to resolve a catalog `storage_class` into its `vm_disk` datastore. Tier 0's YAML
`all:` supplies common build settings; each template can override them, including
an explicit `datastore_id`. `image_datastore_id` remains a Tier 0 staging reference,
not a shared live-disk class. The
[catalog contract](../operations/01-hosting/templates/template-lifecycle.md#catalog-fields-and-defaults)
defines the complete merge and override rules.
Kubernetes roots retain their separate input contract; neither path loads Linux guest inventory/settings.

The cluster's `vm_firmware` matches its approved image. Fresh Talos examples use
UEFI and a network-only NoCloud drive: `bootstrap_network` supplies prefix/gateway,
while `platform_host_ips` remains the single tier-owned IP map. Optional `dns_servers`
overrides qualified host defaults. No Linux users, SSH keys or machine-config
snippets are supplied on that drive; the Talos API owns machine configuration.
Omitted firmware and `bootstrap_network = null` preserve the older BIOS/DHCP contract.
See the [cluster inputs](../deployment/stage-04-kubernetes/procedures/talos-terraform.md#configure).
For new signed nodes, `secure_boot` instead selects an approved local ISO/hash/ISO datastore,
fresh EFI/TPM state and optional TPM-bound system encryption. This uses `template_vm_id = null`
and the matching signed NoCloud installer. Follow [the signed installation inputs](../deployment/stage-04-kubernetes/procedures/secure-boot.md#3-configure-the-boot-policy).
Existing clusters retain their boot/encryption policy; refreshing code does not convert them.
The [network plan](../conventions/network-plan.md#deployment-mapping) assigns each
cluster a prepared SDN VNet. Use its ID as the node bridge with no guest tag.
The optional [SDN subnet lookup](network-inputs.md#sdn-subnet-lookup) replaces
explicit prefix/gateway inputs with an existing VNet reference for either path.

Network keys are guest attachments, not a list of every service a guest can
contact. Tier 1/2 do not need `identity`, `cryptography`, or `ceremony` attachments
just to consume authentication or certificates. See [network inputs](network-inputs.md).

## Local SSH access

Linux clone key lists are empty by default. Before deployment, uncomment and configure
`TF_VAR_ssh_public_key_files` in the consuming tier's `.env.local`; Tier 0's setting does
not populate another tier. Reusable templates keep their CloudInit accounts/keys clear.

Keep both public and private key files outside the repositories, normally under
the execution account's `.ssh/`. In the ignored tier-local `.env.local`, set the
public-key **path**, not its contents:

Edit in the consuming **`<prefix>-tier-N/`** repository.

- `.env.local`: `TF_VAR_ssh_public_key_files`: existing public-key file paths on the execution host

```dotenv
TF_VAR_ssh_public_key_files='["/home/operator/.ssh/id_ed25519.pub"]'
```

Use the actual execution-host path. Terraform reads existing public files at
plan time [2]; it does not copy them into `.tfvars`. The module rejects files
that do not have single-line OpenSSH public-key syntax. This is a format check,
not cryptographic key verification. Ansible uses the matching private
key through `ssh-agent` or local SSH client configuration. Never pass a private
key to Terraform. Cluster-node APIs such as Talos do not use this Linux SSH path.

Linux VM clones receive these keys through `initialization.user_account.keys`, for
the `automation` account by default. Rerun the plan after setting the path. If the
plan redacts the enclosing initialization block, inspect the clone's **Cloud-Init >
SSH public key** after apply; template account-policy verification does not check clone keys.

Git ignore rules cover local inputs and common SSH-key filenames. Ignore rules
do not protect files already tracked or added with `git add -f`; review the
staged diff and enable the project's secret-scanning policy before pushing.
Public keys can appear in cloud-init and Terraform state; protect state and
plans even though a public key is not a private credential.

## OS baseline boundary

Additional sources and public trust are explicit local selections:

| Shared baseline input | Owned change |
| --- | --- |
| `baseline_trust_anchors` | Controller-side public CA files installed in the native EL/Debian trust store |
| `baseline_package_source_profile` | `preserve` by default; `official` selects fixed Rocky, AlmaLinux, Debian or Ubuntu OS endpoints |
| `baseline_rpm_repositories` | New RPM sources with HTTPS URLs and pinned publisher-key fingerprints |
| `repository_proxy_dnf_sources` | Existing DNF stanzas: `file`, `section`, HTTPS `baseurl`; optional `direct: true` or credential-free HTTP(S) `proxy` override |
| `baseline_apt_repositories` | Native deb822 sources with existing vendor keyrings, suites and components |
| `baseline_apt_retired_files` | Explicitly replaced whole source files, retained as `.save` copies |
| `baseline_apt_direct_hosts` | Exact internal APT publication hosts bypassing a global proxy |

The [Shared defaults](../../shared/ansible/roles/baseline/defaults/main.yml) own these schemas.
[Verified consumer deployment](../deployment/stage-02-trust/step-15b-verified-consumers.md)
applies the package/trust subset from the controller without changing guest time, IPv6 or SSH policy.

Shared's [baseline role](../../shared/ansible/roles/baseline/tasks/main.yml) manages
repository/shell proxy settings, explicitly selected existing DNF source URLs,
native package-verification defaults, timezone and the selected IPv6 sysctl policy.
It is not a full security, time-synchronization or service-installation role.
Package policy does not update packages or replace repository definitions/keys; see
[consumer verification](proxy-cache.md#consumer-verification-and-failure-behavior).

SSH access policy, NTP/chrony, host-firewall rules and audit collection must be
prepared and verified through approved templates/OS configuration and the relevant
service procedures. The separate guarded [Linux host security profile](../operations/01-hosting/linux-security.md)
supplies native SSH, chrony, firewalld and audit controls with tier-owned inputs;
it is not silently enabled by the baseline. Service-specific roles add only their implemented controls;
an installed listener does not imply a permitted or safely restricted network path.

Former `baseline_manage_packages`, `baseline_manage_ssh`,
`baseline_disable_password_auth`, `baseline_permit_root_login`,
`baseline_manage_firewall` and `baseline_ntp_enabled` settings had no implementing
tasks. Removing these unused defaults does not alter an existing machine or harden
it. Existing local copies of those values must not be counted as enforced controls.
Verify effective SSH, time, firewall and audit behavior before accepting a host.

<a id="fixed-package-source-profile"></a>

### Fixed package source profile

Select `baseline_package_source_profile: official` in the bootstrap inputs or the owning tier's
`ansible/group_vars/all.yml` when using the policy proxy. Fresh examples select it for proxy consumers;
refresh preserves existing local inputs, so add it explicitly there. [4][5][6]

| OS | Fixed official endpoints |
| --- | --- |
| Rocky | `https://dl.rockylinux.org/pub/rocky/` |
| AlmaLinux | `https://repo.almalinux.org/almalinux/` |
| Enabled EPEL / EPEL testing | `https://dl.fedoraproject.org/pub/epel/` |
| Debian | `https://deb.debian.org/debian`, `https://security.debian.org/debian-security` |
| Ubuntu amd64 | `https://archive.ubuntu.com/ubuntu`, `https://security.ubuntu.com/ubuntu` |
| Ubuntu ports architectures, including arm64 | `https://ports.ubuntu.com/ubuntu-ports` |

The profile keeps distro release/architecture selection, enabled repositories, components, publisher
keys and verification settings. RPM source selection discovers existing `.repo` files; explicit
`repository_proxy_dnf_sources` overrides win. It does not install/enable EPEL, CRB or another repository.
Already enabled CRB is redirected with BaseOS/AppStream; omitting an enabled repository from a manual
override list leaves its mirror selection unchanged.
APT edits only standard OS URI paths in `/etc/apt/sources.list` and `debian.sources`/`debian.list` or
`ubuntu.sources`/`ubuntu.list`. Legacy, deb822 and Debian cloud `mirror+file:` layouts are supported without installing a parser
through a broken repository. Standard Debian local mirror-list references become fixed HTTPS URIs;
the mirror-list files themselves are retained. Other files, such as OpenXPKI/Proxmox sources, stay separately owned.
Complete `baseline_apt_repositories` inputs take precedence over the official APT profile.

For an explicitly pinned DNF route, a source entry may set `proxy: "{{ repository_proxy_url }}"`.
Omit that field to retain its existing choice; use `proxy: ""` to remove the per-repository override
and inherit the global proxy again. `direct: true` and a nonempty proxy are mutually exclusive.
These inputs control configuration; they do not diagnose or repair intermittent transport failures. [7]

Use `preserve` for commissioned internal mirrors or a nonstandard source layout, then supply the
explicit source inputs above. That stops profile edits; it does not restore earlier URLs automatically.
Repository edits retain backups. Review enabled third-party sources and any actual redirects separately;
the profile and proxy allowlist must agree. A proxy rejection is an access decision, not cache slowness.
HTTPS CONNECT forwards encrypted traffic without storing package bodies; use the verified repository
publication path for complete disconnected supply. OS repository support does not expand a service's
supported operating systems; the current CA installer still targets Debian 12.

## Existing collections

Retain existing guest VMIDs and their state when reviewing refreshed examples. Follow the
[existing-installation guidance](../conventions/vmid-convention.md#allocation-and-existing-installations)
for deliberate renumbering.

**Before adopting the shared boot default**, find VMs that relied on an omitted class for
local storage. Set `storage_class = "local"` explicitly to preserve those disks and check
the effective local mapping. Verify both disk mappings and the template import target
against the site's storage before adopting the starter. Compare each planned disk with current placement,
including inherited extra disks. Stop on an unexpected move, replacement or deletion.
Review an intentional migration separately with a verified recovery copy.

Refresh preserves local `common.tfvars`, environment files, and state. Their
explicit values continue to override the new profile. Move common storage and
placement values into the shared profile deliberately. To consolidate an existing
network, add its reviewed complete entry under `shared_network_zones` in the
project-owned profile, then remove only the matching duplicate from local
`network_zones`. Compare plans in every consumer before applying changes.
Refresh does not add this entry to an existing owned profile or remove local duplicates;
older tier-local maps continue working because `shared_network_zones` defaults to `{}`.
Existing `ssh_public_keys` inputs remain accepted
for compatibility; move their material to external `.pub` files and remove the
old assignment after verifying that the plan retains the same authorized keys.

## References

1. [Terraform input variables and precedence](https://developer.hashicorp.com/terraform/language/values/variables)
2. [Terraform file function](https://developer.hashicorp.com/terraform/language/functions/file)
3. [Terraform merge function](https://developer.hashicorp.com/terraform/language/functions/merge)
4. [Rocky repository versions and IDs](https://docs.rockylinux.org/books/admin_guide/13-softwares/).
5. [APT legacy and deb822 source definitions](https://manpages.debian.org/bookworm/apt/sources.list.5.en.html).
6. [Ubuntu package management and source files](https://ubuntu.com/server/docs/how-to/software/package-management/).
7. [DNF proxy configuration and repository precedence](https://dnf.readthedocs.io/en/latest/conf_ref.html#proxy).
