# Network plan and deployment mapping

Reference allocations connect firewall zones, Proxmox SDN VNet IDs and the
supplied deployment inputs. They are editable examples, not detected infrastructure
or an installer. Record selected values in the generated architecture repository's
`platform-standards.md`; individual guest IPs remain in tier-local inventory.

## Contents

- [Read the mapping](#read-the-mapping)
- [VLAN ID ranges](#vlan-id-ranges)
- [Zone overview](#zone-overview)
- [Network allocations](#network-allocations)
- [Deployment mapping](#deployment-mapping)
- [Segmentation](#segmentation)
- [Separate host and VM administration](#separate-host-and-vm-administration)
- [References](#references)

## Read the mapping

- **Layer:** architectural protection position, from Edge through Application / Services to Control.
- **Firewall zone:** networks with compatible traffic policy. A layer can contain several zones.
- **SDN VNet ID:** the Proxmox **Name** field, 2–8 alphanumeric characters starting with a letter;
  hyphens and underscores are not allowed. This project's convention is lowercase.
- **Network label / Alias:** the readable name, separate from the restricted SDN identifier.
- **Logical key:** the Terraform network selection, such as `identity`; it need not match the VNet ID.
- **Tier:** owning repository and impact. It does not name a zone or allocate a VLAN.

Matching UniFi and Proxmox zone labels aid navigation; their configuration and
permissions remain independent. Host-only networks need no guest SDN zone.
UniFi's built-in External and Gateway zones retain their platform meanings. [1][2]

## VLAN ID ranges

These reference ranges are allocations, not security labels or tier numbers. Keep one
site plan and avoid duplicate IDs on shared trunks; local requirements can select other ranges.

| Range | Reference use |
| --- | --- |
| `2-99` | management, access, identity, clustering, storage transport |
| `100-199` | internal services, applications, observability, archive |
| `200-299` | cryptography, ceremony, specialist telemetry |
| `300-399` | edge-facing networks |
| `400+` | projects, labs, local extensions |

## Zone overview

| Zone — UniFi / Proxmox SDN | Included networks — VNet IDs |
| --- | --- |
| [DMZ](#dmz-zone) / `dmz` | `edge`, `build`; ordinary clients on a separate subnet in the baseline |
| [Services](#services-zone) / `services` | `access`, `app`, `obs`, `lab` |
| [Control](#control-zone) / `control` | `ident`, `control`, `admin`, `crypto` and separate backup/archive endpoints |
| [Fabric](#fabric-zone) / none required | Host management, BMC/IPMI, Corosync and Ceph networks; host underlay |

DMZ occupies the **Edge layer**, Services the **Application / Services layer**.
Control and Fabric belong to the foundational **Control layer**, with different
memberships and policy. Control groups privileged VM services. Fabric groups
hardware management and host transport; its name does not enable Proxmox **SDN > Fabrics**.

The baseline retains separate client, edge-server and build VLANs. Prefer a
separate **Clients** zone when workstation policy differs from public servers,
and a separate **Lab** zone for untrusted experiments. Move the selected network
to that zone; do not add another tier-derived zone or assign one network twice.
Same-zone rules still require explicit review. [1]

[![Reference purposes grouped under DMZ, Services, Control and Fabric protection zones](../../architecture/generated/platform/networking/PlatformReferenceNetworkPlan.svg)](../../architecture/generated/platform/networking/PlatformReferenceNetworkPlan.svg)

*Each protection zone owns its purpose networks. DMZ separates External edge,
Delivery edge and ordinary clients. Services and Control retain their individual application and
privileged networks. Fabric separates host management from quorum and storage transport.*
In SkyView, open [PlatformNetworkArchitecture.sysml](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml)
and select **Shared Platform | Reference networks by protection zone**.

Follow a network in either direction. For example, External edge belongs to Edge / DMZ.
The [gateway policy zone](../../architecture/model/cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml)
references that scope. In the [selected SDN design](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
the Edge / DMZ SDN zone owns the `edge` VNet that presents External edge. The
[cache VM](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
owns its NIC and connects it to that shared network through the VNet.
Check the selected attachment, resolved subnet and gateway, then review admitted traffic separately.

## Network allocations

Use the **SDN VNet ID** as the guest's `bridge`. Each VNet owns its VLAN tag on the
manually prepared `vmbr0` fabric. Leave the guest tag unset. The separate `vmbr1`
storage bridge stays outside guest SDN. `—` means no guest VNet is required.
Aliases are suggested labels.

### DMZ zone

| VLAN ID | SDN VNet ID (2–8 chars) | Network label / Alias | Subnet | Gateway | Comments |
| --- | --- | --- | --- | --- | --- |
| `320` | `edge` | External edge | `10.30.30.0/24` | `10.30.30.1` | `external_edge`: public entry points and ordinary outbound proxy/cache. |
| `321` | `build` | Delivery edge | `10.30.31.0/24` | `10.30.31.1` | `delivery_edge`: external runners; authoritative mirror installation is a separate selection. |
| Site-defined | `—` | Ordinary clients | Site-defined | Site-defined | Separate workstation/WiFi subnet; use Clients zone when policy differs. |

### Services zone

| VLAN ID | SDN VNet ID (2–8 chars) | Network label / Alias | Subnet | Gateway | Comments |
| --- | --- | --- | --- | --- | --- |
| `11` | `access` | Application access | `10.10.11.0/24` | `10.10.11.1` | Optional front-end network; not the current identity-provider node attachment. |
| `120` | `app` | Application services | `10.20.20.0/24` | `10.20.20.1` | Shared `application` reference; platform cluster and development data services. |
| `130` | `obs` | Observability backends | `10.20.30.0/24` | `10.20.30.1` | Optional VM alternative; normal observability runs in Kubernetes on `app`. |
| `420` | `lab` | Lab environments | `10.42.20.0/24` | `10.42.20.1` | Lab cluster; Linux labs need a tier-local `application` override. Use Lab zone for untrusted experiments. |

### Control zone

| VLAN ID | SDN VNet ID (2–8 chars) | Network label / Alias | Subnet | Gateway | Comments |
| --- | --- | --- | --- | --- | --- |
| `12` | `ident` | Directory authority | `10.10.12.0/24` | `10.10.12.1` | `identity`: directory primary/replica, DNS and Kerberos. |
| `13` | `control` | Control cluster | `10.10.13.0/24` | `10.10.13.1` | Cluster nodes hosting federation, secrets and control tools. |
| `14` | `admin` | VM administration | `10.10.14.0/24` | `10.10.14.1` | Tier 0 `management` attachment, bootstrap and template NICs. |
| `220` | `crypto` | Cryptographic services | `10.20.21.0/24` | `10.20.21.1` | `cryptography`: issuing CA, optional HSM gateways and standalone secrets variant. |
| `140` | `—` | Backup and archive | `10.20.40.0/24` | `10.20.40.1` | Existing storage endpoints, not the Ceph transport fabric; separate Storage zone if policy differs. |

### Fabric zone

| VLAN ID | SDN VNet ID (2–8 chars) | Network label / Alias | Subnet | Gateway | Comments |
| --- | --- | --- | --- | --- | --- |
| `10` | `—` | Host management | `10.10.10.0/24` | `10.10.10.1` | Proxmox host UI, SSH and API underlay. |
| Site-defined | `—` | Out-of-band management | Site-defined | Site-defined or none | IPMI/BMC/controllers; only the approved administrative path. |
| `20` | `—` | Cluster quorum | Site-defined | None | Corosync 1 on the fabric bond. |
| `21` | `—` | Storage clients | Site-defined | None | Ceph client transport; “public” in Ceph does not mean Internet-facing. |
| `22` | `—` | Storage replication | Site-defined | None | Ceph replication transport; outside guest SDN. |
| `23` | `—` | Cluster quorum 2 | Site-defined | None | Corosync 2 on the storage bond. |

The switched cluster requires both Corosync networks on every member. Assign
non-overlapping subnets to VLANs 20 and 23 and keep both links at MTU 1500. Separate
bonds let either link carry quorum traffic after the other bond fails.
Only host management sets the Proxmox host's IPv4 default gateway. Corosync
and Ceph use their directly attached networks in the
[switched design](../deployment/foundation/proxmox/network.md#host-side-vlans).
The BMC has its own network settings. Restrict host and BMC management to
approved administrative paths.

The [gateway](../deployment/foundation/network/unifi.md) serves DNS and any
enabled DHCP scopes on the selected client networks. Each guest network keeps
its own gateway. See [guest DNS and DHCP](../deployment/foundation/proxmox/step-1c-sdn.md#dns-with-an-existing-gateway).

Membership is enforced by host interfaces, trunks and switching. A UniFi firewall
zone applies only to traffic traversing its enforcement point; it does not inspect
host-local or non-routed switch traffic. Do not add gateway addresses merely to
populate the zone matrix. See [host networking](../deployment/foundation/proxmox/network.md). [3]

Offline custody remains a separate disconnected fabric: reference VLAN `221`,
subnet `10.20.22.0/24`, no connected gateway or guest VNet in this reference.
An optional `telemetry_gateway` network uses VLAN `230` only when its separately
selected intake policy needs it; no default attachment or subnet is supplied.

## Deployment mapping

[![Tier 2 cache and Tier 1 runner use separate DMZ networks, and all three clusters attach to distinct purpose networks](../../architecture/generated/platform/networking/PlatformReferenceNetworkAttachments.svg)](../../architecture/generated/platform/networking/PlatformReferenceNetworkAttachments.svg)

*Figure: Tier 2's selected proxy pair uses External edge. Tier 1's optional VM runner uses Delivery
edge in the same protection zone. Lab and Services KaaS nodes use separate networks in Services.
Control KaaS nodes use the Control cluster network. These reference attachments identify resource dependencies. The
[admission contract](../reference/capabilities/05-networking/01-firewall-policy.md) governs traffic.*
In SkyView, open [PlatformNetworkArchitecture.sysml](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml)
and select **Shared Platform | Selected network attachments across tiers**.

The following rows map **starter inputs** to prepared VNets. VLAN numbers belong
to the VNets. Addressing uses explicit subnets and gateways by default. The [network input contract](../reference/network-inputs.md) defines overrides
and [SDN lookup](../reference/network-inputs.md#sdn-subnet-lookup).

| Deployment / example units | Owning repository and source inputs | Current attachment | Capability guide |
| --- | --- | --- | --- |
| Bootstrap `boot-1` and template NICs | Tier 0 [manual clone](../deployment/foundation/bootstrap/README.md), [catalog](../../tier-0/templates/proxmox.yml.example) | `admin`, VLAN 14 | [Bootstrap](../deployment/foundation/bootstrap/README.md) |
| API gateways and VIP | Tier 0 [gateway inputs](../../tier-0/ansible/group_vars/cluster_endpoint.yml.example) | `management` → `admin`, VLAN 14 | [API endpoint](../deployment/stage-04-kubernetes/procedures/api-endpoint.md) |
| Protected logging: `log-1` | Tier 0 [syslog](../../tier-0/terraform/deployments/syslog/terraform.tfvars.example) | `management` → `admin`, VLAN 14 | [Stage 3](../deployment/stage-03-logging/README.md) |
| Infrastructure CI: `iac-1` | Tier 0 [runner](../../tier-0/terraform/deployments/infrastructure-runner/terraform.tfvars.example) | `management` → `admin`, VLAN 14 | [Stage 9](../deployment/stage-09-development/README.md) |
| Issuer: `ca-1` | Tier 0 [foundation](../../tier-0/terraform/deployments/foundation/terraform.tfvars.example) | `cryptography` → `crypto`, VLAN 220 | [Stage 2](../deployment/stage-02-trust/README.md) |
| Directory: `idm-1`, `idm-2` | Tier 0 [foundation](../../tier-0/terraform/deployments/foundation/terraform.tfvars.example) | `identity` → `ident`, VLAN 12 | [Stage 5](../deployment/stage-05-identity/README.md) |
| Control cluster; Keycloak, cluster Vault and control tools | Tier 0 [cluster](../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example) | Nodes → `control`, VLAN 13; no separate `access` node attachment | [Stage 4](../deployment/stage-04-kubernetes/README.md), [Stage 6](../deployment/stage-06-secrets/README.md) |
| HSM gateways; standalone Vault alternative | Tier 0 [HSM](../../tier-0/terraform/deployments/hsm/terraform.tfvars.example), [Vault](../../tier-0/terraform/deployments/vault/terraform.tfvars.example) | `cryptography` → `crypto`, VLAN 220 | [Trust](../deployment/stage-02-trust/README.md), [Secrets](../deployment/stage-06-secrets/README.md) |
| Platform cluster; delivery, observability, GitLab and build pods | Tier 1 [cluster](../../tier-1/terraform/deployments/kubernetes/terraform.tfvars.example) | Nodes → `app`, VLAN 120; pods are not automatically DMZ VLAN members | [Stage 7](../deployment/stage-07-delivery/README.md), [Stage 8](../deployment/stage-08-observability/README.md), [Stage 9](../deployment/stage-09-development/README.md) |
| Development data: database, cache and repository storage | Tier 1 [development data](../../tier-1/terraform/deployments/development-data/terraform.tfvars.example) | `application` → `app`, VLAN 120 | [Stage 9](../deployment/stage-09-development/README.md) |
| Optional external VM runner: `runner-1` | Tier 1 [Podman runner](../../tier-1/terraform/deployments/podman-runner/terraform.tfvars.example) | `delivery_edge` → `build`, VLAN 321 | [Development platform](../deployment/stage-09-development/README.md) |
| Optional VM observability: `otel-*`, `metric-*`, `search-*` | Tier 1 [VM alternative](../../tier-1/terraform/deployments/observability/terraform.tfvars.example) | `observability` → `obs`, VLAN 130; OS baseline, not product installers | [VM option](../deployment/stage-08-observability/step-1b-dedicated-vms.md) |
| Ordinary proxy/cache: `cache-1`, `cache-2` | Tier 2 [cache](../../tier-2/terraform/deployments/cache/terraform.tfvars.example) | `external_edge` → `edge`, VLAN 320 | [Stage 1](../deployment/stage-01-software-intake/README.md) |
| Edge load balancers: `lb-*` | Tier 2 [edge](../../tier-2/terraform/deployments/edge/terraform.tfvars.example) | `external_edge` → `edge`, VLAN 320 | [Edge publication](../deployment/stage-07-delivery/README.md) |
| Lab cluster | Tier 2 [cluster](../../tier-2/terraform/deployments/kubernetes/terraform.tfvars.example) | Nodes → `lab`, VLAN 420 | [Stage 10](../deployment/stage-10-lab-environments/README.md) |
| Linux lab: `lab-1`, `util-1` | Tier 2 [lab](../../tier-2/terraform/deployments/lab/terraform.tfvars.example) | `application` inherits shared `app`, VLAN 120 until the lab override is selected | [Lab attachment override](../reference/network-inputs.md#guest-attachment) |

## Segmentation

Different ownership does not necessarily require another zone; different access
policy does require an explicit boundary. Keep the following distinctions visible:

- `edge` and `build` remain separate VLANs even in DMZ; public listeners and
  external build jobs receive different endpoint rules.
- `ident`, `control`, `admin` and `crypto` remain separate VLANs in Control. Consumption
  of OIDC or certificate APIs does not grant directory, cluster or HSM administration.
- The protected log receiver stays under Tier 0 ownership. Observability reads
  approved projections; membership in Services supplies no archive deletion authority.
- Untrusted Linux labs require the `application` override before use; a new VM
  named `lab-1` does not itself create VLAN 420 or isolate it from platform services.
- Same-VLAN peer restrictions need local/VNet or switch enforcement; gateway
  inter-zone rules alone do not cover that traffic. [3]

Use the [firewall contracts](../reference/capabilities/05-networking/01-firewall-policy.md) for
permitted listeners and denials, the [UniFi guide](../deployment/foundation/network/unifi.md)
for gateway policy, and the [SDN guide](../deployment/foundation/proxmox/step-1c-sdn.md)
for VNet/subnet preparation. These are manual network prerequisites.

## Separate host and VM administration

For a new installation, prepare `control/admin` on VLAN 14 before the first template.
Tier 0's `network_zones.management` selects this VNet for administrative guests.
Keep Proxmox UI, API and SSH endpoints on the Fabric underlay, VLAN 10.
Authorize only the necessary paths from approved administrators and execution hosts.
Keep BMC, quorum and storage transport on their respective networks.

For existing installations, preserve working inputs until a reviewed cutover.
Record current NICs, addresses and a rollback path with independent console access.
Review affected guest and template plans, inventory, VIPs, DNS, access rules, log
destinations and client settings together. Verify the new paths and expected denials
before retiring old ones. Updating examples or creating a VNet leaves existing NICs unchanged.

## References

1. [UniFi firewall zones, membership and same-zone policies](https://help.ui.com/hc/en-us/articles/115003173168-Zone-Based-Firewalls-in-UniFi).
2. [Proxmox SDN zones, VNet IDs and VLAN attachments](https://raw.githubusercontent.com/proxmox/pve-docs/master/pvesdn.adoc).
3. [UniFi gateway, switch and client isolation boundaries](https://help.ui.com/hc/en-us/articles/18965560820247-Implementing-Network-and-Client-Isolation-in-UniFi).
