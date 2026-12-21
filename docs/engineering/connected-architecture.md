# Review the connected Homelab model

Start with [System Overall](../../architecture/generated/HomelabSystemOverall.svg). For each card,
follow its native identity to the concern-specific view, then to the selected solution and the
resources that support it. Use [the SkyView project-tree guide](../development/skyview.md) to open
the corresponding model file and saved view. Software Intake and Trust have curated double-click
destinations from System Overall. The map also names focused views in other files under their owners.

For a review across owners, follow [service continuity across tiers](service-continuity.md).
This brings the operating, change and independent recovery cases together for one baseline.

## From System Overall

The first column identifies the selected native element. Start with the engineering basis,
then find the consumer and follow the service to its providers. The last column opens the
first focused diagram for that question. The sections below link to the authoritative sources.

Use the [SkyView link format](../development/skyview.md#open-a-saved-diagram-by-url) to open a saved diagram by file and view ID.

| Overall identity | Element | Focused review path | First saved diagram |
| --- | --- | --- | --- |
| `HL-NIST-BASIS` | NIST cloud reference | [Engineering basis](#engineering-basis) | [Organization and services](../../architecture/generated/HomelabPrivateCloudBoundary.svg) |
| `HL-OPERATIONAL-PURPOSE` | Operating purpose | [Engineering basis](#engineering-basis) | [Organization and services](../../architecture/generated/HomelabPrivateCloudBoundary.svg) |
| `HL-OPERATIONAL-NEED` | Operational needs | [Engineering basis](#engineering-basis) | [Intake scenarios](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) |
| `HL-UC-UPDATE` | Maintain software | [Engineering basis](#engineering-basis) | [Intake scenarios](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) |
| `HL-REQ-TIER0-INDEPENDENCE` | Tier 0 independence | [Engineering basis](#engineering-basis) | [Withheld acquisition](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg) |
| `HL-VC-TIER0-INDEPENDENCE` | Assess independence | [Engineering basis](#engineering-basis) | [Withheld acquisition](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg) |
| `HL-VALIDATION-PLAN` | Stakeholder validation plan | [Engineering basis](#engineering-basis) | [Intake scenarios](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) |
| `HL-SYSTEM` | Homelab | [Consumers and providers](#consumers-and-providers) | [System context](../../architecture/generated/HomelabSystemContext.svg) |
| `HL-CLIENTS` | Clients | [Consumers and providers](#consumers-and-providers) | [Organization and services](../../architecture/generated/HomelabPrivateCloudBoundary.svg) |
| `HL-SERVICE-OWNERS` | Service owners | [Consumers and providers](#consumers-and-providers) | [Organization and services](../../architecture/generated/HomelabPrivateCloudBoundary.svg) |
| `HL-PUBLISHER` | Software publishers | [Consumers and providers](#consumers-and-providers) | [System context](../../architecture/generated/HomelabSystemContext.svg) |
| `HL-OPTIONAL-PROVIDER` | Optional external provider | [Consumers and providers](#consumers-and-providers) | [Organization and services](../../architecture/generated/HomelabPrivateCloudBoundary.svg) |
| `HL-EXTERNAL-NETWORKS` | Internet and external networks | [Consumers and providers](#consumers-and-providers) | [Authorization boundaries](../../architecture/generated/service-access/ResourceAccessBoundaries.svg) |
| `HL-ADMIN` | Administrators | [Consumers and providers](#consumers-and-providers) | [System context](../../architecture/generated/HomelabSystemContext.svg) |
| `HL-MANAGEMENT` | Management computer | [Consumers and providers](#consumers-and-providers) | [Bootstrap execution](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg) |
| `HL-INTAKE` | Software Intake | [Intake, from contract to guest](#software-intake) | [Intake logical view](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg) |
| `HL-EDGE` | Public edge | [Public edge and applications](#public-edge-and-applications) | [Published service path](../../architecture/generated/service-access/PublicEdgeReference.svg) |
| `HL-APPLICATIONS` | Applications | [Public edge and applications](#public-edge-and-applications) | [Private Lab application](../../architecture/generated/service-access/PrivateLabApplication.svg) |
| `HL-KAAS-LAB` | Lab KaaS | [The three Kubernetes roles](#the-three-kubernetes-roles) | [Three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg) |
| `HL-DELIVERY` | Software Delivery | [Software Delivery](#software-delivery) | [Approved artifact delivery](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) |
| `HL-KAAS-SERVICES` | Services KaaS | [The three Kubernetes roles](#the-three-kubernetes-roles) | [Services GitLab placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) |
| `HL-IDENTITY` | Identity | [Identity](#identity) | [Identity reference deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) |
| `HL-TRUST` | Trust | [Boot, cryptography and service trust](#boot-cryptography-and-service-trust) | [Boot and key protection](../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg) |
| `HL-KAAS-CONTROL` | Control KaaS | [The three Kubernetes roles](#the-three-kubernetes-roles) | [Control Talos VM realization](../../architecture/generated/platform/kubernetes/ControlKaasTalosVmRealization.svg) |
| `HL-PLATFORM` | Shared platform | [Shared platform and network attachment](#shared-platform-and-network-attachment) | [Platform solution](../../architecture/generated/platform/SharedPlatformSolution.svg) |
| `HL-HARDWARE` | Hardware | [Physical backing](#physical-backing) | [Proxmox host networking](../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg) |
| `HL-DELEGATED-PROVISIONING` | Delegated provisioning | [Management and protection](#management-and-protection) | [Delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg) |
| `HL-BOOTSTRAP-EXECUTION` | Bootstrap execution | [Management and protection](#management-and-protection) | [Bootstrap execution](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg) |
| `HL-CLOUD-SECURITY` | Security across tiers | [Management and protection](#management-and-protection) | [Authorization boundaries](../../architecture/generated/service-access/ResourceAccessBoundaries.svg) |
| `HL-CLOUD-PRIVACY` | Privacy across tiers | [Management and protection](#management-and-protection) | [Evidence and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) |
| `HL-OPERATIONS` | Operations and recovery | [Independent operations and recovery](#independent-operations-and-recovery) | [Evidence and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) |
| `HL-CUSTODY` | Offline custody | [Offline custody](#offline-custody) | [Offline CA ceremony](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg) |

### Engineering basis

Start with the [organization and service boundary](../../architecture/generated/HomelabPrivateCloudBoundary.svg).
The [cloud reference architecture](methodology.md#cloud-reference-architecture) explains how
[HomelabCloudReference](../../architecture/model/HomelabConcept.sysml) applies NIST concepts.
Follow the dependencies from each service or scenario to the reference used to assess it.
The provider in this view is the organization operating Homelab. The operator still needs
evidence for each offering before assigning a cloud service model.

Read the top row as one example. The owner wants to reuse software and keep lower tiers operating.
The [maintenance use case and its guardrail](../../architecture/model/HomelabSystemSpecification.sysml)
lead to the [Intake scenarios](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg).
With [acquisition withheld](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg),
the [verification objective](../../architecture/model/resilience/HomelabVerificationCases.sysml)
checks commissioned Identity operation without Tier 2 retrieval for the agreed interval.
The case's native `verify` relationship identifies the requirement. The line to the use case
records scenario coverage.

Open the [stakeholder validation plan](../../architecture/model/resilience/HomelabVerificationCases.sysml)
and follow its dependencies to the owner's cases for [updates](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml),
[guest provisioning](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) and
[recovery](../../architecture/model/cloud-service-management/foundation/FoundationVerificationCases.sysml).
Record each [decision on intended use](verification.md#stakeholder-validation) separately from the
requirement verdict. SkyView v0.14.0 can display the plan but cannot render a generic SysML
`case` node. The cases retain their native types and remain the source of the validation criteria.

### Consumers and providers

Use [System context](../../architecture/generated/HomelabSystemContext.svg) to identify who
interacts with the system. The [organization boundary](../../architecture/generated/HomelabPrivateCloudBoundary.svg)
distinguishes consuming services, requesting capacity and operating the provider. A publisher
supplies software. A contracted provider has responsibility only for the selected scope.
Follow an external path to [resource authorization](../../architecture/generated/service-access/ResourceAccessBoundaries.svg)
before inferring which operation is permitted. The management computer supplies the host for
[bootstrap execution](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg).

The [provider responsibilities](../../architecture/model/HomelabCapabilityArchitecture.sysml)
reference the [same system roles](../../architecture/model/HomelabLogicalArchitecture.sysml)
shown in the tier rows. Read across a row for ownership and down the rows for the services
involved in a task. Software supply spans Intake and Delivery. Each Kubernetes service is a
workload execution option with its own authority. Shared platform and Hardware show the
resource abstraction and physical layers below the services. A position in this view assigns
neither a host nor a network permission.

### Management and protection

Follow [delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg)
from a service owner's request to the Tier 0 decision. Check both acceptance and refusal.
[Bootstrap execution](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg)
supports commissioning and recovery through protected access. Foundation checks readiness
at the handoff. For restoration, identify the accountable owner, SLA timing and evidence for
return of service and restored protection.

Trace the [security and privacy concerns](../../architecture/model/HomelabCapabilityArchitecture.sysml)
across every tier. For security, check [resource authorization](../../architecture/generated/service-access/ResourceAccessBoundaries.svg)
alongside network admission and change authority. For privacy, start with
[evidence and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg).
Identify whose data is collected, its purpose, permitted readers, disclosure, retention and backup
scope. Protected logs alone leave the privacy assessment open.

### Software Intake

1. The `HL-INTAKE` usage is typed by `SoftwareIntake`, a specialization of the reusable logical service.
   [Logical service boundary](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg)
   shows the service listener, policy proxy and disposable response cache, plus the client and
   approved-source roles. Their links show client connection, dispatch, upstream access and cache I/O.
2. Start with [retrieval goals and proxy checks](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg).
   Follow the [retrieval use cases](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml)
   and [functional architecture](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml)
   for accepted admission, denied requests, HTTP response reuse and HTTPS CONNECT. The
   [roles and obligations](../../architecture/generated/software-intake/SoftwareIntakeObligations.svg)
   view and its [requirements](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml)
   identify the guardrails the service, client or independent recovery path must meet.
3. [Cache members and recovery](../../architecture/generated/software-intake/SoftwareIntakeCacheService.svg)
   connects the reusable guest collection to the common VM-loss scenario and SLA obligation.
   [The Stage 1 reference pair](../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
   allocates the logical roles to the Cache VIP, Squid and per-guest disks.
   [Cache host separation](../../architecture/generated/software-intake/SoftwareIntakeCacheHostPlacement.svg)
   follows the same two guests through their initial Proxmox runtimes to different servers.
   The [Platform rule](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml) covers the whole
   service collection. Trace [creation and subsequent placement](implementation-binding.md#cache-host-separation)
   separately from VIP transfer.
   Follow each NIC to the same [Platform network](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml).
   Software Intake adds its VIP and static assignments to the referenced External edge.
   Both keepalived instances refer to the same endpoint. The
   [deployment guide](../deployment/stage-01-software-intake/README.md#figure-1-controlled-proxy-pair)
   identifies the Terraform inputs and Ansible configuration for the selected reference.
4. Open [cache guest realization](../../architecture/generated/software-intake/SoftwareIntakeCacheGuestRealization.svg)
   for the single `VirtualCacheGuest` definition. The [full-clone deployment](../../architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg)
   shows its two usages against one approved source. Follow the [Platform profile](../../architecture/generated/platform/hosting/ManagedLinuxTemplate.svg)
   back to [HL-REQ-REUSABLE-TEMPLATES](../../architecture/model/HomelabSystemSpecification.sysml)
   and [Tier 0 publication](implementation-binding.md#reusable-vm-templates). Trace the
   approved image to the template disk and each guest's private copy. Follow the same
   managed OS definition into [the Tier 1 worker](../../architecture/generated/software-intake/VerifiedPublicationGuestRealization.svg).
   Review [HL-REQ-INDEPENDENT-CLONE](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
   against both selected guests, including after a source change. Continue to the
   [platform providers](#shared-platform-and-network-attachment) and
   [physical backing](#physical-backing). VM provision, guest network attachment, operating-system
   and cache storage have distinct providers. The actual host and datastore are site inputs.
5. The [verification cases](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml)
   identify the independent checks for the accepted obligations. A product allocation alone does
   not establish no-bypass, publisher trust, recovery, or a passing deployment.
   For limited upstream bandwidth, trace `HL-REQ-INTAKE-REUSE` to `HL-VC-INTAKE-HIT` and the
   [two-client test](../../tests/test_tier_cache_policy.py). A second permitted request for the
   same fresh, shareable variant on the same member should cause no further origin fetch.
   When changing Squid policy, recheck admission, denied requests and representation separation.
6. Follow the [cache and publication VM bindings](implementation-binding.md#software-intake-guest-networks)
   through the zone, Terraform inputs, Ansible targets and selected interface. Reverse the trace
   from [provider and guest observations](software-intake-readback.md) for the cache pair.
7. Walk [operating without Tier 2](../operations/02-software-intake/README.md#operating-without-tier-2).
   Start with `HL-UC-INTAKE-WITHHELD`. Use `HL-VC-INTAKE-WITHHELD` for operating independence
   and `HL-VC-INTAKE-RECOVERY` for restoration. The Tier 1 reader may still serve pinned
   versions. Its availability cannot be a prerequisite for Tier 0.

### Public edge and applications

Follow [one service route](../../architecture/model/security-and-privacy/service-access/ServiceRouteVerificationCases.sysml)
from the consumer's DNS view through the actual policy enforcers and listener to a backend.
Use [the private Lab check](../deployment/stage-10-lab-environments/README.md#verify-the-private-route)
before considering a separate public exposure. For Control, follow the
[application operations](../../architecture/model/application-services/applications/ControlApplicationsUseCases.sysml)
through [their selected bindings](../../architecture/model/application-services/applications/ControlApplicationsProductArchitecture.sysml)
to the [application checks](../deployment/stage-06-secrets/procedures/control-applications.md#verify-the-selected-application).

- Follow the [private Lab workload](../../architecture/model/application-services/lab-environments/LabWorkloadProductArchitecture.sysml)
  from `lab-demo` to `lab-app`. The [human reader](#identity) uses a namespace RoleBinding.
  The Pods use a separate ServiceAccount with token automount disabled. The Ingress consumes
  the [TLS Secret](#boot-cryptography-and-service-trust). Its supplier is a site choice.
  Trace [the approved release](#software-delivery) to the [serving Pods](#the-three-kubernetes-roles)
  before testing the private HTTPS result.

- [Resource authorization boundaries](../../architecture/generated/service-access/ResourceAccessBoundaries.svg)
  connects the general requester and protected operation to identity verification, independent network
  admission and applicable evidence. The following views show selected service and guest realizations.

- [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg)
  follows the ingress listener to a selected application route. [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg)
  covers the internal application and its release and isolation boundaries. The native
  [access scenario](../../architecture/model/security-and-privacy/service-access/HomelabServiceAccess.sysml) provides
  the authorized and refused outcomes. Follow the [runtime trust path](#boot-cryptography-and-service-trust)
  for peer identity and the Lab role for execution. [Public edge guest backing](../../architecture/generated/service-access/PublicEdgeGuestRealization.svg)
  follows the existing edge member type through HAProxy, Keepalived, the single External edge
  NIC, local disk and the eligible Proxmox host pool. The selected origin is a separate input.
  [Approved template and cloned guest](../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg)
  shows the guest OS booting from its own `scsi0`, copied from the stopped template's `scsi0`.
  The template supplies initial NIC and CloudInit device defaults. Open
  [approved Linux template contents](../../architecture/generated/service-access/PublicEdgeTemplateContents.svg) for the Enterprise Linux
  image and selected QEMU guest-agent package. The guest detail shows the running guest service,
  Proxmox channel, selected network and storage.

- [TLS qualification for both published hops](../../architecture/generated/service-access/PublishedTlsQualification.svg)
  follows the existing public listener and approved origin. It tracks negotiated group and peer
  chain evidence separately for each [migration assessment](../reference/capabilities/08-cryptography/07-post-quantum.md#qualify-a-migration).

### The three Kubernetes roles

Start with [cluster provisioning](../reference/capabilities/04-hosting/03-kubernetes.md#implementation).
Follow the [operator scenario](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesUseCases.sysml)
through the [change and inspection decisions](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesFunctionalArchitecture.sysml)
to [the three existing service occurrences](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesLogicalArchitecture.sysml).
Each operator retains the combined VM and Talos state in that tier. Compare
[the selected topology](implementation-binding.md#verify-the-selected-control-kaas-topology)
and [authority checks](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesVerificationCases.sysml)
before accepting a cluster. Then check each workload separately.

Use `KubernetesVerificationCases::assessWorkloadExecution` for one selected namespace.
Follow the [workload execution check](workload-execution.md) from Deployment through
ReplicaSet to ready Pod identities and registered nodes. Compare the Service's ready
endpoint targets with that same Pod set. The [Lab selection](../../architecture/model/application-services/lab-environments/LabWorkloadProductArchitecture.sysml)
binds `checkLabApplication` to the Tier 2 workload. A previous revision still receiving
traffic keeps that handoff open even if the cluster is healthy.

- [Control | NetBox cache workload](../../architecture/generated/control-services/kubernetes/ControlNetBoxCacheWorkload.svg)
  How do the NetBox namespace, headless Service and StatefulSet relate to the cache Pods?
- [Control | NetBox network dependencies](../../architecture/generated/control-services/kubernetes/ControlNetBoxNetworkDependencies.svg)
  Which DNS, ingress, Service and API dependencies must be available to the NetBox deployment?
- [Services KaaS | Promotion workload ownership](../../architecture/generated/software-delivery/kubernetes/ServicesPromotionWorkloadOwnership.svg)
  Which namespace and controller own each promotion workload?
- [Services KaaS | Promotion network dependencies](../../architecture/generated/software-delivery/kubernetes/ServicesPromotionNetworkDependencies.svg)
  Which DNS and API paths reach promotion Jobs and the isolated authority?


- [PostgreSQL databases, instances and claims](../../architecture/generated/control-services/ControlDatabaseInstancesAndClaims.svg)
  shows the logical `keycloak` and `netbox` databases inside their separate CNPG clusters. The
  selected instance count and per-instance storage pattern link to the detailed claim readbacks.

- [Reusable configuration design](../../architecture/generated/HomelabConfigurationDesign.svg)
  owns repeatable host and member counts and resilience constraints.
  [Three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg) shows the accepted
  A/B/C member placements for **Lab**, **Services** and **Control** on the shared physical platform.
  The [Talos realization](../../architecture/model/platform-services/workload-execution/kubernetes/TalosKaasMemberRealization.sysml)
  records each tier's current Terraform input contract, including 1, 3 or 5 control-plane members per
  cluster. Physical host count and the quorum and storage checks belong to the reusable configuration.
  The signed boot image and installer schematic supply the matching guest-agent extension.
  Proxmox separately enables the agent channel for the selected VM.
  The [Lab and Services starter member mappings](../../architecture/model/platform-services/workload-execution/kubernetes/TalosKaasMemberRealization.sysml)
  bind `wctl-1/2/3` and `pctl-1/2/3` to members A/B/C on Proxmox nodes `pve01`, `pve02`
  and `pve03`, respectively. Each mapping selects an existing Talos guest. Confirm actual per-root
  placement against the resolved plan and site readback before qualifying host loss.
- [Independent Lab deployment roots](../../architecture/generated/lab-environments/LabRuntimeProfiles.svg)
  shows the Linux VM and LXC examples and the separate Talos root. The [Stage 10 guide](../deployment/stage-10-lab-environments/README.md#figure-workload-runtimes)
  identifies which network override has to be qualified for untrusted direct guests.
- [Lab workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg)
  follows a Lab collector to Tier 1. For a selected Services workload, see
  [GitLab placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg).
  For Control, see the [private API endpoint](../../architecture/generated/platform/kubernetes/HomelabPrivateApiEndpoint.svg)
  and [Control applications](../../architecture/generated/control-services/ControlApplicationReference.svg).
  [Gateway placement and VIP recovery](../../architecture/generated/platform/kubernetes/PrivateApiGatewayBacking.svg)
  follows the existing guests to separate planned physical hosts and the active-peer loss check.
  [Signed Talos VM realization](../../architecture/generated/platform/kubernetes/ControlKaasTalosVmRealization.svg)
  follows the starter VMs to EFI, vTPM, network and the selected datastore alias. Its model references
  link the same accepted Control slots to physical placement.
  [Basic Control platform](../../architecture/generated/platform/kubernetes/ControlBasicPlatform.svg)
  shows Cilium, cert-manager, Traefik, CloudNativePG and independently sourced Flux. Follow the
  [Stage 4 guide](../deployment/stage-04-kubernetes/README.md) for site inputs and qualification.
- The [Control write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg)
  and [protected receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)
  describe one-host loss obligations and independent logging. Use the
  [recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
  for qualification. The proposed Control storage realization still needs operational evidence.
  The [synthetic receipt probe](verification.md#control-audit-receipt-predicate) exercises the acknowledgment decision.
  Follow [Trust and Identity operations](../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
  through the enforcing owner to the common receipt authority. Review
  [continuity](audit-receipts.md#verify-audit-continuity) across both owners before accepting recovery.
  [Reference state backing](../../architecture/generated/resilience/HomelabControlStateBacking.svg) maps the API, directory and issuer
  evidence scopes to their existing services and backing. Verify effective resources at the site.
- [Database claims and backing](../../architecture/generated/control-services/ControlDatabaseClaimStorage.svg)
  follows Keycloak and NetBox member claims through their effective StorageClass inputs to
  planned class and backing readback. The [Control applications guide](../deployment/stage-06-secrets/procedures/control-applications.md#dependencies-and-ownership)
  owns the product inputs. The [Ceph backing view](../../architecture/generated/platform/CephOsdPhysicalBacking.svg)
  opens the proposed physical media roles.
- [Dedicated Vault VM](../../architecture/generated/control-services/VaultDedicatedVm.svg)
  follows the separate Stage 6 deployment alternative to the TLS endpoint, local system
  disk, Cryptographic services network, Proxmox and independent recovery. The
  [deployment guide](../deployment/stage-06-secrets/step-1b-vault-vm.md) owns the actual
  guest inputs. Control KaaS persistence and host-loss acceptance stay with the selected baseline.
- [Vault persistence and placement](../../architecture/generated/control-services/VaultPersistenceAndPlacement.svg)
  follows the separate claims and selected class into the proposed Raft backing and hardware slots.
  [Vault audit delivery and acceptance](../../architecture/generated/control-services/VaultAuditDeliveryAndAcceptance.svg)
  shows where the file audit stays, where stdout is forwarded, and which independent receipt
  a classified write has to wait for. Follow the [Vault acceptance procedure](../deployment/stage-06-secrets/procedures/vault-kubernetes.md#audit-and-access-contract)
  for the configured path and the [Control recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
  for the planned host-loss and acknowledgment checks.

- [Independent Transit unseal alternative](../../architecture/generated/control-services/VaultTransitUnsealRealization.svg)
  follows the restarting Vault member to its provider identity, its scoped credential and
  independent original recovery. The [seal integration guide](../deployment/stage-06-secrets/step-1c-seal-integration.md)
  owns the two installer bindings. Shamir remains the selected Control reference.

### Software Delivery

- For the [private Lab release](../deployment/stage-10-lab-environments/step-3a-application.md#verify-the-application-release),
  follow [`DeliveryVerificationCases::assessApplicationHandoff`](../../architecture/model/platform-services/software-supply/software-delivery/DeliveryVerificationCases.sysml)
  from the approved digest, target and writer to `LabWorkloadProductArchitecture::checkLabApplication`.
  The Tier 2 recipe owns this deployment. A Tier 1 promotion alone grants no write to Lab.
  Confirm the expected application response and refusal outside the approved scope.
  Reverting to a retained digest requires fresh authorization against the current base.

- [Independent reconciliation and release scope](../../architecture/generated/software-delivery/CrossTierDeliveryAuthority.svg)
  distinguishes Control reconciliation, Tier 1 promotion authority and Services reconciliation.
  [Promotion credential boundary](../../architecture/generated/software-delivery/TierOnePromotionBoundary.svg) follows the
  exact scoped request from Spinnaker through the Job to the application writer and Tier 1 Flux.

- [Approval and exact OCI pull](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg)
  follows candidate publication, accepted release and target-owned reconciliation. The
  [delivery integration model](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryIntegration.sysml)
  describes the release feedback and refusal boundary. Follow
  [Tier 1 delivery authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg),
  [Harbor placement](../../architecture/generated/software-delivery/HarborRegistryReference.svg), and
  [build execution](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg)
  for the selected runtime, storage and execution choices.
- [Scoped Argo CD alternative](../../architecture/generated/software-delivery/ArgoCdApplicationRealization.svg)
  follows an optional Stage 07 choice into private ingress, Keycloak, AppProject policy and local
  Services KaaS namespaces. [Step 2a](../deployment/stage-07-delivery/step-2a-argocd.md#figure-argocd-installation)
  owns recipe inputs and scenario acceptance. The selected fresh route remains Flux with Spinnaker.
- [General Podman runner VM](../../architecture/generated/software-delivery/GeneralPodmanRunnerVm.svg)
  follows the general-build option into `runner-1`, its job source, candidate registry, tagged
  Delivery edge attachment and Proxmox providers. The [deployment procedure](../deployment/stage-09-development/step-14b-podman-runner.md#figure-podman-runner)
  retains site inputs, starter posture and registration acceptance.
- [Protected infrastructure runner and recovery](../../architecture/generated/software-delivery/ProtectedInfrastructureRunner.svg)
  follows the existing trusted execution role into the `iac-1` guest, the management attachment,
  its original workspace, the scoped job and secret interfaces, and the independent recovery
  workstation. The [runner procedure](../deployment/stage-09-development/procedures/infrastructure-runner.md)
  owns the implementation inputs and evidence needed before routine use.

- [Standalone GitLab](../../architecture/generated/software-delivery/GitLabStandaloneVm.svg)
  follows the optional source-control service through Podman, private HTTPS and Git SSH, the
  Application services attachment, disk placement and Proxmox providers. The
  [deployment and acceptance procedure](../deployment/stage-09-development/step-1b-source-control-vm.md)
  owns site inputs and observed evidence.

### Identity

- From System Overall, follow Identity to the existing directory and provider, then
  [passwordless access](../reference/capabilities/09-identity/02-passwordless-access.md).
  Follow `HL-UC-IDENTITY-ENROLL` through `HL-REQ-IDENTITY-PASSWORDLESS` and
  `HL-FN-IDENTITY-ENROLL` to the [two sign-in verifiers](../deployment/stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys).
  Trace both registrations per key back to the same ordinary person. Record local
  and browser results separately under `HL-VC-IDENTITY-FACTORS`.
  Continue through `HL-UC-IDENTITY-ISSUE`, `HL-REQ-IDENTITY-ISSUE` and
  `HL-FN-IDENTITY-ISSUE` to the [workstation and broker](../deployment/stage-05-identity/README.md#20b-bind-the-workstation-and-issue-ssh-certificates).
  Check the source, listener and grant in both directions. Follow the TPM key back
  to the physical client, the human proof to the passwordless client and the CA to
  its own agent. Review `HL-VC-IDENTITY-ISSUE` before using a credential as evidence
  for subsequent host access.
  Follow [host administration](../operations/04-identity.md#how-does-an-operator-reach-a-managed-host)
  from `HL-UC-IDENTITY-HOST` and `HL-REQ-IDENTITY-HOST` through the
  [host decision](../../architecture/model/platform-services/identity/IdentityFunctionalArchitecture.sysml)
  `HL-FN-IDENTITY-HOST`. In the [selected Linux gates](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml),
  follow `HL-PW-GATE` back to the admitted session, the protected policy and
  `HL-PW-APPROVAL`. Trace the latter to the administrator registration, its
  paired directory account and the device grant. Follow the signed decision back
  to the [target check](../deployment/stage-05-identity/README.md#20c-authorize-administrator-actions-on-the-target),
  the one-use permit and the result in protected logging. Review `HL-VC-IDENTITY-HOST`
  and `HL-VAL-IDENTITY-HOST` separately. [Offline checks](privileged-access-checks.md)
  leave live admission, relay placement, effective grants, signing custody, termination
  and operator validation open. Preserve Foundation commissioning and independent recovery.

- [Protected access evidence](../operations/04-identity.md#where-is-the-protected-original-for-an-access-decision)
  joins the decisions to their approved transport. Follow `HL-TRUST-EVENTS` from
  issuance, renewal and revocation to OpenXPKI's audit appender, the enrolled file
  reader and the [issuer path](../deployment/stage-03-logging/procedures/sources.md#trust-and-identity-sources).
  Follow `HL-PW-EVENTS` from the workstation, broker, controller and each destination
  to the existing journal on the executing OS. Trace Keycloak through the scheduled
  pod and the Control node's own collector. Both paths reuse the same TLS receiver
  and protected disk. Trace each original back to the enforcing owner and its private
  outcome. Check `HL-VC-TRUST-EVENTS` and `HL-VC-ID-EVENTS` independently of the
  operation's authorization, any durable receipt and the stakeholder decision.

- [Identity withdrawal](../operations/identity-withdrawal.md) connects
  `HL-UC-IDENTITY-WITHDRAWAL` and `HL-REQ-IDENTITY-WITHDRAWAL` through
  `HL-FN-IDENTITY-WITHDRAWAL` to `hostAccess.withdrawalControl`. Follow
  `HL-PW-WITHDRAW` to the local sign-in mapping, directory, federation, issuer,
  administrator verifier, target state and active Linux sessions. Continue to
  independent consumers that may retain a grant, token or session. Walk each
  result back from `HL-PW-EVIDENCE` to the owner and window in `HL-PW-PLAN`.
  [Verification](verification.md) separates observed closure, timely withdrawal
  and restoration of service and protection. Keep the owner decision in
  `HL-VAL-IDENTITY-ACCESS` separate from `HL-VC-IDENTITY-WITHDRAWAL`.

- [Stage 5 human access](../deployment/stage-05-identity/README.md#step-22-commission-human-cli-login-and-namespace-access)
  connects directory and provider evidence to the consuming API's own role decision.
  Follow [`assessIdentityAccess` and `assessIdentityRecovery`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml)
  through an allowed read, an authenticated refusal, withdrawal and independent administrator access.
  The Control CLI binding and the [Lab application reader](#public-edge-and-applications) are separate grants.

- [Identity reference deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg)
  locates the directory pair and federation role. Continue to
  [Control application placement](../../architecture/generated/control-services/ControlApplicationReference.svg)
  and [runtime peer trust](../../architecture/generated/service-access/HomelabRuntimeTrust.svg) for their
  execution and trust dependencies. The [FreeIPA guest realization](../../architecture/generated/control-services/IdentityGuestRealization.svg)
  follows the same primary and replica through their OS, Directory network, disks and platform
  providers. The [illustrative starting placement](../../architecture/generated/resilience/DirectoryInitialPlacement.svg)
  allocates the same guests to two physical host runtimes. Follow [post-fence placement](../../architecture/generated/resilience/DirectoryPostFencePlacement.svg)
  and the [failure qualification guide](../deployment/foundation/proxmox/failover.md#when-pve01-fails).
  Site placement, independent member loss and rejoin still need evidence.

- [Optional Windows compatibility](../../architecture/generated/control-services/WindowsIdentityCompatibilityReference.svg)
  compares selected Kerberos-backed service access with a separately qualified domain extension.
  The [identity guide](../reference/capabilities/09-identity/01-windows-integration.md#support-modes)
  keeps the operating and recovery boundaries with the chosen scope.

### Boot, cryptography and service trust

Follow [`HomelabSecretAccess::assessSecretLifecycle`](../../architecture/model/platform-services/trust/HomelabSecretAccess.sysml)
from the issuer through each approved consumer to the target that accepts the credential.
[Stage 6](../deployment/stage-06-secrets/README.md#qualify-one-consumer) checks a scoped
read separately from replacement and retirement. Verify the replacement works at the target
and the previous credential remains unusable after recovery. Keep only opaque evidence references.

The [optional native PKCS#11 seal profile](../../architecture/model/platform-services/trust/VaultServerDeploymentProfiles.sysml)
identifies the Enterprise runtime, approved seal provider and separate provider and Vault-data recovery
inputs. Provider access, startup and recovery require qualification before selecting this option.

The [optional trust scopes](../../architecture/model/HomelabLogicalArchitecture.sysml) identify the
shared Tier 1 application CA and the local Tier 2 lab CA. Their [scope and enrollment controls](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml)
require accepted consumer, name, trust-store and custody boundaries before any delegated chain is chosen.
[Offline root maintenance](../../architecture/model/platform-services/trust/HomelabOfflineCertificateAuthority.sysml)
traces local CRL renewal and verification, the encrypted backup and matching receipt, then separate
approval for connected public publication.

[Independent OpenBao signing](../../architecture/generated/trust/OpenBaoSigningReference.svg)
follows the optional signing API from private ingress through the selected guest and local disks
to the qualified hardware key domain and independent recovery.

[Original issuer recovery](../../architecture/generated/trust/OriginalIssuerRecovery.svg)
follows the OpenXPKI writer, MariaDB and original signing provider through independent retention,
isolated readback and separate Tier 0 writer activation.

Follow cross-cutting obligations to the owner that enforces them. Shared Platform Control publishes
the protected baseline. Each selected host or guest enforces its own firmware and unlock policy.
Trust issues or publishes approved public material. A TLS endpoint presents its leaf and the client
checks the peer identity. These paths preserve the already accepted boundary between local startup,
certificate enrollment, and routine service use.

- Double-click **Trust** in System Overall or open
  [Boot integrity, service trust and protected keys](../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg).
  The three bands connect owner-scoped signed boot, runtime trust, optional TPM-enrolled storage,
  and independent recovery with the manual public CA return.
- Follow [Scoped secret access and independent recovery](../../architecture/generated/trust/ScopedSecretAccessAndRecovery.svg)
  from **Trust → Secrets**. Open [HomelabSecretAccess.sysml](../../architecture/model/platform-services/trust/HomelabSecretAccess.sysml)
  in SkyView for the scoped request, allow/refuse behavior and planned verification. Follow the selected Vault
  state, independent protected logging and the approved recovery writer through their existing owners.
- The [boot model](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformBootIntegrity.sysml) separates image
  admission, firmware verification, guest key release and recovery. The existing
  [boot and key-protection figure](../reference/diagrams/boot-integrity-key-protection.svg) shows
  what the focused views need to preserve across these layers.
- The [offline CA ceremony](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)
  shows authorized movement of public CA objects. [HSM client access](../../architecture/generated/trust/HomelabHsmAccess.svg)
  and [USB HSM internals](../../architecture/generated/trust/HomelabUsbHsm.svg) show key operations and
  provider placement. [Runtime service trust](../../architecture/generated/service-access/HomelabRuntimeTrust.svg)
  follows a client's use of the service leaf. Client TLS and issuer signing follow different key paths.
- [Infrastructure PKI chain evidence](../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg)
  correlates the delivered leaf and TLS finding with the accepted ceremony return and the
  independently qualified public issuer certificate.
- From **Trust** in System Overall follow [issuer, provider, publication and custody](../../architecture/model/platform-services/trust/CryptographicTrustLogicalArchitecture.sysml)
  to the [certificate authority solution](../../architecture/model/platform-services/trust/CryptographicTrustProductArchitecture.sysml).
  Commissioning and recovery share the [independent issuer requirement](../../architecture/model/platform-services/trust/CryptographicTrustRequirements.sysml).
  The administrator [reviews activation](../../architecture/model/platform-services/trust/CryptographicTrustFunctionalArchitecture.sysml)
  against the accepted infrastructure return. Follow the [use cases](../../architecture/model/platform-services/trust/CryptographicTrustUseCases.sysml)
  back from the [readiness and recovery checks](../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml).
- Follow [renewal and revocation](../../architecture/generated/trust/CertificateLifecycle.svg)
  from the TLS endpoint to its approved operation, returned leaf and chain. Trace the
  relying client back through published trust objects to the same issuer. A retry
  preserves the operation. Renewal replaces the leaf. Trace a logging producer through
  [its own enrollment](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml).
  Check expiry, a failed change and refusal by each affected client separately.
  Reconcile the retained first records with the later logging handoff. Keep Control write receipts
  and client verification as separate decisions.
- [Infrastructure issuer placement](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg) traces
  the selected `ca-1` VM, Debian, OpenXPKI, MariaDB and public endpoint to external platform resources.
- The [enrollment](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml),
  [runtime trust](../../architecture/model/security-and-privacy/service-access/HomelabRuntimeTrust.sysml) and
  [verification contracts](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml)
  describe the evidence needed to connect configured trust, issuance and client acceptance.

- [Logging certificate enrollment](../../architecture/generated/trust/LoggingCertificateEnrollment.svg)
  follows the logging producer, deployment controller, existing OpenXPKI issuer and separate RA
  review. The [Stage 3 guide](../deployment/stage-03-logging/README.md#figure-4-logging-enrollment)
  retains the deployment sequence and the before-activation checks.

- [Optional network HSM issuer path](../../architecture/generated/trust/NetworkHsmIssuerRealization.svg)
  follows the existing issuer to the installed vendor client and the authorized private partition.
  The [provider guide](../reference/capabilities/08-cryptography/05-network-hsm.md#components-and-boundaries)
  retains administration, recovery and vendor HA checks.

#### Example: from an issuing CA to deployed software and boot evidence

Open [Infrastructure issuer roles and obligations](../../architecture/generated/trust/HomelabIssuerObligations.svg)
from the issuing role in the Trust review. It draws the allocation to software, the requirement
that governs the assembly, and the dependency on a qualified independent receipt for applicable
Control writes. Continue to the product placement for VM disks, network and execution backing.

| Follow | Model and meaning |
| --- | --- |
| Responsibility | Trust owns the infrastructure **Certificate issuance** role. That authority approves and issues within its scope and retains its own original state. |
| Behavior and obligation | [Certificate enrollment](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml) describes the client/operator scenario, its workflow, the permitted-request and completion requirement, and the planned verification case. The issuing authority owns policy and completion. Applicable Control writes also need an independent protected logging receipt. The signing action belongs to the accepted key provider. |
| Selected implementation | The [issuer product model](../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml) allocates the issuing role, policy assessment and workflow commit to **OpenXPKI** inside **Debian** inside **ca-1**. In the [solution](../../architecture/generated/trust/CryptographicTrustSolution.svg), follow the issuer to the signing provider and Apache to the signed public objects. In the [placement view](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg), follow **MariaDB** to the bind mount and verify the volume on `scsi1`. |
| Platform and evidence | The same VM attaches its NIC to the cryptographic-services network and uses Proxmox execution and disk backing. It binds the [platform boot contract](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformBootIntegrity.sysml) to its own boot boundary and vTPM. The host and datastore are site selections. Boot enforcement and any enrolled unlock require observations. |

In the fresh `ca-1` example, the VM owns its vTPM state. The signed boot path checks the
components against the VM firmware's enrolled trust before startup. A selected encrypted volume
may use that exact vTPM for unlock after provisioning and enrollment. The issuer model links
`ca-1` to `HL-REQ-BOOT-INTEGRITY` and its boot boundary to the planned
`HL-VC-BOOT-INTEGRITY` assessment. Verify a cold start with enforcement and refusal, the exact
boot and vTPM identities, and unlock plus independent recovery if the volume is enrolled. Issuer
signing and certificate enrollment retain their own authority and checks.

[Boot Integrity and Key Protection](../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg)
is a cross-cutting view. It selects the native boot, key, service and custody elements relevant to
that concern. The boot model defines typed boundaries, checks, requirements and verification cases
that apply to several machines. Qualification of the issuer workflow and verification of the VM's
startup require different evidence. The issuer model traces to the enrollment requirement. Its
verification case checks the full obligation, including behavior that depends on other parts.
Each overview can show the same selected role without its internals. Each focused view can
expose only the details needed at that level.

- [Software issuer key custody](../../architecture/generated/trust/SoftwareIssuerKeyRealization.svg)
  connects the selected issuer to the optional software-token and retained PEM profiles,
  the original disk and the independent recovery inputs.

- [Single local USB issuer](../../architecture/generated/trust/LocalUsbIssuerRealization.svg) traces
  one approved physical device from the existing issuer guest to its selected Proxmox node.
  [USB provider members and recovery](../../architecture/generated/trust/HomelabHsmRecovery.svg)
  follows the separate authenticated member paths and independent original-key custody.

### Shared platform and network attachment

From **Shared platform** in System Overall, open the [Platform solution](../../architecture/generated/platform/SharedPlatformSolution.svg).
Follow guest provisioning and group protection through Proxmox to the
[physical backing](#physical-backing). The [installation guide](../deployment/foundation/proxmox/README.md#figure-platform-solution)
explains which resources to prepare for the chosen site.

For the behavior behind that solution, start with the [platform use cases](../reference/capabilities/04-hosting/README.md#shared-platform-use-cases)
and [obligations](../reference/capabilities/04-hosting/README.md#design-constraints). Apply the
[guest acceptance decision](../reference/capabilities/04-hosting/02-provisioning.md#guest-provisioning-and-acceptance)
to every guest. Use the [pair screen](implementation-binding.md#verify-multiple-protected-pairs)
to reason about independent groups. For the selected site follow `selectTopology` through
`combinedCapacity` to [assessCombinedCapacity](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml).
Reconcile the approved host identities with [all participating plans](workload-capacity.md).
Trace `ProxmoxCapacityReview` through the [surviving hardware view](../reference/capabilities/04-hosting/05-availability.md#size-the-surviving-hardware).
Each VM contributes one commitment. Each physical server contributes installed capacity less
its own reserves. For the [four-host Ceph deployment](../deployment/foundation/proxmox/README.md#ceph-deployment-by-host),
follow [`FourHostMaintenance::runtimes`](../../architecture/model/configurations/FourHostMaintenance.sysml)
to each `ProxmoxHostRuntime`. Its `ceph` part owns the monitor, OSDs, data tier and any enabled manager.
For example, `storage.host01` references the same part as `runtimes.pve01.ceph`.
Trace the host's public and replication ports to the two shared Fabric segments.
Follow [the VM datastore](implementation-binding.md#ceph-device-backing-and-protected-execution)
from a guest's boot disk through the Linux class or direct Talos ID to `sharedVmDisks`.
Its `backing` reference resolves to the same four-host block service. `templateImports`
references the same Ceph hosts for file staging. The imported image, the template disk
and each clone's disk have separate identities and lifecycles.
Follow the same path back from a lost server to its distinct votes, replicas and affected guests.
Check simultaneous destinations and follow the [verification case](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml)
back to the changed providers and consumers before accepting placement.

Keep the two configurations separate during this review. The Shared Platform product uses
four hosts. [System Overall's context](../../architecture/model/HomelabLogicalArchitecture.sysml)
still uses [ThreeHostBaseline::System](../../architecture/model/configurations/ThreeHostBaseline.sysml)
for the smaller hardware, guest placement and recovery analysis. Matching node names across
the two selections do not transfer the guest allocations or their recovery results. Resolve
each consumer against the selected site's host mapping and repeat the capacity and loss checks.

1. **Request capacity.** Follow the [service owner's request](../../architecture/model/cloud-infrastructure/shared-platform/PlatformUseCases.sysml)
   through [creation or refusal](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml).
   The consuming tier chooses the number and size of guests within policy. Tier 0 controls admission,
   privileged execution, templates and host settings. Verify the [delegated authority](../reference/capabilities/04-hosting/02-provisioning.md)
   and [protected writer](delegated-capacity.md) before offering self-service.
2. **Hand over a guest.** Trace the [provider roles](../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
   to [the selected resources](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml).
   Apply the [Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
   before releasing a guest for configuration. A [mismatch after creation](implementation-binding.md#platform-guest-handoff)
   requires reconciliation. The service owner checks the application separately.
3. **Maintain protection.** Trace [capacity admission and restoration](../reference/capabilities/04-hosting/README.md#protected-capacity-lifecycle)
   from `CapacityProtection` to the [host cluster](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml).
   For each function using `VmGroupProtection`, check
   [every enrolled member](implementation-binding.md#platform-vm-protection) against its rule.
   On loss, identify [what remains usable](../operations/06-resilience/README.md#remaining-protection).
   Tier 0 rechecks the selected capacity. The owner probes the service and records
   [both milestones](../operations/06-resilience/recovery/README.md#plan-for-every-failure).
   Record [verification results and the service owner's decision](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml)
   separately.

To trace a concrete consumer, use the [Shared Platform and Software Intake review](shared-platform-review.md).
The [cache pair and publication worker](../reference/capabilities/04-hosting/02-provisioning.md#guest-provisioning-examples)
share the guest contract. Only the pair requests group protection in that example.

For a guest attachment, start at [the network plan](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml).
Each of its four zones owns its network parts. A network can have subnets with a CIDR and an
optional gateway. The [gateway](../../architecture/model/cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml)
owns policy zones that reference the same scopes. Only routed Fabric traffic needs the corresponding
gateway path. Check switching and host-local paths at their own enforcement points.
For a management guest change, follow Control → VM administration → `admin` VNet → runner NIC and
[its Terraform and Ansible inputs](implementation-binding.md#ceph-device-backing-and-protected-execution).
Then follow references back to the other consumers before changing a shared subnet.

[Optional direct Ceph storage fabric](../../architecture/generated/platform/networking/ProxmoxDirectCephFabric.svg)
follows the three existing host slots through dedicated peer NICs and cables. It traces both
storage purposes to the unselected OVS/RSTP design; commissioning requires independent path checks.

- [Illustrative directory placement before failure](../../architecture/generated/resilience/DirectoryInitialPlacement.svg)
  shows the separated FreeIPA pair and the third host's recovery capacity. The same guest and
  physical-runtime identities are used after fencing.
- [Illustrative directory placement after fencing](../../architecture/generated/resilience/DirectoryPostFencePlacement.svg)
  shows a conditional restart of the same original guest. The starter local disks require separate backing
  qualification for that path.

- [Guest providers and physical equipment](../../architecture/generated/platform/SharedPlatformProviders.svg)
  follows execution, storage and network services. [Delegated lifecycle authority](../../architecture/generated/platform/DelegatedProvisioning.svg)
  distinguishes Tier 0 template ownership from the consuming tier's workload and capacity choices.
- Open [reference networks by zone](../../architecture/generated/platform/networking/PlatformReferenceNetworkPlan.svg) and
  [selected attachments across tiers](../../architecture/generated/platform/networking/PlatformReferenceNetworkAttachments.svg).
  Follow the [network plan](../conventions/network-plan.md) for named networks, zones and
  implementation choices, then [network admission](../../architecture/model/cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml)
  for authorization. Protection zones group networks by exposure. Tier ownership and deployment
  dependencies use a separate axis. A virtual NIC's attachment describes connectivity, while admission
  describes whether a selected communication is allowed.
  The [platform product model](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
  compares [VNet and direct bridge tagging](../../architecture/generated/platform/ProxmoxGuestAttachmentVariants.svg).
  The selected Proxmox zone owns the VNet and the VNet presents the shared network.
  [SDN preparation](../deployment/foundation/proxmox/step-1c-sdn.md) follows manual setup of the
  fabric and storage bridges. Each guest selects the applied VNet on the fabric bridge
  without an extra NIC tag. Direct bridge tagging is an explicit IaC override.
  The three-group SDN reference aligns its groups to Edge/DMZ, Services and Control. Sites can
  also use one guest group. VNet assignment still follows each network's protection policy, and
  routed enforcement belongs to the gateway.

- [Foundation commissioning paths](../../architecture/generated/platform/networking/FoundationNetworkCommissioning.svg)
  and the [commissioning order](../../architecture/generated/platform/networking/FoundationNetworkCommissioningOrder.svg)
  connect local gateway control, client access, Proxmox uplinks and the planned
  network-admission handoff.

- [VMID allocation and retained identity](../../architecture/generated/change-management/HomelabVmidAllocationReference.svg)
  separates new guest and template format, cluster reservation, retained IDs and an approved cutover.
  The [convention](../conventions/vmid-convention.md) owns the digit key and assignment examples.
- [Tier-owned provisioning inputs](../../architecture/generated/deployment/TierGuestProvisioningInputs.svg)
  follows delegated provisioning into the single inventory and ordered data shared by Terraform and
  Ansible. The [illustrative Lab VM](../development/adding-service.md#2c-hardware-selection)
  connects to its tier-owned inventory key, selected network and local disk provider.
- Follow the [Foundation execution role](../../architecture/model/cloud-service-management/foundation/FoundationProductArchitecture.sysml)
  to [Bootstrap](../../architecture/model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml).
  The [guest realization](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg)
  shows the manual `boot-1` clone, independent recovery access, operating system, disks,
  management network, template and API providers. The
  [bootstrap procedure](../deployment/foundation/bootstrap/README.md#figure-1-bootstrap-execution-host)
  retains the approved existing-host and expanded-root choices. Follow
  [the common Linux guest and template](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
  to the [managed specialization](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
  used by [both Software Intake deployments](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml).
  Follow the [commissioning roles](../../architecture/model/cloud-service-management/foundation/FoundationLogicalArchitecture.sysml)
  through the [Foundation handoff](verification.md#foundation-handoff) before Stage 1.

- [Direct Proxmox host management](../../architecture/generated/platform/hosting/ProxmoxHostManagementReference.svg)
  connects the approved Tier 0 execution host to each selected installed Proxmox host over
  authenticated SSH with remote Python. The independent console supports key enrollment
  and host fingerprint checks.

- [Linux deployment state and configuration handoff](../../architecture/generated/deployment/LinuxGuestDeploymentState.svg)
  follows the owning tier’s backend, reviewed saved-plan context and the verified point
  from which configuration can retry without a second apply. The model retains the site readback case.

### Physical backing

- [Proxmox switched host networking](../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg)
  follows each switch attachment to a bond member that references a server NIC. In the
  [switched profile](../../architecture/model/cloud-infrastructure/hardware/networking/ProxmoxHostNetworkRealization.sysml),
  each bond owns its member roles and settings. The bridge references that bond as
  its port and owns its bridge settings and host VLANs. Each `LinuxLink` port references
  its owner's settings. A bridge reads the bond MTU through that port. Its VLANs
  inherit the bridge MTU by default. `standardMtu` and `storageMtu` select the two
  path sizes once. Each switched cluster member requires Corosync 1 on `bond0`
  and Corosync 2 on `bond1`. Both use `HostVlan`. The second selects `standardMtu`
  on the storage bridge. [Qualify each single bond loss](../deployment/foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable)
  against [the platform requirement](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
  `HL-REQ-PLATFORM-COROSYNC`. Shared switching and loss of Ceph or management
  connectivity need separate assessments.
  Only the management VLAN selects the host default gateway. Each VLAN references
  its network for the tag. [Publication](publication.md) checks the selected
  interface name against the owning bridge and that tag.
  Follow [Foundation networking](../deployment/foundation/proxmox/network.md#host-side-vlans)
  to distinguish host routes from guest gateway, DHCP and DNS settings.
- [Platform product architecture](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
  connects Proxmox compute and storage services to physical equipment.
  [Three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg) identifies the
  selected cluster slots and physical failure domains. For a guest without a selected physical
  assignment, trace to the provider and equipment role and keep the site assignment open.
- Each [physical server](../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
  owns its disks, physical network ports and selected capacity. Follow the
  [private hardware inventory](workload-capacity.md#capture-the-physical-inventory) from the approved
  asset through its current readings to the combined workload check. Recheck after replacement.
- [Ceph OSD backing and physical media](../../architecture/generated/platform/CephOsdPhysicalBacking.svg)
  follows each OSD role to its host's data tier, required data extent, optional separate DB and WAL,
  and physical storage roles. The selected site's OSD-to-device assignments, grouped failures,
  pool rule and usable capacity need evidence from the storage qualification.

- [Same-host VMID cutover](../../architecture/generated/change-management/VmidFullCloneCutover.svg)
  follows the source, replacement and their disk provenance to one physical host, with
  startup inspection and ownership handoff. The
  [cutover runbook](../operations/01-hosting/change-vmid.md#figure-vmid-cutover)
  owns the implementation steps and rollback.

- [Availability scenarios](../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
  distinguish a live transfer, fenced restart and failover to surviving application members.
  The [availability guide](../reference/capabilities/04-hosting/05-availability.md#figure-availability-cases)
  retains the comparative timelines and service-specific acceptance context.
  Review the [native mechanism comparison](../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg)
  and the [three focused behavioral views](../reference/capabilities/04-hosting/05-availability.md#availability-behavior-views).
- [Placement after a host rejoins](../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg) connects resource
  priority and automatic CRS rebalancing to the same eligibility check. The operations
  guide identifies the actual policy and migration readback.
- [Platform VM protection](implementation-binding.md#platform-vm-protection) traces host loss to
  the common separation obligation, the Platform requirement and its verification. Follow
  `virtualization.protectedGroups` back to the consumers and compare each complete group
  with current controller, VM and physical host observations.
- [Proxmox HA behavior](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml) distinguishes
  a fenced transfer of an original guest from failed-start retries and planned cluster maintenance.
  The [operations guide](../operations/01-hosting/proxmox-ha.md#figure-fenced-recovery) orders the
  evidence for those gates. Control writers and acknowledgment need their separate checks.
  [Qualified HA maintenance](../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg)
  follows the disarm and armed readbacks for a planned maintenance trial.
- For a [planned one-host drain](../operations/01-hosting/proxmox-ha.md#node-maintenance),
  follow `maintainHost` → `hostMaintenance` → [`maintainHostCapacity`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml).
  The action takes its population and units from [FourHostMaintenance](../../architecture/model/configurations/FourHostMaintenance.sysml).
  Trace each runtime to its own server. Keep HA armed and check the remaining resources
  for each affected consumer. On [interruption](../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance),
  follow `suspendWork` to the per-service SLA assessment and authorized recovery. Trace
  `checkRecoveredPool` and `reviewResume` to the decision to resume the same window,
  then `returnTarget` and `requalify` to the full selection. [Verification and validation](verification.md#planned-host-maintenance)
  cover both decisions.

### Independent operations and recovery

For a stateful service, follow [the recovery point](../operations/06-resilience/backups/recovery-set.md#control-database-point)
through the [Keycloak and NetBox cases](../../architecture/model/resilience/PersistenceRecoveryVerificationCases.sysml).
Start with the exact source database and provider. End with a clean target, verified application
records, restored service and independent evidence of renewed protection.

Follow the [issuer workflow](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml)
to the [`ca-1-os` journal and `ca-1-audit` file](../../architecture/model/security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml).
Keep early issuer evidence under custody until the operator can reconcile it.
At `log-1` check each authenticated stream, original and isolated restore. Then follow
the [independent response view](../operations/06-resilience/protected-logging.md#how-is-fault-survival-demonstrated)
to the operator. [Check source silence, detector silence and workload visibility](operations-evidence.md)
separately. A workload dashboard cannot establish delivery during a Tier 1 outage.

The [Control write coverage](../../architecture/model/resilience/HomelabControlWriteCoverage.sysml)
identifies where the live NetBox media path, original Tier 0 IaC state and protected logging
need qualified success readback. The [planned recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
keep that readback distinct from isolated restore and from the independent audit receipt.

- [Complete host loss](../../architecture/generated/resilience/PlatformCompleteHostLossRecovery.svg) follows independent access,
  the replacement foundation, original bootstrap and trust records, the selected tiers, approved
  writers and a newly proven backup. See the [complete-host-loss procedure](../operations/06-resilience/recovery/platform.md#figure-platform-recovery-sequence).

- [Authenticated log producers and readers](../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg)
  follows scoped Tier 0 producer inputs to the receiver and its retained records. [Control node collectors](../../architecture/generated/trust-and-evidence/ProtectedControlNodeCollection.svg)
  follows the per-node agents, local queues and protected submission path. Each route is separate from
  the [write acknowledgment decision](verification.md#control-audit-receipt-predicate).

- [Security-sensitive operations](../../architecture/generated/trust-and-evidence/SensitiveOperationCoverage.svg)
  connects the issuer and access owner selections to `HL-UC-PL-SENSITIVE`. Follow
  `HL-REQ-TRUST-RECEIPTS` and `HL-REQ-ID-RECEIPTS` through the two review actions
  to the [actual writer and independent receipt authority](implementation-binding.md#security-sensitive-operation-coverage).
  Check return paths under `HL-VC-TRUST-RECEIPTS`, `HL-VC-ID-RECEIPTS` and
  `HL-VC-PL-SENSITIVE`. Receipt review cannot establish an operator's authorization.

- [Target receipts](../operations/04-identity.md#when-can-a-target-release-a-command-or-confirm-closure)
  follows host administration and withdrawal through the destination's authorization
  and session custody roles. The selected Control target owns the OS, protected
  session store, outbox and receipt client. Trace `HL-PW-TARGET-SEND` and
  `HL-PW-TARGET-REPLY` to the same authority as the broker. Return through
  `HL-VC-ID-TARGET-RECEIPTS`. Qualify every actual tier and session independently.
- [Withdrawal receipts](../operations/identity-withdrawal.md#confirm-withdrawal-receipts)
  follows the withdrawal coordinator to the selected Keycloak database and
  the workstation to its active PAM mapping. Both writers use the shared
  authority. Return through `HL-VC-ID-WITHDRAW-RECEIPTS` and check
  the withdrawal SLA and active sessions independently.
- [Independent retirement receipt](../../architecture/generated/trust-and-evidence/IndependentRetirementReceipt.svg)
  follows `HL-UC-PL-RECEIPT` into the broker registry, its receipt client and the
  independent Tier 0 authority. Follow `HL-RC-SEND` and `HL-RC-RETURN` to the
  [three selected voters](audit-receipts.md#select-the-authority), their shared
  platform host references, local state disks and approved admin attachment.
  Return through `HL-VC-PL-RECEIPT` to the Identity withdrawal case.

- [Evidence, telemetry and recovery](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg)
  distinguishes operational signals from protected originals. Follow [independent health](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg),
  [protected logging](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg),
  and [authorized restore inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg)
  to the relevant providers and retained resources.
- Follow the [independent monitor guest](../../architecture/generated/trust-and-evidence/IndependentMonitoringPlacement.svg)
  to the management NIC, its local disk for boot and history, and the optional existing-host path.
- In the [collection and custody solution](../../architecture/generated/trust-and-evidence/ProtectedLoggingSolution.svg),
  follow `ca-1` into the [two issuer streams](../deployment/stage-03-logging/README.md#step-3-select-producers).
  The Debian guest owns its journal and optional forwarder. OpenXPKI owns its audit file.
  Each [sender](../../architecture/model/security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml)
  references the source it reads. Follow the [stream collection and flow](../../architecture/model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml)
  to the existing receiver in the EL10 guest and the original on `log-1`'s data disk.
  The [handoff and replay decisions](../../architecture/model/cloud-service-management/operations/ProtectedLoggingFunctionalArchitecture.sysml)
  reuse the enrollment check. Trace them back through [continuity and release](../../architecture/model/cloud-service-management/operations/ProtectedLoggingRequirements.sysml)
  to the [commissioning and custody scenarios](../../architecture/model/cloud-service-management/operations/ProtectedLoggingUseCases.sysml).
  An incomplete selection withholds producer qualification even when one stream passes.
- For the [Services KaaS solution](../../architecture/generated/trust-and-evidence/ObservabilitySolution.svg),
  follow a reader back to the copies eligible for its source and interval. The
  [query and projection decisions](../../architecture/model/cloud-service-management/operations/ObservabilityFunctionalArchitecture.sysml)
  belong to [analysis and ingestion](../../architecture/model/cloud-service-management/operations/ObservabilityLogicalArchitecture.sysml).
  Follow [each requirement](../../architecture/model/cloud-service-management/operations/ObservabilityRequirements.sysml)
  to its [recovery or change scenario](../../architecture/model/cloud-service-management/operations/ObservabilityUseCases.sysml).
  Remove search from the review path and check independent alerts and original recovery again.
- The [Stage 08 native deployment choice](../../architecture/model/cloud-service-management/operations/ObservabilityDeploymentProfiles.sysml)
  selects one central telemetry runtime for each adopted deployment. Both variants take the same Tier 1
  responsibilities and share recovery and original-evidence boundaries. The site records the selected variant
  and its own acceptance evidence.
  [Signal pipelines](../../architecture/generated/trust-and-evidence/ObservabilityPipelinePlacement.svg)
  and [Lab workload placement](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg)
  connect the selected namespaces and queues to their Tier 1 gateways and backends.
- The [dedicated observability VM branch](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedVms.svg)
  provides the alternative to the [Services KaaS profile](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg).
  It realizes Tier 1 ingestion and analysis through seven dedicated guests, local disks and the prepared
  observability network. The [operating guide](../operations/06-resilience/observability.md#figure-observability-vm-operations)
  describes the associated signal routes, selected readers and evidence boundaries.
- [Independent and offsite copies](../../architecture/generated/resilience/OffsiteRecoveryPath.svg)
  follows one selected compatible set into protected offsite custody and back to the same approved
  writer and isolated target. See the [backup and recovery contract](../reference/capabilities/11-operations/04-backup-recovery.md)
  for copy, authority and retention obligations.
- [GitLab component backup](../../architecture/generated/software-delivery/GitLabDataFilesystemBackup.svg)
  follows the existing PostgreSQL, Redis and Gitaly roles through their optional filesystem-mode jobs,
  independent repositories, candidate recovery material and the authorized restore path.
- [Keycloak database file backup](../../architecture/generated/control-services/KeycloakFilesBackup.svg)
  follows the existing database through scoped backup access, a separate NFS claim and qualified
  retained sets. The [isolated restore guide](../operations/06-resilience/recovery/cnpg-files.md)
  owns read-only import, target staging and readiness and data evidence.
- [NetBox database and media recovery](../../architecture/generated/control-services/NetBoxPairedRecovery.svg)
  ties its distinct live database and RWX media to separate backup inputs and a compatible restore pair.
  The [native recovery procedure](../operations/06-resilience/recovery/control-product-inputs.md#4b-add-the-netbox-media-product)
  records media identity and pairs the separate database restore before application cutover.
- Follow the [receiver guest](../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg)
  to its management NIC and dedicated originals disk, the [routing choices](../../architecture/generated/trust-and-evidence/ProtectedLoggingRoutingChoices.svg)
  to the selected TLS endpoint, and the [checkpoint recovery path](../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg)
  to independent backup. These views keep the additional durable receipt obligation explicit.

- [Kubernetes diagnostic metric export](../../architecture/generated/trust-and-evidence/KubernetesDiagnosticRealization.svg)
  follows Services KaaS agents through the Netdata parents to the selected optional scrape,
  existing gateway and two independent metric store writes. The
  [operations sequence](../operations/06-resilience/observability.md#diagnostic-metric-export)
  retains separate parent and metric-store diagnostics.
- [Checkpoint and backup health](../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg)
  follows the two scheduled jobs into their independent success checks and watchdog deadlines.
  The [logging operations guide](../operations/06-resilience/protected-logging.md#figure-logging-health)
  owns the site checks for storage and recorded recovery.

- [Dedicated observability starter placement](../../architecture/generated/trust-and-evidence/ObservabilityInitialPlacementReference.svg)
  maps seven existing guests to their initial Proxmox slots. The runtime view keeps the
  software, network and local-disk contracts. Site placement still needs readback.

- [Verified restore and controlled cutover](../../architecture/generated/resilience/PlatformRecoveryCutover.svg)
  follows the accepted Tier 1 recovery plan to native Job verification, the approved Git
  and Flux writer and the gated return of production networking.

### Offline custody

- Follow the [offline CA ceremony](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg)
  for public-object handoff and [authorized recovery inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg)
  for independent retention. Keep offline custody outside the online hardware and routed-network structure.
- Follow [ceremony environment and custody](../../architecture/generated/trust/CeremonyEnvironmentReference.svg)
  from the connected public builder through the accepted ISO handoff to separate HSM administration and offline ORCA.
- Follow [ORCA original-state custody](../../architecture/generated/trust/OrcaOriginalStateCustody.svg)
  to local disk unlock, root signing authorization and isolated recovery with independent media and keys.
  The planned recovery check follows the original key, CA state and fingerprint through the separate target.

## Review a path before accepting it

| Question | Evidence to inspect |
| --- | --- |
| Does the focused view follow the same subject? | Look up the usage ID, its definition and the actual saved selection. Use explicit bindings for alternate references to the same occurrence. |
| Does the view show the correct ownership and behavior? | Check composition, reference, interface, allocation, flow and satisfaction against the native model. A boundary drawn around several elements needs an explicit engineering interpretation. |
| Which hardware backs the service? | Follow application/runtime to VM or cluster, backing storage, attachment and physical provider. Record open hardware/host selection at the precise handoff. |
| What verifies the obligation? | Follow the case to its subject and requirement, then to the newest attempted result and input revision. A model-level property and a live acceptance test support different conclusions. |
| Can this replace the guide's diagram? | Compare both in the same section at a readable scale. Check named resources, topology, order, choices and purpose. Keep the existing figure visible until its replacement has passed review. |

## References

- [OMG SysML v2 language, including Parts, Allocation, Verification and Views](https://www.omg.org/spec/SysML/2.0/Language/PDF).
- [INCOSE Systems Engineering Vision 2035, model-based practices](https://sevisionweb.incose.org/model-based-practices).
- [SEBoK logical architecture](https://sebokwiki.org/wiki/Logical_Architecture) and [physical architecture](https://sebokwiki.org/wiki/Physical_Architecture).
- [ISO/IEC/IEEE 42010:2022 architecture description](https://www.iso.org/standard/74393.html).
