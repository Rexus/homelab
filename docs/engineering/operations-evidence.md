# Check private operations evidence

Use the [offline checker](../../scripts/skyview/check_operations.py) to reconcile one
approved attempt with its observations. Choose one question per attempt.

| Kind | Question | Verification case |
| --- | --- | --- |
| `logging` | Did the selected producer obtain the approved identity, and do received and restored records match the same run? | [HL-VC-TRUST-LOGGING](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml) |
| `handoff` | Do the issuer's early journal and application audit records cover first use through the first protected journal event? | [HL-VC-PL-HANDOFF](../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml) |
| [`producer`](#producer-interruption-and-recovery) | Did the selected origin reach the right stream after interruption, and did collection and protection return on time? | [HL-VC-PL-PRODUCER](../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml) |
| [`correlation`](#trust-and-identity-event-correlation) | Can each independently selected decision be matched to one authenticated original on its expected stream? | [HL-VC-TRUST-EVENTS](../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml) and [HL-VC-ID-EVENTS](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) |
| `independent` | Did an independent route reach the operator when source progress or detector liveness stopped? | [HL-VC-OPS-INDEPENDENT-RESPONSE](../../architecture/model/cloud-service-management/operations/OperationsVisibilityVerificationCases.sysml) |
| `workload` | Can the owner query and replay one signal within the permitted scope and, if selected, verify notification? | [HL-VC-OPS-WORKLOAD-VISIBILITY](../../architecture/model/cloud-service-management/operations/OperationsVisibilityVerificationCases.sysml) |

The checker reads local files. It sends no events, makes no provider changes and
authorizes no outage. Use records from a separately authorized exercise. Keep the
plan, observations, raw evidence and decisions in protected storage outside Git.
Exclude keys, credentials and secret values from these inputs.

## Run from the upstream checkout

Set `private` to the protected directory containing one subdirectory per attempt.
The examples use the kind as the directory name. Use distinct directories for retries
so the original findings survive. Supply UTF-8 JSON objects for the plan, observation
and workflow. Supply the logging exports as UTF-8 JSON Lines, except for the
original native appender lines in the Trust comparison.

```bash
python3 scripts/skyview/check_operations.py \
  --plan "$private/logging/plan.json" --observation "$private/logging/observed.json" \
  --workflow "$private/logging/workflow.json" --markers "$private/logging/expected.jsonl" \
  --received "$private/logging/received.jsonl" --restored "$private/logging/restored.jsonl"

python3 scripts/skyview/check_operations.py \
  --plan "$private/handoff/plan.json" --observation "$private/handoff/observed.json" \
  --workflow "$private/handoff/workflow.json" --markers "$private/handoff/expected.jsonl" \
  --received "$private/handoff/received.jsonl" --restored "$private/handoff/restored.jsonl" \
  --event "$private/handoff/event.json" --journal "$private/handoff/journal.json" \
  --audit "$private/handoff/audit.json"

python3 scripts/skyview/check_operations.py \
  --plan "$private/producer/plan.json" --observation "$private/producer/observed.json" \
  --workflow "$private/producer/workflow.json" --markers "$private/producer/expected.jsonl" \
  --received "$private/producer/received.jsonl" --restored "$private/producer/restored.jsonl" \
  --catalogue "$private/producer/source-catalogue.json" --event "$private/producer/original.json" \
  --protection "$private/producer/protection.json"

python3 scripts/skyview/check_operations.py \
  --plan "$private/correlation/plan.json" --observation "$private/correlation/observed.json" \
  --workflow "$private/correlation/workflow.json" --markers "$private/correlation/expected.jsonl" \
  --received "$private/correlation/received.jsonl" --restored "$private/correlation/restored.jsonl" \
  --catalogue "$private/correlation/source-catalogue.json" --events "$private/correlation/events.txt" \
  --originals "$private/correlation/originals.jsonl"

python3 scripts/skyview/check_operations.py \
  --plan "$private/independent/plan.json" --observation "$private/independent/observed.json"

python3 scripts/skyview/check_operations.py \
  --plan "$private/workload/plan.json" --observation "$private/workload/observed.json"
```

## Bind each observation to its plan

| File | Required fields |
| --- | --- |
| Plan | `kind`, unique `attempt`, accountable `owner`, `source`, `approved: true`, `startedAt` and positive integer `maxAgeSeconds`. |
| Observation | Matching `source`, `planSHA256` of the exact approved file, `observedAt` and `evidenceSHA256` identifying the retained supporting evidence. |

Use timestamps with an explicit UTC offset or `Z`. The observation must fall between
the start and the current time, within the approved maximum age at check time.
Use lowercase 64-digit hexadecimal SHA-256 values. Hash files before any reformatting.
The checker validates the form of `evidenceSHA256`. The reviewer must compare it to
the privately retained evidence and verify capture, authorization and custody.

## Logging

Start with [first issuer evidence](../deployment/stage-02-trust/README.md#first-issuer-evidence)
and [check one producer](../deployment/stage-03-logging/README.md#check-one-producer).
For example, select the `ca-1-os` journal and `log-1` receiver. Keep application audit
streams separate. Use the infrastructure issuer path for this comparison.

| Input | Additional fields and checks |
| --- | --- |
| Plan | `receiver`, `requester`, `generation`, `requestSHA256`, `prior`, `auditRequired`, `markerRun` and `markersSHA256` of the original generated manifest. |
| Workflow | Retain the original issuer record with `workflow_id` and `request_sha256`. Match the request to the plan. |
| Observation | `workflowSHA256` of that file, matching `generation`, `state: "SUCCESS"` and `review` with `workflowId`, a distinct `approver`, `approved: true` and `authorityVerified: true`. |
| Producer and receiver | Match `issuedLeafSHA256`, `installedLeafSHA256` and `observedLeafSHA256` using the same certificate encoding. Match `authenticatedStream` to the planned source and `receiver` to its planned identity. |
| Observed findings | Require `durableIssuerState`, `earlyEvidenceRetained`, `installationPermitted`, `peerAndScopeVerified`, `originalRetained` and `isolatedRestore` all true. Supply `receivedSHA256` and `restoredSHA256` for the two exports. |

For initial issuance use `prior: null`. A retry resumes the recorded workflow.
For renewal, supply the preceding `prior.generation` and `prior.workflowId`.
Both must differ from the new values. Verify the prior history separately.

Use the [logging evidence format](../reference/logging-evidence.md#input-format)
and [restore drill](../operations/06-resilience/logging-drill.md). Keep the generated
manifest, receiver export and isolated restore export in three distinct files.
Extract only the original marker messages, without archive envelopes. Match the
manifest's `run_id` to `markerRun`. Both exports must contain every expected ID
and its exact content. Identical duplicates are counted. Missing, changed or
unexpected records withhold the result. Witness the exports independently because
a copied manifest could reproduce the same bytes.

**A workflow ID identifies a request.** For the approved operation, record the
issuer owner's actual Boolean `auditRequired` classification. The checker withholds
unknown classifications and all audit-required operations. Only an explicitly
classified `false` is eligible here. Never infer this value from commissioning order.
A marker match, local original or asynchronous checkpoint cannot establish the
[independent durable receipt](../reference/logging-pipeline.md#commit-and-failure-boundaries)
required for an applicable Control write. Reconcile a pending write against its
original operation and terminal event before reporting success.

## Issuer handoff

Use `kind: "handoff"` with all [logging inputs and checks](#logging). The marker
drill tests a generated batch. Use separate evidence to identify when the receiver
first retained an authenticated journal event. The marker's creation time says
nothing about its arrival. Keep the early records until the retention owner has
separately approved release.

1. In the approved plan, bind `issuer`, `source`, `auditStream` and `receiver` to
   distinct identities. For example, use `ca-1`, `ca-1-os`, `ca-1-audit` and `log-1`.
   Check the [actual file inputs](../deployment/stage-03-logging/procedures/sources.md).
   The starter leaves the audit file list empty until the owner selects the actual
   OpenXPKI audit appender. Compare that input with the retained records.
   Attest `openxpki-audit` only for coverage of that application source. An OS audit
   log alone leaves coverage open. Record `firstUseAt` from independent issuer history
   and `firstEventId` from the identified source event. Include first use in the
   exercise window.
2. Locate that event in the receiver's retained original. Record the following
   non-secret metadata in separate UTF-8 JSON files. Use the same stream names and
   issuer as the plan. Retain the supporting records and attestations privately.

| File | Required fields |
| --- | --- |
| `--event` | `attempt`, `issuer`, receiver-assigned journal `source`, `receiver`, `eventId` matching `firstEventId`, and the receiver's `receivedAt` timestamp. |
| `--journal` | `attempt`, `issuer`, journal `source`, `origin` set to `os-journal`, `coveredFrom`, `coveredThrough`, `attested`, `readable`, `gapFree` and `holdPreserved`. |
| `--audit` | Same fields as the journal record, with `source` equal to the planned `auditStream` and `origin` set to `openxpki-audit`. |

3. Check each range independently against the accessible originals or verified
   retained copies, including any restart or rotation. Require coverage from at
   least `firstUseAt` through `receivedAt`, inclusive. Set the four range flags
   true only after confirming the attestation, readability, absence of gaps and
   preservation of held records. A late start, an early end, lost records or a
   range extending beyond `observedAt` withholds the comparison.
4. In the observation, repeat `issuer`, `auditStream`, `firstUseAt` and
   `firstEventId`. Set `firstProtectedAt` to the observed receipt time and supply
   `eventSHA256`, `journalSHA256` and `auditSHA256` over the exact three files.
   Confirm `clocksVerified` and `firstRetained` only after independently checking
   clock agreement and that this was the first retained event in scope.
   The accepted order is `startedAt ≤ firstUseAt ≤ firstProtectedAt ≤ observedAt`.

A match reports `earlyRanges` and `firstProtectedEvent` as `matched` alongside the
marker counts. It checks the metadata, file digests and attestations. It cannot
inspect the underlying journal or prove application forwarding, historical replay
or an independent Control receipt. Unknown and audit-required classifications
remain blocked. On any gap preserve the source, record the affected interval,
recover available records under the approved procedure and repeat the comparison.
`sourceRelease` stays `unassessed`. The [retention decision](../../architecture/model/cloud-service-management/operations/ProtectedLoggingRequirements.sysml)
also needs an accepted protection boundary, verified copies and explicit authority.

For administrator registration retirement, follow the [independent receipt contract](audit-receipts.md).
The event checker continues to refuse an audit-required classification. Only the
owning broker can reconcile committed state and the original receipt.

## Producer interruption and recovery

Use `kind: "producer"` for **one enrolled stream per attempt**. Include the
[logging inputs](#logging) for the approved identity and marker drill. Use a separate
original from the actual source to check replay. For the reference design, collect
one result for each of the following inputs on `ca-1` with receiver `log-1`.

| Source | Origin | Effective stream and evidence |
| --- | --- | --- |
| `ca-1-os` | `os-journal` | Security journal, with a record from the native journal. |
| `ca-1-audit` | `openxpki-audit` | Security file input, with an issuer event from the approved appender in the installed `log.conf`. |

Preserve issued names. If a separate stream already carries OS audit, select the
issuer's own stream for the second check. A successful TLS probe leaves file
capture open. Repeat for other approved producers with their own inputs.

1. In the plan select the inventory `producer`, receiver-observed IPv4 `address`,
   integer `tier`, `origin` and effective `stream` object from the
   [selected producer inputs](../deployment/stage-03-logging/procedures/sources.md).
   Match `stream.name` to `source`. Use `kind: security` and `input: journal` for
   `os-journal`. For file origins use `input: files`, the approved `kind`,
   absolute `files` list and a top-level `originFile` identifying the actual input.
   Repeat `producer`, `origin`, `stream` and any `originFile` in the observation
   based on installed configuration. Verify file identity independently.
2. Record the approved [restoration plan](../operations/06-resilience/recovery/README.md#plan-for-every-failure)
   as `restorationPlan` using the [shared plan fields](protected-capacity.md#select-the-service-and-restoration-plan).
   Set `affectedService` to the stream name. Bind the planned `startEventIdentity`
   to this exercise. In the observation include the matching
   [incident and two milestones](protected-capacity.md#assess-the-incident) and use
   the same `observedAt` for the incident and observation. Retain any prior miss.
3. Use three distinct private files and record their exact digests in the
   observation as `catalogueSHA256`, `eventSHA256` and `protectionSHA256`.

| File | Comparison |
| --- | --- |
| `--catalogue` | Use the receiver's schema 1 `source-catalogue.json`. Check one TLS entry for the selected name, kind, tier, observed address and exact `CN=<source>`. Exclude legacy UDP and ambiguous names. |
| `--event` | Export a single original [receiver row](../../tier-0/ansible/roles/syslog_ng/templates/receiver.conf.j2) with the selected TLS source, peer and tier. Compare its `message` to the end of `raw` and to `originMessageSHA256` in the observation, calculated over the exact UTF-8 message at the source. |
| `--protection` | Record `attempt`, `source`, `startEventIdentity`, `observedAt` for this probe, `catalogueSHA256`, `eventSHA256` and `restoredSHA256`. Confirm `replayReconciled`, `gapFree`, `duplicatesAccounted` and `protectionRechecked` against the approved recovery scope, queue state and independent restore evidence. |

4. Confirm `clocksVerified` and `originVerified` only after checking the source and
   timestamps independently. Record `resumedAt` when transport returned. Require
   `incident.startedAt ≤ reported_at < resumedAt ≤ received_at`. For this service probe
   use the first qualifying replayed original, its `received_at` as `service.verifiedAt`
   and `eventSHA256` as `service.evidenceRef`. Use the separate protection readback's
   time and digest for `protection.verifiedAt` and `protection.evidenceRef`.
5. In the observation confirm `wrongPeerDenied`, `wrongOriginDenied`,
   `substitutionDenied`, `queuePreserved` and `sourceRetained` with the actual refusal,
   queue and retention findings. Missing evidence or a missed deadline withholds the
   result. Preserve the affected interval even after healthy delivery resumes.

`replayedOriginal` and `producerTiming` report the scoped comparison. Review the
[complete selection](../../architecture/model/cloud-service-management/operations/ProtectedLoggingRequirements.sysml)
under `HL-PL-STREAM-SET` separately. Match one result per required stream to the
same reviewed producer configuration and receiver catalogue. Duplicate, missing
or substituted results leave the producer open. The checker
relies on witnessed source identity, refusal and protection findings. It cannot
independently verify appender ownership, queue contents or archive durability.
Keep `sourceRelease` unassessed and evaluate any required Control receipt separately.

## Trust and Identity event correlation

Use `kind: "correlation"` for one enrolled producer and one stream. Start with
the owner's independently retained decisions. A sample chosen from the receiver
alone can hide missing events. Keep a private record of the selected exercise,
system revisions and owner evidence so the reviewer can reconstruct this scope.

1. Reuse the [logging checks](#logging), including the workflow for **producer
   enrollment**, and the [stream and catalogue inputs](#producer-interruption-and-recovery).
   Supply the same `producer`, `tier`, `address`, `origin`, `stream` and applicable
   `originFile` in the plan. Match the installed inputs in the observation.
   The interruption and protection readbacks belong to a separate `producer` check.
2. Record the approved `eventKinds` as distinct `owner.operation` strings, for
   example `ssh-issuer.complete`. Before comparing with the receiver, bind the
   expected decisions to this plan as a nonempty `expectedEvents` list. Include
   every selected kind. Preserve refusals and pending results alongside successes.

| Field in each expected event | Source |
| --- | --- |
| `eventId` | Unique opaque identifier, 64 lowercase hexadecimal characters. Keep its link to the private owner evidence outside the log payload. |
| `owner`, `operation`, `decision` | The emitting role and its specific outcome. An authorized action can still fail during execution. |
| `at` | Event time in whole UTC epoch seconds. |
| `messageSHA256` | Digest of the exact source message in UTF-8, excluding the line separator. Preserve whitespace and field order. |

3. Use distinct files for the exact source messages (`--events`, one per line)
   and the matching retained receiver rows (`--originals`, one JSON object per
   line). Keep both in protected storage. Include `catalogueSHA256`, `eventsSHA256`
   and `originalsSHA256` in the observation. Follow the relevant owner path below.

   - **Trust** uses `openxpki-audit` from the actual application file on `ca-1`.
     Witness the mapping from each native line to the workflow history and its
     disposition. Assign an opaque event ID for each distinct outcome. Have a
     second reviewer supply the matching event fields in the observation's
     `issuerReview` list. Use `owner: openxpki` and operations `issue`, `renew`
     or `revoke`. Their completed decisions are `issued`, `renewed` and `revoked`
     respectively. Retain `pending`, `refused` or `failed` when applicable.
     The checker compares this witnessed mapping and the exact message bytes.
     The reviewer must interpret the installed appender format and establish
     the actual workflow outcome. Withhold an ambiguous or multiline mapping.
   - **Identity** uses `os-journal` on the actual emitting host. Verify the journal's
     trusted service and process metadata and the associated owner record.
     Export each `homelab-identity` entry's exact `MESSAGE` without prefixes.
     The [identity event helper](../../shared/ansible/roles/identity_event/files/identity_event.py)
     defines the allowed outcomes and minimal payload. Its event ID identifies one
     emitted record. Verify any relationship to a user, grant or session privately.
     For SSH withdrawal, `withdrawn` includes the already-inactive case. Require the
     issuer's prior device state and retirement record to claim a new retirement.
     Native PAM, Keycloak sign-in and SSH listener records require separate review.
4. Confirm `originVerified`, `decisionsVerified`, `clocksVerified` and `sanitized`
   only after checking the actual sources, outcomes, clocks and privacy boundary.
   Reject exposed secrets or private identity fields. Keep the affected record
   under restricted custody and leave its comparison open. Editing the message
   would invalidate the comparison.

The checker matches each event once, in any order, against the TLS scope, exact
`message` and corresponding end of `raw`. It requires
`startedAt ≤ at ≤ reported_at ≤ received_at ≤ observedAt`. Both the event and
observation must be within `maxAgeSeconds` of the check. Missing, stale, changed,
duplicate or unexpected records withhold the result. Inspect `matchedEvents` and
`issuerInterpretation` in the findings. Check every required path separately.
A match covers the reviewed events only. Independent Control receipts, credential
enforcement, actual execution, service recovery and site acceptance remain open.

## Independent response

Follow the [independent monitor procedure](../deployment/stage-06-secrets/procedures/independent-monitoring.md).
Use separate attempts for loss of source progress and loss of detector liveness.
Include the [response fields](#response-fields) in both.

- Set `detector` distinct from `source`. Plan `fault` as `source` or `detector` and
  supply positive integer `sourceWindowSeconds` and `detectorWindowSeconds`.
- Match the observation's `detector` to the plan and its `notice` to the planned fault.
  Record `detectorLastAt` and `sourceLastAt` between start and detection. The source
  time may be unavailable when the detector itself is overdue. A window expires only
  after its full duration.
  An overdue detector takes precedence even if the source is also late.
  Missing liveness alone cannot identify the failed component.
- Confirm `tierOneUnavailable`, `ssoUnavailable`, `independentRoute`, `clocksVerified`
  and `workingTargetCheck`. Record `progressResumedAt` after detection and no later
  than recovery. Preserve evidence of renewed progress and the actual target check.

## Workload visibility

Use the [observability deployment](../deployment/stage-08-observability/README.md)
and [operating guide](../operations/06-resilience/observability.md). Select one
`signal` and authorized `scope` in the plan. Match both in the observation and
confirm `scopedQuery`, `crossScopeDenied` and `replayVerified`. Retain the permitted
query, refusal and replay evidence. Set the plan's Boolean `notify` explicitly.
When true include the response fields below. False leaves notification unassessed.

## Response fields

The plan identifies one `incident`, named `recipient` and positive integer
`deadlineSeconds`. Repeat both identities in the observation and preserve
`priorMiss`. A prior miss prevents a match even after recovery. Record times in
this order within the exercise window.

`detectedAt` → `deliveredAt` → `acknowledgedAt` → `recoveredAt`

Recovery must meet the deadline measured from detection. This check covers the
selected response interval only. Keep the original incident start and service
restoration obligations with the responsible owner.

## Interpret the result

Exit zero returns `status: "matched"`, the kind, plan and observation digests and
scope-specific findings. On a nonzero exit retain the failure and resolve missing,
stale or conflicting evidence with the owner. Never replace a failed attempt with
an earlier pass. The [offline tests](../../tests/test_operations_evidence.py) exercise
these comparisons on synthetic inputs.

`controlWriteAcceptance` and `siteAcceptance` remain `unassessed` even on a match.
Have the operator and owner record separate decisions under `HL-VAL-TRUST-LOGGING`
and `HL-VAL-OPS-VISIBILITY` as applicable. Preserve the observed limits, unresolved
risks, tested revisions and reasons for each decision.
