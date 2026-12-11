# Homelab model in SkyView

Open [SkyView](http://127.0.0.1:8081) in **Default workspace** and choose the current
**Homelab architecture** import. A review snapshot may have a descriptive suffix in its name.
The project root contains `architecture/`, `docs/`, `AGENTS.md` and the implementation folders.

1. For **System Overall**, expand **architecture → models**, then **HomelabLogicalArchitecture.sysml → Diagrams**.
   Choose **Homelab | System overall**. Use **Fit diagram to window** to see all tiers and offline custody.
2. For [three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg),
   use **models → views → HomelabPlacementViews.sysml → Diagrams → Homelab | Three-host placement**.
3. For [reusable configuration design](../../architecture/generated/HomelabConfigurationDesign.svg),
   use **models → platform → PlatformConfiguration.sysml → Diagrams**.
4. For the [Stage 1 proxy pair](../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg), use
   **models → software-intake → SoftwareIntakeProductArchitecture.sysml → Diagrams**.
   Select **Stage 1 | Software Intake reference deployment**.
5. For [reusable Software Intake roles](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg),
   use **models → software-intake → SoftwareIntakeLogicalArchitecture.sysml → Diagrams**.
   For boot trust and recovery, open **models → platform → PlatformBootIntegrity.sysml** in **Code**.
6. Under **models → trust**, open the **Diagrams** branch of `HomelabHsmAccess.sysml`,
   `HomelabUsbHsm.sysml`, or `HomelabOfflineCertificateAuthority.sysml` for the
   [focused trust views](../08-reference/capabilities/08-cryptography/README.md#focused-trust-views).
7. Under **models → service-access → HomelabRuntimeTrust.sysml → Diagrams**, open
   **Trust | Service certificates and client peer verification** for the separate runtime path.

Open the **Diagrams** branch of these sources for the additional saved views.

| Saved view | Project file under `architecture/models/` |
| --- | --- |
| [Shared platform providers](../../architecture/generated/platform/SharedPlatformProviders.svg) | `platform/PlatformLogicalArchitecture.sysml` |
| [Delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg) | `platform/PlatformLogicalArchitecture.sysml` |
| [Control write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg) | `resilience/HomelabControlWriteCoverage.sysml` |
| [Protected evidence receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) | `trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml` |
| [Logging and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) | `HomelabCapabilityArchitecture.sysml` |
| [Verified software publication](../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg) | `software-intake/SoftwareIntakeProductArchitecture.sysml` |
| [Approved artifact delivery](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) | `software-delivery/HomelabArtifactSupply.sysml` |
| [Identity Reference Deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) | `control-services/IdentityProductArchitecture.sysml` |
| [Private Control Kubernetes API Endpoint](../../architecture/generated/platform/HomelabPrivateApiEndpoint.svg) | `platform/HomelabPrivateApiEndpoint.sysml` |
| [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Optional Public Certificate Distribution](../../architecture/generated/service-access/PublicCertificateDistribution.svg) | `service-access/HomelabAccessProductArchitecture.sysml` |
| [Tier 1 delivery authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [GitLab reference placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Build execution boundaries](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Spinnaker runtime and recovery](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Harbor registry reference](../../architecture/generated/software-delivery/HarborRegistryReference.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Boot image publication](../../architecture/generated/software-delivery/BootImagePublication.svg) | `software-delivery/HomelabDeliveryReferenceConfigurations.sysml` |
| [Approved signal paths](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Authorized observability readers](../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Lab workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |
| [Independent health runtime](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Protected logging reference path](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg) | `trust-and-evidence/IndependentOperationsProductArchitecture.sysml` |
| [Authorized recovery inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg) | `resilience/RecoveryAccessArchitecture.sysml` |
| [Control application reference placement](../../architecture/generated/control-services/ControlApplicationReference.svg) | `control-services/ControlApplicationsReference.sysml` |
| [Approved Tier 0 telemetry exports](../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) | `trust-and-evidence/ObservabilityProductArchitecture.sysml` |

`architecture/models/views/HomelabViews.sysml` contains the native viewpoint and view declarations. Opening
its automatic **Model diagram** shows those declarations; the saved architecture overview belongs
to the logical model file above. The placement file instead contains typed references bound to
existing occurrences, with its own saved sidecar. They remain part of the same project.

Use the [current SkyView publication workflow](../engineering/publication.md) to prepare the native
project ZIP, import a fresh project into the local workbench, edit saved layout, export proposals,
validate and regenerate the selected views. Git owns the accepted native model and standard
saved layouts. The project uses SkyView's default colours.

`architecture/models/configurations/ThreeHostBaseline.sysml` selects the accepted counts and A/B/C slots.
Generic definitions use count-driven collections and placement predicates; worker and per-host OSD
values remain unknown. Illustrative twenty-host eligibility and two-host rejection are analytical
screens, not deployed configurations or runtime resilience results.

## Whole-system review

Start with System Overall, then follow these owning native files in the same project. Use **Code**
to read the exact contracts and planned assessment criteria; the curated views select their
own structural questions and do not display every behavior or obligation.

| Review question | Project file under `architecture/models/` |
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
