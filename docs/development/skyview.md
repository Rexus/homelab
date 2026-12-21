# Homelab model in SkyView

## Open the local project

Use the existing Homelab folder in [SkyView](https://127.0.0.1:8081). **Saving source edits
changes files in the selected checkout.** Check the branch and preserve any unsaved source or
layout drafts before switching branches or refreshing files.

A fresh checkout includes the saved views beside their SysML files. From the Homelab
repository root in Linux or WSL, check that they match the publication selections and
print the folder path as the server sees it in that environment.

```bash
python3 scripts/skyview/local_views.py --check
realpath architecture/model
```

In **Default workspace**, register the folder once through **Add project → Local → Browse…**.
Choose the approved **homelab → architecture → model**, then **Select folder → Open folder**.
If the approved location is missing, check the server's folder approvals and choose
**Refresh approved locations**. Use the Linux path visible to the server in WSL.
**Git → Clone** creates a separate checkout. Reserve ZIP imports for offline reviews.
Before editing layouts, follow the [saved view workflow](../engineering/publication.md#use-skyview).

Reuse that registration. Check for `HomelabProject.sysml` at the project root.
After a source edit outside SkyView, bring the workbench into focus. If a file moved,
preserve any draft and reopen it under the new owner in the project map. Update bookmarks
using the [current source path and saved view ID](#open-a-saved-diagram-by-url).

- **Diagram** refreshes a clean projection after the next directory scan. Allow time for
  indexing and check the changed element in the selected view.
- **Code** can keep the earlier text and show **File changed on disk**. Preserve any draft,
  choose **Reload file** and check the updated source before editing.
- If only **Model diagram** appears, verify the project and source file, then
  [check the saved views](../engineering/publication.md#use-skyview) and reopen the owner.

Use the checkout terminal for Git status and signed commits. If the **Repository** panel
cannot read a Windows checkout mounted in WSL, check the branch and changes with Windows Git.
The model can still refresh from disk while the panel reports an error.

## Find a saved view

Use **Model scope** and **Containment** to inspect ownership.
For example, open `cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml` and select
**Platform network plan → Edge / DMZ** to find External edge, Delivery edge and Ordinary clients.
Open `cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml` and inspect **ProxmoxProtectionAlignedSdnGroups**
for the selected VNet hierarchy.

1. For **System Overall**, expand **HomelabLogicalArchitecture.sysml → Diagrams**.
   Choose **Homelab | System overall — private cloud architecture**. Use **Fit diagram to window**.
   Read the design basis above the tiers and follow a service down to Cloud infrastructure.
   Review security, privacy, service management and independent offline custody on the right.
   Double-click **Software Intake** for the logical service boundary or **Trust** for the combined
   boot, service and recovery view. Follow the [connected review map](../engineering/connected-architecture.md#from-system-overall)
   to open other focused views under their owners.
2. For [three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg),
   use **views → HomelabPlacementViews.sysml → Diagrams → Homelab | Three-host placement**.
3. For [reusable configuration design](../../architecture/generated/HomelabConfigurationDesign.svg),
   use **cloud-infrastructure → shared-platform → hosting → PlatformConfiguration.sysml → Diagrams**.
4. For the [Stage 1 proxy pair](../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg), use
   **platform-services → software-supply → software-intake → SoftwareIntakeProductArchitecture.sysml → Diagrams**.
   Select **Stage 1 | Cache solution** to compare both servers, **Stage 1 | Cache full-clone deployment**
   for template provenance and **Stage 1 | Cache guest realization** for their shared structure.
   Change `VirtualCacheGuest` once for both. The two named usages select the Terraform keys.
   For settings shared with `intake-1`, open **cloud-infrastructure → shared-platform → hosting → PlatformGuestTemplates.sysml
   → Diagrams → Platform | Reusable Linux template and guest**. The approved item supplies
   the source. The managed OS supplies the agent for each VM.
   In the same file, select **Shared Platform | Managed Linux baseline lifecycle**.
   Follow the [publication decision](../operations/01-hosting/templates/template-lifecycle.md)
   to a new VM and compare the retained origin of an existing guest. Use
   **PlatformLogicalArchitecture.sysml → Diagrams → Shared Platform | Delegated VM lifecycle authority**
   to trace the two [requests](../engineering/delegated-capacity.md).
5. For [reusable Software Intake roles](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg),
   use **HomelabLogicalArchitecture.sysml → Diagrams → Software Intake | Logical service boundary**.
   The reusable logical definition is in **platform-services → software-supply → software-intake
   → SoftwareIntakeLogicalArchitecture.sysml**.
   For boot trust and recovery, open **cloud-infrastructure → shared-platform → hosting
   → PlatformBootIntegrity.sysml** in **Code**.
6. Under **platform-services → trust**, open **CryptographicTrustProductArchitecture.sysml → Diagrams
   → Cryptographic Trust | Certificate authority solution**. Follow `ca-1` in
   **HomelabIssuerProductArchitecture.sysml → Diagrams → Trust | Infrastructure issuer placement**
   to see its Debian services, guest devices and shared providers. Open
   **CryptographicTrustVerificationCases.sysml → Diagrams → Cryptographic Trust | Issuer readiness and recovery**
   for the checks before release. For key custody, open the **Diagrams** branch of `HomelabHsmAccess.sysml`,
   `HomelabUsbHsm.sysml`, or `HomelabOfflineCertificateAuthority.sysml` for the
   [focused trust views](../reference/capabilities/08-cryptography/README.md#focused-trust-views).
7. Under **security-and-privacy → service-access → HomelabRuntimeTrust.sysml → Diagrams**, open
   **Trust | Service certificates and client peer verification** for the separate runtime path.
8. Back in **CryptographicTrustProductArchitecture.sysml**, select **Cryptographic Trust | Certificate renewal and revocation**.
   Trace the logging producer to **cloud-service-management → operations → ProtectedLoggingProductArchitecture.sysml**
   and open **Protected logging | Collection and custody**. In the same file, select
   **Protected logging | Issuer journal and audit streams**. Follow the journal and OpenXPKI
   file to the two senders inside `ca-1`, then through `syslog-ng` to the data disk in `log-1`.
   In the same folder open **ObservabilityProductArchitecture.sysml**
   and select **Observability | Services KaaS solution**. Follow only the approved copies across tiers.

For [Foundation and Platform](../../architecture/README.md#foundation-and-platform), start in
**cloud-service-management**. Foundation and Bootstrap are siblings in the project map.

- For the commissioning decision, open **foundation → FoundationProductArchitecture.sysml →
  Diagrams → Foundation ready for IaC | Execution and recovery**.
- For the execution host, return to **cloud-service-management** and open
  **bootstrap → BootstrapProductArchitecture.sysml → Diagrams → Foundation bootstrap | boot-1 guest realization**.
- For the shared providers, start at the project root and open **cloud-infrastructure →
  shared-platform → PlatformLogicalArchitecture.sysml → Diagrams → Shared Platform | Guest providers and physical equipment**.
- For the [Platform solution](../deployment/foundation/proxmox/README.md#figure-platform-solution), open
  **PlatformProductArchitecture.sysml → Diagrams → Shared Platform | Platform solution** in that same
  **shared-platform** folder. Follow the guest's disk or network attachment to its provider.

Use **Code** in each owner's `VerificationCases` file for the distinct verification and validation objectives.

Open the **Diagrams** branch of these sources for the additional saved views.

| Saved view | Project file under `architecture/model/` |
| --- | --- |
| [Homelab \| One organization and its service boundary](../../architecture/generated/HomelabPrivateCloudBoundary.svg) | `HomelabLogicalArchitecture.sysml` |
| [Deployment \| Return to Software Intake after trust](../../architecture/generated/deployment/SoftwareIntakeCommissioning.svg) | `deployment/HomelabDeploymentLifecycle.sysml` |
| [Trust \| Infrastructure issuer roles and obligations](../../architecture/generated/trust/HomelabIssuerObligations.svg) | `HomelabLogicalArchitecture.sysml` |
| [Shared Platform \| Proxmox switched host networking](../../architecture/generated/platform/networking/ProxmoxSwitchedHostNetworking.svg) | `cloud-infrastructure/hardware/networking/ProxmoxHostNetworkRealization.sysml` |
| [Shared Platform \| Platform solution](../../architecture/generated/platform/SharedPlatformSolution.svg) | `cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml` |
| [Shared Platform \| Size the surviving hardware](../../architecture/generated/platform/hosting/SurvivingHardware.svg) | `cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml` |
| [Shared Platform \| Ceph deployment by host](../../architecture/generated/platform/hosting/CephHostDeployment.svg) | `views/CephPlacementViews.sysml` |
| [Shared Platform \| Select topology and check workload capacity](../../architecture/generated/platform/hosting/CombinedWorkloadCapacity.svg) | `cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml` |
| [Shared Platform \| Maintain one host with HA](../../architecture/generated/platform/hosting/HostMaintenanceWindow.svg) | `configurations/FourHostMaintenance.sysml` |
| [Shared Platform \| Use cases](../../architecture/generated/platform/PlatformUseCaseCoverage.svg) | `cloud-infrastructure/shared-platform/PlatformUseCases.sysml` |
| [Shared Platform \| Obligations](../../architecture/generated/platform/PlatformObligations.svg) | `cloud-infrastructure/shared-platform/PlatformRequirements.sysml` |
| [Shared Platform \| Guest provisioning and acceptance](../../architecture/generated/platform/PlatformGuestProvisioning.svg) | `cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml` |
| [Shared Platform \| Protected capacity lifecycle](../../architecture/generated/platform/PlatformProtectedCapacity.svg) | `cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml` |
| [Resilience \| Degradation and remaining protection](../../architecture/generated/resilience/PlatformDegradation.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Resilience \| Service and protection restoration](../../architecture/generated/resilience/ServiceAndProtectionRestoration.svg) | `resilience/HomelabRecoveryRequirements.sysml` |
| [Shared Platform \| Guest provisioning examples](../../architecture/generated/platform/PlatformGuestExamples.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Shared Platform \| Ceph OSD backing and physical media](../../architecture/generated/platform/CephOsdPhysicalBacking.svg) | `cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml` |
| [Shared Platform \| Tagged bridge and SDN VNet](../../architecture/generated/platform/ProxmoxGuestAttachmentVariants.svg) | `cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml` |
| [Development \| Protected infrastructure runner and recovery](../../architecture/generated/software-delivery/ProtectedInfrastructureRunner.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Vault \| Claims, CSI and proposed physical placement](../../architecture/generated/control-services/VaultPersistenceAndPlacement.svg) | `application-services/applications/ControlServicesProductArchitecture.sysml` |
| [Vault \| Audit delivery and independent acceptance](../../architecture/generated/control-services/VaultAuditDeliveryAndAcceptance.svg) | `application-services/applications/ControlServicesProductArchitecture.sysml` |
| [Public Edge \| Load-balancer guest and platform backing](../../architecture/generated/service-access/PublicEdgeGuestRealization.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Identity \| Dedicated FreeIPA guests](../../architecture/generated/control-services/IdentityGuestRealization.svg) | `HomelabLogicalArchitecture.sysml` |
| [Protected logging \| Collection and custody](../../architecture/generated/trust-and-evidence/ProtectedLoggingSolution.svg) | `cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml` |
| [Protected logging \| Receiver guest realization](../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Protected logging \| Receiver and routing choices](../../architecture/generated/trust-and-evidence/ProtectedLoggingRoutingChoices.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Protected logging \| Original custody and checkpoint recovery](../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Public Edge \| Approved template and cloned guest](../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Public Edge \| Approved Linux template contents](../../architecture/generated/service-access/PublicEdgeTemplateContents.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Cryptographic Trust \| Certificate authority solution](../../architecture/generated/trust/CryptographicTrustSolution.svg) | `platform-services/trust/CryptographicTrustProductArchitecture.sysml` |
| [Cryptographic Trust \| Certificate renewal and revocation](../../architecture/generated/trust/CertificateLifecycle.svg) | `platform-services/trust/CryptographicTrustProductArchitecture.sysml` |
| [Cryptographic Trust \| Issuer readiness and recovery](../../architecture/generated/trust/CryptographicTrustHandoff.svg) | `platform-services/trust/CryptographicTrustVerificationCases.sysml` |
| [Trust \| Infrastructure issuer placement](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg) | `platform-services/trust/HomelabIssuerProductArchitecture.sysml` |
| [Vault \| Independent Transit unseal alternative](../../architecture/generated/control-services/VaultTransitUnsealRealization.svg) | `platform-services/trust/VaultTransitUnsealRealization.sysml` |
| [Trust \| Optional network HSM issuer path](../../architecture/generated/trust/NetworkHsmIssuerRealization.svg) | `platform-services/trust/NetworkHsmIssuerRealization.sysml` |
| [Trust \| Infrastructure PKI chain evidence](../../architecture/generated/trust/HomelabInfrastructureTrustChain.svg) | `platform-services/trust/HomelabInfrastructureTrustChain.sysml` |
| [Trust \| Logging certificate enrollment](../../architecture/generated/trust/LoggingCertificateEnrollment.svg) | `platform-services/trust/HomelabCertificateEnrollment.sysml` |
| [Software Intake \| Roles and obligations](../../architecture/generated/software-intake/SoftwareIntakeObligations.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml` |
| [Software Intake \| Operating without Tier 2](../../architecture/generated/software-intake/SoftwareIntakeContinuity.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml` |
| [Stage 1 \| Cache members and recovery](../../architecture/generated/software-intake/SoftwareIntakeCacheService.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Platform \| Reusable Linux template and guest](../../architecture/generated/platform/hosting/ManagedLinuxTemplate.svg) | `cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml` |
| [Stage 1 \| Cache full-clone deployment](../../architecture/generated/software-intake/SoftwareIntakeCacheFullClones.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Stage 1 \| Cache guest realization](../../architecture/generated/software-intake/SoftwareIntakeCacheGuestRealization.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Shared Platform \| Selected network attachments across tiers](../../architecture/generated/platform/networking/PlatformReferenceNetworkAttachments.svg) | `cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml` |
| [Shared Platform \| Reference networks by protection zone](../../architecture/generated/platform/networking/PlatformReferenceNetworkPlan.svg) | `cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml` |
| [Foundation network \| Commissioning and verification order](../../architecture/generated/platform/networking/FoundationNetworkCommissioningOrder.svg) | `cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml` |
| [Foundation network \| Commissioning paths](../../architecture/generated/platform/networking/FoundationNetworkCommissioning.svg) | `cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml` |
| [Deployment \| Reference installation order](../../architecture/generated/deployment/HomelabDeploymentOrder.svg) | `deployment/HomelabDeploymentLifecycle.sysml` |
| [Foundation ready for IaC \| Execution and recovery](../../architecture/generated/foundation/HomelabFoundationReference.svg) | `cloud-service-management/foundation/FoundationProductArchitecture.sysml` |
| [Foundation bootstrap \| boot-1 guest realization](../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg) | `cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml` |
| [Organization \| Tier repository ownership](../../architecture/generated/change-management/HomelabTierOwnership.svg) | `cloud-service-management/change-management/HomelabTierOwnership.sysml` |
| [Shared Platform \| Guest providers and physical equipment](../../architecture/generated/platform/SharedPlatformProviders.svg) | `cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml` |
| [Shared Platform \| Delegated VM lifecycle authority](../../architecture/generated/platform/DelegatedProvisioning.svg) | `cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml` |
| [Platform \| VMID full-clone cutover](../../architecture/generated/change-management/VmidFullCloneCutover.svg) | `cloud-service-management/change-management/HomelabVmidCutoverReference.sysml` |
| [Availability \| Placement after a host rejoins](../../architecture/generated/resilience/PlatformPostRejoinPlacement.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Recovery \| Complete host loss](../../architecture/generated/resilience/PlatformCompleteHostLossRecovery.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [Software Intake \| Retrieval goals and proxy checks](../../architecture/generated/software-intake/SoftwareIntakeUseCaseCoverage.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml` |
| [Availability \| Qualified HA maintenance path](../../architecture/generated/resilience/ClusterHaMaintenanceAcceptance.svg) | `cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml` |
| [Lab \| Workload telemetry placement](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Observability \| Services KaaS solution](../../architecture/generated/trust-and-evidence/ObservabilitySolution.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Observability \| Signal pipelines and queue placement](../../architecture/generated/trust-and-evidence/ObservabilityPipelinePlacement.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Availability \| Running-member failover](../../architecture/generated/resilience/PlatformRunningMemberFailover.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Fenced VM restart](../../architecture/generated/resilience/PlatformFencedVmRestart.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Planned live migration](../../architecture/generated/resilience/PlatformPlannedLiveMigration.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Availability \| Live migration, fenced restart and service failover](../../architecture/generated/resilience/PlatformAvailabilityMechanisms.svg) | `resilience/PlatformAvailabilityScenarios.sysml` |
| [Shared platform \| Direct Proxmox host management](../../architecture/generated/platform/hosting/ProxmoxHostManagementReference.svg) | `cloud-infrastructure/shared-platform/hosting/ProxmoxHostManagementReference.sysml` |
| [Recovery \| Verified restore and controlled cutover](../../architecture/generated/resilience/PlatformRecoveryCutover.svg) | `resilience/PlatformRecoveryCutover.sysml` |
| [Observability \| Dedicated VM initial placement](../../architecture/generated/trust-and-evidence/ObservabilityInitialPlacementReference.svg) | `cloud-service-management/operations/ObservabilityInitialPlacementReference.sysml` |
| [Trust \| Software issuer key custody](../../architecture/generated/trust/SoftwareIssuerKeyRealization.svg) | `platform-services/trust/SoftwareIssuerKeyRealization.sysml` |
| [Trust \| USB provider members and recovery](../../architecture/generated/trust/HomelabHsmRecovery.svg) | `platform-services/trust/HomelabHsmAccess.sysml` |
| [Trust \| Single local USB issuer](../../architecture/generated/trust/LocalUsbIssuerRealization.svg) | `platform-services/trust/LocalUsbIssuerRealization.sysml` |
| [Shared platform \| VMID allocation and retained identity](../../architecture/generated/change-management/HomelabVmidAllocationReference.svg) | `cloud-service-management/change-management/HomelabVmidAllocationReference.sysml` |
| [Control \| One-host write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg) | `resilience/HomelabControlWriteCoverage.sysml` |
| [Control \| State backing for API, directory and issuer](../../architecture/generated/resilience/HomelabControlStateBacking.svg) | `resilience/HomelabControlWriteCoverage.sysml` |
| [Control \| Independent audit receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) | `security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| [Operations \| Evidence, telemetry and recovery](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) | `HomelabCapabilityArchitecture.sysml` |
| [Observability \| Kubernetes diagnostic metric export](../../architecture/generated/trust-and-evidence/KubernetesDiagnosticRealization.svg) | `cloud-service-management/operations/KubernetesDiagnosticRealization.sysml` |
| [Protected logging \| Checkpoint and backup health](../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg) | `cloud-service-management/operations/ProtectedLoggingJobHealth.sysml` |
| [Protected logging \| From producer trust to an independent alert](../../architecture/generated/trust-and-evidence/ProtectedSourceResponse.svg) | `cloud-service-management/operations/OperationsVisibilityVerificationCases.sysml` |
| [Public edge \| Qualify both TLS hops and signature paths](../../architecture/generated/service-access/PublishedTlsQualification.svg) | `security-and-privacy/service-access/PublishedTlsQualification.sysml` |
| [Identity \| Optional Windows compatibility](../../architecture/generated/control-services/WindowsIdentityCompatibilityReference.svg) | `platform-services/identity/WindowsIdentityCompatibilityReference.sysml` |
| [Stage 2 \| Verified software publication](../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Verified Publication \| Intake guest and platform backing](../../architecture/generated/software-intake/VerifiedPublicationGuestRealization.svg) | `platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Software Delivery \| Approval and exact OCI pull](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) | `platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml` |
| [Software Delivery \| Registry publication and retrieval](../../architecture/generated/software-delivery/ArtifactRegistryAuthority.svg) | `platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml` |
| [Identity Reference Deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Passwordless sign-in and elevation](../../architecture/generated/control-services/PasswordlessAccess.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| SSH routes and target privileges](../../architecture/generated/control-services/HostAdministration.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Workstation proof and SSH issuance](../../architecture/generated/control-services/WorkstationIssuance.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Controlled administrator elevation](../../architecture/generated/control-services/AdministratorElevation.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Withdrawal and session termination](../../architecture/generated/control-services/IdentityWithdrawal.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Protected access evidence](../../architecture/generated/control-services/IdentityProtectedEvidence.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Identity \| Workstation and WebAuthn enrollment](../../architecture/generated/control-services/HumanEnrollment.svg) | `platform-services/identity/IdentityProductArchitecture.sysml` |
| [Private Control Kubernetes API Endpoint](../../architecture/generated/platform/kubernetes/HomelabPrivateApiEndpoint.svg) | `platform-services/workload-execution/kubernetes/HomelabPrivateApiEndpoint.sysml` |
| [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Homelab \| Service continuity across tiers](../../architecture/generated/resilience/ServiceContinuityReview.svg) | `resilience/HomelabVerificationCases.sysml` |
| [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Lab KaaS \| Private application execution](../../architecture/generated/lab-environments/LabWorkloadRuntime.svg) | `application-services/lab-environments/LabWorkloadProductArchitecture.sysml` |
| [Lab KaaS \| Application handoff checks](../../architecture/generated/lab-environments/LabWorkloadHandoff.svg) | `application-services/lab-environments/LabWorkloadProductArchitecture.sysml` |
| [Optional Public Certificate Distribution](../../architecture/generated/service-access/PublicCertificateDistribution.svg) | `application-services/public-edge/HomelabAccessProductArchitecture.sysml` |
| [Tier 1 Delivery \| Flux and Spinnaker authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Development \| GitLab and external data services](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Standalone GitLab VM \| Service and live data](../../architecture/generated/software-delivery/GitLabStandaloneVm.svg) | `platform-services/software-supply/software-delivery/GitLabStandaloneVmRealization.sysml` |
| [Development \| General CI and optional trusted infrastructure execution](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Kubernetes runner \| Job image startup](../../architecture/generated/software-delivery/KubernetesJobImageStart.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceBehavior.sysml` |
| [Protected logging \| Control node collectors](../../architecture/generated/trust-and-evidence/ProtectedControlNodeCollection.svg) | `security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml` |
| [Protected logging \| Authenticated producers and readers](../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg) | `security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml` |
| [Guest provisioning \| One tier-owned input set](../../architecture/generated/deployment/TierGuestProvisioningInputs.svg) | `cloud-service-management/provisioning/GuestProvisioningInputs.sysml` |
| [Linux guest deployment \| State and configuration handoff](../../architecture/generated/deployment/LinuxGuestDeploymentState.svg) | `cloud-service-management/provisioning/GuestProvisioningInputs.sysml` |
| [Tier 1 Delivery \| Argo CD scoped application alternative](../../architecture/generated/software-delivery/ArgoCdApplicationRealization.svg) | `platform-services/software-supply/software-delivery/ArgoCdApplicationRealization.sysml` |
| [General Podman runner VM \| Job and artifact boundaries](../../architecture/generated/software-delivery/GeneralPodmanRunnerVm.svg) | `platform-services/software-supply/software-delivery/PodmanRunnerVmRealization.sysml` |
| [Tier 1 Delivery \| Spinnaker runtime and file recovery](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Tier 1 Delivery \| Independent Harbor registry](../../architecture/generated/software-delivery/HarborRegistryReference.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Development \| Optional bootable image publication](../../architecture/generated/software-delivery/BootImagePublication.svg) | `platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Observability \| Approved signal paths](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Observability \| Authorized readers](../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Observability \| Log and trace queries](../../architecture/generated/trust-and-evidence/ObservabilityLogAndTraceQueries.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Lab \| Scoped workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |
| [Independent health \| Detection and notification](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Observability \| Deployment profiles](../../architecture/generated/trust-and-evidence/ObservabilityDeploymentProfiles.svg) | `cloud-service-management/operations/ObservabilityDeploymentProfiles.sysml` |
| [Dedicated observability VMs \| Runtime and local state](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedVms.svg) | `cloud-service-management/operations/ObservabilityVmRealization.sysml` |
| [Independent monitoring \| Guest and network placement](../../architecture/generated/trust-and-evidence/IndependentMonitoringPlacement.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Trust \| ORCA original-state custody](../../architecture/generated/trust/OrcaOriginalStateCustody.svg) | `platform-services/trust/HomelabOfflineCertificateAuthority.sysml` |
| [Dedicated observability VMs \| Metrics and search delivery](../../architecture/generated/trust-and-evidence/ObservabilityDedicatedDelivery.svg) | `cloud-service-management/operations/ObservabilityVmRealization.sysml` |
| [Protected logging \| Retained reference path](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg) | `cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml` |
| [Recovery \| Authorized restore inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [GitLab data VMs \| Cold component copies to NAS](../../architecture/generated/software-delivery/GitLabDataFilesystemBackup.svg) | `platform-services/software-supply/software-delivery/GitLabDataBackupRealization.sysml` |
| [Control \| Keycloak database file backup](../../architecture/generated/control-services/KeycloakFilesBackup.svg) | `application-services/applications/ControlApplicationsReference.sysml` |
| [Recovery \| Independent and offsite copies](../../architecture/generated/resilience/OffsiteRecoveryPath.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [Control \| Keycloak database file recovery](../../architecture/generated/control-services/KeycloakFilesRecovery.svg) | `application-services/applications/ControlApplicationsReference.sysml` |
| [Kubernetes \| Cluster provisioning](../../architecture/generated/platform/kubernetes/KubernetesClusterProvisioning.svg) | `platform-services/workload-execution/kubernetes/KubernetesProductArchitecture.sysml` |
| [Control KaaS \| Signed Talos VM realization](../../architecture/generated/platform/kubernetes/ControlKaasTalosVmRealization.svg) | `platform-services/workload-execution/kubernetes/ControlKaasTalosReference.sysml` |
| [Control KaaS \| Basic platform reference deployment](../../architecture/generated/platform/kubernetes/ControlBasicPlatform.svg) | `platform-services/workload-execution/kubernetes/ControlPlatformProductArchitecture.sysml` |
| [Control \| Application reference placement](../../architecture/generated/control-services/ControlApplicationReference.svg) | `application-services/applications/ControlApplicationsReference.sysml` |
| [Observability \| Tier 0 approved exports](../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) | `cloud-service-management/operations/ObservabilityProductArchitecture.sysml` |

`views/HomelabViews.sysml` contains the native viewpoint and view declarations. Opening
its automatic **Model diagram** shows those declarations; the saved architecture overview belongs
to the logical model file above. The placement file instead contains typed references bound to
existing occurrences, with its own saved sidecar. They remain part of the same project.

Use [the publication workflow](../engineering/publication.md#use-skyview) to reconcile saved layout
changes with their versioned files, validate the model and regenerate the selected views.
Keep SkyView's default colours.

`configurations/ThreeHostBaseline.sysml` selects the accepted counts and A/B/C slots.
`configurations/FourHostMaintenance.sysml` selects four independent hosts for
[one-at-a-time maintenance](../operations/01-hosting/proxmox-ha.md#node-maintenance).
Review the four runtime allocations alongside the three-host HA reference. Open
**Shared Platform | Select topology and check workload capacity** in
`cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml` to trace
both selections to the [whole workload check](../reference/capabilities/04-hosting/05-availability.md#check-the-whole-workload).
Generic definitions use count-driven collections and placement predicates; worker and per-host OSD
values remain unknown. Illustrative twenty-host eligibility and two-host rejection are analytical
screens, not deployed configurations or runtime resilience results.

## Open a saved diagram by URL

Keep the `project` and `workspace` parameters from the local project's SkyView tab.
System Overall uses these two additional parameters.

```text
file=HomelabLogicalArchitecture.sysml&view=system-overall
```

For another diagram, take `renderInput.path` and `id` from the
[publication manifest](../../architecture/generated/manifest.json). For the local project, remove
the `architecture/model/` prefix before encoding the remaining path as the `file` query value.
Use `id` for `view`. An offline review ZIP keeps the full repository-relative path.

## Whole-system review

Start with System Overall, then follow these owning native files in the same project. Use **Code**
to read the exact contracts and planned assessment criteria; the curated views select their
own structural questions and do not display every behavior or obligation.

| Review question | Project file under `architecture/model/` |
| --- | --- |
| What does the private cloud provide, and whose authority is preserved? | `HomelabConcept.sysml` |
| How do the [NIST perspectives](../engineering/methodology.md#cloud-reference-architecture) relate to the selected roles? | `HomelabConcept.sysml` (`HomelabCloudReference`), `HomelabCapabilityArchitecture.sysml` and `HomelabLogicalArchitecture.sysml` |
| How does a client reach a named service, sign in and receive an authorized response or refusal? | `security-and-privacy/service-access/HomelabServiceAccess.sysml` |
| What admits a new network connection, and which execution and access boundaries protect a Lab environment? | `cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml` and `application-services/lab-environments/HomelabLabEnvironmentSpecification.sysml` |
| How do tiers request capacity, publish baselines, maintain nodes and release software? | `cloud-service-management/change-management/HomelabChangeUseCases.sysml` |
| When can a guest pass to its owner, and how does the platform protect the group after a change or a host loss? | `cloud-infrastructure/shared-platform/PlatformUseCases.sysml` and `cloud-infrastructure/shared-platform/PlatformRequirements.sysml` |
| Where are authorization, denial, state custody and recovery handoffs connected? | `cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml` |
| Who retains approved artifacts, and how does the runtime retrieve the accepted digest? | `platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml` |
| Which sources can a publisher change, and what confirms the accepted release actually reached its target? | `platform-services/software-supply/software-delivery/HomelabDeliveryIntegration.sysml` |
| Which operator can provision each cluster, and what must pass before handoff? | Open **Kubernetes \| Cluster provisioning** in `platform-services/workload-execution/kubernetes/KubernetesProductArchitecture.sysml`, then follow `KubernetesVerificationCases.sysml` in the same folder. |
| What does Services KaaS host, and what remains independent of Control KaaS? | `HomelabCapabilityArchitecture.sysml` |
| How do public trust objects, evidence and compatible recovery sets cross boundaries? | `security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| How are certificate enrollment and access to a scoped secret accepted or refused? | `platform-services/trust/HomelabCertificateEnrollment.sysml` and `platform-services/trust/HomelabSecretAccess.sysml` |
| Who detects loss of the monitoring service itself? | `HomelabCapabilityArchitecture.sysml` and `security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml` |
| Which Control writes count as successful and what does a host-loss check observe? | `resilience/HomelabControlWriteCoverage.sysml` |
| When may an audit-required Control write report success? | `resilience/HomelabRecoveryRequirements.sysml` and `security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| Which issuer and access operations need that decision? | `cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml` → **Protected logging \| Security-sensitive operations**. Follow the [scope and route selection](../engineering/audit-receipts.md#which-operations-use-this-decision). |
| How is an administrator key retirement reconciled? | `platform-services/identity/IdentityProductArchitecture.sysml` → **Identity \| Independent retirement receipt**. Follow the [authority and broker](../engineering/audit-receipts.md) to `cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml`. |
| What still needs implementation or operational evidence? | `cloud-service-management/change-management/HomelabChangeVerification.sysml` and `security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml` |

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
