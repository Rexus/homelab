# Homelab architecture

Homelab helps one organization run its own IT, from a home lab to a small business with several
administrators. Pool compute, storage and networking, provision repeatably and give each team
access to its services without handing over the platform. Start with administrator-led deployment.
The [private cloud boundary](generated/HomelabPrivateCloudBoundary.svg) and
[scope guide](../docs/08-reference/capabilities/01-background/README.md#where-this-repository-fits)
explain what is delegated and what remains an operating responsibility.

[![Homelab system overall](generated/HomelabSystemOverall.svg)](generated/HomelabSystemOverall.svg)

Read from the hardware up. Tier 0 supplies the foundation, Tier 1 adds shared services and Tier 2
hosts exposed applications, clients and labs. Lower tiers must still operate, start and recover
when higher tiers are unavailable. Controlled updates can wait. Offline custody stays independent.
In SkyView, open [HomelabLogicalArchitecture.sysml](model/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — to-be logical foundation**.

## Choose a path

| I want to… | Start here | Continue to |
| --- | --- | --- |
| Understand the design | [Context](generated/HomelabSystemContext.svg) → [each System Overall part](../docs/engineering/connected-architecture.md#from-system-overall) | [Follow a responsibility](#follow-a-responsibility) |
| Deploy one capability | [Installation order](../docs/03-deployment/README.md#figure-deployment-sequence) | [First retrieval](../docs/03-deployment/stage-01-software-intake/README.md) → [verified publication](../docs/03-deployment/stage-02-trust/step-15b-verified-intake.md) |
| Change a design or implementation | [Read and change the model](#read-and-change-the-model) → [development](../docs/04-development/README.md) | [Model and IaC checks](../docs/engineering/implementation-binding.md) |
| Operate or recover | [Operations](../docs/05-operations/README.md) → [recovery sequence](../docs/05-operations/06-resilience/recovery/platform.md#reference-recovery-sequence) | [Verification gaps](../docs/engineering/verification.md#current-requirement-coverage) |
| Review the migration | [Engineering plan](../docs/engineering/methodology.md#engineering-plan) | [What the earlier design provided](../docs/engineering/legacy-migration.md#what-the-november-design-provided) · [Baseline scope](#baseline-scope) |

## Follow a responsibility

Use the [card-by-card review map](../docs/engineering/connected-architecture.md#from-system-overall)
to move from a System Overall usage through its role, scenario, requirements, solution, backing
resources and verification. These common starting points open the portable SVG for the saved SkyView view.

| System Overall area | Focused design views |
| --- | --- |
| Shared platform | [Providers and physical backing](generated/platform/SharedPlatformProviders.svg) · [Delegated provisioning](generated/platform/DelegatedProvisioning.svg) |
| Software Intake | [Controlled retrieval](generated/software-intake/SoftwareIntakeLogicalView.svg) · [Cache solution](generated/software-intake/SoftwareIntakeControlledProxyPair.svg) · [Full clones](generated/software-intake/SoftwareIntakeCacheFullClones.svg) · [Tier 1 verified publication](generated/software-intake/VerifiedSoftwarePublication.svg) |
| Software delivery | [Approved artifact delivery](generated/software-delivery/ApprovedArtifactDelivery.svg) |
| Trust and custody | [Offline CA ceremony](generated/trust/HomelabOfflineCertificateAuthority.svg) · [HSM client access](generated/trust/HomelabHsmAccess.svg) · [USB HSM internals](generated/trust/HomelabUsbHsm.svg) · [Runtime TLS](generated/service-access/HomelabRuntimeTrust.svg) |
| Control and operations | [Control write coverage](generated/resilience/HomelabControlWriteCoverage.svg) · [Independent audit receipt](generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) · [Logging and telemetry](generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) |

The [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage) links the retained Mermaid sequences, procedures and reference profiles.

| What to review | Native owners |
| --- | --- |
| Operating purpose and platform boundary | [Concept](model/HomelabConcept.sysml), [System Overall source](model/HomelabLogicalArchitecture.sysml) |
| Shared hosting, network boundaries and Lab ownership | [Platform roles](model/platform/PlatformLogicalArchitecture.sysml), [network admission](model/platform/networking/HomelabNetworkPolicy.sysml), [Lab environments](model/lab-environments/HomelabLabEnvironmentSpecification.sysml) |
| Service use and trusted access | [Published service access](model/service-access/HomelabServiceAccess.sysml), [certificate enrollment](model/trust/HomelabCertificateEnrollment.sysml), [service TLS identity](model/service-access/HomelabRuntimeTrust.sysml), [secret access](model/trust/HomelabSecretAccess.sysml) |
| Key providers and offline root custody | [HSM client access](model/trust/HomelabHsmAccess.sysml), [USB HSM](model/trust/HomelabUsbHsm.sysml), [offline CA ceremony](model/trust/HomelabOfflineCertificateAuthority.sysml) |
| Approved supply, change and actual release outcome | [Software intake](model/software-intake/SoftwareIntakeUseCases.sysml), [guarded change](model/change-management/HomelabChangeFunctionalArchitecture.sysml), [artifact supply](model/software-delivery/HomelabArtifactSupply.sysml), [release feedback](model/software-delivery/HomelabDeliveryIntegration.sysml) |
| Independent operations and Control recovery | [Capability roles](model/HomelabCapabilityArchitecture.sysml), [trust and evidence](model/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [Control write coverage](model/resilience/HomelabControlWriteCoverage.sysml), [recovery requirements](model/resilience/HomelabRecoveryRequirements.sysml) |

The [saved-view list](../docs/04-development/skyview.md) locates the focused identity, access, delivery, observability and recovery views in the same project.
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

### Foundation and Platform

**Foundation** is the work to commission or recover control. **Platform** supplies the shared
resources used during that work and afterwards. Both follow the
[Software Intake file pattern](../docs/engineering/conventions.md#subsystem-source-files).

| Follow one question | Foundation | Platform |
| --- | --- | --- |
| Who needs the outcome? | [An administrator regains control](model/foundation/FoundationUseCases.sysml) | [A service owner requests capacity](model/platform/PlatformUseCases.sysml) |
| What must hold? | [Readiness before Stage 1](model/foundation/FoundationRequirements.sysml) | [Guest independence from its template](model/platform/PlatformRequirements.sysml) |
| What happens? | [Assess the selected route](model/foundation/FoundationFunctionalArchitecture.sysml) | [Check, create, inspect or withhold](model/platform/PlatformFunctionalArchitecture.sysml) |
| Who is responsible? | [Administrator, execution host and control](model/foundation/FoundationLogicalArchitecture.sysml) | [Control, execution, storage and network providers](model/platform/PlatformLogicalArchitecture.sysml) |
| What realizes the design? | [Bootstrap VM or approved existing host](model/foundation/FoundationProductArchitecture.sysml) | [Proxmox, guest devices and storage](model/platform/PlatformProductArchitecture.sysml) |
| How will we judge it? | [Handoff checks and recovery walkthrough](model/foundation/FoundationVerificationCases.sysml) | [Clone checks and service-owner exercise](model/platform/PlatformVerificationCases.sysml) |

The [deployment sequence](model/deployment/HomelabDeploymentLifecycle.sysml) uses Foundation's
decision. A manual bootstrap VM and a managed guest share the Platform full-clone rule.
They can use different template revisions. The [managed profile](model/platform/hosting/PlatformGuestTemplates.sysml)
also serves both Software Intake deployments. See [stakeholder validation](../docs/engineering/verification.md#stakeholder-validation)
for the decision each owner still needs to make.

### Example — Software Intake

Use this subsystem as the reference when adding or extending a design. The
[six source files](../docs/engineering/conventions.md#subsystem-source-files) show where to
make each kind of change. Follow one request through them below.

Two machines need the same update. The first request should populate a reusable response.
The second must pass policy again. If it requests the same fresh, shareable representation,
the origin should receive no new request. An HTTPS tunnel gives the proxy no such reusable body.

1. Open the [use cases](model/software-intake/SoftwareIntakeUseCases.sysml) and
   [behavior](model/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
   Follow `HL-SC-HTTP-HIT` and the denial path to the
   [obligations](model/software-intake/SoftwareIntakeRequirements.sysml).
2. Follow the [logical architecture](model/software-intake/SoftwareIntakeLogicalArchitecture.sysml)
   into the [product architecture](model/software-intake/SoftwareIntakeProductArchitecture.sysml)
   to see the selected solution.
   [Cache members and recovery](generated/software-intake/SoftwareIntakeCacheService.svg)
   shows the group and its failure obligations. The [solution](generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
   and [deployment](generated/software-intake/SoftwareIntakeCacheFullClones.svg)
   both expand `cache-1` and `cache-2` from **one** `VirtualCacheGuest` definition.
   Edit that definition to change both cache members. Edit
   [PlatformGuestTemplates.sysml](model/platform/hosting/PlatformGuestTemplates.sysml) for the
   [managed Linux profile](generated/platform/hosting/ManagedLinuxTemplate.svg) shared with `intake-1`.
   The template supplies each boot disk at creation.
   Later template updates leave existing full clones independent. Trace the [VM-loss use case](model/HomelabSystemSpecification.sysml)
   through the [common obligations](model/resilience/HomelabRecoveryRequirements.sysml)
   to the [cache case](model/software-intake/SoftwareIntakeVerificationCases.sysml).
   In the [guest detail](generated/software-intake/SoftwareIntakeCacheGuestRealization.svg),
   the VM owns its OS, NIC and disks. The OS owns Squid, keepalived and the guest agent.
   Follow the NIC to the [shared network](generated/platform/networking/PlatformReferenceNetworkPlan.svg).
3. Compare the [policy template](../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2)
   with [the case](model/software-intake/SoftwareIntakeVerificationCases.sysml) and
   [the offline test](../tests/test_tier_cache_policy.py). A replacement must preserve the same
   acceptance and refusal paths. [Operations](../docs/05-operations/02-software-intake/README.md)
   covers the commissioned service.
4. Compare the [selected guest networks](../docs/engineering/implementation-binding.md#software-intake-guest-networks)
   with the [cache plan and readback](../docs/engineering/software-intake-readback.md).
   Then [withhold intake](../docs/05-operations/02-software-intake/README.md#operating-without-tier-2)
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

Use the [SkyView project tree](../docs/04-development/skyview.md) to open the saved views in
the [review bundle](../docs/engineering/publication.md#publish-and-check). Reconcile proposals against
their Git baseline before republishing. Follow [AGENTS.md](../AGENTS.md) for the change and review checks.

## Baseline scope

| Decision | Model and current limit |
| --- | --- |
| Operating authority | [Service access](model/service-access/HomelabServiceAccess.sysml) separates network admission from permission at the resource. [Protected changes](model/change-management/HomelabChangeVerification.sysml) require a scoped writer. Deployed enforcement remains open. |
| Capacity and placement | [Configuration design](generated/HomelabConfigurationDesign.svg) → [three-host selection](model/configurations/ThreeHostBaseline.sysml) → [placement](generated/HomelabThreeHostPlacement.svg). Lab, Services and Control have separate cluster authorities on shared hosts. Worker and OSD counts remain open. |
| Persistent state | [Control products](model/control-services/ControlServicesProductArchitecture.sysml) show selected databases and Vault with proposed Ceph backing. [Write coverage](model/resilience/HomelabControlWriteCoverage.sysml) and [loss assessments](model/resilience/HomelabRecoveryVerificationCases.sysml) still need site evidence. |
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

[Deployment](../docs/03-deployment/README.md), [development](../docs/04-development/README.md),
[operations](../docs/05-operations/README.md) and [capability references](../docs/08-reference/capabilities/README.md)
retain detailed implementation guidance. Their existing figures are implementation-owned references
unless identified in the generated-view manifest. They do not form another authoritative system model.
