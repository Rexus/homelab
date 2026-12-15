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
In SkyView, open [HomelabLogicalArchitecture.sysml](models/HomelabLogicalArchitecture.sysml)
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
| Software Intake | [Controlled retrieval](generated/software-intake/SoftwareIntakeLogicalView.svg) · [Squid reference pair](generated/software-intake/solution/SoftwareIntakeControlledProxyPair.svg) · [Tier 1 verified publication](generated/software-intake/solution/VerifiedSoftwarePublication.svg) |
| Software delivery | [Approved artifact delivery](generated/software-delivery/ApprovedArtifactDelivery.svg) |
| Trust and custody | [Offline CA ceremony](generated/trust/HomelabOfflineCertificateAuthority.svg) · [HSM client access](generated/trust/HomelabHsmAccess.svg) · [USB HSM internals](generated/trust/HomelabUsbHsm.svg) · [Runtime TLS](generated/service-access/HomelabRuntimeTrust.svg) |
| Control and operations | [Control write coverage](generated/resilience/HomelabControlWriteCoverage.svg) · [Independent audit receipt](generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) · [Logging and telemetry](generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) |

The [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage) links the retained Mermaid sequences, procedures and reference profiles.

| What to review | Native owners |
| --- | --- |
| Operating purpose and platform boundary | [Concept](models/HomelabConcept.sysml), [System Overall source](models/HomelabLogicalArchitecture.sysml) |
| Shared hosting, network boundaries and Lab ownership | [Platform roles](models/platform/PlatformLogicalArchitecture.sysml), [network admission](models/platform/HomelabNetworkPolicy.sysml), [Lab environments](models/lab-environments/HomelabLabEnvironmentSpecification.sysml) |
| Service use and trusted access | [Published service access](models/service-access/HomelabServiceAccess.sysml), [certificate enrollment](models/trust/HomelabCertificateEnrollment.sysml), [service TLS identity](models/service-access/HomelabRuntimeTrust.sysml), [secret access](models/trust/HomelabSecretAccess.sysml) |
| Key providers and offline root custody | [HSM client access](models/trust/HomelabHsmAccess.sysml), [USB HSM](models/trust/HomelabUsbHsm.sysml), [offline CA ceremony](models/trust/HomelabOfflineCertificateAuthority.sysml) |
| Approved supply, change and actual release outcome | [Software intake](models/software-intake/SoftwareIntakeUseCases.sysml), [guarded change](models/change-management/HomelabChangeFunctionalArchitecture.sysml), [artifact supply](models/software-delivery/HomelabArtifactSupply.sysml), [release feedback](models/software-delivery/HomelabDeliveryIntegration.sysml) |
| Independent operations and Control recovery | [Capability roles](models/HomelabCapabilityArchitecture.sysml), [trust and evidence](models/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [Control write coverage](models/resilience/HomelabControlWriteCoverage.sysml), [recovery requirements](models/resilience/HomelabRecoveryRequirements.sysml) |

The [saved-view list](../docs/04-development/skyview.md) locates the focused identity, access, delivery, observability and recovery views in the same project.
The [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage) maps each historical figure to its current view, native contract or guide.

## Read and change the model

Start at [HomelabProject](models/HomelabProject.sysml). The
[concept](models/HomelabConcept.sysml) explains why the platform exists. The
[system specification](models/HomelabSystemSpecification.sysml) defines scenarios and obligations.
The [logical structure](models/HomelabLogicalArchitecture.sysml) and
[capability definitions](models/HomelabCapabilityArchitecture.sysml) show who does the work.
The [native viewpoints](models/views/HomelabViews.sysml) explain the questions behind the drawings.

### Example — Software Intake

Two machines need the same update. The first request should populate a reusable response.
The second must pass policy again. If it requests the same fresh, shareable representation,
the origin should receive no new request. An HTTPS tunnel gives the proxy no such reusable body.

1. Open the [use cases](models/software-intake/SoftwareIntakeUseCases.sysml) and
   [behavior](models/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
   Follow `HL-SC-HTTP-HIT` and the denial path to the
   [obligations](models/software-intake/SoftwareIntakeRequirements.sysml).
2. Follow the [logical service](models/software-intake/SoftwareIntakeLogicalArchitecture.sysml)
   into the [selected solution](models/software-intake/solution/SoftwareIntakeProductArchitecture.sysml).
   In the [guest detail](generated/software-intake/solution/SoftwareIntakeCacheGuestRealization.svg),
   the VM owns its OS, NIC and disks. The OS owns Squid, keepalived and the guest agent.
   Follow the NIC to the [shared network](generated/platform/PlatformReferenceNetworkPlan.svg).
3. Compare the [policy template](../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2)
   with [the case](models/software-intake/SoftwareIntakeVerificationCases.sysml) and
   [the offline test](../tests/test_tier_cache_policy.py). A replacement must preserve the same
   acceptance and refusal paths. [Operations](../docs/05-operations/02-software-intake/README.md)
   covers the commissioned service.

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
| Operating authority | [Service access](models/service-access/HomelabServiceAccess.sysml) separates network admission from permission at the resource. [Protected changes](models/change-management/HomelabChangeVerification.sysml) require a scoped writer. Deployed enforcement remains open. |
| Capacity and placement | [Configuration design](generated/HomelabConfigurationDesign.svg) → [three-host selection](models/configurations/ThreeHostBaseline.sysml) → [placement](generated/HomelabThreeHostPlacement.svg). Lab, Services and Control have separate cluster authorities on shared hosts. Worker and OSD counts remain open. |
| Persistent state | [Control products](models/control-services/ControlServicesProductArchitecture.sysml) show selected databases and Vault with proposed Ceph backing. [Write coverage](models/resilience/HomelabControlWriteCoverage.sysml) and [loss assessments](models/resilience/HomelabRecoveryVerificationCases.sysml) still need site evidence. |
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
