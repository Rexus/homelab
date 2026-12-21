# Publish architecture views

[Architecture entry](../../architecture/README.md) · [Engineering profile](methodology.md)

The [readiness review](readiness-review.md#current-verification-gates) records current model
validation, configuration screening, view regeneration and the live snapshot evidence. Earlier
refresh records are retained for comparison.

## Contents

- [Ownership and stable links](#ownership-and-stable-links)
- [Publish and check](#publish-and-check)
- [Use SkyView](#use-skyview)
- [Supported scope and remaining work](#supported-scope-and-remaining-work)

## Ownership and stable links

Native files under `architecture/model/` own design intent and typed relationships. The versioned
[overview and Intake drill-down layout](../../scripts/skyview/Homelab.views.json),
[placement layout](../../scripts/skyview/HomelabPlacement.views.json),
[configuration layout](../../scripts/skyview/HomelabConfiguration.views.json),
[Foundation overview layout](../../scripts/skyview/HomelabFoundationReference.views.json),
[Bootstrap guest layout](../../scripts/skyview/BootstrapProductArchitecture.views.json),
[platform use cases](../../scripts/skyview/PlatformUseCases.views.json),
[platform obligations](../../scripts/skyview/PlatformRequirements.views.json),
[guest acceptance and capacity lifecycle](../../scripts/skyview/PlatformFunctionalArchitecture.views.json),
[loss and remaining protection](../../scripts/skyview/PlatformAvailabilityScenarios.views.json),
[service and protection deadlines](../../scripts/skyview/HomelabRecoveryRequirements.views.json),
[Platform solution and Ceph layouts](../../scripts/skyview/PlatformProductArchitecture.views.json) and
[proxy-pair layout](../../scripts/skyview/SoftwareIntakeProxyPair.views.json) select those same native identities.
They may position elements and add tier frames; they must not invent relationships or duplicate obligations.
Native view usages record viewpoints and exposed subjects. SkyView uses its default colours and
standard saved-view files for concrete selection and geometry. Its renderer does not execute all
native view filters.

| Stable view ID | Native view ID | Published file | Primary question |
| --- | --- | --- | --- |
| `system-context` | `HL-VIEW-CONTEXT` | [HomelabSystemContext.svg](../../architecture/generated/HomelabSystemContext.svg) | Which external roles interact with Homelab? |
| `private-cloud-boundary` | `HL-VIEW-PRIVATE-BOUNDARY` | [One organization and its service boundary](../../architecture/generated/HomelabPrivateCloudBoundary.svg) | Who operates the platform, who consumes its services and where can an external provider participate? |
| `system-overall` | `HL-VIEW-OVERALL` | [HomelabSystemOverall.svg](../../architecture/generated/HomelabSystemOverall.svg) | How do consumers, tiered services and shared infrastructure fit together under the cloud's management and security responsibilities? |
| `complete-host-loss-recovery` | `HL-VIEW-COMPLETE-HOST-LOSS-RECOVERY` | [Recovery \| Complete host loss](../../architecture/generated/resilience/PlatformCompleteHostLossRecovery.svg) | Which independent inputs, tier checks, and writer observations qualify manual recovery and a new backup? |
| `software-intake-use-case-coverage` | `HL-VIEW-INTAKE-USE-CASE-COVERAGE` | [Software Intake \| Retrieval goals and proxy checks](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) | Which retrieval cases reach the admission guardrail, Squid and its separate relay and refusal checks? |
| `cluster-ha-maintenance-acceptance` | `HL-VIEW-HA-MAINTENANCE-ACCEPTANCE` | [Availability \| Qualified HA maintenance path](../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg) | Which observations allow cluster maintenance and qualify restored protection? |
| `observability-workload-placement` | `HL-VIEW-OBSERVABILITY-WORKLOAD-PLACEMENT` | [Lab \| Workload telemetry placement](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg) | How are the namespace Service, collector queues and existing gateway connected? |
| `observability-pipeline-placement` | `HL-VIEW-OBSERVABILITY-PIPELINE-PLACEMENT` | [Observability \| Signal pipelines and queue placement](../../architecture/generated/trust-and-evidence/ObservabilityPipelinePlacement.svg) | Where do admitted signals queue, reach both metrics stores and pass to OpenSearch? |
| `availability-running-member-failover` | `HL-VIEW-AVAILABILITY-APP-PHASES` | [Availability \| Running-member failover](../../architecture/generated/resilience/PlatformRunningMemberFailover.svg) | How does the private Control API resume through existing members? |
| `availability-fenced-vm-restart` | `HL-VIEW-AVAILABILITY-RESTART-PHASES` | [Availability \| Fenced VM restart](../../architecture/generated/resilience/PlatformFencedVmRestart.svg) | Which observations allow the original VM to cold-start on a survivor? |
| `availability-planned-live-migration` | `HL-VIEW-AVAILABILITY-LIVE-PHASES` | [Availability \| Planned live migration](../../architecture/generated/resilience/PlatformPlannedLiveMigration.svg) | How does the original running guest move to a qualified host? |
| `platform-availability-mechanisms` | `HL-VIEW-PLATFORM-AVAILABILITY-MECHANISMS` | [Availability \| Live migration, fenced restart and service failover](../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg) | Which provider does each availability mechanism use? |
| `directory-initial-placement` | `HL-VIEW-DIRECTORY-INITIAL` | [Availability \| Illustrative directory placement before failure](../../architecture/generated/resilience/DirectoryInitialPlacement.svg) | Where do the original directory guests run before failure and which host retains recovery capacity? |
| `directory-post-fence-placement` | `HL-VIEW-DIRECTORY-POST-FENCE` | [Availability \| Illustrative directory placement after fencing](../../architecture/generated/resilience/DirectoryPostFencePlacement.svg) | Where do the original directory guests run in the illustrative post-fence case? |
| `control-acknowledged-state-backing` | `HL-VIEW-CONTROL-STATE-BACKING` | [Control \| State backing for API, directory and issuer](../../architecture/generated/resilience/HomelabControlStateBacking.svg) | Which reference components and backing must a Control host-loss trial observe? |
| `delivery-cross-tier-authority` | `HL-VIEW-DELIVERY-CROSS-TIER` | [Delivery \| Independent reconciliation and release scope](../../architecture/generated/software-delivery/CrossTierDeliveryAuthority.svg) | Which actor advances accepted Tier 1 application intent, and which reconciler may apply it? |
| `resource-access-boundaries` | `HL-VIEW-RESOURCE-ACCESS-BOUNDARIES` | [Service access \| Resource authorization boundaries](../../architecture/generated/service-access/ResourceAccessBoundaries.svg) | Which existing responsibilities qualify a protected service operation? |
| `cryptographic-trust-solution` | `HL-VIEW-CRYPTOGRAPHIC-TRUST-SOLUTION` | [Cryptographic Trust \| Certificate authority solution](../../architecture/generated/trust/CryptographicTrustSolution.svg) | Which online services, shared guest resources and independent custody inputs support application trust? |
| `certificate-lifecycle` | `HL-VIEW-CERTIFICATE-LIFECYCLE` | [Certificate renewal and revocation](../../architecture/generated/trust/CertificateLifecycle.svg) | What permits replacement and how is client rejection of the old serial established? |
| `trust-issuer-handoff` | `HL-VIEW-TRUST-ISSUER-HANDOFF` | [Cryptographic Trust \| Issuer readiness and recovery](../../architecture/generated/trust/CryptographicTrustHandoff.svg) | What must an operator demonstrate for initial use and for restoration? |
| `infrastructure-issuer-realization` | `HL-VIEW-INFRASTRUCTURE-ISSUER-REALIZATION` | [Trust \| Infrastructure issuer placement](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg) | Which service processes and shared providers support the selected infrastructure issuer? |
| `original-infrastructure-issuer-recovery` | `HL-VIEW-ISSUER-ORIGINAL-RECOVERY` | [Trust \| Original issuer recovery](../../architecture/generated/trust/OriginalIssuerRecovery.svg) | Which compatible inputs and separate approval let the original infrastructure issuer resume with the approved writer? |
| `infrastructure-issuer-routine-public-objects` | `HL-VIEW-INFRASTRUCTURE-ISSUER-ROUTINE-PUBLIC-OBJECTS` | [Trust \| Routine issuer public objects](../../architecture/generated/trust/InfrastructureIssuerRoutinePublicObjects.svg) | Which public issuer objects reach the existing publication input? |
| `cnpg-claim-storage-and-backing` | `HL-VIEW-CNPG-CLAIM-STORAGE-AND-BACKING` | [Control \| Database claims and backing](../../architecture/generated/control-services/ControlDatabaseClaimStorage.svg) | Which class do the Keycloak and NetBox claims request, and what readback qualifies actual backing? |
| `cnpg-claim-collection-review` | `HL-VIEW-CNPG-CLAIM-COLLECTION` | [Control \| PostgreSQL databases, instances and claims](../../architecture/generated/control-services/ControlDatabaseInstancesAndClaims.svg) | Which application database lives in each PostgreSQL cluster, and how are its repeated instances and claims checked? |
| `secret-access-and-recovery-context` | `HL-VIEW-SECRET-ACCESS-AND-RECOVERY-CONTEXT` | [Trust \| Scoped secret access and independent recovery](../../architecture/generated/trust/ScopedSecretAccessAndRecovery.svg) | How do scoped secret access, independent audit and authorized recovery relate? |
| `control-netbox-cache-workload` | `HL-VIEW-K8S-NETBOX-CACHE` | [Control \| NetBox cache workload](../../architecture/generated/control-services/kubernetes/ControlNetBoxCacheWorkload.svg) | How do the NetBox namespace, headless Service and StatefulSet relate to the cache Pods? |
| `control-netbox-network-dependencies` | `HL-VIEW-K8S-NETBOX-NETWORK` | [Control \| NetBox network dependencies](../../architecture/generated/control-services/kubernetes/ControlNetBoxNetworkDependencies.svg) | Which DNS, ingress, Service and API dependencies must be available to the NetBox deployment? |
| `services-promotion-workload-ownership` | `HL-VIEW-K8S-SERVICES-WORKLOADS` | [Services KaaS \| Promotion workload ownership](../../architecture/generated/software-delivery/kubernetes/ServicesPromotionWorkloadOwnership.svg) | Which namespace and controller own each promotion workload? |
| `services-promotion-network-dependencies` | `HL-VIEW-K8S-SERVICES-NETWORK` | [Services KaaS \| Promotion network dependencies](../../architecture/generated/software-delivery/kubernetes/ServicesPromotionNetworkDependencies.svg) | Which DNS and API paths reach promotion Jobs and the isolated authority? |
| `vault-dedicated-vm-runtime` | `HL-VIEW-VAULT-DEDICATED-VM` | [Vault \| Dedicated VM runtime](../../architecture/generated/control-services/VaultDedicatedVm.svg) | How does the Tier 0 VM serve Vault over TLS and retain Raft state and independent recovery inputs? |
| `vault-transit-unseal-alternative` | `HL-VIEW-TRANSIT-ALTERNATIVE` | [Vault \| Independent Transit unseal alternative](../../architecture/generated/control-services/VaultTransitUnsealRealization.svg) | What must be independently available for the Transit startup alternative? |
| `network-hsm-issuer-alternative` | `HL-VIEW-NETWORK-HSM-ISSUER-ALTERNATIVE` | [Trust \| Optional network HSM issuer path](../../architecture/generated/trust/NetworkHsmIssuerRealization.svg) | How could the existing issuer use a private appliance with separate custody? |
| `infrastructure-trust-chain` | `HL-VIEW-INFRASTRUCTURE-TRUST-CHAIN` | [Trust \| Infrastructure PKI chain evidence](../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg) | How does the accepted offline infrastructure CA chain support the leaf observed by a TLS client? |
| `logging-certificate-enrollment` | `HL-VIEW-LOG-CERTIFICATE-ENROLLMENT` | [Trust \| Logging certificate enrollment](../../architecture/generated/trust/LoggingCertificateEnrollment.svg) | How do protected logging producers enroll through the independent RA and existing issuer? |
| `software-intake-obligations` | `HL-VIEW-SOFTWARE-INTAKE-OBLIGATIONS` | [Software Intake \| Roles and obligations](../../architecture/generated/software-intake/SoftwareIntakeObligations.svg) | Who owns admission, publisher verification, independent recovery and independent network enforcement? |
| `platform-baseline-lifecycle` | `HL-VIEW-PLATFORM-BASELINE-LIFECYCLE` | [Shared Platform \| Managed Linux baseline lifecycle](../../architecture/generated/platform/hosting/PlatformBaselineLifecycle.svg) | Which qualification authorizes a new VM and what remains after a successor replaces the source? |
| `managed-linux-template` | `HL-VIEW-MANAGED-LINUX` | [Platform \| Reusable Linux template and guest](../../architecture/generated/platform/hosting/ManagedLinuxTemplate.svg) | Which parts belong to the approved source and which belong to each managed guest? |
| `cache-full-clones` | `HL-VIEW-CACHE-CLONES` | [Stage 1 \| Cache full-clone deployment](../../architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg) | Which template supplies the two independent VM boot disks and what does each VM own? |
| `cache-guest-realization` | `HL-VIEW-CACHE-GUEST-REALIZATION` | [Stage 1 \| Cache guest realization](../../architecture/generated/software-intake/SoftwareIntakeCacheGuestRealization.svg) | How does each guest use its services, disks, network settings and prepared VNet port? |
| `cache-host-placement` | `HL-VIEW-CACHE-HOST-PLACEMENT` | [Stage 1 \| Cache host separation](../../architecture/generated/software-intake/SoftwareIntakeCacheHostPlacement.svg) | Which physical hosts initially run the two guests and which Proxmox HA rule keeps them apart? |
| `platform-reference-attachments` | `HL-VIEW-PLATFORM-NETWORK-ATTACHMENTS` | [Shared Platform \| Selected network attachments across tiers](../../architecture/generated/platform/networking/PlatformReferenceNetworkAttachments.svg) | Which networks do selected guest and cluster deployments consume? |
| `platform-reference-network-plan` | `HL-VIEW-PLATFORM-NETWORK-PLAN` | [Shared Platform \| Reference networks by protection zone](../../architecture/generated/platform/networking/PlatformReferenceNetworkPlan.svg) | Which named networks belong to each protection zone? |
| `foundation-network-commissioning-order` | `HL-VIEW-FOUNDATION-NETWORK-COMMISSIONING-ORDER` | [Foundation network \| Commissioning and verification order](../../architecture/generated/platform/networking/FoundationNetworkCommissioningOrder.svg) | What is the Tier 0 commissioning and verification sequence? |
| `foundation-network-commissioning-path` | `HL-VIEW-FOUNDATION-NETWORK-COMMISSIONING-PATH` | [Foundation network \| Commissioning paths](../../architecture/generated/platform/networking/FoundationNetworkCommissioning.svg) | How does independent gateway control prepare ordinary-client and Proxmox attachments? |
| `three-host-placement` | `HL-VIEW-PLACEMENT` | [HomelabThreeHostPlacement.svg](../../architecture/generated/HomelabThreeHostPlacement.svg) | Where are the declared KaaS and selected Control stateful members allocated across the three hosts? |
| `configuration-design` | `HL-VIEW-CONFIGURATION` | [HomelabConfigurationDesign.svg](../../architecture/generated/HomelabConfigurationDesign.svg) | Which independent counts, placement vectors and resilience predicates define an eligible configuration? |
| `deployment-reference-order` | `HL-VIEW-DEPLOYMENT-ORDER` | [Deployment order](../../architecture/generated/deployment/HomelabDeploymentOrder.svg) | What does Foundation and each numbered stage make available, and in what order? |
| `intake-commissioning` | `HL-VIEW-INTAKE-INCREMENTS` | [Return to Software Intake after trust](../../architecture/generated/deployment/SoftwareIntakeCommissioning.svg) | When can retrieval start and which later checks allow verified publication? |
| `intake-continuity` | `HL-VIEW-INTAKE-CONTINUITY` | [Software Intake \| Operating without Tier 2](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg) | What keeps operating, what must wait and what does a restore or return to service require? |
| `foundation-bootstrap-reference` | `HL-VIEW-FOUNDATION-REFERENCE` | [Foundation ready for IaC](../../architecture/generated/foundation/HomelabFoundationReference.svg) | How does an authorized workstation prepare the platform through the execution host? |
| `foundation-bootstrap-guest-realization` | `HL-VIEW-FOUNDATION-BOOTSTRAP-GUEST-REALIZATION` | [Foundation bootstrap \| boot-1 guest realization](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg) | How does the manually cloned bootstrap guest reach platform services and retain independent recovery? |
| `tier-repository-ownership` | `HL-VIEW-TIER-OWNERSHIP` | [Tier repository ownership](../../architecture/generated/change-management/HomelabTierOwnership.svg) | Which tier repositories own resources and state, and what can shared code do? |
| `software-intake-logical` | `HL-VIEW-SOFTWARE-INTAKE-LOGICAL` | [SoftwareIntakeLogicalView.svg](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg) | Which reusable roles and interfaces provide controlled retrieval? |
| `cache-service` | `HL-VIEW-CACHE-SERVICE` | [Stage 1 \| Cache members and recovery](../../architecture/generated/software-intake/SoftwareIntakeCacheService.svg) | Which failure and recovery obligations govern the reusable cache group? |
| `controlled-proxy-pair` | `HL-VIEW-CONTROLLED-PROXY-PAIR` | [Stage 1 \| Cache solution](../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg) | Which network owns the Cache VIP, how do both NICs attach and where do Squid, keepalived and each local cache run? |
| `hsm-client-path` | `HL-VIEW-HSM-CLIENT-PATH` | [HomelabHsmAccess.svg](../../architecture/generated/trust/HomelabHsmAccess.svg) | How does an authorized client reach a host-bound PKCS#11 provider? |
| `usb-provider-members-and-recovery` | `HL-VIEW-USB-PROVIDER-MEMBERS-AND-RECOVERY` | [Trust \| USB provider members and recovery](../../architecture/generated/trust/HomelabHsmRecovery.svg) | Which provider and custody relationships qualify use of a recovered or alternate endpoint? |
| `local-usb-issuer` | `HL-VIEW-LOCAL-USB-ISSUER` | [Trust \| Single local USB issuer](../../architecture/generated/trust/LocalUsbIssuerRealization.svg) | How does the existing issuer use one local USB token and recover its original key and issuer state? |
| `usb-hsm-internals` | `HL-VIEW-USB-HSM-INTERNALS` | [HomelabUsbHsm.svg](../../architecture/generated/trust/HomelabUsbHsm.svg) | Where do the signing API, hardware provider and protected key operations sit in the USB HSM design? |
| `offline-ca-ceremony` | `HL-VIEW-OFFLINE-CA-CEREMONY` | [HomelabOfflineCertificateAuthority.svg](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg) | What crosses the offline root boundary during subordinate enrollment? |
| `runtime-service-trust` | `HL-VIEW-RUNTIME-SERVICE-TRUST` | [HomelabRuntimeTrust.svg](../../architecture/generated/service-access/HomelabRuntimeTrust.svg) | How does the client verify the identity presented by the serving endpoint after enrollment? |
| `shared-platform-providers` | `HL-VIEW-PLATFORM-PROVIDERS` | [Shared platform providers](../../architecture/generated/platform/SharedPlatformProviders.svg) | Which execution, storage, network and physical backing roles serve the tiers? |
| `shared-platform-solution` | `HL-VIEW-PLATFORM-SOLUTION` | [Shared Platform \| Platform solution](../../architecture/generated/platform/SharedPlatformSolution.svg) | How does Tier 0 provision guests and keep the members of each protected group on independent hosts? |
| `surviving-hardware` | `HL-VIEW-SURVIVING-HARDWARE` | [Shared Platform \| Size the surviving hardware](../../architecture/generated/platform/hosting/SurvivingHardware.svg) | Can the surviving hardware carry the selected guest and storage demand with growth? |
| `ceph-host-deployment` | `HL-VIEW-CEPH-DEPLOYMENT` | [Shared Platform \| Ceph deployment by host](../../architecture/generated/platform/hosting/CephHostDeployment.svg) | Which hosts own the monitors, manager pair and OSDs, and which host networks connect them? |
| `combined-workload-capacity` | `HL-VIEW-COMBINED-CAPACITY` | [Shared Platform \| Select topology and check workload capacity](../../architecture/generated/platform/hosting/CombinedWorkloadCapacity.svg) | Can the selected hosts carry all workloads together during normal operation, a host loss and planned maintenance? |
| `host-maintenance-window` | `HL-VIEW-HOST-MAINTENANCE-WINDOW` | [Shared Platform \| Maintain one host with HA](../../architecture/generated/platform/hosting/HostMaintenanceWindow.svg) | Which hosts remain during a planned drain and what must be verified before continuing? |
| `platform-use-case-coverage` | `HL-VIEW-PLATFORM-USE-CASES` | [Shared Platform \| Use cases](../../architecture/generated/platform/PlatformUseCaseCoverage.svg) | Who requests capacity, checks placement and assesses recovery? |
| `platform-obligations` | `HL-VIEW-PLATFORM-OBLIGATIONS` | [Shared Platform \| Obligations](../../architecture/generated/platform/PlatformObligations.svg) | Which checks apply to every guest and which apply to a protected group? |
| `platform-guest-provisioning` | `HL-VIEW-PLATFORM-GUEST-PROVISIONING` | [Shared Platform \| Guest provisioning and acceptance](../../architecture/generated/platform/PlatformGuestProvisioning.svg) | When may a guest be created and released for configuration? |
| `platform-protected-capacity` | `HL-VIEW-PLATFORM-PROTECTED-CAPACITY` | [Shared Platform \| Protected capacity lifecycle](../../architecture/generated/platform/PlatformProtectedCapacity.svg) | When can the platform admit, withdraw and restore a capacity claim? |
| `platform-degradation` | `HL-VIEW-PLATFORM-DEGRADATION` | [Resilience \| Degradation and remaining protection](../../architecture/generated/resilience/PlatformDegradation.svg) | What survives the loss of one publisher, cache VM or physical host? |
| `service-protection-restoration` | `HL-VIEW-SERVICE-PROTECTION-RESTORATION` | [Resilience \| Service and protection restoration](../../architecture/generated/resilience/ServiceAndProtectionRestoration.svg) | How do the two milestones determine the historical SLA verdict? |
| `platform-guest-examples` | `HL-VIEW-PLATFORM-GUEST-EXAMPLES` | [Shared Platform \| Guest provisioning examples](../../architecture/generated/platform/PlatformGuestExamples.svg) | How do the cache pair and publication worker reuse one provisioning behavior? |
| `delegated-provisioning` | `HL-VIEW-DELEGATED-PROVISIONING` | [Delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg) | Who controls the baseline, guest lifecycle and capacity for each tier? |
| `vmid-full-clone-cutover` | `HL-VIEW-VMID-FULL-CLONE-CUTOVER` | [Platform \| VMID full-clone cutover](../../architecture/generated/change-management/VmidFullCloneCutover.svg) | How does the owning tier accept a full clone while preserving the original as a rollback target? |
| `availability-post-rejoin-placement` | `HL-VIEW-AVAILABILITY-POST-REJOIN` | [Availability \| Placement after a host rejoins](../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg) | Which independent controls can move an enrolled guest after a node rejoins? |
| `proxmox-host-management-ssh` | `HL-VIEW-PROXMOX-HOST-MGMT` | [Shared platform \| Direct Proxmox host management](../../architecture/generated/platform/hosting/ProxmoxHostManagementReference.svg) | How does the approved Tier 0 execution host establish and verify direct Proxmox SSH access? |
| `platform-recovery-cutover` | `HL-VIEW-PLATFORM-RECOVERY-CUTOVER` | [Recovery \| Verified restore and controlled cutover](../../architecture/generated/resilience/PlatformRecoveryCutover.svg) | Which verified receipts allow the approved writer and production connectivity to resume? |
| `observability-dedicated-vm-initial-placement` | `HL-VIEW-OBS-VM-INITIAL-PLACEMENT` | [Observability \| Dedicated VM initial placement](../../architecture/generated/trust-and-evidence/ObservabilityInitialPlacementReference.svg) | Where does the optional Stage 08 starter initially place the seven modeled guests? |
| `software-issuer-key-custody` | `HL-VIEW-SOFTWARE-ISSUER-KEY-CUSTODY` | [Trust \| Software issuer key custody](../../architecture/generated/trust/SoftwareIssuerKeyRealization.svg) | Which original disk, public identity and independently held credentials does software signing recovery require? |
| `vmid-allocation-convention` | `HL-VIEW-VMID-ALLOCATION` | [Shared platform \| VMID allocation and retained identity](../../architecture/generated/change-management/HomelabVmidAllocationReference.svg) | How do owners qualify guest and template numbering without replacing existing identities? |
| `control-write-coverage` | `HL-VIEW-CONTROL-WRITE-COVERAGE` | [Control write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg) | Which eight datasets have distinct successful-write boundaries? |
| `protected-evidence-receipt` | `HL-VIEW-PROTECTED-EVIDENCE-RECEIPT` | [Protected evidence receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) | Which terminal event and correlated receipt cross the independent logging boundary? |
| `logging-and-telemetry` | `HL-VIEW-LOGGING-AND-TELEMETRY` | [Logging and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) | Who owns protected originals, derived queries and compatible recovery copies? |
| `observability-kubernetes-diagnostic-export` | `HL-VIEW-KAAS-DIAGNOSTIC-EXPORT` | [Observability \| Kubernetes diagnostic metric export](../../architecture/generated/trust-and-evidence/KubernetesDiagnosticRealization.svg) | How does the Kubernetes diagnostic export reach both metric stores? |
| `protected-logging-job-health` | `HL-VIEW-PROTECTED-LOGGING-JOB-HEALTH` | [Protected logging \| Checkpoint and backup health](../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg) | Which checkpoints and backup checks can report success and who observes missed deadlines? |
| `protected-source-response` | `HL-VIEW-PROTECTED-SOURCE-RESPONSE` | [Protected logging \| From producer trust to an independent alert](../../architecture/generated/trust-and-evidence/ProtectedSourceResponse.svg) | What connects a reviewed producer identity to retained evidence and an independent response? |
| `published-tls-qualification` | `HL-VIEW-PUBLISHED-TLS-QUALIFICATION` | [Public edge \| Qualify both TLS hops and signature paths](../../architecture/generated/service-access/PublishedTlsQualification.svg) | How are negotiation and signatures qualified independently on each hop? |
| `windows-identity-compatibility-options` | `HL-VIEW-WINDOWS-IDENTITY-COMPATIBILITY` | [Identity \| Optional Windows compatibility](../../architecture/generated/control-services/WindowsIdentityCompatibilityReference.svg) | When is Windows service interoperability enough and what needs a domain extension? |
| `verified-software-publication` | `HL-VIEW-VERIFIED-SOFTWARE-PUBLICATION` | [Verified software publication](../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg) | Where does Tier 1 qualify and publish content, and who verifies it independently? |
| `verified-publication-guest-realization` | `HL-VIEW-VERIFIED-PUBLICATION-GUEST` | [Intake guest and platform backing](../../architecture/generated/software-intake/VerifiedPublicationGuestRealization.svg) | How does the worker reach its cloned boot disk, separate publication storage and Delivery edge? |
| `approved-artifact-delivery` | `HL-VIEW-APPROVED-ARTIFACT-DELIVERY` | [Approved artifact delivery](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) | Which authorities publish, authorize and retrieve an approved OCI digest? |
| `registry-publication-retrieval` | `HL-VIEW-ARTIFACT-REGISTRY-AUTHORITY` | [Registry publication and retrieval](../../architecture/generated/software-delivery/ArtifactRegistryAuthority.svg) | Which approved clients publish and retrieve versions at the registry boundary? |
| `identity-reference-deployment` | `HL-VIEW-IDENTITY-REFERENCE-DEPLOYMENT` | [Identity Reference Deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) | Where do the reference directory, identity provider and its database run, and which paths join them? |
| `identity-passwordless-access` | `HL-VIEW-IDENTITY-FACTORS` | [Identity \| Passwordless sign-in and elevation](../../architecture/generated/control-services/PasswordlessAccess.svg) | Which registrations and authorities distinguish ordinary use from administrator approval? |
| `identity-host-administration` | `HL-VIEW-IDENTITY-SSH` | [Identity \| SSH routes and target privileges](../../architecture/generated/control-services/HostAdministration.svg) | Which routes reach each tier and where does the host enforce privileges? |
| `identity-workstation-issuance` | `HL-VIEW-IDENTITY-ISSUE` | [Identity \| Workstation proof and SSH issuance](../../architecture/generated/control-services/WorkstationIssuance.svg) | Which user and device proofs authorize listener certificates? |
| `identity-administrator-elevation` | `HL-VIEW-IDENTITY-ELEVATION` | [Identity \| Controlled administrator elevation](../../architecture/generated/control-services/AdministratorElevation.svg) | How does an admitted user switch accounts and obtain one narrowly scoped command permit? |
| `identity-withdrawal` | `HL-VIEW-IDENTITY-WITHDRAWAL` | [Identity \| Withdrawal and session termination](../../architecture/generated/control-services/IdentityWithdrawal.svg) | Which owners must confirm denial and session closure by their deadlines? |
| `withdrawal-receipts` | `HL-VIEW-WITHDRAWAL-RECEIPTS` | [Identity \| Withdrawal receipts](../../architecture/generated/control-services/WithdrawalReceipts.svg) | Which original and independent receipt establish each realm and workstation withdrawal? |
| `target-receipts` | `HL-VIEW-TARGET-RECEIPTS` | [Identity \| Target receipts](../../architecture/generated/control-services/TargetReceipts.svg) | Which target decision releases one transition and which evidence confirms login closure? |
| `identity-protected-evidence` | `HL-VIEW-IDENTITY-EVIDENCE` | [Identity \| Protected access evidence](../../architecture/generated/control-services/IdentityProtectedEvidence.svg) | Which journal or pod collector carries each decision to its protected original? |
| `identity-audited-retirement` | `HL-VIEW-AUDITED-RETIREMENT` | [Identity \| Independent retirement receipt](../../architecture/generated/trust-and-evidence/IndependentRetirementReceipt.svg) | Which owner and independent records must agree before the broker reports retirement? |
| `issuer-receipt` | `HL-VIEW-ISSUER-RECEIPT` | [Trust \| Issuer receipt and leaf release](../../architecture/generated/trust/IssuerReceipt.svg) | Which original, confirmation and current certificate status allow release? |
| `protected-logging-sensitive` | `HL-VIEW-SENSITIVE` | [Protected logging \| Security-sensitive operations](../../architecture/generated/trust-and-evidence/SensitiveOperationCoverage.svg) | Which Identity and issuer decisions require independent evidence before acknowledgment? |
| `identity-human-enrollment` | `HL-VIEW-IDENTITY-ENROLL` | [Identity \| Workstation and WebAuthn enrollment](../../architecture/generated/control-services/HumanEnrollment.svg) | Which credentials and controls protect ordinary sign-in at each verifier? |
| `private-kubernetes-api-endpoint` | `HL-VIEW-PRIVATE-KUBERNETES-API-ENDPOINT` | [Private Control Kubernetes API Endpoint](../../architecture/generated/platform/kubernetes/HomelabPrivateApiEndpoint.svg) | How does the private Control API VIP reach Control KaaS through independent gateways? |
| `private-api-gateway-backing` | `HL-VIEW-PRIVATE-API-GATEWAY-BACKING` | [Private Control API \| Gateway placement and VIP recovery](../../architecture/generated/platform/kubernetes/PrivateApiGatewayBacking.svg) | Which hosts run the two gateway examples and how does the private VIP recover after one gateway fails? |
| `published-service-reference` | `HL-VIEW-PUBLISHED-SERVICE-REFERENCE` | [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg) | How do a configured VIP and the Tier 2 edge pool publish one approved application origin? |
| `service-continuity-review` | `HL-VIEW-SERVICE-CONTINUITY` | [Homelab \| Service continuity across tiers](../../architecture/generated/resilience/ServiceContinuityReview.svg) | Which operation, change and tier recovery checks apply to one selected service baseline? |
| `lab-application-access` | `HL-VIEW-LAB-APPLICATION-ACCESS` | [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg) | Which ingress, release and isolation boundaries apply to the reference Lab application? |
| `lab-workload-runtime` | `HL-VIEW-LAB-RUNTIME` | [Lab KaaS \| Private application execution](../../architecture/generated/lab-environments/LabWorkloadRuntime.svg) | How does a private request reach the selected revision, and who uses the TLS Secret, reader grant and workload identity? |
| `lab-workload-handoff` | `HL-VIEW-LAB-HANDOFF` | [Lab KaaS \| Application handoff checks](../../architecture/generated/lab-environments/LabWorkloadHandoff.svg) | What evidence must the operator reconcile before accepting the selected release? |
| `public-certificate-distribution` | `HL-VIEW-PUBLIC-CERTIFICATE-DISTRIBUTION` | [Optional Public Certificate Distribution](../../architecture/generated/service-access/PublicCertificateDistribution.svg) | Where does the Tier 2 controller order and deploy the public leaf, and where does the public challenge arrive? |
| `delivery-flux-authority` | `HL-VIEW-DELIVERY-FLUX-AUTHORITY` | [Tier 1 delivery authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) | Which Tier 1 actor can advance each source and reconcile the accepted revision? |
| `delivery-promotion-boundary` | `HL-VIEW-DELIVERY-PROMOTION-BOUNDARY` | [Tier 1 Delivery \| Promotion credential boundary](../../architecture/generated/software-delivery/TierOnePromotionBoundary.svg) | Which Job reaches the isolated promotion authority and who owns the application Git write? |
| `delivery-gitlab-runtime` | `HL-VIEW-DELIVERY-GITLAB-RUNTIME` | [GitLab reference placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) | Where does GitLab run, and which independently operated data and identity services does it use? |
| `gitlab-standalone-vm` | `HL-VIEW-GITLAB-VM-STANDALONE` | [Standalone GitLab VM \| Service and live data](../../architecture/generated/software-delivery/GitLabStandaloneVm.svg) | How does the standalone GitLab option connect approved clients and keep persistent state? |
| `delivery-ci-execution` | `HL-VIEW-DELIVERY-CI-EXECUTION` | [Build execution boundaries](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg) | How are general CI jobs and optional privileged infrastructure execution separated? |
| `delivery-kubernetes-job-image-start` | `HL-VIEW-DELIVERY-KUBERNETES-JOB-IMAGE-START` | [Kubernetes runner \| Job image startup](../../architecture/generated/software-delivery/KubernetesJobImageStart.svg) | Which runtime starts the approved Kubernetes job image? |
| `protected-control-node-collection` | `HL-VIEW-PROTECTED-CONTROL-NODE-COLLECTION` | [Protected logging \| Control node collectors](../../architecture/generated/trust-and-evidence/ProtectedControlNodeCollection.svg) | How do the Control nodes submit bounded local records to the existing receiver? |
| `protected-log-producer-scope` | `HL-VIEW-PROTECTED-LOG-PRODUCER-SCOPE` | [Protected logging \| Authenticated producers and readers](../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg) | How does the receiver bind an enrolled producer to the allowed reader scope? |
| `tier-guest-provisioning-inputs` | `HL-VIEW-TIER-GUEST-INPUTS` | [Guest provisioning \| One tier-owned input set](../../architecture/generated/deployment/TierGuestProvisioningInputs.svg) | How do both tools use the same tier-owned inputs for the guide guest? |
| `lab-runtime-profiles` | `HL-VIEW-LAB-RUNTIME-PROFILES` | [Lab \| Independent workload deployment roots](../../architecture/generated/lab-environments/LabRuntimeProfiles.svg) | Which deployment roots realize direct Linux guests and Lab KaaS, and how do their example networks and execution authority differ? |
| `linux-guest-deployment-state` | `HL-VIEW-LINUX-GUEST-DEPLOYMENT-STATE` | [Linux guest deployment \| State and configuration handoff](../../architecture/generated/deployment/LinuxGuestDeploymentState.svg) | When can the owning tier retry configuration without applying an already completed plan again? |
| `delivery-argocd-scoped-application` | `HL-VIEW-ARGO-SCOPED-APP` | [Tier 1 Delivery \| Argo CD scoped application alternative](../../architecture/generated/software-delivery/ArgoCdApplicationRealization.svg) | What existing services and scope does the optional local GitOps controller use? |
| `general-podman-runner-vm` | `HL-VIEW-PODMAN-RUNNER-VM` | [General Podman runner VM \| Job and artifact boundaries](../../architecture/generated/software-delivery/GeneralPodmanRunnerVm.svg) | Where does the general Podman runner execute and which services and platform resources does it use? |
| `ceph-osd-physical-backing` | `HL-VIEW-CEPH-OSD-PHYSICAL-BACKING` | [Ceph OSD backing and physical media](../../architecture/generated/platform/CephOsdPhysicalBacking.svg) | Which extents and devices back each host’s OSDs, and what remains a site selection? |
| `guest-attachment-variants` | `HL-VIEW-GUEST-ATTACHMENT-VARIANTS` | [Tagged bridge and SDN VNet](../../architecture/generated/platform/ProxmoxGuestAttachmentVariants.svg) | Which element owns VLAN tagging and the guest network in each attachment variant? |
| `protected-infrastructure-runner` | `HL-VIEW-PROTECTED-INFRASTRUCTURE-RUNNER` | [Protected infrastructure runner and recovery](../../architecture/generated/software-delivery/ProtectedInfrastructureRunner.svg) | Where does the selected trusted runner execute, obtain scoped credentials, keep state and recover? |
| `delivery-spinnaker-recovery` | `HL-VIEW-DELIVERY-SPINNAKER-RECOVERY` | [Spinnaker runtime and recovery](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) | Where does Spinnaker retain its state, and how does the file-backup path recover it? |
| `delivery-harbor-runtime` | `HL-VIEW-DELIVERY-HARBOR-RUNTIME` | [Harbor registry reference](../../architecture/generated/software-delivery/HarborRegistryReference.svg) | Which endpoint, services and retained datasets support scoped OCI access? |
| `delivery-boot-image-publication` | `HL-VIEW-DELIVERY-BOOT-IMAGE-PUBLICATION` | [Boot image publication](../../architecture/generated/software-delivery/BootImagePublication.svg) | How does a candidate bootable disk become an approved Tier 0 template? |
| `observability-solution` | `HL-VIEW-OBSERVABILITY-SOLUTION` | [Services KaaS solution](../../architecture/generated/trust-and-evidence/ObservabilitySolution.svg) | Which stores and readers serve approved signals while Tier 0 retains custody and independent monitoring? |
| `observability-signal-paths` | `HL-VIEW-OBSERVABILITY-SIGNAL-PATHS` | [Approved signal paths](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) | Where do approved operational signals go, and where does protected evidence retain separate authority? |
| `observability-reader-paths` | `HL-VIEW-OBSERVABILITY-READER-PATHS` | [Authorized observability readers](../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) | Which authorization and query paths serve metrics readers and search readers? |
| `log-and-trace-queries` | `HL-VIEW-LOG-AND-TRACE-QUERIES` | [Log and trace queries](../../architecture/generated/trust-and-evidence/ObservabilityLogAndTraceQueries.svg) | How does OpenSearch Dashboards query its approved OpenSearch indices? |
| `observability-workload-export` | `HL-VIEW-OBSERVABILITY-WORKLOAD-EXPORT` | [Lab workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg) | How do scoped Lab signals pass through the namespace collector to central Tier 1 ingestion? |
| `independent-health-runtime` | `HL-VIEW-INDEPENDENT-HEALTH-RUNTIME` | [Independent health runtime](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg) | How do target alerts and detector-liveness alerts reach an operator when ordinary telemetry is unavailable? |
| `observability-deployment-profiles` | `HL-VIEW-OBS-DEPLOYMENT-PROFILES` | [Observability \| Deployment profiles](../../architecture/generated/trust-and-evidence/ObservabilityDeploymentProfiles.svg) | How do two alternative deployments realize the same Tier 1 telemetry work? |
| `dedicated-observability-vms` | `HL-VIEW-OBS-VM-DEDICATED` | [Dedicated observability VMs \| Runtime and local state](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedVms.svg) | Where do the dedicated Tier 1 signal, query and diagnostic services and their data disks run? |
| `independent-monitoring-placement` | `HL-VIEW-INDEPENDENT-MONITORING-PLACEMENT` | [Independent monitoring \| Guest and network placement](../../architecture/generated/trust-and-evidence/IndependentMonitoringPlacement.svg) | How does the independent Tier 0 monitor attach to management and retain its local history? |
| `orca-original-state-custody` | `HL-VIEW-ORCA-CUSTODY` | [Trust \| ORCA original-state custody](../../architecture/generated/trust/OrcaOriginalStateCustody.svg) | Which independent authorizations govern volume unlock, use of the root key and original-state recovery? |
| `ceremony-environment-reference` | `HL-VIEW-CEREMONY-ENVIRONMENT` | [Trust \| Ceremony environment and custody](../../architecture/generated/trust/CeremonyEnvironmentReference.svg) | Which public tools can pass from connected preparation to each local ceremony and which custody stays separate? |
| `independent-openbao-signing` | `HL-VIEW-INDEPENDENT-OPENBAO-SIGNING` | [Trust \| Independent OpenBao signing](../../architecture/generated/trust/OpenBaoSigningReference.svg) | How does the optional signing API reach its eligible members and retain separate service and key recovery? |
| `dedicated-observability-delivery` | `HL-VIEW-OBS-VM-DELIVERY` | [Dedicated observability VMs \| Metrics and search delivery](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedDelivery.svg) | Which VictoriaMetrics and OpenSearch endpoints does each dedicated gateway have configured? |
| `protected-logging-reference-path` | `HL-VIEW-PROTECTED-LOGGING-REFERENCE-PATH` | [Protected logging reference path](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg) | Where are protected originals retained in the reference, and how do completed checkpoint copies cross to the NAS? |
| `authorized-recovery-path` | `HL-VIEW-AUTHORIZED-RECOVERY-PATH` | [Authorized recovery inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg) | How does the affected tier’s approved writer obtain a compatible independent copy and verify an isolated restore? |
| `gitlab-data-filesystem-backup` | `HL-VIEW-GITLAB-DATA-BACKUP` | [GitLab data VMs \| Cold component copies to NAS](../../architecture/generated/software-delivery/GitLabDataFilesystemBackup.svg) | How do separately owned GitLab components create cold snapshots in independent NAS repositories? |
| `keycloak-files-backup` | `HL-VIEW-KEYCLOAK-FILES-BACKUP` | [Control \| Keycloak database file backup](../../architecture/generated/control-services/KeycloakFilesBackup.svg) | How does the file-mode backup job retain complete sets outside the live Keycloak database? |
| `offsite-recovery-path` | `HL-VIEW-OFFSITE-RECOVERY-PATH` | [Recovery \| Independent and offsite copies](../../architecture/generated/resilience/OffsiteRecoveryPath.svg) | How is the offsite set kept and selected if the first backup location is lost? |
| `keycloak-files-recovery` | `HL-VIEW-KEYCLOAK-FILES-RECOVERY` | [Control \| Keycloak database file recovery](../../architecture/generated/control-services/KeycloakFilesRecovery.svg) | How is one selected Keycloak set restored, checked and handed over through an isolated target? |
| `netbox-paired-recovery` | `HL-VIEW-NETBOX-PAIRED-RECOVERY` | [Control \| NetBox database and media recovery](../../architecture/generated/control-services/NetBoxPairedRecovery.svg) | Which separately retained NetBox recovery points are selected and checked together before application cutover? |
| `infrastructure-issuer-obligations` | `HL-VIEW-INFRASTRUCTURE-ISSUER-OBLIGATIONS` | [Infrastructure issuer roles and obligations](../../architecture/generated/trust/HomelabIssuerObligations.svg) | How does OpenXPKI realize the issuing authority and where does acceptance depend on separate signing and protected logging? |
| `proxmox-dual-network-underlay` | `HL-VIEW-PROXMOX-HOST-UNDERLAY` | [Proxmox switched host networking](../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg) | How do member NICs, bonds and bridges carry two separate Corosync paths, and which host VLAN owns the default route? |
| `proxmox-direct-ceph-fabric` | `HL-VIEW-DIRECT-CEPH-FABRIC` | [Shared Platform \| Optional direct Ceph storage fabric](../../architecture/generated/platform/networking/ProxmoxDirectCephFabric.svg) | Which peer NICs and cables form the direct storage mesh, and which two Ceph paths require separate qualification? |
| `vault-persistence-and-placement` | `HL-VIEW-VAULT-PERSISTENCE-AND-PLACEMENT` | [Vault claims, CSI and proposed physical placement](../../architecture/generated/control-services/VaultPersistenceAndPlacement.svg) | How do Vault's separate claims use the selected block class, and how would the proposed Raft backing reach physical hosts? |
| `vault-audit-delivery-and-acceptance` | `HL-VIEW-VAULT-AUDIT-DELIVERY-AND-ACCEPTANCE` | [Vault audit delivery and independent acceptance](../../architecture/generated/control-services/VaultAuditDeliveryAndAcceptance.svg) | Which audit evidence is retained locally or forwarded, and what must an audit-required Vault write wait for before success? |
| `public-edge-guest-realization` | `HL-VIEW-PUBLIC-EDGE-GUEST` | [Public edge guest and platform backing](../../architecture/generated/service-access/PublicEdgeGuestRealization.svg) | How does a reference edge VM host the listener and VIP software, and which shared resources does it use? |
| `identity-guest-realization` | `HL-VIEW-IDENTITY-GUEST-REALIZATION` | [Dedicated FreeIPA guests](../../architecture/generated/control-services/IdentityGuestRealization.svg) | How do the existing directory primary and replica reach the approved EL image, network, guest disks, and Proxmox providers? |
| `protected-logging-receiver` | `HL-VIEW-PROTECTED-LOGGING-RECEIVER` | [Protected logging receiver guest](../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg) | How does log-1 host syslog-ng, attach to the management network and preserve originals on a separate local disk? |
| `protected-logging-routing` | `HL-VIEW-PROTECTED-LOGGING-ROUTING` | [Protected logging receiver and routing choices](../../architecture/generated/trust-and-evidence/ProtectedLoggingRoutingChoices.svg) | Which endpoint does the supplied sender use, and which unselected integrations can add sender redundancy or a shared endpoint? |
| `protected-logging-solution` | `HL-VIEW-PROTECTED-LOGGING-SOLUTION` | [Collection and custody](../../architecture/generated/trust-and-evidence/ProtectedLoggingSolution.svg) | Where are the early issuer records, enrolled stream and retained originals? |
| `protected-logging-producer` | `HL-VIEW-PROTECTED-LOGGING-PRODUCER` | [Issuer journal and audit streams](../../architecture/generated/trust-and-evidence/ProtectedLoggingProducer.svg) | Which local source does each sender read and where does log-1 retain its original? |
| `protected-checkpoint-recovery` | `HL-VIEW-PROTECTED-CHECKPOINT-RECOVERY` | [Protected logging original custody and checkpoint recovery](../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg) | Where are regulatory originals, completed checkpoint copies and independent backups retained, and what is required separately for a durable receipt? |
| `public-edge-clone-provenance` | `HL-VIEW-PUBLIC-EDGE-CLONE-PROVENANCE` | [Public edge approved template and cloned guest](../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg) | Which boot image and device defaults does the template supply, and what does the cloned VM own and configure? |
| `public-edge-template-contents` | `HL-VIEW-PUBLIC-EDGE-TEMPLATE-CONTENTS` | [Public edge approved Linux template contents](../../architecture/generated/service-access/PublicEdgeTemplateContents.svg) | Which approved OS and selected guest-agent package does the stopped template contain? |
| `boot-integrity-key-protection` | `HL-VIEW-BOOT-INTEGRITY-KEY-PROTECTION` | [Boot integrity, service trust and protected keys](../../architecture/generated/trust/HomelabBootIntegrityAndKeyProtection.svg) | Which independent boot, unlock, identity and custody decisions protect a running system? |
| `control-talos-vm-realization` | `HL-VIEW-CONTROL-TALOS-VM-REALIZATION` | [Signed Talos Control VM](../../architecture/generated/platform/kubernetes/ControlKaasTalosVmRealization.svg) | Where do the guest, disks, EFI, vTPM, network and signed boot inputs run? |
| `kubernetes-cluster-provisioning` | `HL-VIEW-KUBERNETES-CLUSTER-PROVISIONING` | [Kubernetes cluster provisioning](../../architecture/generated/platform/kubernetes/KubernetesClusterProvisioning.svg) | Which tier controls each Talos root and where do its VMs run? |
| `control-basic-platform` | `HL-VIEW-CONTROL-BASIC-PLATFORM` | [Basic Control platform](../../architecture/generated/platform/kubernetes/ControlBasicPlatform.svg) | Which Control products, CSI selection and independent Git source support applications? |
| `control-application-reference` | `HL-VIEW-CONTROL-APPLICATION-REFERENCE` | [Control application reference placement](../../architecture/generated/control-services/ControlApplicationReference.svg) | Which named product roles share Control KaaS, and which depend on separate Tier 0 runtime and protected logging? |
| `observability-approved-side-paths` | `HL-VIEW-OBSERVABILITY-APPROVED-SIDE-PATHS` | [Approved Tier 0 telemetry exports](../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) | Which protected projections and independent health measurements may cross to Tier 1, and who retains the originals? |

Register each saved view for publication and give it a visible place in a reader guide.
Start a deployment with the product overview. Place details beside the decision or check
that needs them. Use operations for diagnosis and recovery, and capability references for
design choices. An index entry or a collapsed copy alone leaves a view undiscoverable.

In [Stage 1](../deployment/stage-01-software-intake/README.md), the cache overview shows the
intended result. The installer then sees the clones when choosing a template, the guest when
choosing a network attachment and the two physical hosts when checking HA. The
[recovery procedure](../operations/02-software-intake/README.md#how-is-a-cache-recovered)
uses the member view to explain what remains after a loss.

Embed the scoped SVG in its reader-facing guide. Make it clickable to the full-size SVG. Keep
the caption's explanation, link the exact SysML render input and give the saved SkyView title.
The source and selection in the manifest identify the diagram independently of its output filename.
For example, from a file directly under `docs/development/`:

```markdown
[![Homelab system context](../../architecture/generated/HomelabSystemContext.svg)](../../architecture/generated/HomelabSystemContext.svg)

*Figure: External roles interact with Homelab through scoped interfaces.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../architecture/model/HomelabLogicalArchitecture.sysml)
and select **Homelab | System context — to-be logical foundation**.
```

Use the correct relative depth for the consuming document. Do not copy the SVG into documentation
folders. Renaming a view or semantic identity requires reviewing all incoming links and selectors.
Do not hand-edit generated files. The [generated manifest](../../architecture/generated/manifest.json)
records normalized source hashes, saved-view hashes, deployment baseline, exact renderer
revision and executable hash, native checker identity, selected subjects and output hashes.
The manifest describes design-view generation. Operational verification lives with its assessment.

### Replacing a guide figure

Start from the figure's current place in the guide. Record what the reader uses it to distinguish,
including order, boundaries, names, alternatives and realization detail. Map those details to
native parts, actions, allocations or recorded evidence. Select and lay out the existing native
elements, or add missing source-backed detail to the owning model. Compare both rendered figures
in the actual guide at a readable width. Preserve their visual organization where it carries meaning.

Keep the original inline while a related SkyView figure is being reviewed. Sequences, analysis plots
and deployer-specific views remain visible when the native projection lacks a necessary feature.
The [figure register](legacy-migration.md#november-27-figure-coverage) records available views and
remaining visual coverage. Replace a reader figure in the same section once its owner accepts the
rendered successor. Record the exact original figure and approved view ID in the register, then
update the guide checker to recognize that specific replacement in the same section and order.
Until review, the checker requires each reference figure to stay visible.

## Publish and check

On a busy workstation, `export HOMELAB_NATIVE_TIMEOUT_MINUTES=30` allows
more wall time for each full native validation, selection and probe run.
This optional setting accepts whole minutes from 1 through 60. The longer
of the default and requested limits applies. Leave it unset for normal runs.
The same native checks and acceptance criteria apply throughout.

Software Intake and the boot-protection view are listed beside System Overall in
`HomelabLogicalArchitecture.sysml`. They use the actual `HL-INTAKE` and `HL-TRUST` overview
usages as their subjects. The offline publisher uses SkyView's project-aware renderer over the
validated source snapshot to select elements in the owning Intake, platform, service-access and
ceremony files. Existing single-file views retain their original rendering mode and editable layout.

Run from the repository root in Linux, using the existing AlmaLinux WSL environment on this laptop.
The executable and standards lock are pinned in [toolchain.lock.json](../../scripts/skyview/toolchain.lock.json).
Use the official Linux amd64 executable from the [SkyView v0.14.0 release](https://github.com/Rexus/SkyView/releases/tag/v0.14.0).
The release archive SHA-256 is `e1de72fad897c07aa47e1e6e016fe9a328627e22dc046e2b5e9a37d6104cb56a`.
The verifier uses the [adapter at the same source revision](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/internal/standards/SkyViewValidator.java).
Set these to the installed Linux paths:

```sh
export SKYVIEW_BIN=/path/to/pinned/linux/skyview
export SKYVIEW_SYSML_HOME=/path/to/verified/sysml-2026-04
export SKYVIEW_NATIVE_ADAPTER=/path/to/the/exact/pinned/SkyViewValidator.java
"$SKYVIEW_BIN" standards-info -toolchain "$SKYVIEW_SYSML_HOME"
python3 scripts/skyview/workflow.py publish
python3 scripts/skyview/workflow.py publish --check
```

For a Windows checkout mounted in WSL, set `HOMELAB_BUNDLE_GIT` to an available Windows Git
executable if Linux Git times out scanning the checkout. For example, use
`export HOMELAB_BUNDLE_GIT='/mnt/c/Program Files/Git/cmd/git.exe'`. Validation and rendering still
run through the pinned Linux toolchain. The guide retention check uses the same Git command
to read its historical baseline. If the WSL executable association is missing, point
`HOMELAB_BUNDLE_GIT` at a local executable wrapper that launches the same Windows Git with
`exec /init '/mnt/c/Program Files/Git/cmd/git.exe' git.exe "$@"`. Verify the checkout revision
first. This requires working WSL interoperability and leaves system settings unchanged.

For a fresh Linux environment, use the release's documented JDK and
`"$SKYVIEW_BIN" standards-setup -toolchain "$SKYVIEW_SYSML_HOME"` to provision its pinned standards
bundle before verifying it. See the [standards setup guide](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/docs/standards.md).

Publication first verifies the executable and standards installation, then runs the actual native
project validator on every `.sysml`/`.kerml` input under `architecture/model/`, including SYSMOD.
It validates an exact normalized temporary copy on Linux storage and rejects changed source inputs
before publication. This avoids slow validator I/O on the Windows-mounted checkout; the copy is
temporary tool input, and native source authority stays in Git. Native validation has a bounded
ten-minute budget; a timeout remains a failed/unavailable gate.
SYSMOD is pinned with a disclosed local compatibility patch; see its
[provenance](../../third-party/sysmod/source.json) and
[patch](../../third-party/sysmod/PercentageReferentialConstraint.patch). This is not an unmodified
upstream library claim.
A failed, unavailable or timed-out check stops publication. Current attempt reports and logs stay in
ignored `.tmp/skyview/`; a previous pass is never substituted for a failed new attempt.
Publication also runs the [selected native configuration gate](verification.md#configuration-screening)
against the actual selected values and resolved baseline placements before exporting views. The
manifest records its bounded result and unselected fields separately from static validity. Literal
predicate regression examples remain a separate command; neither gate establishes site resilience.
The evaluator adapter must match the standards installation's adapter hash. Use the exact source
revision above and preserve its LF bytes. The official executable reports adapter SHA-256
`938a4f73a6515ca22b55f651f041b14cfcca5755f89666c263a9aec207567d04`.
The upstream pull-request workflow in `.github/workflows/skyview-publication.yml` installs the pinned
Linux toolchain and runs both the guide check and `publish --check`.

Publication passes the owning source file to SkyView. Context and Overall select native elements from
`architecture/model/HomelabLogicalArchitecture.sysml`, so that exact file is
the rendering input for both CLI and browser. The published boundary explicitly refines its inherited
public supply port; the complete project retains the owning capability definitions in separate files.
Trust similarly refines the same inherited `offlinePublicObjects` interface. Without that native
refinement, the live project shows its port markers while the single-file CLI omits them. This is
the original interface with an explicit redefinition, not another port or a weaker authority boundary;
its signed-public-object/manual-custody contract remains unchanged.
Definition inheritance uses the standard `specializes` spelling because this pinned projection parser
skips the equivalent `:>` shorthand. This is a source-spelling compatibility choice, not a change to
SysML semantics, a relaxed native gate or a SkyView source modification. [4]
Role configuration references use local binding feature values inside their existing usages.
The equivalent outer `bind 'Lab KaaS'.configuration = configuration.lab;` form causes the pinned
projection parser to invent a duplicate role and lose dependency endpoints. Local bindings retain
the same native targets, types and semantic identities; they add no view-only system elements.
When changing the renderer, check both the binding in the native source and the endpoints in
the saved view before retiring this workaround.

The [issuer producer detail](../deployment/stage-03-logging/README.md#step-3-select-producers)
shows the native owners and the suppliers each part depends on. In the pinned CLI,
selecting the leaf parts for a cross-file flow with nested dot paths produces an
endpoint mismatch. The [product](../../architecture/model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml)
keeps `HL-PL-SUBMISSION` and `HL-PL-STREAM-RECORDS` on the typed collection.
The [receiver guest](../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
owns the flow to its disk. The dashed links in the detail identify prerequisites.
Check the native flow separately and revisit leaf selection when changing the CLI.

The placement view uses [HomelabPlacementViews.sysml](../../architecture/model/views/HomelabPlacementViews.sysml)
as its single rendering input, with subject `HL-PLACEMENT-CONTEXT`. Its typed references and volume
redefinitions bind existing contextual occurrences across the logical/product files; they do not
create another host, member or operational volume. Complete native validation resolves those bindings.
The publication manifest records each view's actual input and selection file separately.

The combined boot and key-protection view starts from the same **Trust** usage shown in System
Overall. Publication resolves selections across the validated project snapshot so the boot contract,
runtime trust and offline ceremony remain in their owning files. The saved selectors and native
viewpoint record the review concern. They do not model an additional runtime system.

Configuration design uses
[PlatformConfiguration.sysml](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml),
subject `HL-CFG-PLATFORM-TYPE`, as its rendering input. It shows reusable contracts, while
[ThreeHostBaseline.sysml](../../architecture/model/configurations/ThreeHostBaseline.sysml) selects
concrete values and named subsets. It is not another host inventory or a picture of runtime state.
The [combined workload view](../reference/capabilities/04-hosting/05-availability.md#check-the-whole-workload)
uses the same rendering file and the action `HL-FN-PLATFORM-COMBINED-CAPACITY` as its subject.
It connects the ordinary HA and maintenance selections to the same verification case.

The real SkyView renderer resolves the saved
selectors and relationships, rejects invalid routes/selections and writes the registered SVGs. `--check`
regenerates into scratch and compares the SVGs and manifest without modifying published files.
For offline review it also prepares `.tmp/skyview/Homelab.skyview.zip`, rooted at Homelab with reviewable
Git-tracked sources, guides, code and IaC. It keeps the original repository paths, includes the
freshly rendered outputs and manifest, and places editable saved selections alongside their
owning model files in the ZIP. The connected review map, retained intake SVGs and the named
intake readback and recovery files are included during pre-commit review. Git metadata
and other untracked local files are outside the ZIP.
Only validated SysML sources under `architecture/model/` enter the ZIP as native model inputs.
SkyView reads the adjacent JSON files for presentation. Native evaluation fixtures under
`tests/` remain available in the checkout for the tests that own them.

These exports are the publication baseline. The pinned Linux check verifies native SysML, screens
the three-host HA analysis and [four-host product selection](../../architecture/model/configurations/FourHostMaintenance.sysml),
and compares regenerated SVGs and the manifest byte for byte.
The deployment and maintenance figures use the same four runtime-to-server allocations.
The Ceph view expands real host-owned parts. The publication check resolves each column
to the selected runtime, checks native ownership and matches the daemon counts and
manager visibility against the selected host vectors.
Use the count reported by `local_views.py --check` for the current selection.
The guide check verifies published embeds
and their exact native captions. It also checks that the original reader figures remain
visible in order unless covered by a recorded replacement.

The publisher evaluates the registered native fixtures in one load of the validated source set.
Each fixture keeps its own `Prove()` calculation with up to 31 case bits, within the
pinned pilot's integer range. Every fixture must match its exact expected mask.
In `.tmp/skyview/PublicationProbes.json`, zero means all suites matched. A positive
value identifies the first failing suite in registry order, counting from one.
Later suites remain unqualified until the full run passes. A missing suite, diagnostic,
invalid result or source change blocks publication. The manifest retains each fixture hash,
case count and scope. `intakeContinuityAssessment` covers 16 synthetic cases for lower-tier
dependencies and retained software. `availabilityAssessment` checks VM populations, host
loss margins and synthetic SLA outcomes. `foundationHandoffAssessment` checks 31 cases for
execution access, connected and offline acquisition, template selection and state custody.
`trustChainAssessment` checks 29 chain, activation, replacement, expiry and revocation decisions.
`trustLoggingAssessment` checks 30 enrollment, approval, continuity and source release decisions.
`logProducerAssessment` checks the [selected stream set and replay criteria](../../tests/fixtures/ProtectedLogProducerProbe.sysml)
in 16 cases. The issuer selection has two members. The `log-1` starter has one.
Empty, incomplete or duplicated selections and missing replay evidence must fail.
`operationsVisibilityAssessment` checks 26 silence, response, query coverage, projection and notification decisions.
The [private checks](operations-evidence.md) use separate observations for each exercise.

The [Stage 10 application handoff](../deployment/stage-10-lab-environments/step-3a-application.md#verify-the-application-release)
and [cross-tier review](service-continuity.md) use the following synthetic assessments.

| Manifest assessment | Native fixture | Cases | What it checks |
| --- | --- | ---: | --- |
| `identityAccessAssessment` | [IdentityAccessProbe](../../tests/fixtures/IdentityAccessProbe.sysml) | 31 | Scoped human access, commissioning, withdrawal and independent credential recovery |
| `hostAdministrationAssessment` | [HostAdministrationProbe](../../tests/fixtures/HostAdministrationProbe.sysml) | 31 | Enrolled access, tier-specific routes, account pairing, exact commands and unrestricted approval |
| `workstationIssuanceAssessment` | [WorkstationIssuanceProbe](../../tests/fixtures/WorkstationIssuanceProbe.sysml) | 30 | Device binding, challenge, lifetime, listener set and permission checks |
| `administratorElevationAssessment` | [AdministratorElevationProbe](../../tests/fixtures/AdministratorElevationProbe.sysml) | 24 | Paired identity, one-use approval, protected session and exact diagnostic arguments |
| `identityWithdrawalAssessment` | [IdentityWithdrawalProbe](../../tests/fixtures/IdentityWithdrawalProbe.sysml) | 30 | Owner deadlines, termination, unaffected access, coverage and separate recovery milestones |
| `protectedEventAssessment` | [ProtectedEventProbe](../../tests/fixtures/ProtectedEventProbe.sysml) | 20 | Issuer and access outcomes, exact scope, origin, event identity, digest, timeliness, redaction and missing or duplicate records |
| `independentReceiptAssessment` | [IndependentReceiptProbe](../../tests/fixtures/IndependentReceiptProbe.sysml) | 31 | Selected voters, placement alternatives, quorum, committed indexes, exact replay and owner acknowledgment |
| `issuerReceiptAssessment` | [IssuerReceiptProbe](../../tests/fixtures/IssuerReceiptProbe.sysml) | 28 | Issuer commit, matching receipt, permitted release and continued revocation |
| `withdrawalReceiptAssessment` | [WithdrawalReceiptProbe](../../tests/fixtures/WithdrawalReceiptProbe.sysml) | 23 | Realm and workstation effects, exact scope, active denial, live proof and evidence-only recovery |
| `targetReceiptAssessment` | [TargetReceiptProbe](../../tests/fixtures/TargetReceiptProbe.sysml) | 20 | Switch and command release, blocked root, receipt loss, replay, frozen scope and current absence |
| `auditContinuityAssessment` | [AuditContinuityProbe](../../tests/fixtures/AuditContinuityProbe.sysml) | 27 | Mandatory refusals, voter loss, no quorum, single effect, continued denial, evidence-only recovery and SLA requalification |
| `sensitiveOperationAssessment` | [SensitiveOperationProbe](../../tests/fixtures/SensitiveOperationProbe.sysml) | 31 | Selected issuer and access operations, exact ingress and producer coverage, decision binding, denied access, evidence and release |
| `humanEnrollmentAssessment` | [HumanEnrollmentProbe](../../tests/fixtures/HumanEnrollmentProbe.sysml) | 22 | Two independent keys per ordinary user, local and browser policy, refusal and recovery prerequisites |
| `secretLifecycleAssessment` | [SecretLifecycleProbe](../../tests/fixtures/SecretLifecycleProbe.sysml) | 16 | Consumer scope, replacement, retirement and recovery |
| `workloadExecutionAssessment` | [WorkloadExecutionProbe](../../tests/fixtures/WorkloadExecutionProbe.sysml) | 12 | Deployment revision, controller ownership, scheduled nodes and Service targets |
| `deliveryHandoffAssessment` | [DeliveryHandoffProbe](../../tests/fixtures/DeliveryHandoffProbe.sysml) | 16 | Current revision, target, artifact, writer and application readiness |
| `serviceRouteAssessment` | [ServiceRouteProbe](../../tests/fixtures/ServiceRouteProbe.sysml) | 16 | Resolver, policy, listener, backend and refusal findings for private and public paths |
| `persistenceRecoveryAssessment` | [PersistenceRecoveryProbe](../../tests/fixtures/PersistenceRecoveryProbe.sysml) | 16 | Recovery point identity, independent access, data age and file endpoint or continuous WAL coverage |
| `applicationServiceAssessment` | [ApplicationServiceProbe](../../tests/fixtures/ApplicationServiceProbe.sysml) | 16 | Each selected Control operation, its result and its authorization boundary |
| `serviceLifecycleAssessment` | [ServiceLifecycleProbe](../../tests/fixtures/ServiceLifecycleProbe.sysml) | 16 | Tier independence, service and revision match, original state, return and requalification |

Verify actual grants, secret use, serving Pods and the application response at the site.

`combinedCapacityAssessment` runs [CombinedCapacityProbe](../../tests/fixtures/CombinedCapacityProbe.sysml)
with 26 synthetic cases for topology, planned drains, loss budgets, reserved capacity,
quorum and admission. Its expected result is `67108863` with all 26 bits set.
The [site workload check](workload-capacity.md)
requires the complete inventory and planned resources separately.
`hardwareInventoryAssessment` checks [23 synthetic cases](../../tests/fixtures/HardwareInventoryProbe.sysml).
Six cover physical cores and usable memory. Twelve cover bond member counts, MTU along
the switched path and the management default route. Five cover Corosync redundancy,
including an incomplete pair, a common bond and loss of quorum in either direction.
The separate containment check
compares both bonds, both bridges and their displayed children with the native owners.
For each named host VLAN, `configurationAssessment.switchedHostVlans` records the
owning bridge, selected bond, device name, bound network ID and tag from the selected segment.
Publication rejects a missing or misbound reference or a name that disagrees with
`<bridge>.<tag>`. Both Corosync paths require explicit unit multiplicity on the
interface, network reference and segment. The two paths must use distinct bonds.
The [native regression](../../tests/test_selected_configuration_assessment.py)
rejects an optional second link and a shared bond in isolated copies. It also
changes the Ceph client tag from 21 to 24 and requires the stale `vmbr1.21`
to fail and the updated `vmbr1.24` binding to pass.
`storageQualificationAssessment` checks [27 native cases](../../tests/fixtures/StorageQualificationProbe.sysml)
for allocations, replica I/O, manager survival and rebuild space at the required
milestone. Compare the selected pair with three manager hosts. The four-, five- and
six-host cases use the [maintenance comparison](workload-capacity.md#compare-maintenance-topologies).
The private sizing check also evaluates
each observed storage budget when [storage qualification](workload-capacity.md#qualify-observed-storage) is selected.
`hardwareSizingAssessment` runs [30 native cases](../../tests/fixtures/HardwareSizingProbe.sysml)
for host availability, whole-population totals, growth, dedicated RAM, both CPU limits,
replicated storage, manager separation and protection renewal. The [private design check](workload-capacity.md#check-a-private-design)
evaluates the selected VM quantities, survivor budgets and eligible Ceph pools separately.
`platformGuestHandoffAssessment` checks [creation, evidence scope and guest release](verification.md#platform-guest-handoff)
in 21 synthetic cases. `platformLifecycleAssessment` checks [template approval, retained provenance
and delegated writes](verification.md#baseline-publication-and-delegated-capacity) in 24 cases.
See the
[Foundation handoff](verification.md#foundation-handoff) and
[intake verification scope](verification.md#current-requirement-coverage).

The manifest's `proxmoxHaAssessment` covers 26
synthetic cases for original-guest restart, bounded retry and safe maintenance. The
[HA case](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml) owns the planned
site acceptance. The synthetic result establishes no site operation or Control write durability.

## Use SkyView

Use [the local project](../development/skyview.md#open-the-local-project) for normal work.
Register this checkout's `architecture/model/` once in **Add project → Local** and reopen the same
folder for later changes. This scope keeps native test fixtures outside the project. Open
**HomelabLogicalArchitecture.sysml → Diagrams** for System Overall.

Git tracks the `.<stem>.views.json` files beside their native sources so SkyView can open
the saved views directly after checkout. The publisher reads the selections in
`scripts/skyview/`. The [local view helper](../../scripts/skyview/local_views.py) uses
`VIEW_INPUTS` to pair each source with its selection. Pull requests check those pairs
before generating any files.

From the repository root in Linux or WSL, run the helper before editing a selection to
record the current layout hashes locally. Run it again after editing to refresh unchanged
copies. Use `--check` at any time to compare the files without writing.

```bash
python3 scripts/skyview/local_views.py
python3 scripts/skyview/local_views.py --check
```

After a refresh, return focus to SkyView. Preserve drafts before reloading a stale tab.
Confirm the selected file, its current source and the saved view before reviewing the projection.

- **Source edits.** Saving in the local project writes directly to the checkout. Review
  `git status` and `git diff` in the terminal and keep the usual Git handoff.
- **Layout edits.** **Save views** writes the tracked file beside the SysML source. The helper
  refuses to overwrite local changes and identifies both paths. For System Overall,
  compare `architecture/model/.HomelabLogicalArchitecture.views.json` with
  [Homelab.views.json](../../scripts/skyview/Homelab.views.json). Merge accepted edits into the
  publication selection, preserving other views. Once any local work is safe, restore the
  adjacent copy from the reconciled selection if they still differ. Run the helper and its
  check again. Include both files in the same commit.

[Publish and check](#publish-and-check) after reviewing the native changes and versioned layouts.
Editing only the adjacent layout leaves the exports unchanged and fails the checkout check.

Use the logical intake view in capability references and the realization view in deployment and
operations. When replacing an earlier figure, compare its reading order, named elements, connections
and navigation. Link the historical figure from the owning guide when the current SkyView export
cannot carry forward its annotations or drill-down links.

### Offline review and exchange

For a separate snapshot, choose **Add project → Upload ZIP** and import
`.tmp/skyview/Homelab.skyview.zip`. The ZIP preserves repository paths, so the file for System
Overall is `architecture/model/HomelabLogicalArchitecture.sysml`. Give the snapshot a distinct
name. Compare exported source and layout proposals with their original Git baseline before
reconciling them into the checkout. Keep earlier snapshots while they help recover proposals.

### Earlier snapshot checks

The [verification record](readiness-review.md#current-verification-gates) covers the full
36-file publication check and the completed in-place refresh with default colours and preserved
saved layouts. The earlier whole-system snapshot contained 28 byte-preserved native files and
the same eight non-model project files. It passed complete native validation,
actual selected-baseline assessment and regeneration/check. All four API/CLI views agreed on
selected content, ports, geometry, text and endpoints. Strict byte parity failed for the
characterized 176 bytes of unused allocation/succession CSS. Before the receipt refresh, the live
v0.12.0 build also displayed the existing multiplicity and ordering on two Ceph configuration
attributes that the pinned export omits. The receipt refresh checks the actual live SVGs directly
against its own pre-refresh snapshot. Earlier evidence:
`.tmp/skyview/whole-system-port-refinement/report.json`, with the full publication/check reports under
`.tmp/skyview/whole-system-refresh-20261205T204601.241999Z/`.

Historical snapshots follow. The
earlier reusable-configuration increment passed complete native validation of 23 files with zero
project or library findings and published four real SVGs. Regeneration/check passed against that
source/tool manifest. At that refresh the project exported all 23 native files byte for byte as
published; all previous metadata, saved layouts and the palette were unchanged. Only the new
configuration sidecar was added. The refresh report and before/after exports are retained under ignored
`.tmp/skyview/configuration-source-refresh-20261205T173842.379257Z/`.
Visual review then compacted only this increment's new configuration view to omit incorrectly
assigned documentation. The final sidecar update preserved all 23 sources and every other project
file. Its read-only verification is retained at
`.tmp/skyview/configuration-view-compact-20261205T175758.369166Z/readonly-verification.json`.
The original write report retains its failed checker attempt; no write was retried. The follow-up
corrects that check's unused-CSS detection by inspecting XML element attributes.

**Strict API/CLI SVG byte parity failed and remains recorded as failed.** In that earlier comparison,
each live API SVG added the same 67-byte CSS selector for succession relationship lines. None of
the four selected views had a succession edge. Selected identities, relationships/endpoints, geometry, text, source/view
metadata and all remaining bytes agree with the pinned CLI. This bounded comparison does not
rewrite either SVG or turn the strict check into a pass. The live app had changed externally before
that refresh: v0.10.1, revision `824d4ba6e0c64e299f6165d974920c3d0d355e5b`, modified executable
`ce964d95461384fbdfdb14fcaa5d2e2091d7654059ae01a6c9037a053c52bacb`.
Its identity stayed unchanged during refresh; this task did not update the application. Retain the
publication pin in `toolchain.lock.json`; exact byte parity needs a coordinated common renderer
baseline, not altered architecture or discarded relationships.

The subsequent consumer-authority refresh preserved all 23 sources and the eight other project
files, including layouts and palette. Its then-live server was v0.11.0 at revision `b428c0b`;
strict parity still failed, with 176 bytes of unused allocation/succession CSS differing from the
pinned CLI. Selected identities, endpoints, geometry, text and metadata agreed. Evidence is retained
at `.tmp/skyview/consumer-authority-refresh-20261205T200418.896042Z/report.json`.
That published source fingerprint is
`2f5bce18bdf70366e09f1a7d3ddad6b70fadac8074bc050f211ba791dfe6c02c`.
The later capacity clarification is present only in the working source; it is not part of that snapshot.
This task did not update either live application version.

Prior evidence remains under ignored `.tmp/skyview/`: `api-verification-refreshed.json` records the
19-file overview snapshot; `resilience-source-refresh-20261205T160329.367075Z/` records the 20-file
source refresh; `placement-finalization-20261205T162954.579066Z/` records the 21-file native pass,
source preservation and all three API/CLI SVG matches. That last live server was v0.10.1, clean
revision `824d4ba6e0c64e299f6165d974920c3d0d355e5b`, executable hash
`6f2a2de0bd7e7046f277ae66fadaa3488481fae9ad421b884bca3d3214bcd2f8`.
Those records retain before/after exports and failed attempts, including the inherited-port parity
failure corrected by typed references to the original ports. None establishes runtime host-loss,
write durability or general graphical edit synchronization.

## Supported scope and remaining work

SkyView supports local folders, ZIP exchange, separate native source files, cross-file project reference
resolution, native project validation, saved selection/layout and real offline SVG export. Its shared
renderer supports a structural subset: native part/package/item selections and supported binary
dependencies, connections and projected flows. Typed interface usages have a projection gap in the
pinned renderer. The supply paths use native connections with typed ports. Frames can highlight
tier bands and alternatives. A frame cannot own a network or a service.

The manifest's `containmentAssessment` checks native composite ownership for the two cache guests,
their OSs, devices and services, network plan zones and networks, gateway policy zones and the
aligned Proxmox profile's SDN zones and VNets. It checks the issuer's journal, appender,
forwarder and individual streams, the receiver under its OS and the data disk under its VM.
It compares selected nesting in the proxy, guest,
network and attachment views with the native parents. In the [Platform solution](../deployment/foundation/proxmox/README.md#figure-platform-solution)
it checks the nesting of the selected provider roles, Proxmox runtimes and physical equipment.
It also compares each runtime's server in the view with the native allocation.
The renderer check compares the SVG's
declared parents with the saved view. This is a bounded structural check. A new gateway policy
or VNet still needs review of its target and the independently enforced traffic rules.
Supply connections do not specify protocol behavior or directional item flows. Review the saved
tier groups against the native `tier` attributes; SkyView's geometry/ownership checks do not enforce
that Homelab classification. No automatic tier-classification checker is claimed.

The configuration view is a compact entry to the three parameter contracts. The renderer caps its
attribute list and cannot faithfully display every vector, assertion or documentation owner; open
the native source for complete parameters and guards. This new view omits documentation compartments
whose text the parser assigns to the wrong type. The source retains every annotation and constraint.
Passing an illustrative configuration screen is analytical evidence only. Twenty physical hosts
need not mean twenty voters, storage hosts or OSDs. Two-host boundaries can be ineligible for the
stated one-host-loss contract. Selected worker and OSD values remain unknown; see
[configuration assessment](verification.md#configuration-screening) before claiming completeness.

The placement view selects 36 native elements: nine KaaS members, nine selected Control stateful
members, nine exclusive volumes and three each of Ceph host services, Proxmox runtimes and physical
hosts. The renderer cannot draw native allocation edges. Those allocations stay authoritative in
the [platform product](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
and [Control product](../../architecture/model/application-services/applications/ControlServicesProductArchitecture.sysml)
packages. Host frames group elements visually without changing composition or allocation.
Tier bands repeat inside each host because overlapping cross-cutting frames are unsupported.
Ceph remains proposed, and PostgreSQL primary/Vault leader authority is dynamic. Each selected
stateful member owns its volume; KaaS boot disks may remain local. This bounded solution view does
not cover every Control dataset or establish commissioned placement, storage or failure behavior.

The bounded content/geometry agreement is scoped to these selected views and this source/layout/tool snapshot. The
project API resolves sibling files; the offline CLI does not load them automatically. Current published
selections use the root's declared roles and explicit public boundary ports. Before expanding a view
to inherited detail or moving a selected contract between files, compare actual complete-project API
and CLI exports again. Source preservation and matching selected SVGs do not establish complete
language projection or safe graphical editing of every model element.

Compact overview cards select identity, tier attributes and boundary ports where space permits;
they do not publish every native documentation annotation. The pinned renderer can associate an
annotation with the following element when it appears after another member in a body. The native
source and native validation retain the correct ownership. Compact card heights suppress those
documentation compartments in the overview; read the authoritative `.sysml` for annotation text.
No complete documentation-annotation projection is claimed.

The context SVG selects external human roles as labeled part references because the shared renderer
does not provide human actor glyphs. Acquisition and commissioning/recovery dependencies use native
black-box Homelab endpoints; they do not imply a detailed internal request path. The overall SVG is
a bounded to-be logical selection, not a complete
capability inventory or an as-is deployment assertion. DMZ → Services → Control orientation applies
when those zones are actually modeled in a selected view; this baseline does not invent zone placement.

Future work includes qualifying focused-view navigation and graphical editing, exercising a proposed
contract change through its consumers, and reviewing the first hosted check result.
Add focused views when a review question needs one. The exports cover the selected native elements
and relationships. Complete graphical support, OMG conformance, Git synchronization and site
behavior require separate evidence.

## References

1. [SkyView source-preserving exchange and shared views](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/docs/model-exchange.md).
2. [SkyView native validation and project bundles](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/docs/standards.md).
3. [SkyView portable project format](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/docs/projects.md).
4. [SkyView projection parser](https://github.com/Rexus/SkyView/blob/33bbad69c8b4f99f173f9a9e8347a8b8a91f805a/internal/sysml/parser.go).
