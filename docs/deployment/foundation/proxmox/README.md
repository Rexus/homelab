# Proxmox foundation

Prepare the hosts, storage and networks that will run the first guests. Tier 0 administers
Proxmox and publishes the approved templates. Each service owner chooses capacity within
the [limits of their tier](../../../reference/capabilities/04-hosting/02-provisioning.md).

<a id="figure-platform-solution"></a>

[![Shared Platform solution connecting guest workloads to Proxmox and its physical backing](../../../../architecture/generated/platform/SharedPlatformSolution.svg)](../../../../architecture/generated/platform/SharedPlatformSolution.svg)

**Design view:** Figure 1 shows how Tier 0 provides guest capacity and enforces one rule
per protected VM group. Follow the shared providers down to the three Proxmox nodes
of the HA baseline and their hardware. Different groups can share a host. Record the actual
network equipment and storage devices in Step 1. A single-host pilot can start with local disks.
The proposed Ceph service needs separate commissioning.
In SkyView, open [PlatformProductArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
and select **Shared Platform | Platform solution**.

**Expected result — Manual:** independently reachable hosts with separate fabric (`vmbr0`)
and storage (`vmbr1`) paths, active guest VNets, recorded storage IDs and console recovery.
For [Foundation Figure 1](../README.md#figure-foundation-ready), select a single host or
prepare a cluster for high availability (HA). Both use Proxmox software-defined
networking (SDN) for guests in [Step 5](#step-5-select-optional-branches-before-adding-guests).
Then return to Foundation for templates and the execution host.

**Working repository:** `<prefix>-tier-0` after generation (source: `tier-0/`).
**Run on:** an independent workstation and each host's console/GUI.
**Target:** Proxmox VE 9+; the native dynamic-rebalancing branch requires 9.2+.
**Design:** [compute foundation](../../../reference/capabilities/04-hosting/README.md).

## Contents

- [First deployment order](#first-deployment-order)
- [Platform guides](#platform-guides)
- [References](#references)

<a id="purpose"></a>
<a id="what-this-covers"></a>

## First deployment order

### Step 1: Record host values

For [one-host maintenance with HA](../../../reference/capabilities/04-hosting/05-availability.md#planned-host-maintenance),
plan **at least four independent, eligible hosts** before installation. The
[minimum maintenance configuration](../../../../architecture/model/configurations/FourHostMaintenance.sysml)
uses `pve01` through `pve04`. Any one can drain while at least three remain. Larger pools
already meet this count. Qualify voting, storage, placement and recovery capacity separately
in [Step 1b](step-1b-cluster-ha.md#prepare-and-join-hosts).

Record these in the project platform standards, or a temporary protected record before
the [bootstrap host](../bootstrap/README.md) generates that worksheet.

| Item | Record before installation |
| --- | --- |
| Host | Final short name/FQDN, management IP/CIDR, gateway, DNS and time sources |
| Disks | Boot targets, live guest storage and independent backup destination |
| Network | Physical NICs, switch ports, management VLAN and permitted guest VLANs |
| Recovery | Console/BMC path and verified installation sources |

In the [three-host baseline](../../../../architecture/model/configurations/ThreeHostBaseline.sysml),
Proxmox nodes `pve01`, `pve02` and `pve03` run on separate physical servers. The
[Tier 0 Terraform example](../../../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example)
uses those node names in `nodes.<key>.node_name`. Adding a host to the model does not
join it to the cluster or edit the inventory or Terraform inputs. Select Kubernetes
voters and storage replicas independently. Map each node to its actual server in the
private site records. Use the site's node names in Terraform and inventory.
For an enrolled pool, [evaluate that host mapping](../../../engineering/workload-capacity.md#choose-a-topology-once)
before assigning guests. Keep the approved count and identities with the change record.
Follow the [Proxmox conventions](../../../conventions/proxmox-conventions.md) and
[network plan](../../../conventions/network-plan.md) for the remaining values.

<a id="step-2-install-and-verify-each-host"></a>

### Step 2: Install each host

1. Boot the approved Proxmox installer and select only the intended boot disks.
   On supported fresh hardware, prepare UEFI, Secure Boot and TPM 2.0 through the
   [host firmware procedure](../../../operations/01-hosting/proxmox-host-boot-security.md#3-enable-tpm-and-secure-boot-in-firmware)
   before installation; retain existing enrolled identities on a reused server.
   **Installation removes existing contents on those disks.** Preserve required data first. [1]
2. Enter the final hostname, management address, gateway and independent DNS.
3. Complete installation. From the workstation, open `https://<host-name>:8006/`;
   verify the host/certificate through the console before accepting initial browser trust.
**Expected:** each installed host is reachable independently. An accepted existing host needs
the checks below, not another installation.

### Step 3: Verify management, DNS and time

Check console/UI access, DNS and time on every host. Stop on failed access or incorrect host identity
before configuring a cluster or changing uplinks.

### Step 4: Prepare host networking

Follow [host networking: initial trunk](network.md#step-1-prepare-the-guest-trunk) for the
manual fabric and storage bridge setup. Keep console access during
activation. Return here at Step 5; the network guide does not require a guest before the first template.

For four or more hosts, prefer a switched storage fabric. The
[three-host direct Ceph example](network.md#storage-fabric-ovsrstp) leaves the fourth
host's storage path unspecified.

<a id="step-3-select-optional-branches-before-adding-guests"></a>

<a id="step-5-select-optional-branches-before-adding-guests"></a>

### Step 5: Prepare hosts and activate guest VNets

Choose one host path, then complete 1c before creating the first template or VM.

| Branch | Complete now | Return |
| --- | --- | --- |
| Single-host pilot | Retain the selected host and storage inputs | Step 1c |
| 1b: Cluster and HA | [Join empty hosts](step-1b-cluster-ha.md#prepare-and-join-hosts), check mobility prerequisites; enroll/test disposable HA guests later | Step 1c |
| 1c: Guest SDN | [Create and activate VNets, Steps 1–3](step-1c-sdn.md) on every eligible destination | Step 6 below |

Joining a cluster replaces the joining node's configuration. Decide before adding templates or VMs.
A single-host pilot can run guests without host redundancy. Under Homelab's
[host HA rule](../../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml),
at least two independent hosts must remain after one fails. With three hosts, losing one
leaves two and suspends the HA claim until restoration and requalification. Verify quorum,
usable shared or replicated storage, fencing, capacity and explicit resource enrollment separately.

For each protected function, allow at most one member per physical server. After any one
host fails, check which groups still serve and which guests can restart together. See
[three VM pairs on three hosts](../../../reference/capabilities/04-hosting/05-availability.md#balance-independent-vm-pairs)
and the [automated placement check](../../../engineering/implementation-binding.md#verify-multiple-protected-pairs).
After the VMs exist, Tier 0 must
[enroll the group and verify separation](step-1b-cluster-ha.md#separate-redundant-vms).

<a id="step-4-return-to-the-foundation-path"></a>

### Step 6: Return to the foundation path

After VNet activation, return to [Foundation Step 1](../README.md#step-1-prepare-hosts-and-networks), actions **3–4**,
for storage and firewall checks. Continue through that README's manual-template, bootstrap and
managed-publication steps in order; do not skip directly to Stage 1 from host preparation.
API tokens and Terraform follow creation of the first manual template and bootstrap host.
At [Foundation Step 11](../README.md#step-11-secure-the-foundation), finish host hardening and
verify physical Secure Boot/TPM state from bootstrap before accepting Foundation.

## Platform guides

| Task | Guide |
| --- | --- |
| Host attachments, bonds and storage fabric | [Host networking](network.md) |
| Activate guest VNets on the fabric bridge | [SDN setup](step-1c-sdn.md) |
| Scoped credentials and trust | [API setup](api-access.md) |
| Finish physical host security and TPM commissioning | [Foundation Step 11](../README.md#step-11-secure-the-foundation) |
| Initialize local files and manage installed hosts over SSH | [Bootstrap host-management setup](../../../operations/01-hosting/README.md) |
| Import a verified image in the GUI | [VM templates](templates.md) |
| Publish/adopt and maintain templates | [Template lifecycle](../../../operations/01-hosting/templates/template-lifecycle.md) |
| HA controls and fault behavior | [Menu reference](../../../reference/proxmox-ha.md), [worked failover](failover.md) |
| ProxLB instead of native rebalancing | [Alternative balancer](step-10b-proxlb.md) |
| Restore a disposable guest | [Backup/restore](../../../operations/06-resilience/backups/virtual-machines.md) |
| Apply the Linux service-VM profile after guest deployment | [Stage 1, option 8b](../../stage-01-software-intake/README.md#8b-apply-the-linux-security-profile--optional) |

<a id="related-references"></a>

For broader context, see the [private-cloud model](../../../reference/capabilities/01-background/README.md)
and [Tier 0 checklist](../../../paths/tier-0/README.md).

## References

1. [Proxmox installation guide](https://raw.githubusercontent.com/proxmox/pve-docs/master/pve-installation.adoc).
   Use documentation matching the installed release.
