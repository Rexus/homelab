# Proxmox foundation

Prepare the hosts, storage and networks that will run the first guests. Tier 0 administers
Proxmox and publishes the approved templates. Each service owner chooses capacity within
the [limits of their tier](../../../reference/capabilities/04-hosting/02-provisioning.md).

<a id="figure-platform-solution"></a>

[![Shared Platform solution connecting guest workloads to Proxmox and its physical backing](../../../../architecture/generated/platform/SharedPlatformSolution.svg)](../../../../architecture/generated/platform/SharedPlatformSolution.svg)

**Design view:** Figure 1 uses the [Software Intake pair](../../stage-01-software-intake/README.md)
to show what the platform will provide. Follow the guest requests into Tier 0, then down
to the three Proxmox runtimes and their physical servers. Record the actual network
equipment and storage devices in Step 1. A single-host pilot can start with local disks.
The cache uses local disks in this example. The proposed Ceph service needs separate commissioning.
In SkyView, open [PlatformProductArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
and select **Shared Platform | Platform solution**.

**Expected result — Manual:** independently reachable hosts with an accepted `vmbr0` guest trunk,
recorded live-storage IDs and a working console recovery path. This prepares the host side of
[Foundation Figure 1](../README.md#figure-foundation-ready). Choose clustering, high availability
(HA) and software-defined networking (SDN) in [Step 5](#step-5-select-optional-branches-before-adding-guests).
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

Record these in the project platform standards, or a temporary protected record before
the [bootstrap host](../bootstrap/README.md) generates that worksheet.

| Item | Record before installation |
| --- | --- |
| Host | Final short name/FQDN, management IP/CIDR, gateway, DNS and time sources |
| Disks | Boot targets, live guest storage and independent backup destination |
| Network | Physical NICs, switch ports, management VLAN and permitted guest VLANs |
| Recovery | Console/BMC path and verified installation sources |

Use the [Proxmox conventions](../../../conventions/proxmox-conventions.md) and
[network plan](../../../conventions/network-plan.md); replace example allocations with actual choices.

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
`vmbr0`/VLAN path and any selected bond/storage-fabric alternatives. Keep console access during
activation. Return here at Step 5; the network guide does not require a guest before the first template.

<a id="step-3-select-optional-branches-before-adding-guests"></a>

### Step 5: Select optional branches before adding guests

| Branch | Complete now | Return |
| --- | --- | --- |
| Single-host pilot | No cluster required; retain the selected host/storage inputs | Step 6 below |
| 1b: Cluster and HA | [Join empty hosts](step-1b-cluster-ha.md#prepare-and-join-hosts), check mobility prerequisites; enroll/test disposable HA guests later | Step 6 below |
| 1c: Guest SDN | [Create and activate VNets, Steps 1–3](step-1c-sdn.md); this can accompany either host option | Step 6 below |

Joining a cluster replaces the joining node's configuration; decide before populating
it with templates/VMs. HA needs usable shared/replicated storage, fencing, capacity and
explicit resource enrollment; membership alone is insufficient.

If a service needs redundancy or HA, plan enough eligible hosts to place every member
of its protected group on a different physical server. After the VMs exist, Tier 0 must
[enroll the group and verify separation](step-1b-cluster-ha.md#separate-redundant-vms).

<a id="step-4-return-to-the-foundation-path"></a>

### Step 6: Return to the foundation path

The selected cluster/SDN guide returns here to finish any other selected host option once.
Then return to [Foundation Step 1](../README.md#step-1-prepare-hosts-and-networks), actions **3–4**,
for storage and firewall checks. Continue through that README's manual-template, bootstrap and
managed-publication steps in order; do not skip directly to Stage 1 from host preparation.
API tokens and Terraform follow creation of the first manual template and bootstrap host.
At [Foundation Step 11](../README.md#step-11-secure-the-foundation), finish host hardening and
verify physical Secure Boot/TPM state from bootstrap before accepting Foundation.

## Platform guides

| Task | Guide |
| --- | --- |
| Host attachments, bonds and storage fabric | [Host networking](network.md) |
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
