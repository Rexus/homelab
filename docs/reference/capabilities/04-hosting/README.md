# Hosting and orchestration

Hosting supplies the capacity and isolation needed to execute services. Orchestration
places and maintains those services within authorized resources. The capability applies
to a homelab, private cloud or externally managed runtime; its purpose does not depend
on a particular hypervisor, operating system or scheduler.

A service consumes execution, network attachments and persistent datasets. Its owner
controls the service within that allocation; a separate infrastructure authority
controls the hosts and privileged lifecycle operations.

The [Shared Platform providers](../../../../architecture/generated/platform/SharedPlatformProviders.svg)
show these roles. Open the [Platform solution](../../../deployment/foundation/proxmox/README.md#figure-platform-solution)
to see which resources Tier 0 prepares for guests on the four Proxmox hosts.
[Three-host placement](../../../../architecture/generated/HomelabThreeHostPlacement.svg)
shows the smaller HA example and its Kubernetes voters. The diagram below adds orchestration context.


<a id="reference-hosting-and-orchestration"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":20,"padding":10,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Services["Hosted<br/>services"]
  Runtime["VM / container<br/>runtime"]
  subgraph Contracts["Consumed contracts"]
    direction TB
    Hosts["Execution<br/>capacity"]
    Network["Network<br/>attachments"]
    Storage[("Persistent<br/>datasets")]
    Hosts ~~~ Network ~~~ Storage
  end
  Services -->|Execution| Runtime
  Runtime -. Contracts .-> Contracts
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  class Contracts group
  class Services,Runtime services
  class Hosts,Network control
  class Storage data
```

*Figure: Hosted services consume VM or container execution. The runtime supplies isolation,
placement and lifecycle; its dashed boundary link groups hosting from execution capacity,
reachability from network attachments and persistence from datasets. The dependency group
implies neither common ownership nor a network route.*

<details>
<summary>SkyView design view</summary>

[![Shared platform execution, storage and network providers](../../../../architecture/generated/platform/SharedPlatformProviders.svg)](../../../../architecture/generated/platform/SharedPlatformProviders.svg)

*Figure: The platform provides hosting, storage and networking across tier ownership.*
In SkyView, open [PlatformLogicalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
and select **Shared Platform | Guest providers and physical equipment**.

</details>


Read the figure from service to dependencies: replacing a runtime must preserve its
authorized reachability and data access. Consuming a runtime grants neither host
administration nor ownership of the underlying storage.

<a id="compute-and-cluster-platform"></a>

## Table of contents

- [Shared platform use cases](#shared-platform-use-cases)
- [Components and interfaces](#components-and-interfaces)
- [Supplied and consumed interfaces](#supplied-and-consumed-interfaces)
- [Design choices](#design-choices)
- [Design constraints](#design-constraints)
- [Protected capacity lifecycle](#protected-capacity-lifecycle)
- [Realization](#realization)

## Shared platform use cases

[![Provision a guest, maintain a protected group and restore capacity after host loss](../../../../architecture/generated/platform/PlatformUseCaseCoverage.svg)](../../../../architecture/generated/platform/PlatformUseCaseCoverage.svg)

**Service owner and operator.** The owner requests a guest and identifies all VMs that
provide a protected function. Tier 0 checks placement when membership changes. After a host
loss, the owner checks the surviving service while the operator restores protection.
In SkyView, open [PlatformUseCases.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformUseCases.sysml)
and select **Shared Platform | Use cases**.

The same provisioning behavior serves standalone guests and members of protected groups.
Tier 0 enforces separation within each group. See how
[three independent VM pairs share three hosts](05-availability.md#balance-independent-vm-pairs).
For [planned maintenance with HA](05-availability.md#planned-host-maintenance), start with
at least four eligible hosts so three remain while one is offline.
After a failure, record [service return and restored protection](../../../operations/06-resilience/recovery/README.md#plan-for-every-failure)
against their separate deadlines.

## Components and interfaces

| Component | Function and boundary |
| --- | --- |
| Execution capacity | Processor, memory and device resources on physical, virtual or managed hosts |
| Runtime isolation | Separation of service processes, guests or tenants under an explicit security contract |
| Placement and scheduling | Allocate resources, enforce eligibility/affinity and account for surviving capacity |
| Orchestration and lifecycle | Maintain accepted runtime definitions and coordinate replacement, update and retirement |
| Runtime artifacts | Identify approved images and retain the inputs needed to reproduce the selected runtime |
| Infrastructure control | Authorize privileged lifecycle operations separately from ordinary service use |

A scheduler's placement decision does not establish independent failure domains.
Rescheduling, host restart, service replication and application recovery are distinct
mechanisms. Each realization records which mechanisms it supplies and what they depend on.

In the supplied realization, Proxmox creates the VM boundary and Kubernetes schedules
services within selected node VMs. Start with the [runtime view](01-runtime.md) and
[vertical/horizontal scaling and host capacity](01-runtime.md#scaling-and-host-capacity), then
[infrastructure control](02-provisioning.md#bootstrap-execution) for who can change those
resources. [Kubernetes](03-kubernetes.md) explains cluster boundaries; [lab isolation](04-lab-environments.md)
explains when a project needs a separate cluster.

[Availability, failover and scaling](05-availability.md) compares migration, VM restart and
application failover with before/during/after figures. Use it to choose the protection and
surviving capacity required by a service.

## Supplied and consumed interfaces

| Direction | Interface | Connected capability | Contract |
| --- | --- | --- | --- |
| Provides | Service execution | Identity, cryptography, software, operations and applications | Named owner, isolated resources, capacity and lifecycle |
| Provides | Placement/lifecycle control | Authorized resource definitions | Scoped acceptance, credentials and exclusive ownership of control state |
| Provides | Runtime image references | Guest and workload lifecycle | Known artifact identity and retained build/publication inputs |
| Consumes | Network attachments | [Networking](../05-networking/README.md) | Approved reachability and enforcement; runtime placement grants no network access |
| Consumes | Persistent datasets | [Data and storage](../06-data/README.md) | Explicit interface, attachment semantics, data owner and service-level access |
| Consumes | Administrative identity/trust | [Identity](../09-identity/README.md), [cryptography](../08-cryptography/README.md) | Authenticated scoped access plus independent recovery authority |
| Exchanges | Inventory, health and audit records | [Operations](../11-operations/README.md) | Resource identity and evidence usable when hosted management is unavailable |

[Infrastructure control](02-provisioning.md) defines the protected execution boundary.
Resource definitions, inventory and lifecycle state remain with their owning tier;
shared execution code does not become another owner. Hosting consumes persistent
storage rather than defining one backup policy for every hosted service.

## Design choices

Runtime alternatives can be combined; they are not a mandatory upgrade ladder.

| Realization | Execution boundary | Design obligation |
| --- | --- | --- |
| Bare metal | Service or operating system on an assigned physical host | Explicit device ownership, isolation, replacement and independent control access |
| Virtual machines | Guest operating systems on authorized hypervisor capacity | Guest/host authority separation, images, eligible placement and accessible disks |
| Containers | Processes scheduled on selected hosts or a cluster | Runtime isolation policy, resource limits, service lifecycle and persistent-data attachments |
| Managed runtime | Provider-operated execution or orchestration behind a service API | Explicit provider/consumer responsibilities, credentials, dependencies and recovery/export contract |

A container image alone is not a supported service deployment. A managed API does
not remove the consumer's responsibility for application configuration, authorization
or data. These are architectural alternatives, not a claim that every option has
an installer in this repository.

| Independent choice | Contract that remains stable |
| --- | --- |
| One host or clustered capacity | Defined failure tolerance, placement eligibility and recovery access |
| Mutable or image-based operating systems | Approved versions and a deliberate update/replacement lifecycle |
| Dedicated service or shared orchestrator | Explicit service authority, resource and data boundaries |
| Network/storage attachment mechanism | The same agreed reachability, dataset access and persistence requirements |

The [selection guidance](../02-organization/README.md#selected-design) records selected combinations and consequences.
Physical uplinks, storage fabrics and host configuration belong to their selected
realization rather than the definition of this capability.

<a id="maturity"></a>

## Design constraints

| Concern | Required property |
| --- | --- |
| Isolation | Host/runtime administration is separate from service consumption; labels alone do not prove isolation |
| Availability | Declared host, scheduler, network and storage failure domains; replica count alone is not HA |
| Mobility | Replacement or relocation preserves the service's network, dataset and ownership contracts |
| Lifecycle | Accepted images, definitions and privileged control state are retained independently of hosted delivery |
| Recovery | Recovery authority and inputs survive loss of the runtime and hosted management services |
| Data | Application datasets and infrastructure/cluster state are identified separately; persistence and backup are explicit contracts |

[![Platform obligations for independent clones, guest handoff and protected VM groups](../../../../architecture/generated/platform/PlatformObligations.svg)](../../../../architecture/generated/platform/PlatformObligations.svg)

**What needs checking?** Each guest must be able to boot independently of its template.
Tier 0 checks the resulting guest against the approved request before releasing it for
configuration. Protection adds a check on the complete group and its physical placement.
In SkyView, open [PlatformRequirements.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
and select **Shared Platform | Obligations**.

Follow the [guest acceptance decision](02-provisioning.md#guest-provisioning-and-acceptance)
and the [protected group checks](../../../engineering/implementation-binding.md#platform-vm-protection)
to see which observations each decision needs.

## Protected capacity lifecycle

[![Evidence needed to qualify a protected group, assess a loss and restore protection](../../../../architecture/generated/platform/PlatformProtectedCapacity.svg)](../../../../architecture/generated/platform/PlatformProtectedCapacity.svg)

**What protects the service?** The owner identifies every VM that provides the function.
Tier 0 checks the complete group before a change and confirms actual membership, supervision
and separation across physical hosts afterwards. Follow each dependency to the evidence
needed for that decision.
In SkyView, open [PlatformFunctionalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml)
and select **Shared Platform | Protected capacity lifecycle**.

A protected pair can lose one VM and still serve if the surviving member meets the
service criteria. It has no further VM loss margin. A standalone guest has no peer to
take over. Assess
[what protection remains](../../../operations/06-resilience/README.md#remaining-protection)
for each affected service. After repair, recheck the selected capacity and the owner's
service criteria before restoring the original protection claim.

## Realization

In the selected [product architecture](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml),
Proxmox hosts supply VM execution. [Kubernetes](03-kubernetes.md) supplies orchestration
on the selected node VMs. Talos is the supplied Kubernetes node OS. Other choices require
their own validated integration. See [implementation support](../../implementation-support.md).

Tier 0 owns host control and VM template publication; each consuming tier retains
its definitions, inventory and state.
The approved image catalog supplies guest-image references. Protected workstations
or runners apply authorized operations and access the owning tier's state and recovery
records. A template is an input, not a configured cluster or application.

The [VMID convention](../../../conventions/vmid-convention.md) is a reference allocation,
independent of network policy.

Selected implementation details live in the [reference platform](../03-reference-platform.md),
[host/image prerequisites](../../../deployment/foundation/README.md) and
[cluster deployment guide](../../../deployment/stage-04-kubernetes/README.md).
The [HA realization](../../../deployment/foundation/proxmox/step-1b-cluster-ha.md) distinguishes
failure recovery, placement rules and rebalancing; guest restart is not uninterrupted
application service or recovery from lost data.

[Hosting tasks](../../../operations/01-hosting/README.md) covers normal operation.
[Data and storage](../06-data/README.md) owns persistence interfaces;
[Operations](../11-operations/README.md) owns backup/recovery policy and evidence.
The [platform overview](../README.md#foundational-capabilities) and
[interaction examples](../README.md#how-the-platform-works-together) place hosting in the wider system.
