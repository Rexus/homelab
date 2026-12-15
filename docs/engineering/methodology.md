# Homelab engineering method

This is a tailored, scenario-led use of SYSMOD v5 and agile model-based systems engineering (MBSE).
The engineering model explains intended behavior and boundaries; the existing deployment guides and
Infrastructure as Code (IaC) remain the implementation baseline. A model change does not deploy anything.
The profile is a project working agreement, not a standardized SysML profile or a certification claim.

## Contents

- [Engineering plan](#engineering-plan)
- [Engineering increment](#engineering-increment)
- [Method and language baseline](#method-and-language-baseline)
- [Tailoring record](#tailoring-record)
- [Standards alignment](#standards-alignment)
- [Review and baselines](#review-and-baselines)
- [References](#references)

## Engineering plan

This is Homelab's systems engineering management plan (SEMP). It adapts the core, systems,
infrastructure, native MBSE and verification practices reviewed in CodeOOf Engineering Principles
v0.3.0 (signed tag verified on 2026-12-13 at `00e8e87bdd2d265d9790e28f9b98ab7fd9d8bdfb`).
The working agreement, model, checks and review criteria live here. Contributors can use them
without installing the framework. Revisit this tailoring when scope, authority or risk changes.

One person can fill several roles. Record who made each decision, what it covers and what could
reopen it. Separate authority to accept a design from authority to change a site.

| Review | Accountable role and decision | Evidence to keep |
| --- | --- | --- |
| Need | The service owner defines who needs the capability and which outcomes matter. | Scenario, refusal or failure, agreed criterion and unresolved choices |
| Design | The architect checks responsibility, input ownership and impact across tiers. | Native contracts, alternatives, selected realization, shared providers and verification cases |
| Implementation | The developer follows each material input into its consumer and checks the reverse path. | [Bindings](implementation-binding.md), generated diff where applicable, positive and negative checks |
| Commissioning | The installer identifies the subset that can operate now and the work to revisit. | [Installation path](../03-deployment/README.md#figure-deployment-sequence), authorized plan, readback and unresolved dependencies |
| Operation | The operator reports observed performance, recovery limits and incidents. The owner accepts or reopens the outcome. | Scoped evidence, revision, review date and any exception with its impact, owner and expiry |

### Migration order

Use the [November comparison](legacy-migration.md#what-the-november-design-provided) to preserve
the question each guide answered. Start with the [five system files](../../architecture/README.md#read-and-change-the-model).
Follow [System Overall](connected-architecture.md#from-system-overall) down through each responsible
subsystem. A child folder narrows responsibility. Shared providers keep one home.

| Order | What exists now | Next decision and completion check |
| --- | --- | --- |
| 1. System | The five entry files cover purpose, scenario, obligations, structure and capability roles. The review map addresses 13 overview paths. | Walk service use, delegated change and recovery with their owners. Agree the probes and windows for lower-tier independence. |
| 2. Software Intake | The [reference subsystem](conventions.md#subsystem-source-files) connects six peer files. Its [product architecture](../../architecture/model/software-intake/SoftwareIntakeProductArchitecture.sysml) selects a proxy pair and a later verification worker. | Evaluate the [isolation cases](verification.md#software-intake-during-isolation) against the commissioned services. Review independent supply, failed publication and the conditions for resuming acquisition. |
| 3. Shared infrastructure | [Foundation and Platform](../../architecture/README.md#foundation-and-platform) separate the commissioning decision from the providers it uses. The selected topology lives in [configurations](../../architecture/model/configurations/ThreeHostBaseline.sysml). | Trace each new VM from template through its own devices and services. Extend the runner address and database count checks to remaining consuming roots, resolved plans and site readback. |
| 4. Other owners | Change, delivery, access, trust, independent operations and recovery already have native contracts and guide material. | Prioritize signing and startup dependencies, then protected writes, recovery and growth. Apply the subsystem pattern as each owner changes. Preserve IDs and review the affected guide before retiring a figure. |

Keep the design, installation, development and operations paths pointed at those same parts.
Installation can revisit a capability. A stage transition records a prerequisite for that work,
whereas a continuing operational dependency requires its own engineering relationship.

## Engineering increment

Choose one stakeholder scenario or uncertainty that matters, such as delivering approved software to
Tier 0 without making its normal operation depend on Tier 2. Carry that slice through the connected
model, implementation binding and verification route before expanding the inventory.

1. Establish the system boundary, stakeholders, problem and known brownfield constraints. Attach source
   provenance; a repository declaration is not evidence that the infrastructure is running.
2. Express the actor's goal and normal, failure and recovery scenarios. Record assumptions and questions.
3. Identify the few obligations alternatives must preserve. Keep an observable subject, criterion and
   rationale for each requirement; goals and chosen products need not become requirements.
4. [Trace the connected model](conventions.md#trace-the-connected-model) before adding definitions.
   Refine functions and logical responsibilities, select a product realization where evidence permits,
   and connect those elements with native typed relationships. Examine alternatives and affected consumers.
5. Define verification intent before implementation: setup, action, method and observable pass criterion.
   Define validation against the stakeholder need separately from verification against a requirement.
6. Reconcile the accepted intent with the owning IaC/configuration and operational path. Update the
   affected model, bindings and guides together within the authorized change scope.
7. Validate the complete model and imports, review semantics, generate supported views, run relevant
   implementation checks, and retain actual results with their input revisions.
8. Review the demonstrated increment and remaining risks with the owner. Revise intent or implementation
   explicitly, record the accepted baseline, and select the next uncertainty.

These activities can overlap, recur at subsystem level and repeat inside an iteration. The directory
order does not prescribe a waterfall lifecycle. Avoid creating an artifact merely to fill a checklist.
The useful outcome is a small, connected and reviewable engineering increment.

## Method and language baseline

The pinned dependency is **SYSMOD release 5.1.8**, tag `5.1.8`, commit
`8f31218785be3cab5097e74742d1aaf849f1e2aa`, published 2026-10-31. The core file's upstream header
still says `v5.1.7`; that version label is retained. A documented local compatibility patch makes
its Percentage bounds assertion referential without changing the bounds or weakening validation.
The release tag, commit, upstream and patched source hashes identify the adopted dependency. [1][2]

The vendored [core library](../../architecture/model/libraries/sysmod/SYSMOD.sysml) and its required
[process-reference dependency](../../architecture/model/libraries/sysmod/SYSMOD15288.sysml) are imported
together. The core supplies `Project`,
`SystemContext`, `ExtendedStakeholder`, `ExtendedConcern`, `ExtendedRequirement` and `SystemUseCase`.
Its project features connect brownfield, system idea, specification, functional, logical and product
contexts; black box and white box contexts are distinct. Its native allocations include
`functional2logical`, `functionalImpl2logicalImpl`, `logical2product` and `logicalImpl2productImpl`.
They express allocation claims, not tested implementation coverage. [2]

Use the imported definitions where supported and appropriate; specialize or redefine their actual
features rather than inventing same-named local substitutes. The adopted project concerns and context
subjects are explicitly bound to their actual usages. Not every optional SYSMOD feature must be
populated. The generic inherited requirement/product contexts are incomplete method scaffolding; they
are not the accepted Tier 0 guardrail or its realization. Do not equate inheritance of the library's
default process with evidence that its activities
were performed. This tailored working loop is the selected project process; the library process is
reference content, not an executed workflow.

Binding the actual system idea and problem into `Project` also carries the upstream library's
problem-satisfaction assertion onto `HL-PROBLEM`. Treat this as a design hypothesis that the idea
addresses the engineering need; it is not demonstrated problem closure, owner validation or a
runtime verdict. The generic inherited product/requirement scaffold does not target the accepted
Tier 0 independence guardrail.

The target language is **OMG SysML 2.0**, based on **KerML 1.0**, both formally adopted in September 2025.
The current OMG pages supply formal March 2026 document revisions. Tool/parser and standard-library
revisions must be recorded separately in the validation/publication evidence. Parser support can be a
bounded subset; that does not change the language target or justify pseudocode. [3][4]

The core library is Apache-2.0. Preserve its copyright/license header and the supplied
[license](../../third-party/sysmod/LICENSE). The [dependency record](../../third-party/sysmod/source.json)
pins the exact inputs. The upstream root at this commit has no `NOTICE` file. No upstream book text,
AI prompt library, example project or optional view library is vendored. `SYSMOD15288.sysml` is required
because the core's refinement dependencies reference `ISO15288Processes`; omitting it leaves unresolved
library references. The core's one local semantic correction and change notice are recorded in
[compatibility](../../third-party/sysmod/Compatibility.md); the process-reference file remains
unmodified. [2][5]

## Tailoring record

| Topic | Homelab choice and rationale | Review trigger |
| --- | --- | --- |
| Project scale | One repository; one accountable owner may perform stakeholder, architect, developer and operator roles. Keep the roles distinguishable in reviews. | Multiple owners or contractual delivery |
| Concept | Keep problem, stakeholders, needs, brownfield, system idea and objectives discoverable in native model documentation. Separate desired state from source-observed state. | New stakeholders, purpose or boundary |
| Specification | Use native use cases and behavior for scenarios. Reserve requirements for actual guardrails. Do not invent availability or security thresholds. | Accepted new obligation or failure scenario |
| Architecture | Functional, logical and product concerns refine one connected design. Logical design is technology independent; product/solution design records selected deployable and tangible elements. | Responsibility, interface or realization change |
| Decomposition | Keep the five system entry files. Group detailed packages by accountable owner or cross-system concern. Follow the [Software Intake pattern](conventions.md#subsystem-source-files) so all aspects of a subsystem stay together as its realization changes. Tiers and protection zones remain separate classifications. | Readability or independent ownership |
| Analysis | Add a native analysis case and reproducible calculation/simulation only to resolve a real question. No empty analysis packages. | Quantitative trade-off or dynamic behavior |
| Verification | Keep planned verification cases separate from observed results. Native parsing checks model consistency, not live service behavior. | Requirement, tool or implementation change |
| Validation | Plan [stakeholder assessments](verification.md#stakeholder-validation) alongside verification. Review actual use in the intended environment and record the stakeholder decision separately. | Changed need, environment or operational feedback |
| Tooling | SysML is semantic authority; SkyView is the design surface. Persist supported layout separately and reconcile graphical proposals into Git. | Tool support or interchange change |
| Agility | Work in risk-prioritized increments with short feedback and explicit decisions. Revisit assumptions using operational evidence. | Slow feedback, excessive artifacts or recurring defects |
| AgileML | Borrow lean recursive refinement as inspiration. Do not import its UML/SysML profile or claim AgileML conformance; retain native SysML v2 use cases when useful. [6] | A separately approved profile adoption |
| Conformance | Claim documented alignment only. No clause-by-clause assessment, organizational audit or professional certification is supplied by this foundation. | A real conformance obligation |

## Standards alignment

Editions and publication status were checked on **2026-12-05** against publisher sources. This mapping
states the project intent and adoption boundary. It is not a conformance matrix: public abstracts and
catalogues do not substitute for assessing every applicable provision of the complete standards.

| Reference baseline | Selected practice | Explicit boundary |
| --- | --- | --- |
| ISO/IEC/IEEE 15288:2023, edition 2, published | Stakeholder needs, architecture, analysis, implementation, integration, V&V, configuration and operational feedback are connected iteratively and recursively. [7] | This foundation does not evidence every lifecycle process or outcome. |
| ISO/IEC/IEEE 24641:2023, edition 1, published | Plan scope/model governance; build, verify, validate and manage models; record tool limitations. [8] | Tool capability qualification and full or tailored conformance assessment remain outside this baseline. |
| ISO/IEC/IEEE 24748-10:2026, edition 1, published | Adaptable boundaries, iterative increments, feedback-driven decisions, shared knowledge and continual integration/testing. [9] | It is published guidance, not a draft and not a mandatory folder or ceremony scheme. |
| ISO/IEC/IEEE 42010:2022, edition 2, published | Declare entity of interest, stakeholders, concerns, viewpoints, views, correspondences and significant decisions. [10] | View completeness and consistency still require review; this document does not assert an assessed conforming architecture description. |
| ISO/IEC/IEEE 29148:2018, edition 2, published and current; revision underway | Source-based requirements with a subject, rationale, observable acceptance and controlled change. [11] | No complete requirements-information-item audit. The DIS successor is not adopted as a published edition. |
| OMG SysML 2.0 / KerML 1.0 | Native typed semantics, complete import validation and semantic review. [3][4] | A tool import or attractive diagram does not establish language conformance or design correctness. |

### Cloud and security scope

- Compare the service offering with the five characteristics in
  [NIST SP 800-145](https://csrc.nist.gov/pubs/sp/800/145/final). One organization can pool
  resources and provide network access while administrators still handle provisioning.
  Review on-demand self-service, rapid elasticity and measured service separately with actual
  request, capacity and usage records. The [scope guide](../08-reference/capabilities/01-background/README.md#where-this-repository-fits)
  identifies when a dedicated cloud control plane may be justified.
- Apply [NIST SP 800-207](https://csrc.nist.gov/pubs/sp/800/207/final) to the resource being
  requested. For [service access](../../architecture/model/service-access/HomelabServiceAccess.sysml),
  follow `HL-REQ-SERVICE-ACCESS` to `HL-VC-SERVICE-ACCESS`. Check the authorized path and
  rejection of unauthorized access even from an attached network.
- Relate segmentation, least privilege and availability in
  [CIS Controls v8.1 safeguard 12.2](https://cas.docs.cisecurity.org/en/latest/source/Controls12/)
  to [network admission](../../architecture/model/platform/networking/HomelabNetworkPolicy.sysml).
  Check `HL-REQ-NETWORK-ADMISSION` with `HL-VC-NETWORK-ADMISSION` and review independence
  on loss of a higher tier. Neither a VLAN nor a zone name grants permission.
- [CIS safeguard 2.5](https://cas.docs.cisecurity.org/en/latest/source/Controls2/) concerns
  authorized software execution. `HL-REQ-INTAKE-ADMISSION` controls requests to a source.
  Record endpoint enforcement and execution evidence separately before claiming coverage.

## Review and baselines

Record an accepted engineering baseline using its Git revision, source provenance, dependency/tool
pins, unresolved assumptions, verification evidence and supported publications. Use a named release/tag
only when an owner actually accepts one. A branch name or a successful parse is not acceptance.

Architecture review checks purpose and stakeholder coverage, boundary/interface consistency, the
distinction between as-is and to-be, the meaning/direction of relationships, implementation ownership
and honest evidence status. Resolve contradictions in their owning model/source; do not hide them in
view layout or overwrite expected intent with an implementation-derived inventory.

A design-only increment can establish validated intent and defined verification routes while leaving
implementation compliance unclaimed. Failed, blocked, missing, skipped or stale mandatory evidence
keeps the affected implementation outcome open. Tailoring changes are reviewed like design changes:
state the reason, affected concerns, evidence impact and review trigger.

## References

Numbered primary references and dependency provenance are maintained in [Verified sources](sources.md).
