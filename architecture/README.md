# Homelab architecture

Homelab helps one organization run its own IT, from a home lab to a small business with several
administrators. Pool compute, storage and networking, provision repeatably and give each team
access to its services without handing over the platform. Start with administrator-led deployment.
The [private cloud boundary](generated/HomelabPrivateCloudBoundary.svg) and
[scope guide](../docs/reference/capabilities/01-background/README.md#where-this-repository-fits)
explain what is delegated and what remains an operating responsibility.

[![Homelab system overall](generated/HomelabSystemOverall.svg)](generated/HomelabSystemOverall.svg)

Start on the left with the people and external systems that use or support Homelab. Follow
their services through the tiers to Cloud infrastructure below. Tier 0 controls the Shared
platform that manages the hardware. The top shows what guides the design and how to assess it.
On the right, service management, security and privacy span the tiers. Offline custody stays independent.
In SkyView, open [HomelabLogicalArchitecture.sysml](model/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — private cloud architecture**.

The [NIST mapping](../docs/engineering/methodology.md#cloud-reference-architecture) explains how
to assess each offering. Lower tiers must still operate, start and recover when higher tiers
are unavailable. Controlled updates can wait.

## Choose a path

| I want to… | Start here | Continue to |
| --- | --- | --- |
| Understand the design | [Context](generated/HomelabSystemContext.svg) → [each System Overall part](../docs/engineering/connected-architecture.md#from-system-overall) | [Follow a responsibility](#follow-a-responsibility) |
| Deploy one capability | [Installation order](../docs/deployment/README.md#figure-deployment-sequence) | [First retrieval](../docs/deployment/stage-01-software-intake/README.md) → [verified publication](../docs/deployment/stage-02-trust/step-15b-verified-intake.md) |
| Trace a system need into IaC | [Engineering plan and workflow](../docs/engineering/methodology.md#engineering-plan) | [Foundation to Software Intake](../docs/engineering/methodology.md#foundation-to-software-intake) |
| Change a design or implementation | [Read and change the model](#read-and-change-the-model) → [development](../docs/development/README.md) | [Model and IaC checks](../docs/engineering/implementation-binding.md) |
| Operate or recover | [Operations](../docs/operations/README.md) → [recovery sequence](../docs/operations/06-resilience/recovery/platform.md#reference-recovery-sequence) | [Verification gaps](../docs/engineering/verification.md#current-requirement-coverage) |
| Review the migration | [Engineering plan](../docs/engineering/methodology.md#engineering-plan) | [What the earlier design provided](../docs/engineering/legacy-migration.md#what-the-november-design-provided) · [Baseline scope](#baseline-scope) |

## Follow a responsibility

Use the [card-by-card review map](../docs/engineering/connected-architecture.md#from-system-overall)
to move from a System Overall usage through its role, scenario, requirements, solution, backing
resources and verification. These common starting points open the portable SVG for the saved SkyView view.

| System Overall area | Focused design views |
| --- | --- |
| Shared platform | [Platform solution](generated/platform/SharedPlatformSolution.svg) · [Providers and physical backing](generated/platform/SharedPlatformProviders.svg) · [Delegated provisioning](generated/platform/DelegatedProvisioning.svg) |
| Software Intake | [Controlled retrieval](generated/software-intake/SoftwareIntakeLogicalView.svg) · [Cache solution](generated/software-intake/SoftwareIntakeControlledProxyPair.svg) · [Host separation](generated/software-intake/SoftwareIntakeCacheHostPlacement.svg) · [Full clones](generated/software-intake/SoftwareIntakeCacheFullClones.svg) · [Tier 1 verified publication](generated/software-intake/VerifiedSoftwarePublication.svg) |
| Software delivery | [Approved artifact delivery](generated/software-delivery/ApprovedArtifactDelivery.svg) |
| Trust and custody | [Certificate authority solution](generated/trust/CryptographicTrustSolution.svg) · [Issuer placement](generated/trust/HomelabIssuerProductArchitecture.svg) · [Readiness and recovery](generated/trust/CryptographicTrustHandoff.svg) · [Offline CA ceremony](generated/trust/HomelabOfflineCertificateAuthority.svg) · [HSM client access](generated/trust/HomelabHsmAccess.svg) · [USB HSM internals](generated/trust/HomelabUsbHsm.svg) · [Runtime TLS](generated/service-access/HomelabRuntimeTrust.svg) |
| Control and operations | [Control write coverage](generated/resilience/HomelabControlWriteCoverage.svg) · [Independent audit receipt](generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) · [Logging and telemetry](generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) |

The [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage) links the retained Mermaid sequences, procedures and reference profiles.

| What to review | Native owners |
| --- | --- |
| Operating purpose and cloud boundary | [Concept and NIST references](model/HomelabConcept.sysml), [capability perspectives](model/HomelabCapabilityArchitecture.sysml), [System Overall source](model/HomelabLogicalArchitecture.sysml) |
| Shared hosting, network boundaries and Lab ownership | [Platform roles](model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml), [network admission](model/cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml), [Lab environments](model/application-services/lab-environments/HomelabLabEnvironmentSpecification.sysml) |
| Service use and trusted access | [Published service access](model/security-and-privacy/service-access/HomelabServiceAccess.sysml), [certificate enrollment](model/platform-services/trust/HomelabCertificateEnrollment.sysml), [service TLS identity](model/security-and-privacy/service-access/HomelabRuntimeTrust.sysml), [secret access](model/platform-services/trust/HomelabSecretAccess.sysml) |
| Cryptographic Trust | [Use cases](model/platform-services/trust/CryptographicTrustUseCases.sysml), [requirements](model/platform-services/trust/CryptographicTrustRequirements.sysml), [activation review](model/platform-services/trust/CryptographicTrustFunctionalArchitecture.sysml), [logical roles](model/platform-services/trust/CryptographicTrustLogicalArchitecture.sysml), [CA solution](model/platform-services/trust/CryptographicTrustProductArchitecture.sysml), [issuer guest](model/platform-services/trust/HomelabIssuerProductArchitecture.sysml), [verification and validation](model/platform-services/trust/CryptographicTrustVerificationCases.sysml) |
| Key providers and offline root custody | [HSM client access](model/platform-services/trust/HomelabHsmAccess.sysml), [USB HSM](model/platform-services/trust/HomelabUsbHsm.sysml), [offline CA ceremony](model/platform-services/trust/HomelabOfflineCertificateAuthority.sysml) |
| Approved supply, change and actual release outcome | [Software intake](model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml), [guarded change](model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml), [artifact supply](model/platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml), [release feedback](model/platform-services/software-supply/software-delivery/HomelabDeliveryIntegration.sysml) |
| Protected Logging | [Use cases](model/cloud-service-management/operations/ProtectedLoggingUseCases.sysml), [requirements](model/cloud-service-management/operations/ProtectedLoggingRequirements.sysml), [handoff](model/cloud-service-management/operations/ProtectedLoggingFunctionalArchitecture.sysml), [custody roles](model/cloud-service-management/operations/ProtectedLoggingLogicalArchitecture.sysml), [solution](model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml), [verification and validation](model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml) |
| Observability | [Use cases](model/cloud-service-management/operations/ObservabilityUseCases.sysml), [requirements](model/cloud-service-management/operations/ObservabilityRequirements.sysml), [read coverage](model/cloud-service-management/operations/ObservabilityFunctionalArchitecture.sysml), [roles](model/cloud-service-management/operations/ObservabilityLogicalArchitecture.sysml), [solution](model/cloud-service-management/operations/ObservabilityProductArchitecture.sysml), [verification and validation](model/cloud-service-management/operations/ObservabilityVerificationCases.sysml) |
| Independent operations and Control recovery | [Capability roles](model/HomelabCapabilityArchitecture.sysml), [trust and evidence](model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [Control write coverage](model/resilience/HomelabControlWriteCoverage.sysml), [recovery requirements](model/resilience/HomelabRecoveryRequirements.sysml) |

The [saved-view list](../docs/development/skyview.md) locates the focused identity, access, delivery, observability and recovery views in the same project.
The [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage) maps each historical figure to its current view, native contract or guide.

## Read and change the model

Homelab has **one system model**. The files under `architecture/model/` organize its
source by responsibility. The diagrams show different views of that same model.

Start at [HomelabProject](model/HomelabProject.sysml). The
[concept](model/HomelabConcept.sysml) explains why the platform exists. The
[system specification](model/HomelabSystemSpecification.sysml) defines scenarios and obligations.
The [logical structure](model/HomelabLogicalArchitecture.sysml) and
[capability definitions](model/HomelabCapabilityArchitecture.sysml) show who does the work.
The [native viewpoints](model/views/HomelabViews.sysml) explain the questions behind the drawings.

### Find the responsible subsystem

Use the [provider responsibilities](model/HomelabCapabilityArchitecture.sysml) to find the
subject of a change. The directories organize the one native model. A service can use a
provider in another directory and keep its own authority, requirements and verification cases.

| Under `architecture/model/` | What lives there |
| --- | --- |
| [Application services](model/application-services/) | [Applications](model/application-services/applications/) and their workload details, [public edge](model/application-services/public-edge/) and [lab environments](model/application-services/lab-environments/). Control applications retain Tier 0 ownership. |
| [Platform services](model/platform-services/) | [Software Intake](model/platform-services/software-supply/software-intake/) and [Software Delivery](model/platform-services/software-supply/software-delivery/) share the software supply responsibility. [Kubernetes](model/platform-services/workload-execution/kubernetes/) provides workload execution. [Identity](model/platform-services/identity/) and [Trust](model/platform-services/trust/) own their service contracts. |
| [Cloud infrastructure](model/cloud-infrastructure/) | [Shared platform](model/cloud-infrastructure/shared-platform/) supplies guest hosting, storage and logical networking. [Hardware networking](model/cloud-infrastructure/hardware/networking/) records NICs, switches and physical links. The shared platform files still define equipment types and storage providers. |
| [Cloud service management](model/cloud-service-management/) | [Bootstrap](model/cloud-service-management/bootstrap/) qualifies the execution host. [Foundation](model/cloud-service-management/foundation/) assesses readiness. [Provisioning](model/cloud-service-management/provisioning/), [change management](model/cloud-service-management/change-management/) and [operations](model/cloud-service-management/operations/) cover the service lifecycle. |
| [Security and privacy](model/security-and-privacy/) | [Service access](model/security-and-privacy/service-access/) and [trust and evidence](model/security-and-privacy/trust-and-evidence/) cover cross-service controls. Follow the links to the services that enforce them. |

Keep [resilience](model/resilience/) and [deployment sequencing](model/deployment/) at system
scope. [Configurations](model/configurations/) select the shared baseline. [Views](model/views/)
select existing elements, and [libraries](model/libraries/) contain the adopted native definitions.
Reader guides retain their installation order and existing SVG links. Use the
[SkyView guide](../docs/development/skyview.md) to open the corresponding model file.

### Foundation and Platform

**Foundation** decides when the administrator can commission the system or regain control.
**Bootstrap** independently qualifies the execution host. **Shared Platform** supplies guest
execution, storage and network attachments during provisioning, operation and recovery. All three follow the
[Software Intake file pattern](../docs/engineering/conventions.md#subsystem-source-files).

Follow the [Foundation overview](generated/foundation/HomelabFoundationReference.svg) into the
[Bootstrap detail](generated/foundation/HomelabBootstrapExecutionRealization.svg). Foundation's
`bootstrap` reference (`HL-FOUNDATION-BOOTSTRAP`) points to `HL-BOOT1-REALIZATION`. Both views use
the same execution role and workspace. Change the host design in
[Bootstrap](model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml)
and keep the Stage 1 handoff decision in
[Foundation](model/cloud-service-management/foundation/FoundationFunctionalArchitecture.sysml).

For **Shared platform** in System Overall, open the [Platform solution](generated/platform/SharedPlatformSolution.svg).
The [four-host product](model/configurations/FourHostMaintenance.sysml) selects the
[Ceph deployment](../docs/deployment/foundation/proxmox/README.md#ceph-deployment-by-host).
Each runtime owns its Ceph services. The [three-host HA analysis](model/configurations/ThreeHostBaseline.sysml)
retains the smaller workload placement and loss scenarios.
Follow [a service owner's request](../docs/engineering/connected-architecture.md#shared-platform-and-network-attachment)
from approved capacity to a guest ready for configuration. For installation, start with the
[Proxmox foundation](../docs/deployment/foundation/proxmox/README.md#figure-platform-solution).

For planned host work, follow [maintainHost](model/HomelabSystemSpecification.sysml) through
[the HA requirement](model/resilience/HomelabRecoveryRequirements.sysml) to the
[four-host selection](model/configurations/FourHostMaintenance.sysml) and
[maintenance decision](../docs/operations/01-hosting/proxmox-ha.md#node-maintenance).
Three hosts meet the normal HA population rule. At least four are needed to keep three
eligible during a drain. Check all affected providers and services before admitting work.
For another site count, follow the [topology and workload decision](../docs/reference/capabilities/04-hosting/05-availability.md#check-the-whole-workload)
to the [private selection and IaC checks](../docs/engineering/workload-capacity.md).

| Follow one question | Foundation | Bootstrap | Platform |
| --- | --- | --- | --- |
| Who needs the outcome? | [Administrator regains control](model/cloud-service-management/foundation/FoundationUseCases.sysml) | [Administrator prepares an execution host](model/cloud-service-management/bootstrap/BootstrapUseCases.sysml) | [Service owner requests capacity](model/cloud-infrastructure/shared-platform/PlatformUseCases.sysml) |
| What must hold? | [Stage 1 readiness](model/cloud-service-management/foundation/FoundationRequirements.sysml) | [Qualified access](model/cloud-service-management/bootstrap/BootstrapRequirements.sysml) | [Guest handoff, clone independence and VM protection](model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) |
| What happens? | [Assess handoff](model/cloud-service-management/foundation/FoundationFunctionalArchitecture.sysml) | [Check the chosen access route](model/cloud-service-management/bootstrap/BootstrapFunctionalArchitecture.sysml) | [Check, create, inspect or withhold](model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml) |
| Who is responsible? | [Commissioning roles](model/cloud-service-management/foundation/FoundationLogicalArchitecture.sysml) | [Execution host and dependencies](model/cloud-service-management/bootstrap/BootstrapLogicalArchitecture.sysml) | [Shared providers](model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml) |
| What realizes the design? | [Workstation to Proxmox API](model/cloud-service-management/foundation/FoundationProductArchitecture.sysml) | [Manual VM or approved Linux host](model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml) | [Proxmox, guest devices and storage](model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml) |
| How is it assessed? | [Handoff and recovery walkthrough](model/cloud-service-management/foundation/FoundationVerificationCases.sysml) | [Access, clone and restoration checks](model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml) | [Guest checks and service-owner exercise](model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) |

The [deployment sequence](model/deployment/HomelabDeploymentLifecycle.sysml) uses Foundation's
decision. A manual bootstrap VM and a managed guest share the Platform full-clone rule.
They can use different template revisions. The [managed profile](model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
also serves both Software Intake deployments. See [stakeholder validation](../docs/engineering/verification.md#stakeholder-validation)
for the decision each owner still needs to make.

### Example — Software Intake

Use this subsystem as the reference when adding or extending a design. The
[six source files](../docs/engineering/conventions.md#subsystem-source-files) show where to
make each kind of change. Follow one request through them below.

Two machines need the same update. The first request should populate a reusable response.
The second must pass policy again. If it requests the same fresh, shareable representation,
the origin should receive no new request. An HTTPS tunnel gives the proxy no such reusable body.

1. Open the [use cases](model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml) and
   [behavior](model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
   Follow `HL-SC-HTTP-HIT` and the denial path to the
   [obligations](model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml).
2. Follow the [logical architecture](model/platform-services/software-supply/software-intake/SoftwareIntakeLogicalArchitecture.sysml)
   into the [product architecture](model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
   to see the selected solution.
   [Cache members and recovery](generated/software-intake/SoftwareIntakeCacheService.svg)
   shows the group and its failure obligations. The [solution](generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
   and [deployment](generated/software-intake/SoftwareIntakeCacheFullClones.svg)
   both expand `cache-1` and `cache-2` from **one** `VirtualCacheGuest` definition.
   Edit that definition to change both cache members. Edit
   [PlatformGuestTemplates.sysml](model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml) for the
   [managed Linux profile](generated/platform/hosting/ManagedLinuxTemplate.svg) shared with `intake-1`.
   The template supplies each boot disk at creation.
   Later template updates leave existing full clones independent. Trace the [VM-loss use case](model/HomelabSystemSpecification.sysml)
   through the [common obligations](model/resilience/HomelabRecoveryRequirements.sysml)
   to the [cache case](model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml).
   In the [guest detail](generated/software-intake/SoftwareIntakeCacheGuestRealization.svg),
   the VM owns its OS, NIC and disks. The OS owns Squid, keepalived and the guest agent.
   Follow the NIC to the [shared network](generated/platform/networking/PlatformReferenceNetworkPlan.svg).
3. Compare the [policy template](../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2)
   with [the case](model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) and
   [the offline test](../tests/test_tier_cache_policy.py). A replacement must preserve the same
   acceptance and refusal paths. [Operations](../docs/operations/02-software-intake/README.md)
   covers the commissioned service.
4. Compare the [selected guest networks](../docs/engineering/implementation-binding.md#software-intake-guest-networks)
   with the [cache plan and readback](../docs/engineering/software-intake-readback.md).
   Then [withhold intake](../docs/operations/02-software-intake/README.md#operating-without-tier-2)
   in the design walkthrough. Follow the decisions for continued service, delayed downloads,
   independent restoration and re-entry.

<a id="original-m055"></a>

### Software Intake model navigation reference

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":24,"padding":12},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  System["Homelab architecture"]
  Context["Context, actors and guardrails"]
  Capabilities["Capability designs"]
  Intake["Software intake<br/>Connected SysML model"]
  Others["Other capabilities<br/>Existing documented views"]
  UseCases["Use Cases<br/>Actors, goals and scenarios"]
  Requirements["Requirements<br/>Essential guardrails"]
  Functions["Functions<br/>Inputs, outputs and behavior"]
  Design["Software intake design<br/>Contracts, realization and resource views"]
  Providers["Shared platform contracts<br/>Virtualization, storage and networking"]
  Hardware["Backing equipment and physical links<br/>Documented context; site placement separate"]
  Test["Test<br/>Criteria, checks and evidence"]
  System --> Context
  Context --> Capabilities
  Capabilities --> Intake
  Capabilities --> Others
  Intake --> UseCases
  UseCases --> Functions
  UseCases --> Requirements
  Functions --> Design
  Requirements --> Design
  Design --> Test
  Design -. requires resources .-> Providers
  Providers -. backed by .-> Hardware
  UseCases -. validates goals .-> Test
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
```

*Figure: Follow intake from goals and requirements through behavior, design, providers and verification. The system project and subsystem links below locate the current model structure.*

Use the [SkyView project tree](../docs/development/skyview.md) to open the saved views in
the [review bundle](../docs/engineering/publication.md#publish-and-check). Reconcile proposals against
their Git baseline before republishing. Follow [AGENTS.md](../AGENTS.md) for the change and review checks.

## Baseline scope

| Decision | Model and current limit |
| --- | --- |
| Operating authority | [Service access](model/security-and-privacy/service-access/HomelabServiceAccess.sysml) separates network admission from permission at the resource. [Protected changes](model/cloud-service-management/change-management/HomelabChangeVerification.sysml) require a scoped writer. Deployed enforcement remains open. |
| Capacity and placement | The [four-host product](model/configurations/FourHostMaintenance.sysml) selects [two OSDs per host](generated/platform/hosting/CephHostDeployment.svg). The [configuration design](generated/HomelabConfigurationDesign.svg) also covers a [three-host analysis](model/configurations/ThreeHostBaseline.sysml) of [Lab, Services and Control placement](generated/HomelabThreeHostPlacement.svg). Worker and OSD counts remain open in that smaller analysis. |
| Persistent state | [Control products](model/application-services/applications/ControlServicesProductArchitecture.sysml) show selected databases and Vault with proposed Ceph backing. [Write coverage](model/resilience/HomelabControlWriteCoverage.sysml) and [loss assessments](model/resilience/HomelabRecoveryVerificationCases.sysml) still need site evidence. |
| Acceptance | [Readiness review](../docs/engineering/readiness-review.md) separates language validation, implementation checks and commissioning. Host-loss timing remains an owner decision. |

## Engineering guides

- [Method and standards tailoring](../docs/engineering/methodology.md)
- [Modeling conventions and architecture description](../docs/engineering/conventions.md)
- [Verification strategy and current evidence](../docs/engineering/verification.md)
- [Model-to-implementation bindings and baselines](../docs/engineering/implementation-binding.md)
- [View publication and SkyView contract](../docs/engineering/publication.md)
- [Sources and pinned versions](../docs/engineering/sources.md)
- [Legacy migration and preserved work](../docs/engineering/legacy-migration.md)

## Implementation references

[Deployment](../docs/deployment/README.md), [development](../docs/development/README.md),
[operations](../docs/operations/README.md) and [capability references](../docs/reference/capabilities/README.md)
retain detailed implementation guidance. Their existing figures are implementation-owned references
unless identified in the generated-view manifest. They do not form another authoritative system model.
