# Service runtimes and infrastructure

Services run either in dedicated guest operating systems or as workloads in a
Kubernetes cluster. In the supplied Proxmox realization, the cluster nodes are also
VMs: Kubernetes adds a service lifecycle inside the hosting foundation rather than
replacing it. Tier ownership remains separate from physical placement.

## Completed hosting model

[![Shared Platform guest providers and physical equipment](../../../../architecture/generated/platform/SharedPlatformProviders.svg)](../../../../architecture/generated/platform/SharedPlatformProviders.svg)

**Logical view.** The Tier 0 hosting, storage and network providers support separately owned guests.
The equipment row shows the reference server-to-network attachment. Follow the [provider model](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
and [System Overall](../../../../architecture/generated/HomelabSystemOverall.svg) to trace consumers
through their providers to the equipment.
In SkyView, open [PlatformLogicalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
and select **Shared Platform | Guest providers and physical equipment**.

The [Ceph deployment by host](../../../deployment/foundation/proxmox/README.md#ceph-deployment-by-host)
shows the selected four Proxmox hosts. The [three-host placement](../../../../architecture/generated/HomelabThreeHostPlacement.svg)
shows the smaller HA example and Kubernetes voter placement.

**Reference realization:** Proxmox supplies connected VM execution across the tiers. A service can run in a
dedicated VM or in a Kubernetes cluster whose nodes are VMs. The hosting layer
does not change the service's authority classification or transfer its resource
definitions and state to another tier.

![Guest ownership on a common hosting foundation](../../diagrams/hosting-runtime-placement.svg)

*Figure: Dedicated VMs and cluster-node VMs occupy the same hosting foundation. Kubernetes workloads
remain inside their node-VM runtime. Tier rows identify workload ownership; the hosts
to their right supply shared physical capacity under Tier 0 operation, not one pool per row.*

The VM boundary is the first hosting layer; the cluster inside node VMs is the
second. The [cluster roots](../../../../tier-0/terraform/deployments/kubernetes/main.tf)
and [VM resources](../../../../tier-0/terraform/deployments/kubernetes/machines.tf)
implement this nesting for the control-cluster reference. The other tier roots use
the same model; no shared Kubernetes control plane spans the rows.

The rows describe placement and ownership, not network connectivity or a shared
control plane. The [Kubernetes topology](03-kubernetes.md) selects three independent
tier clusters, each with its own API, inventory, state and credentials. Dedicated
VMs remain available alongside them. Host placement and failure-domain separation
remain explicit project decisions.

In the reference allocation, the directory pair and protected execution VM are
dedicated Tier 0 guests, while selected control services use the Tier 0 cluster.
Tier 1 cluster management is scoped to Tier 2 workload clusters and has no
authority over Tier 0. Offline root keys and their ceremony environment remain
outside this connected hosting model.

## Table of contents

- [Completed hosting model](#completed-hosting-model)
- [Runtime realizations](#runtime-realizations)
- [Boot integrity and key protection](#boot-integrity-and-key-protection)
- [Scaling and host capacity](#scaling-and-host-capacity)
- [Storage interfaces](#storage-interfaces)
- [Persistence and recovery](#persistence-and-recovery)
- [Failure domains](#failure-domains)
- [Related designs and procedures](#related-designs-and-procedures)
- [References](#references)

## Runtime realizations

Both realizations expose the service's agreed client interface. Their deployment,
storage and recovery mechanisms differ and require a recorded service design.

| Concern | Dedicated VM realization | Kubernetes realization |
| --- | --- | --- |
| Execution | Service processes in an owned guest OS | Workloads on the selected cluster's node VMs |
| Client interface | Published service endpoint with service authentication and authorization | Published service endpoint with service authentication and authorization |
| Administration | Guest and service access, separate from hypervisor authority | Cluster and workload access, separate from hypervisor authority |
| Persistent data | Explicit guest disks, external services or storage attachments | Explicit persistent volumes or external data services; node replacement must preserve required data |
| Lifecycle | Approved images plus the selected configuration/update model | Cluster lifecycle plus service reconciliation and data lifecycle |
| Recovery inputs | Guest definitions, configuration, service data and scoped credentials | Cluster definitions and state, service manifests, service data and scoped credentials |

The directory pair's dedicated-VM placement is part of the reference design.
A runtime alternative for another service does not imply migration of that pair
or of any existing service. Moving a service requires an explicit data and
lifecycle design, even when its client interface remains unchanged.

## Boot integrity and key protection

The VM boundary in the hosting figure is also a boot and recovery boundary. Permanent services
combine a signed boot chain, a unique machine key-protection identity, authenticated service
connections and restricted administration. These controls protect different parts of the system.

<a id="figure-runtime-service-trust"></a>

[![The PKI issuer supplies the leaf and chain that the service presents to the client](../../../../architecture/generated/service-access/HomelabRuntimeTrust.svg)](../../../../architecture/generated/service-access/HomelabRuntimeTrust.svg)

*Figure: The service installs the issued leaf and chain at its TLS endpoint. The client
checks the presented identity against the requested service name and accepted trust. The HSM
option protects the issuer key used during enrollment, and the offline root authorizes the issuer
through a separate ceremony.* [Native runtime trust model](../../../../architecture/model/security-and-privacy/service-access/HomelabRuntimeTrust.sysml).
In SkyView, open [HomelabRuntimeTrust.sysml](../../../../architecture/model/security-and-privacy/service-access/HomelabRuntimeTrust.sysml)
and select **Trust | Service certificates and client peer verification**.

The original layered figure below keeps the boot, storage and recovery controls in context.
The [boot integrity and recovery model](../../../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformBootIntegrity.sysml)
owns signed-boot admission, optional TPM-enrolled volume unlock and the planned restore checks.

<a id="figure-boot-integrity"></a>

![Boot integrity, authenticated services and protected key custody](../../diagrams/boot-integrity-key-protection.svg)

*Figure: Conceptual security layers. Read the boot checks and service dependencies left to right.
Each host and guest has its own boot chain. Service identity and authorization protect runtime use;
an enrolled TPM policy protects storage keys, while a selected HSM protects the issuer's signing key.
Offline root trust enters through a ceremony; the dashed link is not a network connection.*

Enrollment is a certificate-lifecycle operation, not a lookup on every client request.
[Editable figure and render record](../../diagrams/boot-protection-render.md).

[![Boot integrity, service trust, enrolled storage unlock and independent custody](../../../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg)](../../../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg)

*Figure: With signed boot selected, each host or guest admits only its own approved boot chain.
Dashed arrows point to prerequisites. A selected encrypted volume uses its machine's enrolled TPM
policy. The service presents its TLS peer evidence to the client. The OpenXPKI ceremony card shows
the same issuing authority receiving public signed objects via the authorized custodian.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Trust | Boot integrity, service trust and protected keys**.

The [Talos guest realization](../../../../architecture/generated/platform/kubernetes/ControlKaasTalosVmRealization.svg)
shows the VM's EFI state, system disk and vTPM. The [issuer placement](../../../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg)
shows how OpenXPKI uses the selected signing provider. The [offline custody view](../../../../architecture/generated/trust/OrcaOriginalStateCustody.svg)
shows where the ceremony's original state is retained.

Follow the recovery path for the affected layer. [Preserve boot identity and recover](../../../operations/01-hosting/guest-hardening.md#boot-recovery)
covers the boot chain and enrolled volume. The issuer guide covers [renewal](../../../operations/03-cryptography/certificate-authority.md#how-is-a-service-certificate-renewed)
and [revocation and CRL publication](../../../operations/03-cryptography/certificate-authority.md#how-is-a-certificate-revoked-and-its-crl-published).
The [issuer recovery acceptance checks](../../../operations/03-cryptography/issuer-recovery.md#accept-recovery)
cover the restored authority and a client trust check before service resumes.

These are complementary controls, not one automatic chain. Signed boot checks the selected boot
components; it does not validate every application or data file. Where the storage profile enrolls
a TPM boot policy, key release depends on satisfying that policy. Attaching the device alone does
not enroll a volume. The [operations guide](../../../operations/01-hosting/guest-hardening.md#control-decisions)
maps these roles to the selected implementation and its acceptance checks. [2][3]

| Control | Protects | Required companion |
| --- | --- | --- |
| Secure Boot | Admission of trusted signed boot components | Approved images, maintained signing/revocation trust and verification inside the running OS |
| TPM | Machine-bound key operations and measured-boot policy where explicitly enrolled | Unique per-machine state and independently usable recovery; attachment alone encrypts nothing |
| HSM | Application signing keys used by the issuer or another selected consumer | Per-consumer permissions, supported integration and separate wrapped-key recovery |
| PKI | Authenticated service names, channels and identities | Renewal/revocation, peer verification and least-privilege access |
| Independent recovery | Restoration after loss of a runtime, key provider or storage | Coherent data/configuration/boot state and recovery credentials outside that failure domain |

A virtual TPM shares the hypervisor's trust boundary; it does not replace separately controlled
physical key custody. A signed boot chain does not authorize service requests, and a service
certificate does not protect its operating-system image. Keep the layers simple and explicit.

The supplied realization selects vendor-signed UEFI Linux images and per-VM TPM 2.0 for new service
VMs. Talos has a signed installation route with TPM-bound system-volume encryption. Existing
guests retain their boot/key identity during routine reconciliation; an explicit maintenance or
replacement operation admits changes. The [commissioning guide](../../../operations/01-hosting/guest-hardening.md#control-decisions)
owns implementation, actual guest proof and recovery acceptance. Application-key custody remains
in the [cryptography design](../08-cryptography/README.md).

[![Infrastructure public CA trust chain and TLS peer evidence](../../../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg)](../../../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg)

*Figure: An approved offline public root and subordinate result anchors the selected infrastructure
issuer and published chain. The service presents its own leaf and the client verifies that peer.
Boot admission, guest key release and offline custody have separate evidence and failure boundaries.*
In SkyView, open [HomelabInfrastructureTrustChain.sysml](../../../../architecture/model/platform-services/trust/HomelabInfrastructureTrustChain.sysml)
and select **Trust | Infrastructure PKI chain evidence**.

## Scaling and host capacity

**Vertical scaling** gives an existing instance more CPU or RAM. **Horizontal scaling** adds instances
or hosts. Choose the layer that is constrained: larger node VMs, more workers and more application
replicas solve different capacity problems.

### How VM sizes fill a host

This illustrative allocation uses the repository's shared VM profiles. Each host has the **same
16 GiB guest-memory budget**, after separately budgeting host OS, hypervisor and storage overhead.
Read each row from allocated VMs on the left to unallocated capacity on the right.


<a id="reference-how-vm-sizes-fill-a-host"></a>

```mermaid
%%{init: {"theme":"base","themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
block-beta
  columns 8
  HostA["Physical host A / guest-memory budget"]:8
  L["large"]:4 RA["Unallocated reserve<br/>Recovery / growth"]:4
  HostB["Physical host B / guest-memory budget"]:8
  M1["medium"]:2 M2["medium"]:2 RB["Unallocated reserve<br/>Recovery / growth"]:4
  HostC["Physical host C / guest-memory budget"]:8
  M3["medium"]:2 S1["small"]:1 S2["small"]:1 RC["Unallocated reserve<br/>Recovery / growth"]:4
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  class HostA,HostB,HostC boundary
  class L,M1,M2,M3,S1,S2 services
```

*Figure: VM rectangle widths represent configured RAM: one large, two medium, or one medium plus
two small VMs occupy the same memory. Each host retains half its guest budget. These are illustrative packing
patterns in an example pool, not deployed inventory or measured utilization; the picture shows no
network routes, application replication or automatic capacity reservation.*

| VM profile in the figure | vCPUs | Configured RAM |
| --- | --- | --- |
| `small` | 2 | 2 GiB |
| `medium` | 2 | 4 GiB |
| `large` | 4 | 8 GiB |

The [Shared size catalog](../../../../shared/config/guest-sizes.json) owns the actual values, including
`tiny`, `xl` and memory-heavy `-mem` variants. Size names describe allocations, not service importance.
The selected service's minimums still apply; the cluster root rejects undersized node profiles.
CPU demand, disk capacity/IOPS and network throughput need their own budgets; equal RAM does not mean
equal processing capacity. The VM module uses fixed RAM with ballooning disabled.

### What changes at each layer

| Layer | Vertical: larger instance | Horizontal: more instances | Control in this project |
| --- | --- | --- | --- |
| VM or Kubernetes node VM | Change its `size`, or explicit `cores` / `memory` overrides | Add guest or worker definitions, matching inventory and address entries | Owning tier's Terraform inputs and original state |
| Kubernetes application | Adjust the supported CPU/memory requests and limits | Change supported replica counts and qualify routing/data behavior | Selected service's Helm values or manifests |
| Physical hosting | Expand an existing host's hardware | Commission additional eligible hosts and their network/storage access | Foundation host lifecycle; physical expansion is external work |

The [VM module](../../../../tier-0/terraform/modules/vm/main.tf) resolves profile values and per-field
overrides. The [cluster root](../../../../tier-0/terraform/deployments/kubernetes/main.tf) sizes its declared
node map separately. Kubernetes then schedules application requests within node allocatable capacity;
changing a VM size does not change pod requests or replica counts. [1]

Scaling is an explicit reviewed IaC change here. Retain existing resource keys, identities and state;
review restart/replacement requirements before resizing. Application replication must use its native
data/quorum lifecycle. No cluster autoscaler is supplied. Proxmox HA/rebalancing relocates or restarts
existing VMs; it adds neither instances nor physical capacity.

The [availability guide](05-availability.md#how-scaling-changes-the-failure-budget) connects these
changes to redundancy, failover and HA, with separate migration and host-loss illustrations.

### Keep room for failure as well as growth

Budget against the selected failure scenario, such as **N+1**: required workloads must still fit after
losing one host. In the picture, one host's RAM allocation fits into a survivor's reserve; actual
recovery also needs eligible placement, CPU, reachable storage, networking and application recovery.
Free RAM spread across several hosts cannot run a VM that fits on none of them. Growth consumes the
same reserve, so recheck the failure budget before allocating it. Terraform does not enforce this
physical-host capacity budget automatically.

Use [platform inputs](../../platform-inputs.md#find-supported-settings) to find sizing fields,
[worker operations](../../../operations/01-hosting/kubernetes-and-labs.md#add-capacity) to add cluster capacity,
and the [HA guide](../../../deployment/foundation/proxmox/step-1b-cluster-ha.md) to qualify surviving placement.

## Storage interfaces

Dedicated VMs use declared guest disks or external data services. Kubernetes
workloads use persistent volumes or external services, with attachment and reclaim
behavior chosen separately from pod scheduling. In both cases, replacing execution
must preserve the selected dataset's identity, access scope and consistency.

[Data and storage](../06-data/README.md#storage-interfaces) defines block, file and object
contracts. Its [reference realization](../06-data/README.md#reference-realization) distinguishes
live block volumes, NAS backup files and native object endpoints.

## Persistence and recovery

Persistent data can survive guest or pod replacement without being independently
recoverable after storage loss. Restoring a service requires its compatible data,
configuration, secrets and lifecycle records; infrastructure and cluster state
have their own recovery inputs alongside application data.

The [persistence contract](../06-data/README.md#persistence-and-recovery) owns dataset
responsibilities and the transferred data view. [Operations](../11-operations/04-backup-recovery.md)
owns independent copies, retention and recovery objectives; hosting consumes those contracts.

## Failure domains

An availability claim includes the resources and dependencies that can fail
together. Tier separation, multiple VM names and a cluster label do not establish
independent failure domains by themselves.

| Domain | Required design property |
| --- | --- |
| Physical hosts | Placement identifies which guests fail together and which surviving capacity can run the required services |
| Cluster control | The selected node and quorum design identifies the failures it can tolerate and its independent recovery inputs |
| Service replicas | Replicas have a deliberate placement and data design rather than an assumed benefit from their count |
| Storage | Data placement, access paths and restore material support the declared host and service failure scenarios |
| Networking | Uplinks, switches, routing and host fabrics have recorded shared dependencies and reachable recovery paths |
| Hosted management | Loss of source control, registry, identity or inventory tooling leaves the required lower-tier recovery inputs available |

Tier 0 recovery does not require Tier 1 or Tier 2 services; Tier 1 recovery does
not require Tier 2 workloads. Normal consumption of higher-tier source or
artifact services is compatible with this rule only when protected recovery
copies and local administrative execution remain available.

## Related designs and procedures

- Parent: [Hosting and orchestration](README.md).
- Whole system: [reference platform](../03-reference-platform.md), [interaction index](../README.md#how-the-platform-works-together) and [selection guidance](../02-organization/README.md#selected-design).
- Interfaces: [networking](../05-networking/README.md), [infrastructure control](02-provisioning.md) and [tier ownership](../02-organization/01-tier-ownership.md).
- Realization: [host/image foundation](../../../deployment/foundation/README.md#step-1-prepare-compute-and-templates) and [Kubernetes capability](../../../deployment/stage-04-kubernetes/README.md).
- Persistence: [Data and storage](../06-data/README.md), including its selected storage qualification links.
- Acceptance and implementation coverage: [deployment readiness](../../../deployment/readiness.md).

## References

Storage-interface sources are maintained in [Data and storage](../06-data/README.md#references).
The hosting figure is the repository's selected reference, not a cloud-provider deployment claim.

1. [Kubernetes: resource requests, limits and scheduling](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/).
2. [Proxmox: UEFI trust, Secure Boot and virtual TPM](https://github.com/proxmox/pve-docs/blob/master/qm.adoc#bios-and-uefi).
3. [Talos: signed boot chain and TPM-bound disk unlock](https://docs.siderolabs.com/talos/v1.13/platform-specific-installations/bare-metal-platforms/secureboot).
