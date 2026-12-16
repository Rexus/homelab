# UniFi zone firewall

Prepare the gateway, switch trunks and separated client networks before deploying guests.
The controller and recovery path remain available independently of hosted platform services.

<a id="figure-1-network-commissioning-path"></a>

The [native network-admission requirement](../../../../architecture/model/cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml) supplies the acceptance boundary
for UniFi rules. This setup example describes zone membership; the procedure applies a
new-connection permission only after approving the exact source, destination and listener.


[![Independent control and separate client and Proxmox commissioning paths](../../../../architecture/generated/platform/networking/FoundationNetworkCommissioning.svg)](../../../../architecture/generated/platform/networking/FoundationNetworkCommissioning.svg)

**Design view:** *Figure: A privileged local workstation uses independent gateway control. Tier 0 prepares separate paths for ordinary wired clients, optional access points and explicitly tagged Proxmox uplinks. Proxmox retains host management. The site can select UniFi or a qualified equivalent.*
In SkyView, open [FoundationNetworkCommissioning.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml)
and select **Foundation network | Commissioning paths**.

<a id="reference-unifi-zone-firewall"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  Admin["Local privileged<br/>workstation"] --> Controller["Gateway / independent<br/>Network application"]
  Controller --> Switch["Adopted switch<br/>Optional APs"]
  Switch --> Hosts["Proxmox management<br/>Guest trunks"]
  Switch --> Clients["Separate ordinary-client<br/>networks"]
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  class Admin,Clients actor
  class Controller,Switch,Hosts control
