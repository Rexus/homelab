# Homelab engineering instructions

This is the repository's working contract for people and agents. Start at [README](README.md),
then the [architecture entry](architecture/README.md) and the affected part of the native model.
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

Use the [Homelab engineering plan](docs/engineering/methodology.md#engineering-plan) for the
project's own responsibilities, change paths and acceptance criteria. All working rules and
checks are available in this repository. No external engineering framework checkout is needed.

1. Select the affected scenario and boundary. Read the relevant model elements, implementation and consumers.
   Before adding a declaration, [trace the connected model](docs/engineering/conventions.md#trace-the-connected-model)
   from the project root. Find existing definitions, shared occurrences and indirect providers across
   owners. Import or qualify their names and use the appropriate native relationships.
2. Record whether each statement is accepted to-be intent, as-is repository observation, assumption,
   unknown or measured evidence. Repository code does not establish a deployed site.
3. Reconstruct the affected whole-system story from the retained capability guides, old Git sources
   and current IaC before eliciting detail. Reuse verified decisions; ask only about real conflicts
   or missing choices. Preserve newer accepted intent when an older implementation differs.
   Model behavior and roles before choosing products. Add requirements for actual accepted
   obligations, not every function or box.
4. Use the [local SkyView project](docs/development/skyview.md#open-the-local-project)
   registered against this checkout's `architecture/model/` directory. Reuse that registration.
   Native `.sysml` owns semantic meaning. Saving source edits changes the checkout directly.
   Preserve drafts before refreshing. Confirm the selected source and saved view against the
   current files before relying on a projection. Reserve ZIPs for offline review and exchange.
5. Walk each changed path from System Overall through the need, scenario, obligation and
   behavior to its selected realization, resource providers and physical or site boundary. Walk
   it back to every affected consumer and verification case. For each link, check what the
   part provides or requires, who owns and enforces the contract, and what would demonstrate
   acceptance or refusal.
   Identify links used for provisioning, startup, authorized change or recovery. Trace their inputs
   and retained state separately from steady-state operation. Repair the native link and update
   its affected owners and bindings.
6. Validate the entire model and imports with the pinned native parser. Review typing, subjects,
   direction and meaning. Trace every changed selection back to the system root and check all
   affected uses of each shared definition or provider. Record any broken path at its owner.
   Rendering or text matching cannot substitute for native validation.
7. Regenerate selected views with the pinned SkyView CLI. Check stale output, semantic selection,
   layout and the actual reader path. Try the overview-to-detail route in SkyView when available.
   Compare any replacement to its existing guide figure. Run affected implementation checks
   when implementation changes.
8. Report scope, newest evidence, missing coverage and blockers honestly. A dependency, allocation,
   satisfaction assertion, parse success or passing isolated fixture is not runtime verification.

Use [methodology](docs/engineering/methodology.md), [conventions](docs/engineering/conventions.md),
[verification](docs/engineering/verification.md), [bindings](docs/engineering/implementation-binding.md)
and [publication](docs/engineering/publication.md). Record material decisions and review triggers there
or in the owning element's native documentation. Do not rely on chat history.

## Language, method and ownership

- Use standard SysML v2/KerML constructs supported by the pinned validator. Never invent syntax,
  copy v1 stereotypes as v2, or silently reinterpret a dependency as a stronger relationship.
- Definitions are reusable kinds; usages are contextual occurrences. Composition, references,
  interfaces, flows, allocation, satisfaction and verification have different meanings.
- Keep baseline host/member/disk counts and A/B/C slots in the selected configuration, not generic
  definitions. Drive native collection multiplicities from count parameters; express admissible
  placement, quorum and failure bounds as native constraints. Use explicit variants for structural
  choices. Follow [reusable modeling](docs/engineering/conventions.md#reusable-definitions-and-baseline-configuration).
  The selected [three-host configuration](architecture/model/configurations/ThreeHostBaseline.sysml)
  refines the reusable [platform contracts](architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml);
  a different topology gets its own selection rather than edits to the three-host baseline slots.
  For private pools use the [native topology selection and combined workload check](docs/engineering/workload-capacity.md).
  Bind every reviewed root to the same physical mapping. Keep one evacuation fixed across all
  subsequent losses for each drain. A passing pair or isolated root cannot qualify a shared pool.
  For planned host maintenance, use the [four-host selection](architecture/model/configurations/FourHostMaintenance.sysml)
  and `HostMaintenancePopulation`. Exclude one target from the existing healthy pool and
  retain the HA minimum. Four is the floor for this use case. Count larger pools as they are.
  Check the evacuated placement and each further covered loss against actual quorum, fencing,
  workload, network and storage constraints. Requalify the full pool before the next drain.
  Keep host, voter, worker, disk and replica counts independent. Check the accepted baseline,
  a materially different eligible case and an ineligible boundary. Put product input limits
  such as the current Talos Terraform voter counts under the selected implementation.
- SYSMOD v5 is a tailored method/library, not an assurance certificate. Use the pinned release;
  preserve its license and attribution. Follow the engineering profile's explicit omissions.
  Claim alignment with lifecycle/architecture/requirements standards only to the documented scope.
- Homelab has **one connected system model**. Its packages divide responsibility, its files
  organize the source and its views select what to show. A chain of meaningful relationships
  through intermediate elements is sufficient for traceability. Add a direct link to the root
  only when it expresses an independent engineering fact.
- Start at `architecture/model/HomelabProject.sysml` and System Overall. Keep the five
  system entry files together under `architecture/model/`. They are `HomelabProject.sysml`,
  `HomelabConcept.sysml`, `HomelabSystemSpecification.sysml`, `HomelabLogicalArchitecture.sysml`,
  and `HomelabCapabilityArchitecture.sysml`.
- Follow the [Software Intake file pattern](docs/engineering/conventions.md#subsystem-source-files)
  when adding or extending a subsystem. Keep UseCases, Requirements, FunctionalArchitecture,
  LogicalArchitecture, ProductArchitecture and VerificationCases together under the same owner.
  ProductArchitecture owns the selected realization. Keep details of that same design there
  and select them in focused views. Do not add a parallel Realization file. Descend only for a
  subsystem with its own responsibility and interfaces, independent of the level of detail.
  Combine small concerns when useful and omit empty files.
  Plan [verification and validation](docs/engineering/verification.md#stakeholder-validation)
  together in VerificationCases. Keep requirement verdicts separate from stakeholder decisions
  about intended use, even when both draw on the same exercise.
  Follow the [model ownership map](architecture/README.md#find-the-responsible-subsystem).
  Use `application-services/`, `platform-services/`, `cloud-infrastructure/`,
  `cloud-service-management/` and `security-and-privacy/` for the provider responsibilities.
  Bootstrap and Foundation are peers under `cloud-service-management/`. Foundation references
  the reusable execution host and owns the readiness decision. Keep Software Intake and Delivery
  under `platform-services/software-supply/` and shared Kubernetes roles under
  `platform-services/workload-execution/kubernetes/`. Keep workload details with their consumer.
  Place shared hosting and logical network providers in `cloud-infrastructure/shared-platform/`.
  Keep cross-system resilience under `resilience/` and commissioning order under `deployment/`.
  Introduce a narrower directory only when it has an actual source owner.
  Keep native viewpoint definitions and placement projections under `views/`.
- Put shared contracts and providers in their owning package. Connect subsystem contributions to
  system requirements and verification with typed native relationships and stable identifiers.
  Keep the provider independent of its example consumers. Use generic requests, VM groups
  and protection behavior in the platform solution. Bind named workloads under their owning
  consumer and show them in deployment or integration views. For multiple protected groups,
  derive a placement and test each host loss across the whole pool. Verify peer separation,
  surviving members and simultaneous restart capacity separately. Balance alone proves none of them.
  Keep cross-owner system baselines in `configurations/` and vendored native libraries in `libraries/`.
- Keep every selected System Overall part on the [connected review map](docs/engineering/connected-architecture.md).
  Follow its usage or reusable type to logical responsibilities, scenarios and obligations, then to
  selected software, VM or cluster, network and storage providers, and physical backing. Add typed
  allocations, connections or references where the model needs them. Use the existing owner and
  preserve any unresolved site assignment at the point where it becomes relevant.
- Follow these relationships in both directions. Identify the concern or requirement the part
  addresses, the behavior it performs, the contracts it depends on, and the consumers relying on it.
  For a cross-cutting obligation, identify the enforcing subject under its actual owner, the provider
  of each required input, and the verification case. Trace the relevant production and refusal paths.
  Record missing trace, implementation, selection or evidence where it occurs.
- Keep each configuration value with its authoritative owner. Model accepted requirements,
  constraints and bindings. Keep implementation selections such as the bridge, guest VLAN tag,
  subnet, gateway and disk size in IaC or owned site configuration. Record the model ID, file,
  input key, resolution or override path and check. Read actual values from their owner and check
  that they reach the intended consumer and meet applicable constraints. Qualify effective site
  targets with plans or observations where needed. A minimum needs an accepted obligation.
- Bind each selected deployment count and resilience constraint to its owning IaC root. Compare the
  validated native configuration with the full planned resource set before apply. Check count,
  distinct identities, roles, required host separation, surviving quorum and available evidence for
  the selected failure budget. Resolve unknown required plan values before accepting that scope.
- After apply, verify the expected resource identities and placement from current provider inventory
  and required service membership checks. Qualify runtime health and loss behavior separately.
  Keep plan, inventory and resilience results traceable to the selected model and IaC revisions.
- When a reviewed update generates Terraform inputs, project only architecture-owned values into an
  explicit input consumed by the owning root. IaC retains stable resource keys and concrete site
  settings. Review resource replacements and deletions in the plan before any authorized apply.
- Show a VM NIC inside its VM and the shared network outside. Connect at the actual NIC port.
  Select a prepared Proxmox SDN VNet for guest NICs in the product and starter inputs. Supply
  the VNet ID as the bridge without a second guest VLAN tag. Subnet lookup is independent.
  Prepare the host bridges manually. Carry guest SDN on the fabric bridge and keep storage
  separate. Keep host management on VLAN 10 and VM administration on the admin VNet on VLAN 14.
  Retain the direct tagged-bridge path as an explicit IaC override and test it separately.
- Keep the need and the selected solution separate. Qualify product-specific features under their
  product and selection conditions. Guest management is a capability. A QEMU guest agent and its
  enabled Proxmox channel are distinct elements of a selected implementation. Firmware enforces Secure
  Boot. An enrolled volume uses the selected machine TPM for unlock. Link each applicable check
  to the enforcing subject and its verification case.
- Use native composition for owned parts. A VM owns its OS and virtual devices. The OS owns
  its services. Use references for shared resources and allocations for assigned runtime or
  physical placement. Use typed connections for attachments and dependencies for use or
  provenance. A dependency points from consumer to supplier. A frame can emphasize a tier
  or failure domain. A real network zone owns its network parts. The gateway owns its policy
  zones, and Proxmox owns its SDN zones and VNets. Bind both providers to the relevant
  model scope. Keep policy, attachment and admission distinct. When a view explains
  containment, use the actual native parent and check its ownership through the parser.
- Trace a clone to the approved boot image and device defaults. Show what comes from the image,
  what deployment selects, and what it installs afterwards. The new VM owns its own OS, boot
  disk and configured NIC. Keep its initialization, site attachment, storage backing and fresh
  vTPM state distinct from template defaults. Where the source defines a template boot disk, show
  the approved image contents, source disk and cloned disk as distinct elements. The cloned OS
  boots from its own disk. Show image import and disk copy as provisioning provenance.
  Show any separately attached workspace or data disk as a guest-owned device with its own
  creation or reuse path and actual storage provider. Verify attachment and mount separately.
  Keep private site addresses and credentials out of the upstream model.
- Reuse the same native parts and relationships across views. Keep the clone view focused on the
  image, VM and devices. Expand services in the guest detail and keep shared providers outside.
  Omit repeated detail from one view while preserving its native trace and a route to the detail.
- Use PascalCase filenames with a subject and artifact suffix, such as
  `SoftwareIntakeRequirements.sysml`, and descriptive kebab-case owner folders. Track native
  `.sysml` and their SkyView layouts in the model tree. Preserve package names, semantic IDs
  and view IDs on path-only moves.
  Update all references, view inputs, procedures that link to the model and automated checks.
- Keep the publication selections under `scripts/skyview/` and track matching
  `.<stem>.views.json` files beside their native sources so a fresh checkout opens in SkyView.
  [Reconcile layout edits](docs/engineering/publication.md#use-skyview) before refreshing or publishing.
  Run `python3 scripts/skyview/local_views.py --check` and include both paths in the same change.
  Preserve layouts and default colours.
- Register and publish every saved view under `scripts/skyview/`. Write its SVG and the
  shared manifest under `architecture/generated/`. Give every published view
  at least one visible home in a reader guide under `docs/`. A link, index entry, engineering
  register, hidden comment or collapsed section alone does not count. Every SkyView caption
  explains the figure, links the exact rendering `.sysml` file, and names the saved view recorded
  in the manifest. Keep migration history in the engineering register.
  Keep each reader-facing reference figure visible in its guide until a SkyView replacement has
  passed visual review. Preserve the figure's reading order, meaningful labels, grouping, layout,
  inputs, alternatives and relationships. Use text and tables to support the figure. When the
  renderer cannot preserve the required sequence, data plot or visual boundaries, keep the
  original diagram visible and record which native view or renderer feature is still needed.
  Organize new subsystem outputs by owner. Keep a single authoritative model and regenerate its
  outputs. The review ZIP preserves repository paths and limits native inputs to `architecture/model/`.
- Keep the first level of `docs/` organized by unnumbered purpose. Preserve stage, step and
  chapter numbers below that level. Express the reading order in the manual's entry page.
- In every deployment guide, make the first figure the selected product or solution overview.
  Show what a successful installation will provide, its consumers and its dependencies.
  Then put each detail beside the first decision, action or acceptance check it helps the
  installer make. Keep first installation focused. Link to operations for failure handling,
  maintenance and restoration, and to capability references for design rationale and variants.
  Reuse the same view in another guide only when it answers a question there.
- Follow [Stage 1](docs/deployment/stage-01-software-intake/README.md) as the worked example.
  Start with Cache solution. Show full clones when selecting the template and storage,
  guest realization when configuring the network, and host separation when enrolling the
  provisioned VMs in HA. Explain members and recovery in [cache operations](docs/operations/02-software-intake/README.md#how-is-a-cache-recovered).
  Keep critical prerequisites and links to later checks before the installer commits to a choice.
  Verify the reading order and captions in both the upstream guide and generated manual.
- Reconcile replaced architecture figures against the [historical figure register](docs/engineering/legacy-migration.md#november-27-figure-coverage).
  Compare the rendered replacement with the original reader's question, named parts, key paths,
  reading order and links. Keep reusable roles in logical views and name source-backed selected products
  and resource choices in deployment views. Record the owning SysML identities, saved view and
  verified scope. A related structural view can accompany an original sequence or deployment
  figure. Treat it as a successor only after the actual rendered view meets the original purpose.
  Link reference analyses and operating procedures from their owning element or case and leave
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
- Show equivalent repeated parts once, with their native multiplicity. Show the count parameter in a
  reusable view. In a selected deployment view, use the resolved count from the configuration. Expand
  individual occurrences when their settings, roles, attachments, physical placement or failure
  behavior matter to the question. Link the compact view to the placement or per-member verification
  when the reader needs that detail.
- Reuse the collection and member type across these views. Use variants for design choices such as
  tagged bridge versus prepared SDN VNet. Keep named baseline roles available for allocation,
  fault scenarios and operator steps that depend on the identity of a particular member.
- Derive common failure obligations once from the system scenario. Apply them to each selected
  service with a justified design assertion and service-specific checks. Separate a supported
  standalone selection from a redundant deployment. Name the failure unit and re-evaluate
  remaining protection after a loss. Follow [failure scope and restoration](docs/engineering/conventions.md#failure-scope-and-restoration).
  Every failure requires a restoration plan with an accountable owner and SLA-defined timing.
  Record return of service and requalification of the selected protection separately.
- For Kubernetes, follow [API scope and runtime](docs/engineering/conventions.md#kubernetes-api-scope-and-runtime).
  Keep logical service realization, API scope, controller ownership, Service selection and
  Pod scheduling separate. Trace workload objects from their selected cluster and applicable
  namespace. Trace node roles through the selected VM and physical host allocation. Compare
  modeled bindings with effective IaC and qualify runtime observations separately.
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
- Send verified SkyView findings directly to the existing **SkyView Backlog** chat. Do not create
  handover files. Check prior reports and send only new findings or evidence. Include the exact
  build, affected view, minimal reproduction, expected and observed behavior, workaround and
  relevant issue links. Distinguish suspected causes from confirmed defects. Keep Homelab's
  design decisions and verification limits in the owning guide. Do not edit SkyView or publish
  private model material without authorization.
- Check changed relative links and anchors. Keep deployment/development/operations procedures and
  IaC intact unless the task authorizes changing their behavior. Repair references after retirement.
- For implementation work, bind applicable native criteria to real checks and material inputs.
  Missing, failed, stale, skipped, blocked or uncovered mandatory evidence leaves that scope open.
  Never replace the newest failed attempt with an older pass or relax intent to match code.
- Distinguish model validity, semantic review, rendered selection, isolated tests, site verification
  and owner validation. State which were performed; retain exact remaining gaps.
