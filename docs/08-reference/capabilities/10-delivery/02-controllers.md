# Release orchestration and reconciliation

Delivery must answer two questions: which release may advance, and how the running system stays
aligned with that accepted choice. Separate these responsibilities and their authority.

<a id="authority-and-ownership"></a>

<a id="reference-release-orchestration-and-reconciliation"></a>

| Scope | Named elements |
| --- | --- |
| Tier 2 | Application runtimes |
| Tier 1 | Managed · services<br>Release · orchestration<br>Reconciliation<br>Accepted state · Platform / apps |
| Tier 0 | Control services<br>Control · reconciliation<br>Independent · accepted state |

| From | Relationship | To |
| --- | --- | --- |
| Reconciliation | Apply state → | Managed · services |
| Reconciliation | Read state → | Accepted state · Platform / apps |
| Release · orchestration | Promote app → | Accepted state · Platform / apps |
| Control · reconciliation | Apply state → | Control services |
| Control · reconciliation | Read state → | Independent · accepted state |
| Tier 1 | Optional approved integration ⇢ | Tier 2 |

Release orchestration advances application intent. Reconciliation reads that intent and
controls its authorized resources. Platform and application state have separate write permissions;
Tier 0 retains independent reconciliation and recovery. The table uses product-neutral roles.

## Contents

- [Responsibilities](#responsibilities)
- [Dependency ordering](#dependency-ordering)
- [Failure and recovery](#failure-and-recovery)
- [Selection criteria](#selection-criteria)
- [Realization](#realization)

## Responsibilities

| Capability | Responsibility | Authority boundary |
| --- | --- | --- |
| Release orchestration | Coordinate a release request, policy/evidence checks, required approval, promotion and outcome verification | Submit only the accepted application change; no infrastructure or platform administration |
| Desired-state reconciliation | Observe accepted state, compare it with runtime state, apply scoped changes and correct drift continuously | One active owner per resource; separate platform and application identities |
| Dependency ordering | Hold a component until declared prerequisites and lifecycle checks are ready | Operates within the reconciliation scope; readiness does not authorize a release |
| Change authorization | Bind an authenticated decision to the exact artifact, configuration, destination and proposed change | The credential holder rejects unapproved or changed operations, including direct API calls |
| Infrastructure lifecycle and bootstrap | Provision hosts/clusters and establish the minimum reconciliation runtime | Independent protected execution and recovery authority |

These are responsibilities, not a requirement for five services. A product may implement several
roles if their permissions and guarantees remain enforceable. The selected design uses accepted
state as the handoff: the release workflow publishes intent, and the reconciler owns runtime writes.
The [release sequence](README.md#application-delivery) shows that handoff;
[approval controls](04-approval-controls.md) define which changes may cross it.

## Dependency ordering

Continuous reconciliation includes dependency coordination: controllers must exist before their
custom resources, storage before databases, and restored compatible data before application writers.
File order alone establishes none of those conditions.

<a id="reference-dependency-ordering"></a>

1. **Reconciliation → Accepted state** — Read selected revision<br>Dependencies / checks
1. **Reconciliation → Data service** — Apply accepted data-service configuration
1. **Data service ⇢ Reconciliation** — Not ready<br>Restore incomplete
1. **Note for Reconciliation and Application** — Dependent application remains held
1. **Reconciliation → Data service** — Reobserve readiness<br>and restore evidence
1. **Data service ⇢ Reconciliation** — Accepted generation<br>Data checks passed
1. **Reconciliation → Application** — Apply accepted consumer configuration
1. **Application ⇢ Reconciliation** — Observed revision / health
1. **Repeat — While accepted state remains active**
   1. **Reconciliation → Application** — Compare desired / observed state<br>Correct drift

Dependency gates delay consumers until their prerequisites satisfy the declared checks.
The loop maintains accepted state; it does not choose a new release or substitute for native data recovery.

This is **desired-state reconciliation with dependency ordering**. Release orchestration coordinates
the wider release workflow, which may include human decisions, tests and promotion between targets.
Neither function's successful status alone proves end-to-end service availability.

## Failure and recovery

- A rejected or changed proposal must not advance accepted state. An unavailable approval service
  cannot grant access to the publication or target credentials.
- An unavailable source or release portal must not authorize destruction of running workloads.
  Reconciliation reports a blocked condition and retains the last accepted intent.
- Maintenance pauses the actual reconciliation graph, drains in-flight work and controls application
  writers. It preserves unrelated scopes and intentional pauses before controlled resumption.
- Recovery uses independently retained state, artifacts, keys and native data backups. Restore
  prerequisites before consumers, fence stale executions, verify data, then resume accepted state.

Tier 1 delivery holds no Tier 0 runtime credentials or infrastructure state authority.
[Infrastructure execution](../04-hosting/02-provisioning.md) and
[recovery](../11-operations/04-backup-recovery.md) retain their own protected paths.

<a id="choices"></a>

## Selection criteria

Select products against the responsibilities above: scoped identities, authenticated approval,
immutable artifact/configuration identity, exact revision reporting, dependency/health gates,
controlled pause/resume, drift correction and independent recovery. Record administrative bypasses
and edition/version limits. A product name or pipeline diagram proves none of those controls.

For another deployment model, a pipeline can own runtime writes directly. That changes the ownership
contract: another reconciler must not compete for the same objects. A local controller in another
tier is likewise an explicit scope selection, not an inherited permission grant.

## Realization

[D-041](../../../07-decisions/README.md#d-041) records the selected product composition.
The [Tier 1 implementation](../../tier-1-delivery.md) maps each product to these roles;
its [approval profile](../../spinnaker-approval.md) records exact native behavior and enforcement.
Follow [Stage 7](../../../03-deployment/stage-07-delivery/README.md) to deploy it and
[delivery operations](../../../05-operations/05-delivery.md) to maintain it.
