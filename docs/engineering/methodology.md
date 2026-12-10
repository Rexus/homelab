# Homelab engineering method

This is a tailored, scenario-led use of SYSMOD v5 and agile model-based systems engineering (MBSE).
The engineering model explains intended behavior and boundaries; the existing deployment guides and
Infrastructure as Code (IaC) remain the implementation baseline. A model change does not deploy anything.
The profile is a project working agreement, not a standardized SysML profile or a certification claim.

## Contents

- [Engineering increment](#engineering-increment)
- [Method and language baseline](#method-and-language-baseline)
- [Tailoring record](#tailoring-record)
- [Standards alignment](#standards-alignment)
- [Review and baselines](#review-and-baselines)
- [References](#references)

## Engineering increment

Choose one stakeholder scenario or uncertainty that matters, such as delivering approved software to
Tier 0 without making its normal operation depend on Tier 2. Carry that slice through the connected
model, implementation binding and verification route before expanding the inventory.

1. Establish the system boundary, stakeholders, problem and known brownfield constraints. Attach source
   provenance; a repository declaration is not evidence that the infrastructure is running.
2. Express the actor's goal and normal, failure and recovery scenarios. Record assumptions and questions.
3. Identify the few obligations alternatives must preserve. Keep an observable subject, criterion and
   rationale for each requirement; goals and chosen products need not become requirements.
4. Refine functions and logical responsibilities, select a product realization where evidence permits,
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

The vendored [core library](../../architecture/models/libraries/sysmod/SYSMOD.sysml) and its required
[process-reference dependency](../../architecture/models/libraries/sysmod/SYSMOD15288.sysml) are imported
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
| Decomposition | Start with the five system entry files. Keep deeper models together by accountable owner or cross-system concern. Use about five files per owner as a navigation target. Tiers and protection zones remain separate classifications. | Readability or independent ownership |
| Analysis | Add a native analysis case and reproducible calculation/simulation only to resolve a real question. No empty analysis packages. | Quantitative trade-off or dynamic behavior |
| Verification | Keep planned verification cases separate from observed results. Native parsing checks model consistency, not live service behavior. | Requirement, tool or implementation change |
| Validation | Review stakeholder scenarios and intended outcomes; runtime acceptance remains open until exercised in the declared environment. | Changed need or operational feedback |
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
