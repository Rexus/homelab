# Modeling conventions and architecture description

Homelab's architecture description consists of the native model, selected views and supporting
engineering records. The native model owns system meaning. This guide owns conventions, not a second
inventory. It tailors architecture-description practice without claiming ISO 42010 conformance.

## Contents

- [Scope and status](#scope-and-status)
- [Structure and names](#structure-and-names)
  - [Subsystem source files](#subsystem-source-files)
- [Trace the connected model](#trace-the-connected-model)
- [Reusable definitions and baseline configuration](#reusable-definitions-and-baseline-configuration)
- [Semantics and traceability](#semantics-and-traceability)
- [Kubernetes API scope and runtime](#kubernetes-api-scope-and-runtime)
- [Views and layout](#views-and-layout)
- [Decisions and open questions](#decisions-and-open-questions)

## Scope and status

The subject is Homelab, a private-cloud deployment kit and intended operated system. Clients,
administrators, publishers and a separately controlled management computer are external roles relative
to its logical system boundary. Offline custody is a reference to an independently controlled role,
not an implicitly connected runtime. Stakeholders currently cover only the owner's combined roles.
The initial problem/need/objective concern describes the architecture engineering project. Operational
Homelab objectives beyond the explicit tier-independence direction still need stakeholder elicitation;
this baseline does not imply a complete system concept or requirements specification.

Keep status near the native element: accepted to-be intent, as-is repository observation, assumption,
unknown or observed evidence. The brownfield is reconstructed from versioned files; no live discovery
was performed. Product files may record the existing selection while logical files describe intended
responsibilities. Do not read an allocation across those scopes as evidence of implemented parity.

## Structure and names

Use **the Homelab model** for the whole system. Call its subdivisions packages, source files
or views according to their role. `architecture/model/` is the established source directory.
`architecture/model/HomelabProject.sysml` is the project entry. The five system entry files
listed in [AGENTS.md](../../AGENTS.md#language-method-and-ownership) form the first navigation level.
Below them, organize sources by [cloud responsibility](methodology.md#cloud-reference-architecture).
Use `application-services/` for the applications and public edge, `platform-services/` for shared
services, and `cloud-infrastructure/` for the shared platform and physical equipment. Keep
commissioning, provisioning, change and operations in `cloud-service-management/`. Use
`security-and-privacy/` for cross-service access and evidence contracts. A service still owns its
enforcement decisions and checks. A folder groups sources. Native relationships establish ownership,
authority and dependencies across these groups.

Keep the detailed system-wide concerns beside their related definitions and cases, such as the Control
write obligation and its assessment in `resilience/`. Native views live in `views/`, cross-owner configurations
in `configurations/`, and vendored language libraries in `libraries/`.

Use PascalCase filenames combining subject and artifact, such as `HomelabRecoveryRequirements.sysml`
or `SoftwareIntakeFunctionalArchitecture.sysml`, and kebab-case folders.
Only `.sysml` belongs in the native source tree.

Use stable short names such as `HL-INTAKE` and `HL-REQ-TIER0-INDEPENDENCE`; preserve them across file
renames. Qualified names and owning contexts still matter: short names alone do not turn usages of
one definition into the same deployed instance. External tool UUIDs are not architecture identities.

### Subsystem source files

Use [Software Intake](../../architecture/model/platform-services/software-supply/software-intake/) as the reference for new and
extended subsystems. Keep these six files side by side when all six concerns apply. Omit
empty placeholders. Replace `SoftwareIntake` with the subsystem name. The three architecture concerns follow
[SYSMOD](methodology.md#method-and-language-baseline). Homelab chooses the filenames and layout.

| Source file | Question it answers | Example from the same cache request |
| --- | --- | --- |
| [SoftwareIntakeUseCases.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml) | Who needs what outcome, and under which scenarios? | A second client requests the same update in `httpHit`. |
| [SoftwareIntakeRequirements.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml) | Which obligations must any solution meet? | `avoidRepeatDownload` requires the proxy to return an eligible match without another upstream request. |
| [SoftwareIntakeFunctionalArchitecture.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml) | What behavior and exchanges produce the outcome? | `HttpRetrieval` checks admission before lookup and returns a fresh match. |
| [SoftwareIntakeLogicalArchitecture.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeLogicalArchitecture.sysml) | Which technology-independent roles and interfaces carry that behavior? | `PolicyProxy` has ports for incoming requests, upstream requests and cache access. |
| [SoftwareIntakeProductArchitecture.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml) | Which concrete elements realize those roles, and how are they connected? | The proxy role is allocated to Squid on both members of the selected cache pair. |
| [SoftwareIntakeVerificationCases.sysml](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | How are obligations checked and intended use assessed? | `admittedHttpHit` checks bytes and origin requests. `validateSharedUpdates` asks whether the operator's maintenance workload benefits. |

**Product architecture is the selected realization.** Keep the parts, connections and
allocations owned by a subsystem in its `<Subsystem>ProductArchitecture.sysml`. Use views
to select the detail a reader needs. For example, the [cache solution](../deployment/stage-01-software-intake/README.md#figure-1-controlled-proxy-pair),
[full clones](../deployment/stage-01-software-intake/README.md#cache-full-clone-deployment)
and [guest internals](../deployment/stage-01-software-intake/README.md#cache-guest-realization)
all use the same Software Intake product architecture.

**Split by responsibility.** A subsystem with its own responsibility and interfaces gets
its own folder and product architecture. Keep shared networks, templates and hosts with
their providers and reference them from consumers. For example,
[Shared Platform](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
provides execution and guest network attachment to Software Intake and other services.
Neither file size nor a more detailed view creates a subsystem. Do not create a parallel
realization file, `solution/` folder or `product/` folder.

Treat existing `*Realization.sysml` files as legacy exceptions. Before migrating each one,
identify who owns its content. Merge it into the owning subsystem's product architecture
or give a distinct subsystem its own `<Subsystem>ProductArchitecture.sysml`. Preserve the
native identities and update references and views when migrating.

Follow the [worked example](../../architecture/README.md#example--software-intake) to review the native
relationships. Use the [publication manifest](../../architecture/generated/manifest.json) to find
the rendering source for each [published view](../../architecture/generated/software-intake/).
Existing SVG locations stay stable when a source moves.

[Foundation, Bootstrap and Platform](../../architecture/README.md#foundation-and-platform) use the
same six files. Foundation and Bootstrap are peers under `cloud-service-management/`.
[Bootstrap](../../architecture/model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml)
owns execution host alternatives, workspace layout and access qualification.
[Foundation](../../architecture/model/cloud-service-management/foundation/FoundationProductArchitecture.sysml)
references that execution role when deciding readiness for commissioning or recovery.
[Deployment](../../architecture/model/deployment/HomelabDeploymentLifecycle.sysml) orders the handoffs.

Under `cloud-infrastructure/shared-platform/`, keep hosting contracts, boot protection, host
management and template profiles in `hosting/` and network admission in `networking/`.
Follow [physical host wiring](../../architecture/model/cloud-infrastructure/hardware/networking/ProxmoxHostNetworkRealization.sysml)
under `cloud-infrastructure/hardware/`. The
[private cluster API](../../architecture/model/platform-services/workload-execution/kubernetes/HomelabPrivateApiEndpoint.sysml)
belongs with Kubernetes under `platform-services/workload-execution/`.
The selected site-independent baseline stays in `configurations/`.
Keep [stakeholder validation](verification.md#stakeholder-validation) beside the checks it draws on.

## Trace the connected model

Start at [HomelabProject.sysml](../../architecture/model/HomelabProject.sysml).
The project's logical context binds to [`context.homelab`](../../architecture/model/HomelabLogicalArchitecture.sysml)
(`HL-SYSTEM`), the system behind [System Overall](connected-architecture.md#from-system-overall).
The ownership tree gives each element a home. Shared providers connect different branches.

1. **Find the owner first.** Before adding an element, follow the selected usage, its type and
   inherited members. Look for an existing provider, contract or definition across packages.
   Import the required names or use qualified names. Imports make names visible. The actual
   typing, binding, connection, allocation or other native relationship explains the design.
2. **Follow each dependency.** Trace the required inputs of each provider in turn, including
   provisioning, startup, normal operation, change and recovery where applicable. Stop at an
   owned source, physical backing or a declared external boundary. Inspect each distinct usage
   even when several share a type. Reuse an existing path when branches meet.
3. **Check the return path.** From each changed selection, show how it reaches `HL-SYSTEM`.
   A chain through intermediate elements is sufficient. For example, trace Squid through
   the guest OS, cache VM, cache service and Software Intake to Homelab. That path needs
   no extra dependency from Squid to the system root. Check the meaning of each link
   separately. An indirect path does not imply a direct allocation or satisfaction claim.
   Inspect incoming uses across the whole model to find affected consumers, requirements,
   implementation bindings and verification cases. Preserve the direction of each relationship.
   Check for a missing link, a local copy or a reference bound to the wrong occurrence.
   Repair gaps in scope and record any open path at its owner. A package import or diagram
   link alone cannot close a gap. Leave unused library members and unselected options outside
   the selected design.

For example, follow `HL-INTAKE` through [`HL-INTAKE-CACHE-REALIZATION`](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
to `referenceExample`. Both cache VMs use the same guest definition. Their clone source
and the Tier 1 publication worker's source both bind to [one approved Platform item](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml).
Follow its publication action to [Shared platform Control](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml).
Starting at that item must reveal both consumers and their [verification obligations](verification.md#reusable-vm-templates).
Checking only the two cache VMs would miss the worker.

## Reusable definitions and baseline configuration

Generic definitions describe responsibilities, interfaces and admissible structure. Keep the selected
host/member/disk counts, A/B/C design slots and concrete placements in a separate native baseline
configuration. Baseline identifiers remain stable references to that accepted selection; they are
not a reason to embed its topology in a reusable type.
The current owners are [PlatformConfiguration](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml)
for the reusable contract and [ThreeHostBaseline](../../architecture/model/configurations/ThreeHostBaseline.sysml)
for accepted values, named subsets and contextual specialization. Generic logical/product types
consume those parameters through native collection multiplicities and bindings.

For example, [`ProxmoxVirtualization`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
defines `hosts[hostCount]` using one `ProxmoxHostRuntime` type. `ThreeHostBaseline::ProxmoxTopology`
selects exactly three occurrences, `pve01`, `pve02` and `pve03`. Platform allocates them to
the independent physical servers `hostA`, `hostB` and `hostC`, respectively. Reuse those occurrences
in the [Platform solution](../deployment/foundation/proxmox/README.md#figure-platform-solution)
and consumer placement views.
Keep [site name mappings](../deployment/foundation/proxmox/README.md#step-1-record-host-values)
private. Select a different topology for another host count. Use the
[native selection and shared capacity check](workload-capacity.md) for a site-specific
population. Keep named baseline allocations stable and approve each new mapping explicitly.

[FourHostMaintenance](../../architecture/model/configurations/FourHostMaintenance.sysml)
selects the same runtime and server types for a different question. Can any one host
be taken out for planned work while the others retain HA? Apply
[`HostMaintenancePopulation`](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
to the existing eligible pool. It reuses `HighAvailabilityPopulation` after excluding
one host. Four is the smallest eligible count. A ten-host pool still has ten hosts.
The host under maintenance can rotate. Keep the unexpected-loss budget independent.
If another host fails, suspend planned work and prioritize recovery of the failed host.
Distinguish requalifying the drained selection for the same window from restoring the
full selection before the next drain. For four hosts the sequence is 4 → 3 → 2 → 3 → 4.
Check [the window](verification.md#planned-host-maintenance) separately from the population.

Expose variable counts as parameters and use them in native collection multiplicities. Add native
constraints for bounds, replica/quorum relationships, allocation and independent failure domains;
a count attribute that leaves the collection fixed does not make the model configurable. Separate
OSD/device population from host failure-domain count: additional devices on one host do not create
additional host failure domains. Express alternatives that change structure through explicit native
variants or specializations, rather than a count parameter or layout conditional alone.
Use strictly ascending `storageHostIndices`; align `osdCountsByHost` and `replicaCopiesByHost` to
that order. Normalize a selected host subset and its vectors together. Rejecting unsorted input
enforces this canonical representation; it does not declare the underlying subset unsafe.
Voter distribution spans all physical-host slots, while storage and OSD populations use their
selected host subset. Workers do not vote. Baseline worker/OSD values remain unselected.
The physical-host collection is ordered: its selected tuple defines the slot identities used by
the vectors. Assess actual resolved member/monitor-to-runtime-to-physical-host allocations against
those slots; a plausible vector alone does not establish a matching placement.
The current predicate family assesses one failed physical host; it is not an approximation for
several simultaneous host failures. Change that contract explicitly before claiming broader coverage.

For each affected reusable change, check the accepted baseline and at least one materially different
configuration, plus an invalid boundary. A two-versus-twenty count comparison is useful when it
exercises the actual variation; do not treat every possible configuration as eligible for the same
guarantees. Verify the resulting collection sizes and placement/failure constraints, with expected
acceptance or rejection recorded against the model/tool revision. Preserve accepted guarantees,
baseline identities, bindings and selected views. An ineligible configuration must fail its stated
constraints rather than silently relaxing an obligation.

Use the actual supported native validator and evaluator for the claimed check. Distinguish parsing,
constraint evaluation, semantic review and runtime evidence. If a necessary variation cannot be
evaluated, record that exact open gate and do not claim configurability is complete. Keep observation
and provenance with the owning model/evidence record; do not introduce a parallel JSON inventory or
an implementation-derived expectation merely to make the check pass.

### Failure scope and restoration

Model the failure once at the level where the goal applies. For example, start at
[`continueAfterVmLoss`](../../architecture/model/HomelabSystemSpecification.sysml).
The [shared resilience requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
own the failure unit, minimum population and restoration obligations. Each solution adds
only its own contract and verification. Reuse the same service type for the members in
a selected deployment. Expand named occurrences when comparing the actual IaC keys,
attachments, placement or failure paths. Repeating a deployment symbol must not create
another copy of the member policy.

The [cache service](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
refines the inherited VM count to `ScalarValues::Natural` with `:>>`. Only the selected deployment
sets the value. The shared VM rule still requires at least one member and two for redundancy.
The explicit type also keeps the pinned validator from rejecting the inherited multiplicity
when it loads the service before its base. The [selection check](../../scripts/skyview/selected_configurations.py)
follows the redefinition to `VmBackedService` and checks that membership and host separation
use the same count. Recheck both file orders when changing the native validator.

| Term in Homelab | Design minimum | Check separately |
| --- | --- | --- |
| Standalone | One functioning unit | Recovery after loss, with an outage allowed by the SLA. |
| Redundant | At least two independent units at the specified boundary | Loss of any one from healthy operation leaves a safe path with sufficient capacity. |
| Highly available host cluster | At least three independent hosts, with at least two after one loss | Verify placement, service survival, quorum, state and the applicable deadlines. |

The [native HA rule](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
defines `HighAvailabilityPopulation(n)` as `RedundantPopulation(n - 1)`. Requiring at least
two independent hosts after one loss gives a minimum of three. A single-host pilot satisfies
the generic `hostCount >= 1` bound and has no host redundancy. Classify the selected design and
current condition separately. Withdraw HA at two. Recalculate each service's ability to lose
another unit using its actual survivor requirement. The size of a quorum never follows the
number of reachable voters. Two VMs on one host do not provide two host failure domains.

For **every VM-backed function claiming redundancy or HA**, require one member per physical
host throughout creation, movement, restart and repair. Platform owns the
[Proxmox protection contract](implementation-binding.md#platform-vm-protection).
Each consumer references a rule from `virtualization.protectedGroups` and supplies the
complete set of VMs for that function. Bind a parameterized population to its existing
collection and count. Keep independent functions in separate rules. A quorum check and
an initial placement alone cannot establish continued separation.

Keep the provider design independent of any particular consumer. Show generic guest
behavior, protected groups and host constraints in the provider overview. Place named
guests, initial assignments and service-specific checks in the consumer's design.
Use [multiple independent pairs](implementation-binding.md#verify-multiple-protected-pairs)
to verify how groups share capacity. Treat a balanced example as a test case and check
the actual placement again after moves, host loss and repair.

Record [a restoration plan](../operations/06-resilience/recovery/README.md#plan-for-every-failure)
for every failure, including when a standby took over. The SLA supplies the timing.

## Semantics and traceability

| Native construct | Meaning in this baseline |
| --- | --- |
| Concern and `frame` | Problem/need/objective context, not a contractual test verdict |
| Use case subject and actor | Goal relative to Homelab and external maintainer role |
| Action definition | Bounded responsibility, not automatically a running service |
| Allocation | Function-to-logical and logical-to-product design mapping |
| Connection and typed ports | Selected communication boundary, not a firewall permission or protocol specification |
| Dependency | Its stated association/use meaning; no inferred data flow or execution ordering |
| Requirement with required constraint | Sourced obligation, including explicitly informal criteria; acceptance/evidence status stays explicit |
| Verification objective `verify` | Intended requirement assessment, not an observed pass |
| View and viewpoint | Selected subject and stakeholder question, separate from graphical layout |

Write enum literal usages with the explicit standard keyword, for example `enum tier0;`.
It preserves their native meaning and makes their names visible to the pinned SkyView reader.

Informal required constraints are deliberate: runtime acceptance needs real procedures and inputs,
not a tautological Boolean expression. Do not add a satisfaction assertion before the design claim
is justified. Adding one later still does not establish verification. Product allocation and external
implementation bindings remain distinct from native composition or physical hosting.

A guest composes its virtual devices and running operating system. The operating system hosts
service processes. An approved VM template is a provisioning input, and the cloned guest retains
its own operating-system instance. Use a full clone for each template-derived VM. Trace the
image import, source disk and independent guest boot disk separately. A published successor
changes the source for new guests. Existing guests require their own authorized changes.
The [Platform requirement](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
and [verification case](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml)
apply to each selected guest. A NIC attaches to a separately owned network. A virtual disk
uses external storage backing through a datastore. Model the service access point and the service
that publishes or owns it separately when there is a failover decision. Select one proven physical
owner only when the configuration supplies it.

### Shared template and guest definitions

Use [PlatformGuestTemplates.sysml](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
for the managed Linux profile. `ref item` declares a non-owning usage. A colon gives its
type and `=` binds it to a particular value. An import makes a name available. None of
these choices depends on file placement.

```sysml
ref item 'Approved Linux clone source' : ManagedLinuxTemplate =
    PlatformGuestTemplates::'Approved managed Linux template';
```

Define image contents and common defaults on `ManagedLinuxTemplate`. The approved item
selects that profile. A catalog entry resolves the revision for each deployment. The
package in the image supplies each guest's own agent. Put common guest services on
`ManagedLinuxGuestOperatingSystem` and the channel on `ManagedLinuxGuest`. Specialize or
type a workload with that guest, then refine only its own devices and services. Keep the
generic OS suitable for guests with different management choices.

## Kubernetes API scope and runtime

Start a service review at its logical purpose and follow the selected workload realization to the
cluster that hosts it. In a cluster-facing view, group the resources that the Kubernetes API scopes
to a namespace under that namespace. Keep namespaces at the same level. Keep cluster-scoped resources
such as Nodes, StorageClasses and CRDs at the cluster level. An operator can run in one namespace
and reconcile a namespaced custom resource in another. See the [namespace rules](https://kubernetes.io/docs/concepts/overview/working-with-objects/namespaces/).

Show the named workload controller and its declared Pod template when those answer the view's question.
Show Kubernetes ownership as its own relationship. The Deployment controller manages ReplicaSets,
which own Pods. StatefulSets and Jobs own their Pods. Show a Service's selector or explicit backend separately
from those ownership links. Use the same logical service identity across the service and cluster views.
See [owners and dependents](https://kubernetes.io/docs/concepts/overview/working-with-objects/owners-dependents/)
and [Service routing](https://kubernetes.io/docs/concepts/services-networking/service/).

The runtime view follows the declared control-plane and worker roles through the selected Kubernetes
nodes, Talos VMs and Proxmox physical placements. Pod scheduling is a separate relationship.
Use the selected control-plane scheduling setting when a compact profile has zero dedicated workers.
Keep voter, worker, workload replica and desired completion counts separate. Show one representative
template for identical replicas. Expand individual observed Pods or nodes when identity, scheduling,
storage or failure behavior matters. See [Kubernetes nodes](https://kubernetes.io/docs/concepts/architecture/nodes/).

Bind each selected realization to its actual IaC owner and cluster context. Check Terraform's planned
nodes and effective Talos role settings separately from rendered Kubernetes objects. For the workload
scope under review, check the exact API group, kind and resource identity together with its namespace
or cluster scope. Compare meaningful replica settings, selectors, named ports and dependency references
with the effective render. A live readback separately checks ownership UIDs, ready endpoints, actual
Pod placement and backing when the acceptance case needs them.

Trace network dependencies from their actual consumer. Show site DNS and an ingress frontend when
clients enter the cluster. Inside the cluster, trace the service name to the selected Service and its
backend. A headless Service with a selector exposes Pod addresses through cluster DNS, while a regular
Service provides a virtual service address. Keep DNS and routing distinct from policy admission and
ready endpoints. Model a Kubernetes API dependency for consumers that call it, including bootstrap
agents and controllers. An application API carried by Ingress has its own lifecycle and consumers.
See [Kubernetes Service DNS](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/).

## Views and layout

| Stable view ID | Native view | Primary question |
| --- | --- | --- |
| `system-context` | `HL-VIEW-CONTEXT` | What is inside the system and which roles interact with it? |
| `system-overall` | `HL-VIEW-OVERALL` | How do consumers, tiered services and shared infrastructure fit together under the cloud's management and security responsibilities? |
| `three-host-placement` | `HL-VIEW-PLACEMENT` | Where are the declared KaaS and selected Control stateful members allocated across the three hosts? |
| `configuration-design` | `HL-VIEW-CONFIGURATION` | Which independent parameters and resilience predicates define eligible configurations? |

Saved SkyView selections reference the same native identities. Use native parts for containment.
A VM owns its OS, NIC and disks. The guest OS owns its services. Each network belongs to one
[network zone](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml).
The gateway owns policy zones. Proxmox owns the selected SDN zones and VNets. Both refer
to the network plan. A shared network stays outside the guest. Connect its VNet at the
NIC port and trace tagging to the manually prepared fabric bridge. Keep host management,
quorum and storage transport outside guest SDN. Direct bridge tagging remains an explicit
IaC override. Subnet lookup is independent of the attachment.
Frames can mark tier bands or alternatives and carry no engineering relationship.
Native tier attributes own capability tier membership. Place Tier 2 at the top, Tier 1 in the
middle, Tier 0 at the bottom and hardware below.
DMZ, Services and Control run left to right when shown. Keep clients/publishers left, administrators
below clients, management lower left and independent offline custody right. Prefer consumer/provider
left-to-right except where the vertical tier/supply relationship takes precedence. Lab, Services and
Control name the three KaaS roles.

For System Overall, place the [design basis](methodology.md#cloud-reference-architecture)
above the services, the external context on the left and cross-tier service management,
security and privacy on the right. Show independent custody separately. Put Cloud infrastructure
below the service tiers with Shared platform above Hardware. Retain the Tier 0 authority of
Shared platform. Use references to group existing roles by responsibility, such as software
supply or workload execution. Follow those roles to their requirements and providers through
the native relationships. Keep deployment sequencing in the commissioning views.

Use the default SkyView palette, orthogonal connectors and readable captions. A structural view is
not a complete function/use-case/verification diagram. Current SkyView rendering coverage is documented
in [publication](publication.md); do not fabricate graphical support. Native model detail remains
accessible even when a renderer cannot show that construct. New views need a distinct engineering
question, not a mandatory diagram checklist.
The [connected review map](connected-architecture.md#from-system-overall) gives every Overall card a
route to focused views. Use a single selected card in the overview and choose fewer or different
members for the focus view. The hierarchy of `.sysml` files and the hierarchy of displayed parts
serve different purposes. Keep editable declarations with their engineering owner and use scoped
exposure or bound references when a view crosses owners.
Use element kinds, labels and placement to keep software, virtual resources, tangible equipment
and information distinguishable. The cross-tier operations aggregate
does not acquire one tier merely from its position; its child roles carry native tier attributes.

Keep renderer-specific exposure in typed native view-reference contexts bound to existing occurrences;
do not move tool limitations into generic system definitions or create duplicate operational members.
Preserve the accepted baseline's IDs and view selections while checking the references against their
native owners. Record each verified SkyView limitation once in the owning engineering record and
prepare a copyable handover: pinned tool/build, minimal reproducer, expected/actual behavior, affected
identities, evidence, workaround and remaining verification. Reuse an existing matching handover and
update its evidence; label unverified suspicions separately. A tool finding does not authorize edits
to the SkyView application.

## Decisions and open questions

- Adopt one repository and SysML v2 authority. Review if a genuine independently released model
  library or multi-repository consumer requires another boundary.
- Adopt SYSMOD v5 as a tailored toolbox and preserve native typed links. Review on library upgrades;
  inherited project contexts are scaffolding until explicitly populated, not complete artifacts.
- The initial Identity/intake slice is now joined by recovered intake and tier-recovery obligations,
  behavior and provider roles. Agree concrete probes, retained inputs and failure windows per site;
  model capture does not establish system-wide fulfillment.
- Use retained capability guides, old Git sources and current IaC before asking how the system fits
  together. Reconcile sourced intent, observed implementation and newer accepted decisions; ask only
  about actual conflicts or missing choices. Preserve that provenance in the owning native model.
- Do not infer scanning, promoted artifact storage, service replication, HA, physical equipment
  inventory or firewall enforcement from legacy drawings. Qualify each claim against its source
  and scope; commissioned acceptance needs its own evidence.
- Preserve implementation-owned diagrams while their procedures still use them; migrate one scope
  at a time to the generated-view publication contract. No mass rewrite of operational manuals.

See [sources](sources.md) for standard editions and [methodology](methodology.md) for tailoring limits.
