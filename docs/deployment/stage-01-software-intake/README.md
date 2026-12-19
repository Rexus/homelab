# Stage 1: Software intake

Establish approved update access, then connect the existing bootstrap and Proxmox hosts.
Deploy the Tier 2 cache shown below or [use an existing approved proxy or mirror](#1b-use-existing-approved-supply).

<a id="figure-1-controlled-proxy-pair"></a>

[![Stage 1 reference deployment with a Cache VIP, two Squid and keepalived guests, and independent cache disks](../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)](../../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)

**Design view:** Figure 1 shows the Tier 2 cache on the [External edge](../../conventions/network-plan.md#dmz-zone)
network. Approved clients in Tier 1 and Tier 0 send HTTP or HTTPS CONNECT requests to one
**Cache VIP**. Each VM has its own NIC on External edge. Keepalived advertises the VIP on
one healthy member at a time. Squid contacts approved sources and writes eligible HTTP
responses to that guest's own disk.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 1 | Cache solution**.

**IaC:** Tier 2 [cache inputs](../../../tier-2/terraform/deployments/cache/terraform.tfvars.example)
and [cache recipe](../../../tier-2/ansible/playbooks/deployment/outbound-cache.yml)
create and configure the guests and their disks. Clients, upstreams and networking already exist.
See the [intake design](../../reference/capabilities/07-software-intake/README.md) and
[request sequence](../../reference/capabilities/07-software-intake/README.md#cache-request-and-response)
for HTTP caching and HTTPS CONNECT.

**Prerequisites:** [Foundation](../foundation/README.md), a tested Linux template and independent
bootstrap software access. New cache VMs need an approved initial package source before their VIP works.

**Working repositories:** `<prefix>-tier-2` for cache resources, `<prefix>-tier-0` for existing-host
consumers and Shared for common platform references.

**Automation:** the Squid/keepalived installer and existing-host proxy configuration are supplied.
This stage is complete without PKI or a hosted registry. Verified publication is selected at
[Stage 2, option 15b](../stage-02-trust/README.md#15b-verified-repository-and-artifact-publication-optional),
after its issuance prerequisites exist. Harbor belongs to Stage 7.
See [coverage](../../reference/implementation-support.md#stage-coverage).

> [!TIP]
> [Reapply cache configuration or troubleshoot access](../../operations/02-software-intake/README.md)
> or review [cache members and recovery](../../operations/02-software-intake/README.md#how-is-a-cache-recovered)
> for an existing deployment.

## Installation order

| Actions | Result |
| --- | --- |
| [1–2: select and initialize](#step-1-choose-the-supply-route) | New cache, existing cache update, or existing accepted supply |
| [3–8: configure and deploy](#step-3-select-shared-storage-and-template-references) | Cache VMs and policy, including the optional Windows scope |
| [9: test supply](#step-9-test-the-accepted-supply) | Approved requests work before consumer changes |
| [10–13: connect bootstrap](#step-10-configure-bootstrap-intake) | Package and shell settings applied and verified |
| [14–16: connect Proxmox](#step-14-configure-proxmox-update-inputs) | Existing hosts retrieve their approved APT updates |
| [17–18: restrict and record](#step-17-retire-temporary-egress) | Replacement paths verified, bypass denied and completion recorded |
| [19: secure the deployment](#step-19-secure-the-intake-deployment) | Commissioning access closed and operating controls recorded |

For a new cache, follow **1a → 2a → 3–19**. For an existing cache update, follow **2b → 9–19**.
For existing approved supply, follow **1b → 9–19** without creating cache resources.

## Step 1: Choose the supply route

### 1a: Create the proxy/cache pair — main path

Use the reference pair in [Figure 1](#figure-1-controlled-proxy-pair) or adjust its size
before the first plan. The prepared bootstrap's OS-packaged Ansible or selected venv
runs the installer. Its precheck prepares declared controller dependencies.

#### Choose the cache population

- **Reference pair** — keep `cache-1` and `cache-2` as shown in the examples below.
- **One VM** — keep a single key and the VIP. There is no takeover or redundancy claim.
- **Larger group** — add a key per guest and check the [priority range](../../reference/proxy-cache.md#service-shape).

Match each key across Terraform `vm_instances`, the Ansible `cache` group and `platform_host_ips`.
Assign each guest a unique VMID and address. Review [member loss and recovery](../../operations/02-software-intake/README.md#how-is-a-cache-recovered)
and [Platform separation for redundant groups](../foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms)
before choosing storage. Continue at Step 2.

<a id="2b-use-existing-approved-supply--alternative"></a>

### 1b: Use existing approved supply

Record its proxy URL or native repository endpoints, approved clients, source restrictions and owner.
Continue at Step 9. Mirror repository/tool configuration must already be commissioned by its owner;
this route does not install mirror services or another cache pair.

<a id="step-1-deploy-the-policy-proxy-and-cache"></a>
<a id="step-1-prepare-the-cache-inputs"></a>

## Step 2: Initialize cache inputs

### 2a: New pair — main path

Run from **`<prefix>-tier-2/`** on the prepared bootstrap:

```bash
bash scripts/init-local-files.sh --setup cache
```

**Expected:** missing ignored inputs are created; existing configuration is preserved. No VM is created.
Continue at Step 3.

### 2b: Existing pair update

Use [update adoption](step-2b-adopt-update.md) for an already deployed pair. It refreshes automation,
reviews retained policy and reconciles existing hosts without recreating them. Select any Windows
policy additions at that guide's policy review, before its Ansible run. Rejoin at Step 9.

<a id="step-3-configure-the-cache-deployment"></a>
<a id="shared-references-check-once"></a>

## Step 3: Select Shared storage and template references

Check the [Foundation handoff](../../engineering/foundation-handoff.md) for this cache
root and environment. Compare the effective VMID and approved revision for each guest
with the tested template. If an override selects a different source, qualify that
selection before cloning.

### Cache full-clone deployment

[![One approved Linux template supplies full clones for cache-1 and cache-2](../../../architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg)](../../../architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg)

**Design view:** Tier 0 imports the approved Linux image into the template's `scsi0`.
Terraform copies that disk in full for each cache VM and adds a separate `scsi1` for Squid.
The starter requests fresh vTPM state on each new VM and needs a TPM-free source.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 1 | Cache full-clone deployment**.

Choose the [tested template](../foundation/proxmox/templates.md#shared-managed-linux-profile)
for new VMs and rebuilds. Existing VMs boot from their own disks and need a separate update.
The [cache root](../../../tier-2/terraform/deployments/cache/variables.tf) rejects `full_clone = false`.
Before retiring a source, [check existing clones](../../engineering/software-intake-readback.md#interpret-the-result)
for linked disks and preserve an approved rebuild path.

For a redundant group, prepare for [host separation in Step 8a](#cache-host-separation).
The starter uses local disks. Qualify shared or supported replicated backing for every
required volume, including `scsi0`, `scsi1`, EFI, TPM state and CloudInit, on the
[eligible HA destinations](../foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable).
The cache contents are disposable, but the VM still needs the configured disk to start.

Edit in **`<prefix>-shared/`**:

| File | Set |
| --- | --- |
| `config/platform.tfvars` | `default_platform_node_name`: an existing destination node, such as `pve01`; `proxmox_storage_classes.local.vm_disk`: VM-image storage, such as `local-zfs`; omit `cloud_init_drive` to inherit it |
| `templates/proxmox-catalog.tfvars` | `default_linux_vm_template_id`: the clone-tested Linux template approved by Tier 0, for example Rocky `9101` |

The logical class `local` is not the datastore named `local`. Import storage and VM-disk storage
have different requirements; retain other valid classes. See [storage mapping](../../reference/platform-inputs.md#vm-disk-storage).

<a id="tier-2-inputs-edit-before-deployment"></a>

## Step 4: Set Tier 2 credentials and VM inputs

Edit in **`<prefix>-tier-2/`**:

| File | Set |
| --- | --- |
| `.env.local` | Actual `PROXMOX_API_URL`, token ID/secret and `TF_VAR_ssh_public_key_files`; Tier 2 does not inherit Tier 0's credentials |
| `terraform/deployments/cache/terraform.tfvars` | One entry per [selected key](#choose-the-cache-population) with a free VMID, creation node, size, storage and OS/data disks. |
| `ansible/group_vars/all.yml` | `platform_internal_domain` for standalone hosts and stable services; `platform_domain` for directory members/authority; hostname prefix/suffix and the clone's `ansible_user` |

For redundant caches, set `proxmox_node_name` in each [VM entry](../../../tier-2/terraform/deployments/cache/terraform.tfvars.example)
to a different [destination qualified by Tier 0](../foundation/proxmox/step-1b-cluster-ha.md#terraform-against-the-cluster).
The example leaves these fields unset. Use the site's node names and check the full plan
for entries that would inherit the same default. Give Tier 0 the complete group and VMIDs
to prepare [enrollment](#cache-host-separation).
Before planning, prepare the [reviewed capacity selection and SLA](../../engineering/protected-capacity.md#select-the-service-and-restoration-plan)
in `.terraform/protection/cache/prod/selection.json`. Match the selected keys and VMIDs.
Use the same rule name as Tier 0, such as `tier2-cache-separate` for the pair.
[Select the approved guest profile](../../engineering/guest-handoff.md#approve-the-request)
once and reference it from both cache keys.

In **Tier 2 `.env.local`**, uncomment `TF_VAR_ssh_public_key_files` and use the actual absolute
public-key path from [bootstrap SSH setup](../foundation/bootstrap/README.md#step-3-prepare-the-execution-accounts-ssh-key):

```dotenv
TF_VAR_ssh_public_key_files='["/home/automation/.ssh/id_ed25519.pub"]'
```

The matching private key remains on the execution host or agent. Empty clone key inputs
do not inherit the key used to log into the bootstrap VM.

## Step 5: Select the network attachment

### Cache guest realization

[![Shared cache VM definition with guest services, boot disk copy and separate cache storage](../../../architecture/generated/software-intake/SoftwareIntakeCacheGuestRealization.svg)](../../../architecture/generated/software-intake/SoftwareIntakeCacheGuestRealization.svg)

**Design view:** Each cache VM owns a VirtIO NIC that connects to External edge through
the shared `edge` VNet. The VNet handles tagging on the fabric trunk. Each OS needs its
own static address and the network's subnet and resolver settings.
Linux boots from `scsi0` with the guest agent installed. Enable the Proxmox agent channel
separately. Ansible configures Squid and keepalived and mounts `scsi1` at `/var/spool/squid`.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 1 | Cache guest realization**.

Compare the [Platform attachment choices](../../../architecture/generated/platform/ProxmoxGuestAttachmentVariants.svg)
and check the [host, storage and network providers](../../../architecture/generated/platform/SharedPlatformProviders.svg)
for the selected site.

<a id="5a-applied-sdn-vnet"></a>

Check `external_edge` inside `network_zones` in **`<prefix>-tier-2/terraform/common.tfvars`**.
Confirm [VNet activation](../foundation/proxmox/step-1c-sdn.md#step-3-activate-sdn-on-the-nodes)
on every eligible destination and substitute the site's subnet and gateway.

```hcl
external_edge = {
  bridge       = "edge"
  vlan_id      = null
  cidr_ipv4    = "10.30.30.0/24"
  gateway_ipv4 = "10.30.30.1"
}
```

Use the applied VNet ID (`edge`) for the bridge. **External edge** is its readable alias.
Leave the guest tag unset. Check the token's [scoped VNet permissions](../foundation/proxmox/api-access.md#2b-existing-sdn-vnet).
Host IPs come from `cache.yml` whether using explicit values or
[optional subnet lookup](../../reference/network-inputs.md#sdn-subnet-lookup).

<a id="5b-regular-vlan-aware-bridge"></a>

For an existing direct bridge installation, preserve its [explicit override](../../reference/network-inputs.md#guest-attachment)
until a reviewed cutover. Continue with Step 6.

## Step 6: Set addresses and cache policy

For the pair, keep the `cache-1: {}` and `cache-2: {}` inventory entries. Otherwise
match the [selected keys](#choose-the-cache-population). The inherited connection formula
reads this IP map. See the [inventory/address contract](../../reference/platform-inputs.md#inventory-and-connection-addresses).

Edit **`<prefix>-tier-2/ansible/group_vars/cache.yml`**. Replace these example addresses
with reserved site values:

```yaml
platform_host_ips:
  cache-1: 10.30.30.20
  cache-2: 10.30.30.21
cache_proxy_vip_cidr: "10.30.30.22/24"
cache_keepalived_virtual_router_id: 40
cache_squid_allowed_cidrs:
  - 10.10.10.0/24
  - 10.10.14.20/32
  - 10.30.30.0/24
cache_validation_url: https://dl.fedoraproject.org/pub/epel/
```

Reserve every member address and the VIP separately. CloudInit receives each member's
address, the subnet prefix and gateway. Keepalived applies the VIP's own prefix on the
active member. Never put the VIP in `platform_host_ips`.

Check each guest's effective DNS servers against the network specification. The current
[VM module](../../../tier-2/terraform/modules/vm/main.tf) leaves resolver configuration
to the site. VNet lookup alone does not set it. Separately, create
`cache.internal.example.com` in the independent DNS service, pointing to the VIP.
Use the selected `platform_internal_domain`, such as `example.internal`, in place of `internal.example.com`.
The example's `cache_proxy_fqdn` follows that setting and falls back to `platform_domain` in older inputs.
Keep the service name when a cache host later joins the directory. Machine names such as `cache-1`
follow that host's enrollment role. See the [service naming convention](../../conventions/service-dns.md).

Use the approved bootstrap address (`boot-1` as a `/32`) and Proxmox host sources.
Approve any additional VM administration clients individually. Check their actual source
addresses when moving them between networks. Narrow `cache_squid_allowed_domains`
to the selected repositories, required tools and redirect destinations. An empty list is rejected.
Use exact source hostnames where possible; `.example.com` permits that whole domain and its subdomains.
The bootstrap's default collection precheck uses approved pinned Git sources. Permit their Git hosts;
explicit Galaxy acquisition instead needs its API and approved artifact destinations. Use prepared
archives for disconnected execution; see [collection source choices](../../reference/control-node-tooling.md#collection-sources)
and [existing-cache recovery](../../reference/control-node-tooling.md#recover-an-existing-cache-that-blocks-galaxy).
Connected Python tooling also needs `pypi.org` for its package index and `files.pythonhosted.org`
for package files; the example includes both exact hosts. An approved internal pip index or
prepared wheels can replace that supply. See [repairing blocked pip downloads](../../operations/02-software-intake/README.md#python-runtime-installation-reports-a-proxy-403).
Terraform's connected path also needs `registry.terraform.io` for the locked provider registries,
plus the selected providers' package hosts. The example includes HashiCorp and GitHub source domains.
Disconnected execution uses the [prepared provider mirror](../foundation/bootstrap/step-3e-bootstrap-offline.md#9-select-local-sources-and-verify).
Keep `cache_validation_denied_url` outside the allowed sources; the default uses a reserved `.invalid` name.
Keep `cache_validation_url` within that policy and `repository_proxy_enabled: false` for cache hosts,
so their initial installation does not depend on their own unfinished VIP.

Before retiring temporary egress in Step 17, include Stage 2's selected sources in this policy.
The supplied issuer uses `packages.openxpki.org` for signed Debian packages and its repository key;
add that exact hostname to `cache_squid_allowed_domains`. Include the issuer's reserved cryptography
subnet in `cache_squid_allowed_cidrs`, for example `10.20.21.0/24` when that is the configured subnet.
The policy builder fetches pinned configuration from GitHub on the controller. Hardware SDK sources
and Stage 3's approved syslog-ng repository need their own selected hostnames and redirect targets.
Review the [issuer defaults](../../../tier-0/ansible/roles/openxpki/defaults/main.yml) and
[receiver package inputs](../../../tier-0/ansible/group_vars/syslog.yml.example) before selecting them.

Keep `cache_squid_data_device` on the dedicated Terraform `scsi1` disk. The reference uses
`/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1`; Linux `/dev/sda` and `/dev/sdb` order can
differ between clones. Existing deployments must verify that link before switching. Optional
`cache_squid_data_uuid` pins a known filesystem. An OS/partitioned device, foreign use or hidden
files cause the storage guard to stop before Squid is stopped or a filesystem is created.

## Step 7: Select Windows Update scope

| Choice | Action | Continue |
| --- | --- | --- |
| **7a: Linux/bootstrap supply** | Keep the accepted Linux/tool policy | Step 8 |
| **7b: Windows Update** | [Prepare the cache-policy extension](step-7b-windows-update.md#1-prepare-the-route) for existing managed Windows clients | Step 8; validate the Windows consumer after Step 9 |

The optional guide owns Windows endpoint-management and Delivery Optimization requirements.
Those are an external management contract, not manual setup of a new Windows guest.

<a id="step-2-deploy-the-selected-intake-path"></a>
<a id="2a-create-the-proxycache-pair--main-path"></a>
<a id="step-4-deploy-the-cache-pair"></a>

## Step 8: Deploy the cache pair

Deploy the [selected members](#choose-the-cache-population) using the pair in [Figure 1](#figure-1-controlled-proxy-pair) as the example.
Existing approved supply follows its own owner and rejoins at Step 9.

<a id="4a-provision-and-configure-the-pair--main-path"></a>

### 8a: Provision and configure the pair — main path

The selected, verified blank data disk is formatted for rebuildable cache data; an accepted existing
filesystem is reused and mounted by UUID.
Confirm that the target VMs/disks contain no required data.
Review the separate [Proxmox NIC and guest-filtering controls](../foundation/network/firewall.md#proxmox-guest-interfaces);
the NIC Firewall flag and the guest's firewalld policy are separate controls.

CIDR validation uses `ansible.utils` and Python `netaddr` on the bootstrap/controller.
They are declared in Tier 2's [collection](../../../tier-2/ansible/requirements.yml) and
[Python requirements](../../../tier-2/ansible/requirements.txt). The setup precheck verifies both,
even when the collection is already installed: OS-packaged Ansible uses `python3-netaddr`;
an active venv receives its own `netaddr` dependency. Offline `check` mode verifies prepared
dependencies without installing them.

For a selected shared topology, [prepare the pool and peer reviews](../../engineering/workload-capacity.md#record-the-complete-pool)
alongside the cache selection first. Review the resulting `review.tfplan.pool.json` for combined capacity.

From **`<prefix>-tier-2/`**, save a private plan for review.

```bash
bash scripts/deploy.sh cache --plan-only --plan-file .terraform/plans/review.tfplan
```

The wrapper checks the selected group and its initial destinations. Inspect the adjacent
`review.tfplan.capacity.json` and run the [cache plan check](../../engineering/software-intake-readback.md)
against this binary and the independently selected keys. It defaults to the reference pair.
Review a new plan for any membership change. Stop if placement or required inputs are unresolved.

After approval, provision the guests. This command consumes the reviewed plan without another prompt.

```bash
bash scripts/deploy.sh cache --terraform-only --plan-file .terraform/plans/review.tfplan
```

[Record the actual provider and guest observations](../../engineering/guest-handoff.md#record-the-observations)
in `.terraform/protection/cache/prod/guests.json`. Check the independent disks, boot profile,
placement and network of **each** cache. Keep the receipt and state if either check fails.
The next command verifies the handoff for the complete group before configuring either member.

```bash
bash scripts/deploy.sh cache --ansible-only
```

For a combined run that stopped after applying, [resume the handoff](../../engineering/guest-handoff.md#resume-after-a-hold).
Do not provision again to retry configuration.

**Expected:** all selected hosts accept SSH, Squid responds and exactly one host owns the VIP.
The deployment host checks the VIP and each node checks its local proxy. For groups with peers,
default validation briefly stops keepalived on the owner, checks takeover and restarts it.
A single VM skips takeover. VIP validation requires every member to have completed deployment.
Protect the working owner after a peer's configuration failure. Treat a failed takeover as an
availability failure even if cleanup restarted the owner.
If Terraform fails partway through, retain state and follow [partial-apply recovery](../../reference/repository-scripts.md#partial-terraform-apply).

<a id="cache-host-separation"></a>

#### Enroll the redundant cache in Proxmox HA

Skip this step for a single VM. It retains the VIP without a redundancy or HA claim.

[![A single Proxmox Keep Separate rule covers cache-1 and cache-2 on different physical servers](../../../architecture/generated/software-intake/SoftwareIntakeCacheHostPlacement.svg)](../../../architecture/generated/software-intake/SoftwareIntakeCacheHostPlacement.svg)

**Design view:** The [three-host example](../foundation/proxmox/README.md#step-1-record-host-values)
starts `cache-1` on `pve01` (`hostA`) and `cache-2` on `pve02` (`hostB`).
Tier 0 enforces the Platform's **Keep Separate** rule as VMs move.
Keepalived moves the VIP between healthy guests.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 1 | Cache host separation**.

After creation, compare `.terraform/protection/cache/prod/applied.json` with the reviewed plan.
Confirm the complete group of stable keys and actual VMIDs with Tier 0 using the
[protected group handoff](../../engineering/protected-capacity.md#hand-off-a-protected-group-to-tier-0).
Tier 0 follows the [Platform enrollment procedure](../foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms)
under its own change approval. Tier 2 deployment alone leaves placement unqualified.

The [starter inputs](../../../tier-2/terraform/deployments/cache/terraform.tfvars.example)
select VMIDs 2411 and 2412. For this pair, Tier 0 merges the following entries into its
existing `ansible/group_vars/proxmox_ha.yml` maps after confirming the actual VMIDs and
[all required disks and networks](../foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable).
Match `tier2-cache-separate` to the Tier 2 receipt. Preserve other services' entries.

```yaml
proxmox_ha_resources:
  cache-1: {vmid: 2411, hastate: started}
  cache-2: {vmid: 2412, hastate: started}
proxmox_ha_rules:
  tier2-cache-separate:
    type: resource-affinity
    affinity: negative
    disable: false
    resources: [cache-1, cache-2]
```

Verify the [active rule, members and physical locations](../../engineering/software-intake-readback.md#record-current-observations)
against the same plan and binding. If required storage or another prerequisite is missing,
leave HA qualification open. Verify [takeover and restoration](../../operations/02-software-intake/README.md#how-is-a-cache-recovered)
separately.

Continue through **8b** if selected, then **Step 9**.

<a id="4b-apply-the-linux-security-profile--optional"></a>

### 8b: Apply the Linux security profile — optional

With SSH and approved package access working on each cache VM, apply the
[Linux service-VM profile](../../operations/01-hosting/linux-security.md).
Include the approved client ports, operator sources and VRRP peers before activating its firewall.
Return here for **Step 9** to retest the cache and any selected takeover under the selected policy.

<a id="3a-test-the-intake-path"></a>
<a id="step-5-test-the-selected-intake-path"></a>

## Step 9: Test the accepted supply

Before changing host proxy settings, test from **the bootstrap host** and each intended consumer network.
For a proxy, use the accepted endpoint explicitly:

```bash
read -r -p "Proxy URL (example http://10.30.30.22:3128): " PROXY_URL
read -r -p "Approved download URL (example https://packages.openxpki.org/v3/bookworm/Release.key): " APPROVED_URL
curl --fail --noproxy '' --proxy "$PROXY_URL" --output /dev/null "$APPROVED_URL"
```

| Check | Expected result |
| --- | --- |
| Approved source through proxy | Download succeeds |
| Unapproved HTTP destination | HTTP 403; deployment validation checks every selected node and the VIP |
| Unapproved HTTPS CONNECT or forbidden source network | Request is denied; include a real network-boundary check |
| Selected HTTP cacheable object, when HTTP caching is required | A repeated request produces a Squid cache hit; HTTPS CONNECT is not cached |

For native mirrors, test their actual repository/tool retrieval instead.
If **7b** is selected, complete [Windows consumer configuration and validation](step-7b-windows-update.md#3-configure-the-windows-consumer)
before accepting that option. Stop on failed approved retrieval or policy checks.
Temporary bootstrap acquisition access may still exist here; retire it only after its replacement
works in Steps 10–16, then prove direct-WAN bypass is denied.

<a id="3b-configure-the-existing-bootstrap-host"></a>
<a id="step-6-connect-the-bootstrap-host"></a>

## Step 10: Configure bootstrap intake

Run on **`boot-1`, from `<prefix>-tier-0/`**:

```bash
cp -n ansible/group_vars/bootstrap.yml.example ansible/group_vars/bootstrap.yml
```

Edit **Tier 0 `ansible/group_vars/bootstrap.yml`**. Choose 10a or 10b, then continue at Step 11.
This configures the existing bootstrap; it is not another Terraform setup or inventory enrollment.

### 10a. Policy proxy

| Input | Set |
| --- | --- |
| `bootstrap_software_intake_mode` | `proxy` |
| `repository_proxy_url` | Accepted service URL, such as `http://cache.internal.example.com:3128`; an accepted VIP is also valid; no credentials |
| `shell_proxy_no_proxy_extra` | Internal HTTP/HTTPS destinations that bypass the proxy, for example the Proxmox API hostname and IP; no scheme/path |
| `baseline_package_source_profile` | `official` for fixed Rocky, AlmaLinux, Debian or Ubuntu sources; `preserve` for commissioned custom/internal mirrors |

This local recipe reads `bootstrap.yml` explicitly. Enter the actual service URL there, even when
other tier inputs derive it from `platform_internal_domain`. Bootstrap can use the cache while
retaining its independent administration and DNS path.

Set this in **Tier 0 `ansible/group_vars/bootstrap.yml`** for the proxy path:

```yaml
baseline_package_source_profile: official
```

The profile selects endpoints for the actual OS before package installation. It removes mirror
selection from enabled Rocky/Alma repositories, including enabled EPEL, and fixes Debian/Ubuntu
APT endpoints. Existing release names, components, enabled/disabled choices and publisher trust
remain intact. The cache example permits all four distributions, including `.ubuntu.com`.
Review the [source profile and custom overrides](../../reference/platform-inputs.md#fixed-package-source-profile)
when using a local mirror, third-party repository or a nonstandard source-file layout.

For managed Linux guests, also set `baseline_package_source_profile: official` beside the accepted
proxy settings in **each owning tier's `ansible/group_vars/all.yml`**. A cache host building its own
proxy must retain independent accepted package access; never point it at its unavailable VIP.

### 10b. Native mirrors or disconnected supply

Set `bootstrap_software_intake_mode: mirror` and `baseline_package_source_profile: preserve`.
Retain the commissioned native repository/tool
configurations and prepared offline artifacts. This removes the recipe's package/shell proxy settings;
it does not install a mirror or replace pip, collection or Terraform source configurations.
The [bootstrap intake reference](procedures/bootstrap-consumer.md) covers field behavior and rollback.

## Step 11: Apply bootstrap configuration

Run on **`boot-1`, from `<prefix>-tier-0/`**, using its prepared Ansible installation and authorized sudo:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/bootstrap-software-intake.yml -e @ansible/group_vars/bootstrap.yml
```

The precheck prepares declared collections through the accepted source. Disconnected runs source
the prepared `offline.env` and prefix this command with `CONTROL_NODE_COLLECTIONS_MODE=check`.
Add `--ask-become-pass` only when the account actually requires a sudo password.
**Expected:** native package policy, package-proxy settings and login-shell settings are reconciled;
the selected source profile is applied before subsequent package installs. No VM, inventory entry or state is created.

**IaC:** Tier 0 [inputs](../../../tier-0/ansible/group_vars/bootstrap.yml.example) and
[local play](../../../tier-0/ansible/playbooks/deployment/bootstrap-software-intake.yml)
reuse Shared's [package](../../../shared/ansible/roles/baseline/tasks/repository_proxy.yml)
and [shell](../../../shared/ansible/roles/baseline/tasks/shell_proxy.yml) proxy tasks.

## Step 12: Load shell settings

For proxy mode, run on **`boot-1` in the current Bash terminal**:

```bash
source /etc/profile.d/shell-proxy.sh
```

A fresh SSH login also loads them. For mirror mode, use a fresh login to discard the previous
terminal's proxy variables; the proxy file is removed. No reboot is needed. Ansible cannot change
its parent terminal. Reactivate the selected venv/offline environment if used.
HTTPS Git normally uses these variables; SSH Git remotes retain their own approved SSH route.

## Step 13: Verify bootstrap package and tool access

Run on **`boot-1`**, for EL10:

```bash
sudo dnf --refresh --setopt='*.skip_if_unavailable=False' makecache
```

For Debian/Ubuntu, use this block instead on **`boot-1`**:

```bash
sudo apt-get -o APT::Update::Error-Mode=any update
```

Require successful approved package and tool retrieval. Repeat Step 9's explicit download with
the bootstrap's accepted endpoint; verify required Git, pip, collections, Terraform and artifacts.
For explicit Galaxy acquisition, test its [API and artifact route](../../reference/control-node-tooling.md#galaxy-through-a-policy-proxy).
Stop on failed required sources; login-shell proxy settings alone do not configure every tool/service.

<a id="3d-connect-proxmox-host-updates"></a>
<a id="step-7-connect-proxmox-host-updates"></a>

## Step 14: Configure Proxmox update inputs

Reuse the `hypervisors` inventory and authorized SSH account already accepted during Foundation.
If registration is missing, complete [host registration](../../operations/01-hosting/README.md)
first; do not provision CA/directory guests to manage existing hosts.

For proxy consumers, edit **Tier 0 `ansible/group_vars/all.yml`**:

```yaml
repository_proxy_enabled: true
repository_proxy_url: "http://cache.{{ platform_internal_domain | default(platform_domain) }}:3128"
```

Use the actual accepted endpoint. Ensure host subnets and enabled Debian, Proxmox and Ceph repository
domains are admitted. The proxy does not supply an enterprise subscription or change repository choice.
For native mirrors, retain the existing owner's accepted APT definitions and skip the proxy apply in
Step 15; continue with Step 16. No native mirror installer is implied by that path.

Select the registered account and list targets from **`<prefix>-tier-0/`**:

```bash
read -r -p 'Proxmox host SSH user (example: root): ' PVE_SSH_USER
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
  -e @ansible/group_vars/all.yml -e "ansible_user=$PVE_SSH_USER" \
  ansible/playbooks/proxmox-hosts.yml --list-hosts
```

**Expected:** only the intended registered hosts. The account needs accepted root/sudo access.

## Step 15: Apply Proxmox proxy configuration

Run from **`<prefix>-tier-0/`**, retaining `PVE_SSH_USER`:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
  -e @ansible/group_vars/all.yml -e "ansible_user=$PVE_SSH_USER" ansible/playbooks/proxmox-hosts.yml
```

**Expected:** the [host play](../../../tier-0/ansible/playbooks/proxmox-hosts.yml) and
[proxy role](../../../tier-0/ansible/roles/proxmox_host/tasks/main.yml) reconcile Datacenter/APT
proxy settings and package-verification policy. This installs no updates and reboots no host.
Add `--ask-become-pass` only if the selected account requires it.

## Step 16: Verify host APT access

Run from **`<prefix>-tier-0/`** against the registered hosts, with the same SSH account:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible hypervisors --playbook-dir ansible \
  -i ansible/inventory/hosts.yml -e @ansible/group_vars/all.yml -e "ansible_user=$PVE_SSH_USER" \
  --become -m ansible.builtin.command -a 'apt-get -o APT::Update::Error-Mode=any update'
```

**Expected:** every enabled repository refreshes successfully. Stop on denied sources, subscription,
signature or TLS errors. Use the [APT diagnostic runbook](../../operations/02-software-intake/apt-refresh.md)
for failures. Install patches later through the [maintenance procedure](../../operations/02-software-intake/host-updates.md#how-are-proxmox-updates-installed),
one cluster host at a time; patch rollout is not a prerequisite for completing update access.

## Step 17: Retire temporary egress

After Steps 13 and 16 pass, remove temporary bootstrap/host WAN allowances through the existing
network-policy owner. Keep explicitly accepted external-service exceptions, such as the selected
Windows DO path, separately scoped. Repeat approved retrieval and prove unapproved direct-WAN
bypass is denied from each consumer network. These Ansible recipes change no central firewall rules.
Hosts pull content; Tier 2 receives no host credentials or management access.

<a id="step-2-connect-the-approved-consumers"></a>
<a id="step-3-accept-controlled-intake"></a>
<a id="step-3-connect-and-verify-consumers"></a>

## Step 18: Record completion and continue

Update **`<prefix>-architecture/deployments.md`** with the selected route/options and verified
bootstrap/host consumers. Keep independent recovery artifacts and the selected endpoint/checks.
This establishes supply and access policy, not installed patches, approved releases or an offline mirror.
Native verification/failure defaults still require review of repository-specific overrides and publisher keys.

## Step 19: Secure the intake deployment

Complete the [common hardening checkpoint](../../operations/01-hosting/guest-hardening.md) for cache
guests and the existing consumers configured here. Confirm restricted source/client lists, denied direct
egress, independent administration and retained bootstrap artifacts. Preserve the verified package-trust
and selected boot policy; enabling Secure Boot is a separately qualified image change, not proxy setup.
Record the accepted controls before marking this stage complete.

## Capability available

**Result:** the selected supply and consumers work with unapproved bypass denied. Continue from **Tier 0**
at [Stage 2: Cryptographic trust](../stage-02-trust/README.md), then
[Stage 3: Protected logging](../stage-03-logging/README.md).

<a id="3c-configure-later-linux-deployments"></a>

## Use the intake path in later deployments

When another tier/setup is initialized, edit **that tier's `ansible/group_vars/all.yml`**.
Reuse the accepted endpoint; do not replace an already accepted host configuration with another example:

```yaml
repository_proxy_enabled: true
repository_proxy_url: "http://cache.{{ platform_internal_domain | default(platform_domain) }}:3128"
```

A hostname is valid when independent DNS already resolves it.
Optional `repository_proxy_fqdn`/`repository_proxy_ip` inputs can supply a temporary hosts entry
before directory DNS exists. Keep the cache setup's own proxy override disabled.

The later deployment's [Shared baseline role](../../../shared/ansible/roles/baseline/tasks/repository_proxy.yml)
applies these defaults when those guests are created. This section deploys no future hosts.
Native mirrors need their own commissioned repository configuration instead.
Kubernetes uses its separate [image-access inputs](../stage-04-kubernetes/procedures/image-access.md).
See the [policy and sizing reference](../../reference/proxy-cache.md) when extending the allowed consumers.

## Extend the capability later

| Extension | When and ownership | Relation to the early path |
| --- | --- | --- |
| Retained RPM/APT repositories and selected files | [Stage 2, option 15b](../stage-02-trust/README.md#15b-verified-repository-and-artifact-publication-optional) | Install after issuance, retain local audit records, then accept consumer cutover before leaving Stage 2 |
| Wider vulnerability policy | [Design extension](../../reference/capabilities/07-software-intake/01-verification.md); OCI/Trivy integration remains separate | Add target-specific gates; ordinary proxy tunnels remain unscanned |
| OCI registry | [Stage 7 artifact supply](../stage-07-delivery/procedures/registry.md); Tier 1, Harbor is an example | Store/promote container images and compatible OCI artifacts; does not replace RPM/APT repositories |
| Patch rollout | Tier-owned maintenance automation; not supplied end to end | Use approved content with test/reboot/health gates; content availability alone is not patch compliance |
| Move existing cache/logging DNS to the internal namespace | [Service-domain cutover](../../operations/01-hosting/service-domain-cutover.md) | Preserve local inputs and prepare DNS/TLS before changing consumers |

Repository and registry services can share intake policy and approval records,
but use their own protocols, credentials, persistence and recovery contracts.
Do not create another ordinary proxy merely because Harbor is introduced.
Do not remove retained bootstrap/recovery artifacts when these hosted services become available.