```

**Manual:** **Figure 1: Network commissioning path.** Controller adoption precedes switch-port and
VLAN/firewall configuration, establishing the host and client attachments used below.
The [network inputs](../../../../shared/config/platform.tfvars) are references consumed by guest IaC,
not a UniFi controller or switch installer. Ordinary clients remain Tier 2 / Edge;
controller and physical-network administration remain Tier 0 / Control.

**Working repository:** `<prefix>-tier-0` (source: `tier-0/`) for network policy.
Configuration is applied in the network controller, not by a supplied IaC installer.

**Design:** [firewall contracts](../../../reference/capabilities/05-networking/01-firewall-policy.md).

## Table of contents

- [Prerequisites](#prerequisites)
- [Step 1: Bring up the network](#bring-up-the-network)
- [Step 2: Assign networks to zones](#map-the-architecture)
- [Step 3: Apply the policy](#apply-the-policy)
- [Step 4: Verify and return](#verify)
- [References](#references)

## Prerequisites

Use a gateway/release supporting zone-based firewalling; check the current
official requirements. [1] Keep a local recovery path, configuration backup,
and approved [network plan](../../../reference/capabilities/05-networking/README.md#example-network-plan).

This is a manual translation, not gateway automation. No zone is created just
because a tier repository exists.

A UniFi switch alone is not the zone-firewall gateway. Use a supported UniFi
gateway plus its Network application, or apply equivalent policy on the existing
router/firewall. Keep that control/recovery path available before the future
Kubernetes cluster or hosted identity service exists. [1]

<a id="bring-up-the-network"></a>

## Step 1: Bring up the network

Follow the commissioning path in [Figure 1](#figure-1-network-commissioning-path):

1. Commission the gateway and Network application using the selected model's
   procedure. Adopt switches/APs over a working management network before changing
   their VLANs. Retain local recovery access and a configuration export. [3]
2. In **UniFi Network > Settings > Networks**, create the approved networks from the
   [network plan](../../../conventions/network-plan.md#network-allocations).
   Start with management, a client subnet and the first guest network; add later
   purpose networks before their consumers. For each selected network, enter:

   | Setting | Value source |
   | --- | --- |
   | Name | Selected purpose/alias in the project platform standards |
   | VLAN ID | That network's actual allocation; not a tier number |
   | Gateway/subnet | The selected gateway address and prefix |
   | DHCP | A deliberate range excluding static guest addresses, or disabled when unused |
   | DNS | Independent bootstrap resolver; the gateway resolver is valid when configured |

   Field locations vary by gateway/release; use that model's matching help.
3. Configure the port path end to end, then continue at **Step 2** for zone membership.
   Move one test port/client first; verify management access before cutting over uplinks. [4]

| Port purpose | Assignment to verify |
| --- | --- |
| Ordinary wired client | Access port with the selected client network as native/untagged; no guest/control trunk |
| Proxmox or switch uplink | Explicit allowed tagged VLANs and a documented native/drop policy matching both ends |
| AP uplink | Required management connectivity plus only selected wireless VLANs; verify the AP-specific native/tagged rules [4] |

Native traffic on an intentional client access port is not the same as an accidental
native VLAN on a server trunk. Do not copy a tagged-only server profile onto the
only current controller or workstation path without a tested cutover.

[![Foundation commissioning and verification sequence](../../../../architecture/generated/platform/networking/FoundationNetworkCommissioningOrder.svg)](../../../../architecture/generated/platform/networking/FoundationNetworkCommissioningOrder.svg)

**Design view:** *Figure: Establish gateway control, prepare managed devices, and then prepare the networks and ports. Assign zones and scope the rules before verifying and retaining evidence.*
In SkyView, open [FoundationNetworkCommissioning.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml)
and select **Foundation network | Commissioning and verification order**.

<a id="map-the-architecture"></a>

## Step 2: Assign networks to zones

In the gateway's **Zone-Based Firewall** settings, create the selected custom zones,
then assign each network to its recorded zone. Preserve management/recovery access
while changing membership. Apply the endpoint/listener rules in Step 3 before accepting the result. [1]

Use the existing DMZ zone and purpose-named Services, Control and Fabric groups.
Layers describe protection; zones group networks with compatible policy,
independently of tier ownership.
Assign each network to one zone. [1]

For the optional Proxmox SDN path, use the matching `dmz`, `services` and
`control` groups in the [SDN field guide](../proxmox/step-1c-sdn.md). Create the VLAN
membership on both platforms; SDN groups do not configure the gateway's policy.

| Layer / purpose | Zone | Example member networks |
| --- | --- | --- |
| Edge | built-in `DMZ` | separate `external_edge`, `client` and `delivery_edge` VLANs |
| Application | custom `Services` | `application`, application-only `access`, telemetry |
| Control: privileged guest services | custom `Control` | `identity`, `control_cluster`, `cryptography`; selected VM-administration split |
| Control: hardware and host transport | custom `Fabric` | host management, BMC/IPMI, Corosync and Ceph; guest-management split described in the network plan |
| Offline custody | none on the connected gateway | isolated ceremony/recovery fabric |

Use a separate `Lab` or other purpose-named zone when its policy differs.
Do not put untrusted labs into a service subnet merely to keep the zone count low.
Host-only cluster/storage fabrics can remain on controlled, non-routed switching.
Fabric is the local UniFi policy name, not the Proxmox SDN Fabrics feature.
The [network plan](../../../conventions/network-plan.md) supplies the short VNet
IDs, per-zone allocations and current deployment attachments. Prefer a separate
Clients zone when workstation policy differs from edge servers.

WAN stays External. Gateway covers the gateway's own traffic, not the Control
layer. VPN membership is not administrative privilege. Review default Internal,
VPN, and same-zone policies; they are not this repository's intended rules. [1]

Keep these as separate VLANs/subnets even when assigned to DMZ. Add explicit
DMZ-to-DMZ rules for named listeners and retain a deny fallback. Client membership
does not publish a WAN listener. Privileged jump hosts and bootstrap VMs target
Control; the [current mixed management attachment](../../../conventions/network-plan.md#separate-host-and-vm-administration)
needs explicit inputs to separate it from Fabric. A remote-access entry requires its own reviewed policy.

<a id="apply-the-policy"></a>

## Step 3: Apply the policy

In the Zone Matrix, select the source row and destination column. Narrow each
allow by endpoint and listener, then keep a deny fallback. Review reverse
traffic; Auto Allow Return Traffic can provide replies. [1]

Example: `apps-to-dns` selects `Services` to `Control`, the approved app
subnet, the DNS server addresses, and TCP/UDP `53`. It does not allow the
whole Services zone to every Control endpoint.

Use the [firewall contracts](../../../reference/capabilities/05-networking/01-firewall-policy.md#rule-contracts)
for other flows. Preserve necessary gateway DHCP/DNS while restricting its
admin interfaces. [1] Apply equivalent intent to IPv6 and review NAT/VPN paths.

<a id="verify"></a>

## Step 4: Verify and return

Run the [policy tests](../../../reference/capabilities/05-networking/01-firewall-policy.md#rollout-and-validation),
including same-zone pairs and admin-denial checks. Gateway rules do not replace
local switch/client isolation. [2] Confirm rules and counters, then export the
reviewed configuration into project-owned documentation.

Renaming old tier-prefixed zones does not itself preserve policy. Review their
member networks and scoped rules before combining anything; retain separate
zones whenever access requirements differ.

Continue with [Proxmox host setup](../proxmox/README.md#first-deployment-order), then storage and
the firewall acceptance checks in Foundation. The policy above is already applied; do not create
the same rules again on the firewall page. Revisit these rules when a later capability
adds a listener; stage membership does not automatically open network access.

## References

Sources checked 2026-10-16.

1. [Ubiquiti: Zone-Based Firewalls in UniFi](https://help.ui.com/hc/en-us/articles/115003173168-Zone-Based-Firewalls-in-UniFi)
2. [Ubiquiti: Implementing Network and Client Isolation](https://help.ui.com/hc/en-us/articles/18965560820247-Implementing-Network-and-Client-Isolation-in-UniFi)
3. [Ubiquiti: Device adoption](https://help.ui.com/hc/en-us/articles/360012622613-UniFi-Device-Adoption)
4. [Ubiquiti: Switch port VLAN assignment](https://help.ui.com/hc/en-us/articles/26136855808919-Switch-Port-VLAN-Assignment-Trunk-Access-Ports)
