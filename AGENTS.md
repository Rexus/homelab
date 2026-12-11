# Homelab engineering instructions

This is the repository's working contract for people and agents. Start at [README](README.md),
then the [architecture entry](architecture/README.md) and the affected native model.
Personal instructions supplied by the user still apply. `.ai/` retains supporting context;
this file owns the project workflow when older notes disagree.

## Scope and safety

- One repository: architecture intent, implementation and operational guides remain together.
- Use the requested Homelab source checkout. Inspect branch, status and diff before editing.
  Preserve unrelated and uncommitted changes, historical releases and existing branches.
- Never deploy, destroy resources, alter live firewall rules, handle signing custody or run an
  outage/recovery experiment merely to validate the model. Those require a separately authorized task.
- Keep secrets, live inventories, credentials and generated build bundles out of source control.
  Linux is the build/test target. Use the existing AlmaLinux WSL environment on the Windows host.
- Leave routine work uncommitted. Do not push or open a PR unless requested; retain signing policy.

## Model-first change loop

1. Select the affected scenario/concern and boundary; read its `.sysml`, implementation and consumers.
2. Record whether each statement is accepted to-be intent, as-is repository observation, assumption,
   unknown or measured evidence. Repository code does not establish a deployed site.
3. Reconstruct the affected whole-system story from the retained capability guides, old Git sources
   and current IaC before eliciting detail. Reuse verified decisions; ask only about real conflicts
   or missing choices. Preserve newer accepted intent when an older implementation differs.
   Model behavior and roles before choosing products. Add requirements for actual accepted
   obligations, not every function or box.
4. Propose/edit the design in SkyView using the repository model and saved layout. Native `.sysml`
   in `architecture/models/` owns semantic meaning; SkyView is the design tool and projection.
   Reconcile exported proposals with their Git baseline before replacing authoritative sources.
5. Follow affected native relationships: concerns/frames, scenario coverage, actions, allocations,
   connections/ports, requirements and verification objectives. Update every affected consumer and binding.
6. Validate the entire model and imports with the pinned native parser. Review typing, subjects,
   direction and meaning. Rendering or text matching cannot substitute for native validation.
7. Regenerate selected views with the pinned SkyView CLI. Check stale output, semantic selection,
   layout and the actual reader path. Run affected implementation checks when implementation changes.
8. Report scope, newest evidence, missing coverage and blockers honestly. A dependency, allocation,
   satisfaction assertion, parse success or passing isolated fixture is not runtime verification.

Use [methodology](docs/engineering/methodology.md), [conventions](docs/engineering/conventions.md),
[verification](docs/engineering/verification.md), [bindings](docs/engineering/implementation-binding.md)
and [publication](docs/engineering/publication.md). Record material decisions and review triggers there
or in the owning model's native documentation; do not rely on chat history.

## Language, method and ownership

- Use standard SysML v2/KerML constructs supported by the pinned validator. Never invent syntax,
  copy v1 stereotypes as v2, or silently reinterpret a dependency as a stronger relationship.
- Definitions are reusable kinds; usages are contextual occurrences. Composition, references,
  interfaces, flows, allocation, satisfaction and verification have different meanings.
