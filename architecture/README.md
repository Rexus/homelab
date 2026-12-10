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
[configuration contract](models/architecture/logical/platform/PlatformConfiguration.sysml); the
accepted [ThreeHostBaseline](models/configurations/ThreeHostBaseline.sysml) places one member of each three-member cluster on
each of exactly three shared Proxmox hosts. The native [platform realization](models/architecture/product/platform/PlatformProductArchitecture.sysml)
owns those allocations; the overview does not display all nine members. The proposed
[Control service realization](models/architecture/product/tier0/ControlServicesProductArchitecture.sysml)
connects per-service PostgreSQL and Vault state to candidate replicated block storage. Ceph remains
a proposal, and the intended topology and durability contracts are not evidence of commissioning.
Dashed custody dependencies describe authorized offline procedures, not an online
root service. The [legacy comparison](../docs/engineering/legacy-migration.md#system-overall-review)
records the additional gaps recovered during review.

## Contents

- [Read and change the model](#read-and-change-the-model)
- [Follow a responsibility](#follow-a-responsibility)
- [Baseline scope](#baseline-scope)
- [Engineering guides](#engineering-guides)
- [Implementation references](#implementation-references)

## Read and change the model

Open the [system context](generated/HomelabSystemContext.svg) for the boundary and external roles,
then [System Overall](generated/HomelabSystemOverall.svg). Use
[configuration design](generated/HomelabConfigurationDesign.svg) when changing counts or placement
constraints, and [three-host placement](generated/HomelabThreeHostPlacement.svg) for the selected
baseline. The shared semantic home is
[HomelabLogicalArchitecture.sysml](models/architecture/logical/HomelabLogicalArchitecture.sysml).
The [project entry](models/HomelabProject.sysml) connects the concept, specification, functional,
logical, product and verification packages. [Native views](models/views/HomelabViews.sysml) state
their questions; the [overview layout](../scripts/skyview/Homelab.views.json) selects the rendered elements.
The [placement reference context](models/views/HomelabPlacementViews.sysml) binds typed references
to the existing occurrences; its [saved layout](../scripts/skyview/HomelabPlacement.views.json)
shows nine KaaS members, nine selected Control stateful members and their nine exclusive volumes,
plus the three Ceph host-service, Proxmox and physical-host roles. It creates no additional inventory.
The [configuration layout](../scripts/skyview/HomelabConfiguration.views.json) selects the reusable
parameter contracts; worker and per-host OSD counts remain unknown in the selected baseline.

Open [System Overall in SkyView](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Farchitecture%2Flogical%2FHomelabLogicalArchitecture.sysml&view=system-overall)
or [three-host placement in SkyView](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Fviews%2FHomelabPlacementViews.sysml&view=three-host-placement).
Open [configuration design in SkyView](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Farchitecture%2Flogical%2Fplatform%2FPlatformConfiguration.sysml&view=configuration-design)
for the reusable contract. The [project-tree guide](../docs/04-development/skyview.md) locates each owning file.
Use the prepared project bundle described in the
[publication guide](../docs/engineering/publication.md). Exported edits are proposals against their
source revision; reconcile them into Git before regenerating. No automatic bidirectional semantic
synchronization is claimed. Read [AGENTS.md](../AGENTS.md) before making a change.

SkyView uses its default colours and standard saved layouts. The
[readiness review](../docs/engineering/readiness-review.md#current-verification-gates) records
native validation, configuration screening, publication and the live snapshot separately.

## Follow a responsibility

| What to review | Native owners |
| --- | --- |
| Operating purpose and platform boundary | [Concept](models/concept/HomelabConcept.sysml), [System Overall source](models/architecture/logical/HomelabLogicalArchitecture.sysml) |
| Shared hosting, network boundaries and Lab ownership | [Platform roles](models/architecture/logical/platform/PlatformLogicalArchitecture.sysml), [network admission](models/architecture/logical/platform/HomelabNetworkPolicy.sysml), [Lab environments](models/specification/HomelabLabEnvironmentSpecification.sysml) |
| Service use and trusted access | [Published service access](models/specification/HomelabServiceAccess.sysml), [certificate enrollment](models/architecture/functional/HomelabCertificateEnrollment.sysml), [secret access](models/architecture/functional/HomelabSecretAccess.sysml) |
| Approved supply, change and actual release outcome | [Software intake](models/specification/SoftwareIntakeUseCases.sysml), [guarded change](models/architecture/functional/HomelabChangeFunctionalArchitecture.sysml), [artifact supply](models/architecture/functional/HomelabArtifactSupply.sysml), [release feedback](models/architecture/functional/HomelabDeliveryIntegration.sysml) |
| Independent operations and Control recovery | [Capability roles](models/architecture/logical/HomelabCapabilityArchitecture.sysml), [trust and evidence](models/architecture/logical/HomelabTrustAndEvidenceContracts.sysml), [Control write coverage](models/verification/HomelabControlWriteCoverage.sysml), [recovery requirements](models/specification/HomelabRecoveryRequirements.sysml) |

## Baseline scope

| Concern | Authoritative source | Current limit |
| --- | --- | --- |
| Problem, owner needs and objective | [Concept](models/concept/HomelabConcept.sysml) | Operating purpose/authority/recovery concerns are connected alongside the engineering-project objective; additional independent stakeholders and site service scope remain open |
| Authorized capacity, maintenance and release | [Change scenarios](models/specification/HomelabChangeUseCases.sysml), [functions](models/architecture/functional/HomelabChangeFunctionalArchitecture.sysml), [assessments](models/verification/HomelabChangeVerification.sysml) | Guarded exact-operation handoffs, denied-write state preservation, scoped writer and independent intent recovery captured; deployed enforcement and runtime assessments remain unqualified |
| Public trust objects, protected evidence and recovery sets | [Contracts](models/architecture/logical/HomelabTrustAndEvidenceContracts.sysml), [assessments](models/verification/HomelabTrustAndEvidenceVerification.sysml) | Typed publication/copy/checkpoint boundaries and role-specific runtime allocations captured; endpoint freshness, original protection, dataset compatibility and site independence need their own evidence |
| Maintenance, foundation bootstrap, host loss and recovery | [System specification](models/specification/HomelabSystemSpecification.sysml), [recovery requirements](models/specification/HomelabRecoveryRequirements.sysml) | Accepted scenarios and obligations captured; commissioned-service coverage, surviving capacity and site acceptance remain open |
| Intake use cases and behavior | [Scenarios](models/specification/SoftwareIntakeUseCases.sysml), [functional architecture](models/architecture/functional/SoftwareIntakeFunctionalArchitecture.sysml) | HTTP/CONNECT and bootstrap-clone intent; no executed simulation or fresh runtime result |
| Intake boundary and guardrails | [Logical intake](models/architecture/logical/tier2/SoftwareIntakeLogicalArchitecture.sysml), [requirements](models/specification/SoftwareIntakeRequirements.sysml) | Independent egress and retained recovery supply still need site bindings |
| Tiered roles and capability responsibilities | [Overall logical model](models/architecture/logical/HomelabLogicalArchitecture.sysml), [capabilities](models/architecture/logical/HomelabCapabilityArchitecture.sysml) | KaaS authority, inventory/IPAM, Identity/Trust and custody responsibilities captured; product and site coverage remain bounded |
| Shared providers, equipment and member placement | [Logical platform](models/architecture/logical/platform/PlatformLogicalArchitecture.sysml), [product selection](models/architecture/product/platform/PlatformProductArchitecture.sysml) | Accepted three-host placement is distinct from repository-observed local disks/attachments; physical inventory, enforcement and failure qualification remain open |
| Reusable configuration and selected baseline | [Configuration contract](models/architecture/logical/platform/PlatformConfiguration.sysml), [ThreeHostBaseline](models/configurations/ThreeHostBaseline.sysml) | Counts constrain native collections and placement predicates; illustrative twenty-host/two-host screening is analytical, while selected worker/OSD values and site qualification remain open |
| Control persistence proposal | [Control products](models/architecture/product/tier0/ControlServicesProductArchitecture.sysml) | Existing CNPG/Vault choices with explicit implementation gaps; Ceph remains proposed and no host-loss or durability assessment has run |
| Intake product selection and reference example | [Product architecture](models/architecture/product/SoftwareIntakeProductArchitecture.sysml) | Generic Squid role, separate cache-pair example and distinct Tier 1 publication worker; no inferred deployed population or proxy scanning |
| Verification intent | [Operating case](models/verification/HomelabVerificationCases.sysml), [recovery cases](models/verification/HomelabRecoveryVerificationCases.sysml), [intake cases](models/verification/SoftwareIntakeVerificationCases.sysml) | Native targets and criteria are authoritative; every new runtime assessment remains unexecuted |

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
