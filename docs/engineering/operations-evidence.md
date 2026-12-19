# Check private operations evidence

Use the [offline checker](../../scripts/skyview/check_operations.py) to reconcile one
approved attempt with its observations. Choose one question per attempt.

| Kind | Question | Verification case |
| --- | --- | --- |
| `logging` | Did the selected producer obtain the approved identity, and do received and restored records match the same run? | [HL-VC-TRUST-LOGGING](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml) |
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
and workflow. Supply the logging exports as UTF-8 JSON Lines.

```bash
python3 scripts/skyview/check_operations.py \
  --plan "$private/logging/plan.json" --observation "$private/logging/observed.json" \
  --workflow "$private/logging/workflow.json" --markers "$private/logging/expected.jsonl" \
  --received "$private/logging/received.jsonl" --restored "$private/logging/restored.jsonl"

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
