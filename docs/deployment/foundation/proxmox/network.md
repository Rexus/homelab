# Proxmox host networking

Prepare the fabric bridge (`vmbr0`) on each host and verify management access.
The switched storage design adds a second bridge (`vmbr1`). Guest SDN later
uses `vmbr0` to present the approved VLANs as VNets.

<a id="figure-1-separated-fabric-and-storage-paths"></a>

The [Shared Platform Providers view](../../../../architecture/generated/platform/SharedPlatformProviders.svg) identifies guest network
attachment. The [network-admission requirement](../../../../architecture/model/cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml) separately controls
connections. The diagram below expands the sample trunk, bridge and storage-fabric wiring.


<a id="reference-proxmox-host-networking"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Switches["Managed switches or upstream fabric"]
  subgraph Fabric["Fabric"]
    direction TB
    FabricBond["bond0<br/>fabric bond<br/>MTU 1500"]
    FabricBridge["vmbr0<br/>fabric bridge<br/>VLAN-aware<br/>MTU 1500"]
    Management["Host-management IPs<br/>Proxmox UI, API, SSH"]
    QuorumPrimary["corosync 1"]
    Guests["access, identity, application,<br/>external_edge, cryptography guests"]
    FabricBond --> FabricBridge
    FabricBridge --> Management
    FabricBridge --> QuorumPrimary
    FabricBridge --> Guests
  end
  subgraph Storage["Storage Fabric"]
    direction TB
    StorageBond["bond1<br/>storage bond<br/>MTU 9000"]
    StorageBridge["vmbr1<br/>storage bridge<br/>VLAN-aware<br/>MTU 9000"]
    QuorumSecondary["corosync 2<br/>often MTU 1500"]
    CephPublic["ceph_public"]
    CephCluster["ceph_cluster"]
    StorageBond --> StorageBridge
    StorageBridge --> QuorumSecondary
    StorageBridge --> CephPublic
    StorageBridge --> CephCluster
  end
  Switches --> FabricBond
  Switches --> StorageBond
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class Switches,FabricBond,FabricBridge,StorageBond,StorageBridge,Management,QuorumPrimary,QuorumSecondary control
  class Storage,CephPublic,CephCluster data
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Fabric network
```

**Manual:** **Figure 1. Separated fabric and storage paths.** Every switched cluster member
requires two Corosync links at MTU 1500. Corosync 1 shares the fabric bond with
management and guest traffic. Corosync 2 shares the storage bond with Ceph.
A single-host pilot without clustering can start with one guest trunk and local disks.
The [shared platform profile](../../../../shared/config/platform.tfvars) and
[Tier 0 network inputs](../../../../tier-0/terraform/common.tfvars.example)
reference prepared VNets. Guest Terraform leaves the underlying bridges and bonds to the operator.

<details>
<summary>SkyView design view</summary>

[![Shared platform execution, storage and network providers](../../../../architecture/generated/platform/SharedPlatformProviders.svg)](../../../../architecture/generated/platform/SharedPlatformProviders.svg)

**Design view:** *Figure: The reusable host foundation separates guest attachments from execution and storage. The wiring option below names the bridges, bonds and fabric paths.* [Shared platform model](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml).
In SkyView, open [PlatformLogicalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
and select **Shared Platform | Guest providers and physical equipment**.

</details>


**Working repository:** `<prefix>-tier-0` (source: `tier-0/`).

**Design:** [network boundaries](../../../reference/capabilities/05-networking/README.md).

## Table of contents

- [Step 1: Prepare the guest trunk](#step-1-prepare-the-guest-trunk)
- [Step 2: Complete the selected host paths](#step-2-complete-the-selected-host-paths)
- [Purpose](#purpose)
- [Shared network reference](#shared-network-reference)
- [What to implement on Proxmox](#what-to-implement-on-proxmox)
- [Recommended host pattern](#recommended-host-pattern)
- [Bonds and bridges](#bonds-and-bridges)
- [Storage fabric OVS/RSTP](#storage-fabric-ovsrstp)
- [SDN for guest networks](#sdn-for-guest-networks)
- [Host-side VLANs](#host-side-vlans)
- [VLAN strategy](#vlan-strategy)
- [MTU planning](#mtu-planning)
- [Single-trunk fallback](#single-trunk-fallback)
- [Host-side notes](#host-side-notes)
- [Validation checklist](#validation-checklist)

## Step 1: Prepare the guest trunk

**Run in:** the Proxmox GUI, with a tested independent host console open.
Use the existing switch/gateway VLANs from the [network plan](../../../conventions/network-plan.md).
The initial path needs one VLAN-aware bridge. A local-storage pilot can defer the storage branch.

[![Physical switch ports through Proxmox NICs and bonds to the bridges and their host VLAN interfaces](../../../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg)](../../../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg)

**Design view:** *Each bond supplies a port to its Linux bridge. Only management on `vmbr0.10` sets the host default gateway. The two Corosync links use separate bonds through `vmbr0.20` and `vmbr1.23`. Both use MTU 1500 even though Ceph uses MTU 9000 on `vmbr1`.*
In SkyView, open [ProxmoxHostNetworkRealization.sysml](../../../../architecture/model/cloud-infrastructure/hardware/networking/ProxmoxHostNetworkRealization.sysml)
and select **Shared Platform | Proxmox switched host networking**.

1. Open **Node > System > Network**. Match the physical NICs to their switch ports.
   Inspect the installer-created `vmbr0` and preserve the working management route.
   For a bonded trunk, prepare the switch aggregation and [Linux bond](#bonds-and-bridges)
   before selecting it as a bridge port. A single NIC can supply the initial trunk.
2. Edit that bridge, or create the planned **Linux Bridge** if absent:

   | Field | Set to |
   | --- | --- |
   | Name | `vmbr0`, consistently on every eligible host |
   | Bridge ports | Actual prepared uplink NIC or previously configured bond; no guessed NIC names |
   | VLAN aware | Enabled for the selected VNet VLANs |
   | VLAN IDs | Only approved VLANs carried by the upstream trunk |
   | IPv4/CIDR and gateway | Leave blank on the bridge for tagged management. Preserve an existing native management address and gateway here until an approved cutover. |
   | MTU | `1500` for the initial path, matching the prepared underlay |

3. For tagged management, create or inspect the **Linux VLAN** `vmbr0.10` on
   `vmbr0` with tag `10`. Assign the host's reserved address and prefix from
   [Fabric](../../../conventions/network-plan.md#fabric-zone) and set the only host
   IPv4 default gateway here (`10.10.10.1` in the example). Configure the host
   resolver separately. The reference uses the gateway's DNS service.
4. Confirm the switch and host agree on tagged and native traffic. Review pending
   changes, then **Apply Configuration**. Verify GUI, API, SSH and name resolution
   before repeating on other hosts. Qualify guest connectivity on the first
   disposable clone later.

Host IPs belong on the selected bridge/VLAN interface, not its slave NIC. Do not
attach offline custody to connected trunks. Use the [validation checklist](#validation-checklist)
before declaring the path ready.

<a id="step-2-select-optional-network-branches"></a>

## Step 2: Complete the selected host paths

| Selection | Continue with | Return after |
| --- | --- | --- |
| Switched cluster | Prepare [both bonds and bridges](#bonds-and-bridges), then [both Corosync interfaces and Ceph VLANs](#host-side-vlans) on every host | Each Corosync subnet reaches all peers over its own bond and storage MTU is verified end to end |
| Single-host pilot without clustering | Verify management and the guest trunk from Step 1 | Management access and trunk settings are verified |
| Direct full-mesh Ceph fabric | [OVS/RSTP alternative](#storage-fabric-ovsrstp) | Separate storage path, MTU and loop recovery are qualified |

After validating the selected host paths, return to [Proxmox host setup, Step 5](README.md#step-5-select-optional-branches-before-adding-guests)
to decide on clustering, then activate guest VNets before Foundation storage/firewall acceptance.

## Purpose

Use this guide to decide how the chosen network design is implemented on
Proxmox hosts.

It focuses on host uplinks, bonds, bridges, VLAN-aware bridges, and the
host-side paths often needed for `management`, `corosync`, and Ceph.

This guide does not redefine the global network model. It assumes the external
switching, routing, and firewalling already exist.

In this Proxmox guide, `management` means the host-management network used to
reach the Proxmox web UI, API, and SSH on VLAN 10. The Linux guest input key
`management` selects the separate `admin` VNet on VLAN 14.

## Shared network reference

Use [Network placement](../../../reference/capabilities/05-networking/README.md)
as the source of truth for:

- logical network names such as `management`, `access`, `identity`, `application`,
  `cryptography`, `external_edge`, and `ceremony`
- the deployable guest `network_zones` keys used in Terraform
- the locally configured SDN VNet ID or non-SDN bridge, optional VLAN tag, and
  subnet values

This page explains how those networks are presented on hosts. Proxmox SDN
zones and Terraform `network_zones` are not gateway firewall zones. Use the
[network input reference](../../../reference/network-inputs.md) for guest fields
and the [firewall policy](../../../reference/capabilities/05-networking/01-firewall-policy.md) for access rules.

## What to implement on Proxmox

On the Proxmox side, decide and document:

- which NICs are used for the primary uplinks
- whether those uplinks are bonded
- which bridge carries the normal fabric traffic
- which bridge carries storage traffic when separating storage
- whether the bridges are VLAN-aware
- which guest VLANs to carry on `vmbr0` for the selected SDN VNets
- whether any trunks allow native or untagged VLANs at all
- whether `corosync`, `ceph_public`, or `ceph_cluster` use shared or dedicated
  uplinks
- where the Proxmox host-management, `corosync`, and Ceph IPs live
- which MTU is used on each bond, bridge, and VLAN-backed path

## Recommended host pattern

Bring up the VLAN-aware `vmbr0` fabric at MTU 1500 first. Verify management access.
For [Figure 1](#figure-1-separated-fabric-and-storage-paths), add `vmbr1` on the
storage uplink and validate storage MTU along the entire path. Keep guest SDN off `vmbr1`.

This is a connected-host pattern, including protected Tier 0 control systems.
Offline `ceremony` and custody assets require separate isolated hosts/fabric;
do not attach those assets to these connected trunks.

## Bonds and bridges

In **Node > System > Network**, build the fabric path first. Verify management
access before repeating the sequence for the switched storage path.

1. Match the site's fabric and storage NICs to their actual switch ports.
   Record the two sets separately and verify the switch aggregation settings.
2. On each **Linux Bond**, select its physical member interfaces. Set its
   bonding mode, MTU and startup behavior to the approved values for that link.
3. On each **Linux Bridge**, set **Bridge ports** to the corresponding bond
   (`bond0` for `vmbr0`, `bond1` for `vmbr1`). Set VLAN awareness, allowed
   tags, MTU and startup behavior on the bridge.
4. Create the [host-side VLANs](#host-side-vlans) under their respective
   bridge and verify the parent, tag, address and route on each host.

| Component | Typical use | MTU | Notes |
| --- | --- | --- | --- |
| `bond0` | fabric bond | `1500` | use for the main host-management, guest, access, identity, and application trunk |
| `vmbr0` | fabric bridge | `1500` | keep it VLAN-aware; document any intentional native management VLAN on both switch and host, and prevent accidental untagged guest access |
| `bond1` | storage bond | `9000` | use for storage-heavy traffic when Ceph benefits from jumbo frames |
| `vmbr1` | storage bridge | `9000` | use OVS with RSTP for direct/full-mesh storage fabric; otherwise keep it VLAN-aware and limited to storage VLANs plus the second Corosync VLAN |
| extra copper ports | dedicated Corosync alternative | `1500` | qualify both paths separately if the site uses dedicated NICs |

Bonding and bridge notes:

- when using `802.3ad` for `bond0` or `bond1`, configure the switch side for
  LACP too
- in UniFi this is exposed through port aggregation. [1]
- terminate ordinary LACP on one logical switch. Spanning two independent switches
  requires a supported and configured MC-LAG/stacking design; two purchased switches
  do not provide that automatically. [1][2]
- on other switch platforms, the same setup is often presented more explicitly
  as dynamic `LACP` on the member ports or a port-channel
- allow only the selected VLANs on each bridge and its switch trunk. A tagged
  `vmbr0` with management, primary quorum and the example guest VNets could carry
  `10-14 20 120 130 220 320-321 420`. Omit unused guest tags and omit `20` if
  primary quorum uses a dedicated NIC
- on the switched cluster, carry `21-23` on `vmbr1` and its switch trunk.
  VLANs 21 and 22 serve Ceph. VLAN 23 carries Corosync 2

## Storage fabric OVS/RSTP

For a three-node direct/full-mesh storage fabric, use Open vSwitch with RSTP on
the storage bridge. This follows the
[Proxmox full-mesh Ceph pattern](https://pve.proxmox.com/wiki/Full_Mesh_Network_for_Ceph_Server)
and gives the storage fabric a faster loop-recovery mechanism than classic
Linux bridge STP.

Use this for the storage side only:

- install `openvswitch-switch` on every Proxmox node before switching the
  storage fabric to OVS
- keep the fabric side, host-management, and guest SDN underlay separate from
  this storage bridge unless the design intentionally collapses them
- do not mix Linux bridge or Linux bond members inside the same OVS path
- adapt NIC names, IP addresses, MTU, and path costs per node
- prefer a switched storage fabric when the cluster will grow beyond three
  nodes

[![Optional three-host direct Ceph storage fabric](../../../../architecture/generated/platform/networking/ProxmoxDirectCephFabric.svg)](../../../../architecture/generated/platform/networking/ProxmoxDirectCephFabric.svg)

**Design view:** Each of the three Proxmox hosts supplies two dedicated peer NICs to an Open vSwitch storage bridge with RSTP. The three cables form a physical triangle. Qualify `ceph_public` client access and `ceph_cluster` OSD replication and recovery separately over the candidate fabric. Site port identities, addressing, MTU and spanning-tree settings require verification. In SkyView, open [ProxmoxHostNetworkRealization.sysml](../../../../architecture/model/cloud-infrastructure/hardware/networking/ProxmoxHostNetworkRealization.sysml) and select **Shared Platform | Optional direct Ceph storage fabric**.


Minimal storage-fabric shape:

```text
node-1 ens18 ----- ens19 node-2
node-2 ens18 ----- ens19 node-3
node-3 ens18 ----- ens19 node-1
```

Example `/etc/network/interfaces` pattern for `vmbr1`:

```ini
auto ens18
iface ens18 inet manual
    ovs_type OVSPort
    ovs_bridge vmbr1
    ovs_mtu 9000
    ovs_options other_config:rstp-enable=true other_config:rstp-path-cost=150 other_config:rstp-port-admin-edge=false other_config:rstp-port-auto-edge=false other_config:rstp-port-mcheck=true vlan_mode=native-untagged

