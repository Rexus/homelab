# Tier ownership

Tiers divide repositories by **potential impact**, not network location.
Lower-numbered tiers can affect more of the environment. Network names and
VLANs remain purpose-based; they do not need tier prefixes.

<a id="figure-tier-ownership"></a>

## Owners and impact


<a id="reference-owners-and-impact"></a>

```mermaid
%%{init: {"theme":"base","themeVariables":{"lineColor":"#627581","fontFamily":"Arial, sans-serif","fontSize":"14px","edgeLabelBackground":"#f8fafc"},"fontFamily":"Arial, sans-serif"}}%%
block-beta
  columns 1
  T2["Tier 2 / edge and workloads<br/>Owns workload resources and state"]
  T1["Tier 1 / shared platform<br/>Owns platform resources and state"]
  T0["Tier 0 / infrastructure and trust<br/>Owns protected resources and state"]
  Shared["Shared execution code<br/>No tier inventory or state ownership"]
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T2 tier2
  class T1 tier1
  class T0 tier0
  class Shared actor
```

*Figure 1 - Tiers own their resources and state; shared automation supports each tier without taking ownership.*

[![Tier repositories and shared execution code](../../../../architecture/generated/change-management/HomelabTierOwnership.svg)](../../../../architecture/generated/change-management/HomelabTierOwnership.svg)

**Figure.** Tier 2 owns workload resources and state, Tier 1 owns platform resources and state, and Tier 0 owns protected resources and state. Shared execution code supports the tiers while each tier retains its inventory and state.
In SkyView, open [HomelabTierOwnership.sysml](../../../../architecture/model/cloud-service-management/change-management/HomelabTierOwnership.sysml)
and select **Organization | Tier repository ownership**.

<details>
<summary>SkyView design view</summary>

[![Homelab tier ownership and shared dependencies](../../../../architecture/generated/HomelabSystemOverall.svg)](../../../../architecture/generated/HomelabSystemOverall.svg)

*Lab, Services and Control run workloads under separate tier authorities. Tier 0 retains
control of the Shared platform shown below them in Cloud infrastructure.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — private cloud architecture**.

</details>


Review tier responsibilities in [System Overall](../../../../architecture/generated/HomelabSystemOverall.svg)
and VM request authority in [Delegated provisioning](../../../../architecture/generated/platform/DelegatedProvisioning.svg).
The [native state-custody and guest-baseline requirements](../../../../architecture/model/HomelabSystemSpecification.sysml)
govern the writer and the protected settings.

## Table of contents

- [Tier meanings](#tier-meanings)
- [Repository role](#repository-role)
- [Dependency rule](#dependency-rule)
- [Placement and execution](#placement-and-execution)

<a id="purpose"></a>

## Tier meanings

See [Figure 1](#figure-tier-ownership) for the participants and boundaries.

Placement shows ownership and impact; it does not grant network access.

| Tier | Responsibility | Examples |
| --- | --- | --- |
| Tier 0 | Infrastructure and trust | Proxmox, physical networks/storage, all template publication, identity authority, PKI, privileged automation |
| Tier 1 | Shared platform services | Source control, registries, authoritative mirrors, general runners, platform telemetry |
| Tier 2 | Edge, clients and workloads | Public edge load balancers, ordinary outbound caches, clients, applications, development environments, labs |

Classify the instance by its authority, not its product. A runner with
hypervisor credentials belongs to Tier 0. A workload-local secret service is
not automatically Tier 0. Reassess ownership when privileges change.

## Repository role

| Repository | Owns |
| --- | --- |
| Each tier | Its Terraform resources, deployment inputs, Ansible inventory, service configuration, and separate state roots |
| Shared | Reusable scripts, baseline roles, sizes, approved image and platform references; never inventory, Terraform resources, or state |
| Architecture | Project conventions, design, service records, recovery procedures, and upstream auto-docs |

Terraform and Ansible use the same host inputs within each tier. Tier 0 alone
maintains template recipes and approves the shared consumer catalog.
The [code map](../../../development/code-layout.md) explains file
placement; the [generator contract](../../../development/generated-repositories.md)
explains repository creation and refresh.

## Dependency rule

- Tier 0 must recover without Tier 1 or Tier 2 services.
- Tier 1 must recover without Tier 2 services, including public ingress and caches.
- A service must not be the only source of its own recovery inputs.

Retain protected code, artifacts, inventory, state, credentials, and backups
outside the recovery target. Source control, registries, identity, and inventory
applications can support normal operation without becoming the only recovery
path. Consuming a service does not grant authority to administer it.

<a id="tier-and-zone-placement"></a>
<a id="tier-0-shape"></a>
<a id="day-2-control-services"></a>
<a id="tier-1-and-tier-2-direction"></a>
<a id="mapping-from-current-repo"></a>
<a id="design-guardrails"></a>

## Placement and execution

Public edge load balancers belong to Tier 2 / Edge. Ordinary outbound caches
and clients also belong to Tier 2, without infrastructure credentials. Tier 1
Internet-facing build runners and authoritative mirrors use separate DMZ subnets;
sharing a zone never transfers ownership or grants peer access.

Bootstrap VMs, infrastructure runners and the Control jump belong to Tier 0 on
protected Control networks. Services owns its own Tier 1 jump. Each relay admits
only the [approved ordinary client and destination](../09-identity/02-passwordless-access.md)
for that tier. Privilege is decided on the destination. A remote access boundary
requires an isolated entry service and a separate target-tier access contract.
Keep Tier 0 service and recovery credentials off ordinary edge hosts.
Internal control/API load balancers follow their target authority and remain
independent of the Tier 2 public edge.

Connected Tier 0 systems use protected Control networks. Offline root keys and
custody remain physically separate; a VLAN or firewall deny is not an air gap.
See the [network map](../05-networking/README.md) and [control platform design](../03-reference-platform.md).

Workload definitions remain tier-local even when Tier 0 executes provisioning.
The protected execution path must control credentials, accepted code, approval,
and state access. Ordinary Tier 1/2 jobs cannot gain Tier 0 authority by reaching
a runner or API. The [request contract](../04-hosting/02-provisioning.md#delegated-provisioning)
defines the intended self-service boundary; no such controller is shipped yet.

Follow the [deployment stages](../../../deployment/README.md) for bootstrap,
service integration, and handover. Stages describe readiness, not another tier.