- Keep baseline host/member/disk counts and A/B/C slots in the selected configuration, not generic
  definitions. Drive native collection multiplicities from count parameters; express admissible
  placement, quorum and failure bounds as native constraints. Use explicit variants for structural
  choices. Follow [reusable modeling](docs/engineering/conventions.md#reusable-definitions-and-baseline-configuration).
  The selected [three-host configuration](architecture/models/configurations/ThreeHostBaseline.sysml)
  refines the reusable [platform contracts](architecture/models/platform/PlatformConfiguration.sysml);
  a different topology gets its own selection rather than edits to the three-host baseline slots.
- SYSMOD v5 is a tailored method/library, not an assurance certificate. Use the pinned release;
  preserve its license and attribution. Follow the engineering profile's explicit omissions.
  Claim alignment with lifecycle/architecture/requirements standards only to the documented scope.
- Start at `architecture/models/HomelabProject.sysml` and System Overall. Keep the five
  system entry files together under `architecture/models/`. They are `HomelabProject.sysml`,
  `HomelabConcept.sysml`, `HomelabSystemSpecification.sysml`, `HomelabLogicalArchitecture.sysml`,
  and `HomelabCapabilityArchitecture.sysml`.
- Group a subsystem's related requirements, behavior, design and verification under its owner.
  Group cross-system concerns under named folders such as `resilience/` and `change-management/`.
  Aim for about five source files per owner as a navigation target. Keep a larger set together when
  it answers one coherent engineering scope. Split when responsibility or review scope warrants it.
  Keep native viewpoint definitions and placement projections under `views/`.
- Put shared contracts and providers in their owning model. Connect subsystem contributions to
  system requirements and verification with typed native relationships and stable identifiers.
  Keep cross-owner system baselines in `configurations/` and vendored native libraries in `libraries/`.
- Use PascalCase filenames with a subject and artifact suffix, such as
  `SoftwareIntakeRequirements.sysml`, and descriptive kebab-case owner folders. Keep only native
  `.sysml` in the model tree. Preserve package names, semantic IDs and view IDs on path-only moves.
  Update all references, view inputs, procedures that link to the model and automated checks.
- Use SkyView's standard saved-view files to select and arrange those native identities. Keep the
  versioned selections under `scripts/skyview/`. The repo-root review ZIP places editable copies
  beside their owning models. Preserve existing layouts and use default colours.
- Publish SVGs and the manifest under `architecture/generated/` and link to them from guides.
  Embed the matching generated SVG where readers need the figure. Every figure caption explains
  what is shown, links the exact rendering `.sysml` file, and gives the exact saved SkyView view title.
  Use the ownership and selection recorded in the publication manifest. Keep historical dates and
  migration notes in the engineering register. Express procedures or datasets that need additional
  detail as steps, tables, or linked evidence. Do not put Mermaid in the guides.
  Organize new subsystem outputs by owner. Keep a single authoritative model and regenerate its
  outputs. The review ZIP preserves repository paths and limits native inputs to `architecture/models/`.
- Reconcile replaced architecture figures against the [historical figure register](docs/engineering/legacy-migration.md#november-27-figure-coverage).
  Compare the rendered replacement with the original reader's question, named parts, key paths,
  reading order and links. Keep reusable roles in logical views and name source-backed selected products
  and resource choices in deployment views. Record the owning SysML identities, saved view and
  verified scope. Keep the original accessible when the replacement leaves a reader need open.
  Link reference analyses and operating procedures from their owning model or case and leave
  measurement evidence with its source.
- Isolate renderer workarounds in typed native view references bound to the existing occurrences.
  Preserve general model semantics, accepted baseline identities and guarantees; never clone an
  inventory, change relationship kinds or hardcode reusable definitions merely to obtain a drawing.

## View grammar

- Tier 2 top, Tier 1 middle, Tier 0 bottom, tangible hardware beneath. Tiers describe ownership;
  DMZ, Services and Control are separate protection classifications, arranged left to right.
- Prefer consumers left and providers right; internet/publishers/clients left, administrators below
  clients, management/bootstrap computer at lower left near hardware, offline custody on the right.
  Allow a documented routing exception when tier placement is more meaningful.
- KaaS names are Lab (Tier 2), Services (Tier 1), Control (Tier 0). These roles do not prove provisioned
  clusters. Software Intake may supply lower tiers over controlled interfaces without making Tier 0
  operationally dependent on Tier 2. Connectivity never implies a network permission.
- Every selected view has one stable ID, subject, question and level of detail. Reuse semantic
  identities across context/overall/detail. Navigation is not an engineering relationship.
- Use SkyView's default presentation with its standard editable saved views. Inspect rendered
  figures for direction, labels, clipping and layout.
  SkyView structural rendering limitations remain explicit; do not fake unsupported exports.

## Review and completion gates

- Keep language validity, connected design coverage, implementation agreement, runtime evidence
  and owner acceptance separate. Before whole-platform adoption, review normal operation,
  authorized change and independent recovery across the existing subsystem boundaries.
  Unknown site values and planned commissioning may remain explicit in a scoped design baseline;
  do not call a parser pass complete architectural acceptance or require a built site to review design.
- Record source provenance and exact versions before importing an old fact or external library.
  Preserve unverified legacy claims as unknowns or implementation references, not accepted intent.
- Before retiring architecture material, compare its engineering meaning with the current native
  model. Add only missing responsibilities, contracts, scenarios and verification intent; reuse
  existing identities. Record source/status and unresolved coverage, then remove superseded workflows
  and repair their consumers. Historical passes do not become evidence for the current model.
- Run `python3 scripts/skyview/workflow.py publish` using the pinned Linux tool, then its `--check`
  mode. Run `python3 scripts/skyview/check_guide_figures.py` to verify all embeds and captions.
  Pull requests run these checks together. Consult publication instructions for exact tooling.
- Before completing a reusable-model change, check the accepted baseline, a materially different
  configuration and an invalid boundary. Verify actual multiplicities and placement/failure
  constraints, not only parameter attributes or prose; distinguish OSD/device counts from host
  failure domains. Record methods, inputs and expected/observed outcomes. Unsupported or unevaluated
  mandatory variation remains open; a parser pass is not proof of configurable behavior.
  Publication must run the [selected native configuration gate](scripts/skyview/check_configurations.py)
  on actual selected values and resolved baseline placements before writing views. Literal test
  vectors are separate predicate regressions (`--mode examples`), not assessment of the selection.
  Use the pinned evaluator as described in [verification](docs/engineering/verification.md).
  Record unselected fields and bounded analytical scope; never turn a partial screen into complete
  configuration qualification or runtime resilience evidence.
- Preserve accepted guarantees and baseline IDs, bindings and selected views through refactoring.
  Reject configurations that cannot meet those guarantees instead of weakening the obligations.
- For every verified SkyView shortcoming, prepare a copyable handover with exact tool identity,
  minimal reproducer, expected/actual behavior, affected model/view, evidence and bounded workaround.
  Update an existing matching record rather than duplicating it; distinguish hypotheses from verified
  defects. Keep source provenance and remaining gates explicit. Do not edit the SkyView app without
  authorization for that work.
- Check changed relative links and anchors. Keep deployment/development/operations procedures and
  IaC intact unless the task authorizes changing their behavior. Repair references after retirement.
- For implementation work, bind applicable native criteria to real checks and material inputs.
  Missing, failed, stale, skipped, blocked or uncovered mandatory evidence leaves that scope open.
  Never replace the newest failed attempt with an older pass or relax intent to match code.
- Distinguish model validity, semantic review, rendered selection, isolated tests, site verification
  and owner validation. State which were performed; retain exact remaining gaps.