auto ens19
iface ens19 inet manual
    ovs_type OVSPort
    ovs_bridge vmbr1
    ovs_mtu 9000
    ovs_options other_config:rstp-enable=true other_config:rstp-path-cost=150 other_config:rstp-port-admin-edge=false other_config:rstp-port-auto-edge=false other_config:rstp-port-mcheck=true vlan_mode=native-untagged

auto vmbr1
iface vmbr1 inet static
    address 10.15.15.50/24
    ovs_type OVSBridge
    ovs_ports ens18 ens19
    ovs_mtu 9000
    up ovs-vsctl set Bridge ${IFACE} rstp_enable=true other_config:rstp-priority=32768 other_config:rstp-forward-delay=4 other_config:rstp-max-age=6
    post-up sleep 10
```

Verify RSTP after applying the host network change:

Run on **the selected Proxmox host as an authorized root operator**.

```bash
ovs-appctl rstp/show
```

<a id="optional-sdn-for-guest-networks"></a>

## SDN for guest networks

Follow [Step 1c: SDN guest networks](step-1c-sdn.md) before attaching guests.
The procedure owns VNet setup and Terraform attachment examples; the host underlay
and validation checklist remain in this guide. It is selected from Proxmox host setup after
this underlay is ready; this reference is not another required visit to that workflow.

## Host-side VLANs

For the switched design, add a **Linux VLAN** for each selected host network.
Use the bridge as the raw device and take the tag from the
[Fabric allocations](../../../conventions/network-plan.md#fabric-zone).
For example, the Ceph client network on `vmbr1` with tag `21` gives the
interface name `vmbr1.21`. Assign the site's reserved address and prefix on
that interface. Use the bridge MTU unless the network calls for a smaller one.

| Purpose | Linux VLAN | MTU | IPv4 default gateway |
| --- | --- | --- | --- |
| Host management (UI, API, SSH) | `vmbr0.10` | `1500` | `10.10.10.1` |
| Corosync 1 | `vmbr0.20` | `1500` | None |
| Corosync 2 | `vmbr1.23` | `1500` | None |
| Ceph clients (`ceph_public`) | `vmbr1.21` | `9000` | None |
| Ceph replication and recovery (`ceph_cluster`) | `vmbr1.22` | `9000` | None |

Give every member an address on each of the two non-overlapping Corosync subnets.
Trace `vmbr0.20` to `bond0` and `vmbr1.23` to `bond1`. Verify that the bonds
share no physical NICs. A common upstream switch can still affect both links.
Keep quorum and Ceph traffic outside guest SDN.

Guest networks use [VNet IDs](../../../conventions/network-plan.md#network-allocations)
on the fabric trunk. The VNet owns its VLAN tag.

## VLAN strategy

This is not Proxmox-specific, but it makes the Proxmox bridge configuration
easier to keep readable. Read more in
[Network architecture](../../../reference/capabilities/05-networking/README.md#vlan-id-strategy).

Recommended practice:

- record deployable guest network attachments in Terraform `network_zones` so
  automation matches the host implementation
- record the VNet ID as `bridge` and omit `vlan_id`. Direct bridge tagging remains an
  [explicit IaC override](../../../reference/network-inputs.md#guest-attachment)
- keep host-only platform VLANs in the Proxmox host/network documentation
- decide the reserved VLAN ID ranges early because later changes are harder
  across bridges, guests, switches, and firewalls
- group consecutive approved tags as in the [bridge examples](#bonds-and-bridges)

## MTU planning

Keep MTU explicit in the host design.

Recommended practice:

- keep the fabric side on `1500` MTU unless a documented requirement calls for a higher value
- keep the storage side on `9000` MTU since Ceph traffic benefits from jumbo
  frames
- ensure the switch is configured for jumbo frames when using MTU above
  `1500`
- set MTU explicitly on the bonds, bridges, and VLAN-backed paths that need it
- if a bridge carries any `9000` MTU VLANs, the bridge itself cannot stay below
  that requirement
- set `vmbr1.23` to `1500` while keeping the storage bridge at `9000`
- keep VM MTU decisions aligned with the Proxmox-side network design; this
  repository does not carry MTU in the tier-local Terraform guest network inputs

## Single-trunk fallback

If the environment cannot justify or support a separate storage bond, collapse
the design onto one main bonded trunk.

Use this fallback when:

- the host does not have enough ports
- the storage uplinks are not fast enough to justify separation
- Ceph traffic is not heavy enough to deserve its own bond

Practical Ceph threshold examples:

- treat `25+ Gbit` as a more natural floor for NVMe-backed Ceph separation
- treat `10+ Gbit` as a more natural floor for HDD-backed Ceph separation

When using the single-trunk fallback:

- set the bridge MTU high enough for the Ceph networks if they need `9000`
- keep explicit MTU settings on the Proxmox host paths
- two Corosync VLANs sharing a single trunk cannot meet the switched cluster's
  requirement to survive loss of either bond

## Host-side notes

- put host IPs on bridges or VLAN subinterfaces, not on the physical slave NICs
- use descriptions on each bond, bridge, and VLAN so it is obvious what they
  carry, for example `fabric bridge`, `management port`, or `ceph cluster port`
- verify management and storage connectivity independently before enabling guest attachments
- this repository does not configure the physical switch, router, or firewall

## Validation checklist

Before running automation, confirm:

- each node has the expected NIC members, bond, bridge port and parent for every host VLAN
- every host has a single IPv4 default route via management and can reach its configured resolver
- VLAN tags exist end-to-end on the underlay where needed
- after the host setup's SDN step, every selected VNet is active on each eligible host
  before the first template or guest attaches
- template, Linux guest and Kubernetes inputs use the VNet IDs without guest tags
- SDN VNets are only used for guest/workload networks, not host-management,
  Corosync, or Ceph transport networks
- any intentional native/untagged management path matches both ends; no bridge or trunk accidentally exposes another network
- no host IPs are left on bond slaves or physical NICs by mistake
- on each switched cluster member, both Corosync interfaces reach their peers
  on separate bonds without a default gateway. Verify the configured cluster
  links in [Step 1b](step-1b-cluster-ha.md#prepare-and-join-hosts)
- `ceph_public` and `ceph_cluster` are separated when Ceph is in use
- the storage bridge and Ceph paths use the expected `9000` MTU when that is
  part of the design
- MTU, routes, and host-side naming are consistent across the nodes that should
  be interchangeable

## References

Switch aggregation guidance checked 2026-10-16. Verify support for the actual hardware.

1. [Ubiquiti: Port aggregation and MC-LAG distinction](https://help.ui.com/hc/en-us/articles/360007279753-Port-Aggregation-FAQs)
2. [Ubiquiti: MC-LAG commissioning and supported devices](https://help.ui.com/hc/en-us/articles/19133507506711-Configuring-MC-LAG-in-UniFi-Network)
