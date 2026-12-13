# Homelab architecture

**To-be architecture baseline.** The [readiness review](../docs/engineering/readiness-review.md)
records the adoption decision, verification evidence and remaining commissioning work.

This is the new SysML v2 foundation for Homelab. Native model sources own accepted design intent;
SkyView owns the saved presentation of those same elements. This baseline connects the tiered
system, recovered capability responsibilities, software-intake behavior, accepted resilience design
and repository-observed product choices. It distinguishes intended design from source observations
and a live site inventory.

[![Homelab system overall](generated/HomelabSystemOverall.svg)](generated/HomelabSystemOverall.svg)

The overall view shows type-level roles, Tier 2 above Tier 1 above Tier 0, with hardware below and independent
custody on the right. Software Intake supplies lower tiers through controlled interfaces. Supply
does not establish an operational Tier 0 dependency or grant connectivity. KaaS roles are Lab,
Services and Control; their presence here does not assert three deployed clusters.
Focused native files refine the existing overall identities. Context and Overall select the
system boundary and main relationships; they do not display every captured capability or scenario.
Operations is a cross-tier aggregate whose child roles retain native tier classifications, rather
than an additional Tier 1 deployment. Shared platform providers and the equipment beneath them are distinct.
The three KaaS roles have independent API/state/administrative authority while consuming shared
platform resources. Reusable definitions consume the native
[configuration contract](models/platform/PlatformConfiguration.sysml); the
accepted [ThreeHostBaseline](models/configurations/ThreeHostBaseline.sysml) places one member of each three-member cluster on
each of exactly three shared Proxmox hosts. The native [platform realization](models/platform/PlatformProductArchitecture.sysml)
owns those allocations; the overview does not display all nine members. The proposed
[Control service realization](models/control-services/ControlServicesProductArchitecture.sysml)
connects per-service PostgreSQL and Vault state to candidate replicated block storage. Ceph remains
a proposal, and the intended topology and durability contracts are not evidence of commissioning.
Dashed custody dependencies describe authorized offline procedures, not an online
root service. The [legacy comparison](../docs/engineering/legacy-migration.md#system-overall-review)
records the additional gaps recovered during review.
In SkyView, open [HomelabLogicalArchitecture.sysml](models/HomelabLogicalArchitecture.sysml)
and select **Homelab | System overall — to-be logical foundation**.
Use the [connected review paths](../docs/engineering/connected-architecture.md#from-system-overall)
to follow any overview card to its owning model and focused views.

## Contents

- [Read and change the model](#read-and-change-the-model)
- [Follow a responsibility](#follow-a-responsibility)
- [Baseline scope](#baseline-scope)
- [Engineering guides](#engineering-guides)
- [Implementation references](#implementation-references)

## Read and change the model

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

Open the [system context](generated/HomelabSystemContext.svg) for the boundary and external roles,
then [System Overall](generated/HomelabSystemOverall.svg). Use
[configuration design](generated/HomelabConfigurationDesign.svg) when changing counts or placement
constraints, and [three-host placement](generated/HomelabThreeHostPlacement.svg) for the selected
baseline. The shared semantic home is
[HomelabLogicalArchitecture.sysml](models/HomelabLogicalArchitecture.sysml).
The [project entry](models/HomelabProject.sysml) connects the system and subsystem models.
Five system entry files sit directly under `models/`. Focused models follow their subsystem or
cross-system concern. [Software Intake](models/software-intake/SoftwareIntakeRequirements.sysml) keeps
its requirements, scenarios, design and cases together. [Native views](models/views/HomelabViews.sysml)
state their questions. The [overview layout](../scripts/skyview/Homelab.views.json) selects the rendered elements.
The [placement reference context](models/views/HomelabPlacementViews.sysml) binds typed references
to the existing occurrences; its [saved layout](../scripts/skyview/HomelabPlacement.views.json)
shows nine KaaS members, nine selected Control stateful members and their nine exclusive volumes,
plus the three Ceph host-service, Proxmox and physical-host roles. It creates no additional inventory.
The [configuration layout](../scripts/skyview/HomelabConfiguration.views.json) selects the reusable
parameter contracts; worker and per-host OSD counts remain unknown in the selected baseline.

Open [SkyView](http://127.0.0.1:8081) and choose the current **Homelab architecture** import.
System Overall opens by default. The [project-tree guide](../docs/04-development/skyview.md) locates
the owning files and saved views. Review the [controlled proxy pair](generated/software-intake/SoftwareIntakeControlledProxyPair.svg)
before deploying Stage 1. Follow [Trust and cryptography](../docs/08-reference/capabilities/08-cryptography/README.md#focused-trust-views)
for the HSM client, USB provider and offline CA views.
Use the [historical figure register](../docs/engineering/legacy-migration.md#november-27-figure-coverage)
to trace historical figures and find its remaining model or view work.
Use the prepared project bundle described in the
[publication guide](../docs/engineering/publication.md). Exported edits are proposals against their
source revision; reconcile them into Git before regenerating. No automatic bidirectional semantic
synchronization is claimed. Read [AGENTS.md](../AGENTS.md) before making a change.

SkyView uses its default colours and standard saved layouts. The
[readiness review](../docs/engineering/readiness-review.md#current-verification-gates) records
native validation, configuration screening, publication and the live snapshot separately.

## Follow a responsibility

Use the [card-by-card review map](../docs/engineering/connected-architecture.md#from-system-overall)
to move from a System Overall usage through its role, scenario, requirements, solution, backing
resources and verification. These common starting points open the portable SVG for the saved SkyView view.

| System Overall area | Focused design views |
| --- | --- |
| Shared platform | [Providers and physical backing](generated/platform/SharedPlatformProviders.svg) · [Delegated provisioning](generated/platform/DelegatedProvisioning.svg) |
| Software Intake | [Controlled retrieval](generated/software-intake/SoftwareIntakeLogicalView.svg) · [Squid reference pair](generated/software-intake/SoftwareIntakeControlledProxyPair.svg) · [Tier 1 verified publication](generated/software-intake/VerifiedSoftwarePublication.svg) |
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

## Baseline scope

| Concern | Authoritative source | Current limit |
| --- | --- | --- |
| Problem, owner needs and objective | [Concept](models/HomelabConcept.sysml) | Operating purpose/authority/recovery concerns are connected alongside the engineering-project objective; additional independent stakeholders and site service scope remain open |
| Authorized capacity, maintenance and release | [Change scenarios](models/change-management/HomelabChangeUseCases.sysml), [functions](models/change-management/HomelabChangeFunctionalArchitecture.sysml), [assessments](models/change-management/HomelabChangeVerification.sysml) | Guarded exact-operation handoffs, denied-write state preservation, scoped writer and independent intent recovery captured; deployed enforcement and runtime assessments remain unqualified |
| Public trust objects, protected evidence and recovery sets | [Contracts](models/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [assessments](models/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml) | Typed publication/copy/checkpoint boundaries and role-specific runtime allocations captured; endpoint freshness, original protection, dataset compatibility and site independence need their own evidence |
| Maintenance, foundation bootstrap, host loss and recovery | [System specification](models/HomelabSystemSpecification.sysml), [recovery requirements](models/resilience/HomelabRecoveryRequirements.sysml) | Accepted scenarios and obligations captured; commissioned-service coverage, surviving capacity and site acceptance remain open |
| Intake use cases and behavior | [Retrieval goals and proxy checks](generated/software-intake/SoftwareIntakeUseCaseCoverage.svg), [Scenarios](models/software-intake/SoftwareIntakeUseCases.sysml), [functional architecture](models/software-intake/SoftwareIntakeFunctionalArchitecture.sysml) | HTTP/CONNECT and bootstrap-clone intent; no executed simulation or fresh runtime result |
| Intake boundary and guardrails | [Logical intake](models/software-intake/SoftwareIntakeLogicalArchitecture.sysml), [requirements](models/software-intake/SoftwareIntakeRequirements.sysml) | Independent egress and retained recovery supply still need site bindings |
| Tiered roles and capability responsibilities | [Overall logical model](models/HomelabLogicalArchitecture.sysml), [capabilities](models/HomelabCapabilityArchitecture.sysml) | KaaS authority, inventory/IPAM, Identity/Trust and custody responsibilities captured; product and site coverage remain bounded |
| Shared providers, equipment and member placement | [Logical platform](models/platform/PlatformLogicalArchitecture.sysml), [product selection](models/platform/PlatformProductArchitecture.sysml) | Accepted three-host placement is distinct from repository-observed local disks/attachments; physical inventory, enforcement and failure qualification remain open |
| Reusable configuration and selected baseline | [Configuration contract](models/platform/PlatformConfiguration.sysml), [ThreeHostBaseline](models/configurations/ThreeHostBaseline.sysml) | Counts constrain native collections and placement predicates; illustrative twenty-host/two-host screening is analytical, while selected worker/OSD values and site qualification remain open |
| Control persistence proposal | [Control products](models/control-services/ControlServicesProductArchitecture.sysml) | Existing CNPG/Vault choices with explicit implementation gaps; Ceph remains proposed and no host-loss or durability assessment has run |
| Intake product selection and reference example | [Product architecture](models/software-intake/SoftwareIntakeProductArchitecture.sysml) | Generic Squid role, separate cache-pair example and distinct Tier 1 publication worker; no inferred deployed population or proxy scanning |
| Verification intent | [Operating case](models/resilience/HomelabVerificationCases.sysml), [recovery cases](models/resilience/HomelabRecoveryVerificationCases.sysml), [intake cases](models/software-intake/SoftwareIntakeVerificationCases.sysml) | Native targets and criteria are authoritative; every new runtime assessment remains unexecuted |

The models use native concern framing, use-case subjects/actors, connections at typed ports, allocation and
verification objectives. An allocation records a design mapping; it does not prove complete realization.
No current guardrail gains a satisfaction claim or passing verdict from the migration. Retained
implementation fixtures are candidate checks to reconcile with the native cases, not inherited proof.
The host-loss timing direction accepts a few minutes of interruption; no numeric deadline has been
agreed. Follow the [verification guide](../docs/engineering/verification.md) for current assessment gaps.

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
