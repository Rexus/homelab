# Homelab model in SkyView

Open [SkyView](https://127.0.0.1:8081) in **Default workspace** and choose the current
**Homelab architecture** import. A review snapshot may have a descriptive suffix in its name.
The project root contains `architecture/`, `docs/`, `AGENTS.md` and the implementation folders.

If **Diagram view** lists only **Model diagram**, check which project you opened.
The [review ZIP](../engineering/publication.md#use-skyview) places saved views next to their
native owners. In a server folder, use **Model scope** and **Containment** to inspect ownership.
For example, open `platform/networking/PlatformNetworkArchitecture.sysml` and select
**Platform network plan → Edge / DMZ** to find External edge, Delivery edge and Ordinary clients.
Open `platform/PlatformProductArchitecture.sysml` and inspect **ProxmoxProtectionAlignedSdnGroups**
for the optional VNet hierarchy.

1. For **System Overall**, expand **architecture → model**, then **HomelabLogicalArchitecture.sysml → Diagrams**.
   Choose **Homelab | System overall — to-be logical foundation**. Use **Fit diagram to window** to see all tiers and offline custody.
   Double-click **Software Intake** for the logical service boundary or **Trust** for the combined
   boot, service and recovery view. Follow the [connected review map](../engineering/connected-architecture.md#from-system-overall)
   to open other focused views under their owners.
2. For [three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg),
   use **model → views → HomelabPlacementViews.sysml → Diagrams → Homelab | Three-host placement**.
3. For [reusable configuration design](../../architecture/generated/HomelabConfigurationDesign.svg),
   use **model → platform → PlatformConfiguration.sysml → Diagrams**.
4. For the [Stage 1 proxy pair](../../architecture/generated/software-intake/solution/SoftwareIntakeControlledProxyPair.svg), use
   **model → software-intake → solution → SoftwareIntakeProductArchitecture.sysml → Diagrams**.
   Select **Stage 1 | Cache solution** to compare both servers, **Stage 1 | Cache full-clone deployment**
   for template provenance and **Stage 1 | Cache guest realization** for their shared structure.
   Change `VirtualCacheGuest` once for both. The two named usages select the Terraform keys.
   For settings shared with `intake-1`, open **model → platform → PlatformGuestTemplates.sysml
   → Diagrams → Platform | Reusable Linux template and guest**. The approved item supplies
   the source. The managed OS supplies the agent for each VM.
   An imported ZIP is a snapshot. Import the latest bundle as a new project to keep local edits.
5. For [reusable Software Intake roles](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg),
   use **HomelabLogicalArchitecture.sysml → Diagrams → Software Intake | Logical service boundary**.
   The reusable logical definition is in **model → software-intake → SoftwareIntakeLogicalArchitecture.sysml**.
   For boot trust and recovery, open **model → platform → PlatformBootIntegrity.sysml** in **Code**.
6. Under **model → trust**, open the **Diagrams** branch of `HomelabHsmAccess.sysml`,
   `HomelabUsbHsm.sysml`, or `HomelabOfflineCertificateAuthority.sysml` for the
   [focused trust views](../08-reference/capabilities/08-cryptography/README.md#focused-trust-views).
7. Under **model → service-access → HomelabRuntimeTrust.sysml → Diagrams**, open
   **Trust | Service certificates and client peer verification** for the separate runtime path.

Open the **Diagrams** branch of these sources for the additional saved views.

| Saved view | Project file under `architecture/model/` |
| --- | --- |
| [Homelab \| One organization and its service boundary](../../architecture/generated/HomelabPrivateCloudBoundary.svg) | `HomelabLogicalArchitecture.sysml` |
| [Deployment \| Return to Software Intake after trust](../../architecture/generated/deployment/SoftwareIntakeCommissioning.svg) | `deployment/HomelabDeploymentLifecycle.sysml` |
| [Trust \| Infrastructure issuer roles and obligations](../../architecture/generated/trust/HomelabIssuerObligations.svg) | `HomelabLogicalArchitecture.sysml` |
| [Shared Platform \| Proxmox switched host networking](../../architecture/generated/platform/ProxmoxSwitchedHostNetworking.svg) | `platform/networking/ProxmoxHostNetworkRealization.sysml` |
| [Shared Platform \| Ceph OSD backing and physical media](../../architecture/generated/platform/CephOsdPhysicalBacking.svg) | `platform/PlatformProductArchitecture.sysml` |
| [Shared Platform \| Tagged bridge and SDN VNet](../../architecture/generated/platform/ProxmoxGuestAttachmentVariants.svg) | `platform/PlatformProductArchitecture.sysml` |
| [Development \| Protected infrastructure runner and recovery](../../architecture/generated/software-delivery/ProtectedInfrastructureRunner.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Vault \| Claims, CSI and proposed physical placement](../../architecture/generated/control-services/VaultPersistenceAndPlacement.svg) | `control-services/ControlServicesProductArchitecture.sysml` |
| [Vault \| Audit delivery and independent acceptance](../../architecture/generated/control-services/VaultAuditDeliveryAndAcceptance.svg) | `control-services/ControlServicesProductArchitecture.sysml` |
| [Public Edge \| Load-balancer guest and platform backing](../../architecture/generated/service-access/PublicEdgeGuestRealization.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Identity \| Dedicated FreeIPA guests](../../architecture/generated/control-services/IdentityGuestRealization.svg) | `HomelabLogicalArchitecture.sysml` |
| [Protected logging \| Receiver guest realization](../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Protected logging \| Receiver and routing choices](../../architecture/generated/trust-and-evidence/ProtectedLoggingRoutingChoices.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Protected logging \| Original custody and checkpoint recovery](../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Public Edge \| Approved template and cloned guest](../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Public Edge \| Approved Linux template contents](../../architecture/generated/service-access/PublicEdgeTemplateContents.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Trust \| Infrastructure issuer placement](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg) | `trust/HomelabIssuerProductArchitecture.sysml` |
| [Vault \| Independent Transit unseal alternative](../../architecture/generated/control-services/VaultTransitUnsealRealization.svg) | `control-services/VaultTransitUnsealRealization.sysml` |
| [Trust \| Optional network HSM issuer path](../../architecture/generated/trust/NetworkHsmIssuerRealization.svg) | `trust/NetworkHsmIssuerRealization.sysml` |
| [Trust \| Infrastructure PKI chain evidence](../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg) | `trust/HomelabInfrastructureTrustChain.sysml` |
| [Trust \| Logging certificate enrollment](../../architecture/generated/trust/LoggingCertificateEnrollment.svg) | `trust/HomelabCertificateEnrollment.sysml` |
| [Software Intake \| Roles and obligations](../../architecture/generated/software-intake/SoftwareIntakeObligations.svg) | `software-intake/SoftwareIntakeRequirements.sysml` |
| [Software Intake \| Operating without Tier 2](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg) | `software-intake/SoftwareIntakeFunctionalArchitecture.sysml` |
| [Stage 1 \| Cache members and recovery](../../architecture/generated/software-intake/solution/SoftwareIntakeCacheService.svg) | `software-intake/solution/SoftwareIntakeProductArchitecture.sysml` |
| [Platform \| Reusable Linux template and guest](../../architecture/generated/platform/ManagedLinuxTemplate.svg) | `platform/PlatformGuestTemplates.sysml` |
| [Stage 1 \| Cache full-clone deployment](../../architecture/generated/software-intake/solution/SoftwareIntakeCacheFullClones.svg) | `software-intake/solution/SoftwareIntakeProductArchitecture.sysml` |
| [Stage 1 \| Cache guest realization](../../architecture/generated/software-intake/solution/SoftwareIntakeCacheGuestRealization.svg) | `software-intake/solution/SoftwareIntakeProductArchitecture.sysml` |
| [Shared Platform \| Selected network attachments across tiers](../../architecture/generated/platform/PlatformReferenceNetworkAttachments.svg) | `platform/networking/PlatformNetworkArchitecture.sysml` |
| [Shared Platform \| Reference networks by protection zone](../../architecture/generated/platform/PlatformReferenceNetworkPlan.svg) | `platform/networking/PlatformNetworkArchitecture.sysml` |
| [Foundation network \| Commissioning and verification order](../../architecture/generated/platform/FoundationNetworkCommissioningOrder.svg) | `platform/networking/FoundationNetworkCommissioning.sysml` |
| [Foundation network \| Commissioning paths](../../architecture/generated/platform/FoundationNetworkCommissioning.svg) | `platform/networking/FoundationNetworkCommissioning.sysml` |
| [Deployment \| Reference installation order](../../architecture/generated/deployment/HomelabDeploymentOrder.svg) | `deployment/HomelabDeploymentLifecycle.sysml` |
| [Foundation ready for IaC \| Execution and recovery](../../architecture/generated/deployment/HomelabFoundationReference.svg) | `deployment/HomelabFoundationReference.sysml` |
| [Foundation bootstrap \| boot-1 guest realization](../../architecture/generated/deployment/HomelabBootstrapExecutionRealization.svg) | `deployment/HomelabFoundationReference.sysml` |
| [Organization \| Tier repository ownership](../../architecture/generated/change-management/HomelabTierOwnership.svg) | `change-management/HomelabTierOwnership.sysml` |
| [Deployment order](../../architecture/generated/deployment/HomelabDeploymentOrder.svg) | `deployment/HomelabDeploymentLifecycle.sysml` |
| [Foundation ready for IaC](../../architecture/generated/deployment/HomelabFoundationReference.svg) | `deployment/HomelabFoundationReference.sysml` |
| [Tier repository ownership](../../architecture/generated/change-management/HomelabTierOwnership.svg) | `change-management/HomelabTierOwnership.sysml` |
| [Shared platform providers](../../architecture/generated/platform/SharedPlatformProviders.svg) | `platform/PlatformLogicalArchitecture.sysml` |
| [Delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg) | `platform/PlatformLogicalArchitecture.sysml` |
| [Platform \| VMID full-clone cutover](../../architecture/generated/change-management/VmidFullCloneCutover.svg) | `change-management/HomelabVmidCutoverReference.sysml` |
| [Availability \| Placement after a host rejoins](../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Recovery \| Complete host loss](../../architecture/generated/resilience/PlatformCompleteHostLossRecovery.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [Software Intake \| Retrieval goals and proxy checks](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) | `software-intake/SoftwareIntakeUseCases.sysml` |
| [Availability \| Qualified HA maintenance path](../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg) | `resilience/ProxmoxHaBehavior.sysml` |
| [Lab \| Workload telemetry placement](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Observability \| Signal pipelines and queue placement](../../architecture/generated/trust-and-evidence/ObservabilityPipelinePlacement.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Availability \| Running-member failover](../../architecture/generated/resilience/PlatformRunningMemberFailover.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Fenced VM restart](../../architecture/generated/resilience/PlatformFencedVmRestart.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Planned live migration](../../architecture/generated/resilience/PlatformPlannedLiveMigration.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Live migration, fenced restart and service failover](../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Shared platform \| Direct Proxmox host management](../../architecture/generated/platform/ProxmoxHostManagementReference.svg) | `deployment/ProxmoxHostManagementReference.sysml` |
| [Recovery \| Verified restore and controlled cutover](../../architecture/generated/resilience/PlatformRecoveryCutover.svg) | `resilience/PlatformRecoveryCutover.sysml` |
| [Observability \| Dedicated VM initial placement](../../architecture/generated/trust-and-evidence/ObservabilityInitialPlacementReference.svg) | `trust-and-evidence/ObservabilityInitialPlacementReference.sysml` |
| [Trust \| Software issuer key custody](../../architecture/generated/trust/SoftwareIssuerKeyRealization.svg) | `trust/SoftwareIssuerKeyRealization.sysml` |
| [Trust \| USB provider members and recovery](../../architecture/generated/trust/HomelabHsmRecovery.svg) | `trust/HomelabHsmAccess.sysml` |
| [Trust \| Single local USB issuer](../../architecture/generated/trust/LocalUsbIssuerRealization.svg) | `trust/LocalUsbIssuerRealization.sysml` |
| [Shared platform \| VMID allocation and retained identity](../../architecture/generated/change-management/HomelabVmidAllocationReference.svg) | `change-management/HomelabVmidAllocationReference.sysml` |
| [Control write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg) | `resilience/HomelabControlWriteCoverage.sysml` |
| [Control state backing](../../architecture/generated/resilience/HomelabControlStateBacking.svg) | `resilience/HomelabControlWriteCoverage.sysml` |
| [Protected evidence receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) | `trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| [Logging and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) | `HomelabCapabilityArchitecture.sysml` |
| [Observability \| Kubernetes diagnostic metric export](../../architecture/generated/trust-and-evidence/KubernetesDiagnosticRealization.svg) | `trust-and-evidence/KubernetesDiagnosticRealization.sysml` |
| [Protected logging \| Checkpoint and backup health](../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg) | `trust-and-evidence/ProtectedLoggingJobHealth.sysml` |
| [Public edge \| Qualify both TLS hops and signature paths](../../architecture/generated/service-access/PublishedTlsQualification.svg) | `service-access/PublishedTlsQualification.sysml` |
| [Identity \| Optional Windows compatibility](../../architecture/generated/control-services/WindowsIdentityCompatibilityReference.svg) | `control-services/WindowsIdentityCompatibilityReference.sysml` |
| [Verified software publication](../../architecture/generated/software-intake/solution/VerifiedSoftwarePublication.svg) | `software-intake/solution/SoftwareIntakeProductArchitecture.sysml` |
| [Verified Publication \| Intake guest and platform backing](../../architecture/generated/software-intake/solution/VerifiedPublicationGuestRealization.svg) | `software-intake/solution/SoftwareIntakeProductArchitecture.sysml` |
| [Approved artifact delivery](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) | `software-delivery/HomelabArtifactSupply.sysml` |
| [Software Delivery \| Registry publication and retrieval](../../architecture/generated/software-delivery/ArtifactRegistryAuthority.svg) | `software-delivery/HomelabArtifactSupply.sysml` |
| [Identity Reference Deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) | `control-services/IdentityProductArchitecture.sysml` |
| [Private Control Kubernetes API Endpoint](../../architecture/generated/platform/HomelabPrivateApiEndpoint.svg) | `platform/HomelabPrivateApiEndpoint.sysml` |
| [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Optional Public Certificate Distribution](../../architecture/generated/service-access/PublicCertificateDistribution.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Tier 1 delivery authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [GitLab reference placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Standalone GitLab VM \| Service and live data](../../architecture/generated/software-delivery/GitLabStandaloneVm.svg) | `software-delivery/GitLabStandaloneVmRealization.sysml` |
| [Build execution boundaries](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Kubernetes runner \| Job image startup](../../architecture/generated/software-delivery/KubernetesJobImageStart.svg) | `software-delivery/HomelabDeliveryReferenceBehavior.sysml` |
| [Protected logging \| Control node collectors](../../architecture/generated/trust-and-evidence/ProtectedControlNodeCollection.svg) | `trust-and-evidence/ProtectedLogProducerRealization.sysml` |
| [Protected logging \| Authenticated producers and readers](../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg) | `trust-and-evidence/ProtectedLogProducerRealization.sysml` |
| [Guest provisioning \| One tier-owned input set](../../architecture/generated/deployment/TierGuestProvisioningInputs.svg) | `deployment/GuestProvisioningInputs.sysml` |
| [Linux guest deployment \| State and configuration handoff](../../architecture/generated/deployment/LinuxGuestDeploymentState.svg) | `deployment/GuestProvisioningInputs.sysml` |
| [Tier 1 Delivery \| Argo CD scoped application alternative](../../architecture/generated/software-delivery/ArgoCdApplicationRealization.svg) | `software-delivery/ArgoCdApplicationRealization.sysml` |
| [General Podman runner VM \| Job and artifact boundaries](../../architecture/generated/software-delivery/GeneralPodmanRunnerVm.svg) | `software-delivery/PodmanRunnerVmRealization.sysml` |
| [Spinnaker runtime and recovery](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Harbor registry reference](../../architecture/generated/software-delivery/HarborRegistryReference.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Boot image publication](../../architecture/generated/software-delivery/BootImagePublication.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Approved signal paths](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Authorized observability readers](../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Observability \| Log and trace queries](../../architecture/generated/trust-and-evidence/ObservabilityLogAndTraceQueries.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Lab workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Independent health runtime](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Observability \| Deployment profiles](../../architecture/generated/trust-and-evidence/ObservabilityDeploymentProfiles.svg) | `trust-and-evidence/ObservabilityDeploymentProfiles.sysml` |
| [Dedicated observability VMs \| Runtime and local state](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedVms.svg) | `trust-and-evidence/ObservabilityVmRealization.sysml` |
| [Independent monitoring \| Guest and network placement](../../architecture/generated/trust-and-evidence/IndependentMonitoringPlacement.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Trust \| ORCA original-state custody](../../architecture/generated/trust/OrcaOriginalStateCustody.svg) | `trust/HomelabOfflineCertificateAuthority.sysml` |
| [Dedicated observability VMs \| Metrics and search delivery](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedDelivery.svg) | `trust-and-evidence/ObservabilityVmRealization.sysml` |
| [Protected logging reference path](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Authorized recovery inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [GitLab data VMs \| Cold component copies to NAS](../../architecture/generated/software-delivery/GitLabDataFilesystemBackup.svg) | `software-delivery/GitLabDataBackupRealization.sysml` |
| [Control \| Keycloak database file backup](../../architecture/generated/control-services/KeycloakFilesBackup.svg) | `control-services/ControlApplicationsReference.sysml` |
| [Recovery \| Independent and offsite copies](../../architecture/generated/resilience/OffsiteRecoveryPath.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [Control \| Keycloak database file recovery](../../architecture/generated/control-services/KeycloakFilesRecovery.svg) | `control-services/ControlApplicationsReference.sysml` |
| [Control KaaS \| Signed Talos VM realization](../../architecture/generated/platform/ControlKaasTalosVmRealization.svg) | `platform/kubernetes/ControlKaasTalosReference.sysml` |
| [Control KaaS \| Basic platform reference deployment](../../architecture/generated/platform/ControlBasicPlatform.svg) | `platform/kubernetes/ControlPlatformProductArchitecture.sysml` |
| [Control application reference placement](../../architecture/generated/control-services/ControlApplicationReference.svg) | `control-services/ControlApplicationsReference.sysml` |
| [Approved Tier 0 telemetry exports](../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |

`architecture/model/views/HomelabViews.sysml` contains the native viewpoint and view declarations. Opening
its automatic **Model diagram** shows those declarations; the saved architecture overview belongs
to the logical model file above. The placement file instead contains typed references bound to
existing occurrences, with its own saved sidecar. They remain part of the same project.

Use the [current SkyView publication workflow](../engineering/publication.md) to prepare the native
project ZIP, import a fresh project into the local workbench, edit saved layout, export proposals,
validate and regenerate the selected views. Git owns the accepted native model and standard
saved layouts. The project uses SkyView's default colours.

`architecture/model/configurations/ThreeHostBaseline.sysml` selects the accepted counts and A/B/C slots.
Generic definitions use count-driven collections and placement predicates; worker and per-host OSD
values remain unknown. Illustrative twenty-host eligibility and two-host rejection are analytical
screens, not deployed configurations or runtime resilience results.

## Open a saved diagram by URL

Keep the `project` and `workspace` parameters from your SkyView tab. Set `file` to the
repository-relative model path and `view` to the saved view ID. For System Overall, the
two navigation parameters are:

```text
file=architecture%2Fmodel%2FHomelabLogicalArchitecture.sysml&view=system-overall
```

For another diagram, use `renderInput.path` and `id` from the
[publication manifest](../../architecture/generated/manifest.json). Encode the model path as a
query value. The project already needs to contain the model and saved diagram.

## Whole-system review

Start with System Overall, then follow these owning native files in the same project. Use **Code**
to read the exact contracts and planned assessment criteria; the curated views select their
own structural questions and do not display every behavior or obligation.

| Review question | Project file under `architecture/model/` |
| --- | --- |
| What does the private cloud provide, and whose authority is preserved? | `HomelabConcept.sysml` |
| How does a client reach a named service, sign in and receive an authorized response or refusal? | `service-access/HomelabServiceAccess.sysml` |
| What admits a new network connection, and which execution and access boundaries protect a Lab environment? | `platform/HomelabNetworkPolicy.sysml` and `lab-environments/HomelabLabEnvironmentSpecification.sysml` |
| How do tiers request capacity, publish baselines, maintain nodes and release software? | `change-management/HomelabChangeUseCases.sysml` |
| Where are authorization, denial, state custody and recovery handoffs connected? | `change-management/HomelabChangeFunctionalArchitecture.sysml` |
| Who retains approved artifacts, and how does the runtime retrieve the accepted digest? | `software-delivery/HomelabArtifactSupply.sysml` |
| Which sources can a publisher change, and what confirms the accepted release actually reached its target? | `software-delivery/HomelabDeliveryIntegration.sysml` |
| What does Services KaaS host, and what remains independent of Control KaaS? | `HomelabCapabilityArchitecture.sysml` |
| How do public trust objects, evidence and compatible recovery sets cross boundaries? | `trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| How are certificate enrollment and access to a scoped secret accepted or refused? | `trust/HomelabCertificateEnrollment.sysml` and `trust/HomelabSecretAccess.sysml` |
| Who detects loss of the monitoring service itself? | `HomelabCapabilityArchitecture.sysml` and `trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml` |
| Which Control writes count as successful and what does a host-loss check observe? | `resilience/HomelabControlWriteCoverage.sysml` |
| When may an audit-required Control write report success? | `resilience/HomelabRecoveryRequirements.sysml` and `trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| What still needs implementation or operational evidence? | `change-management/HomelabChangeVerification.sysml` and `trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml` |

The [readiness review](../engineering/readiness-review.md) records closure scope and remaining
adoption gates. A refreshed project is a review snapshot; it does not approve a merge or establish
deployed enforcement, durability or recovery.

Placement host frames annotate the native allocations; they do not compose guests into Proxmox or
replace allocation relationships. Tier bands repeat per host. Ceph remains proposed, selected members
have independent volumes, and PostgreSQL/Vault leaders are not permanently assigned to a host.
The view records intended placement, not a deployed inventory or an executed failover result.

The former pre-foundation integration and its acceptance reports belong to the preserved
working copy. They do not establish parity, round-trip safety or verification of this new baseline.
See the [migration audit](../engineering/legacy-migration.md) and [verification strategy](../engineering/verification.md).
