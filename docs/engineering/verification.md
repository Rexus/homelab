# Verification and validation strategy

Model validity, design credibility, implementation verification and fitness for use are separate
claims. This foundation supplies design intent and a verification plan; it does not certify a site.

## Contents

- [Gates](#gates)
- [Current requirement coverage](#current-requirement-coverage)
- [Configuration screening](#configuration-screening)
- [Scenario coverage](#scenario-coverage)
  - [Trust authorization and custody](#trust-authorization-and-custody)
- [Evidence and baselines](#evidence-and-baselines)
- [Next validation increment](#next-validation-increment)

## Gates

1. **Native model:** lint all authored sources and imported SYSMOD with the pinned pilot/parser and
   official libraries. Report unsupported constructs, unresolved references, typing and native errors.
   Keep third-party library warnings distinct. Tolerant inspection is not validation.
2. **Semantic review:** examine definitions/usages, ownership, interface payloads, endpoint direction,
   allocations, requirement subject and verification objective. A parsed model can still be wrong.
3. **Publication:** regenerate with the pinned SkyView renderer and compare the selected identities,
   typed relationships, source/layout hashes and output bytes. Inspect actual rendered placement and
   reader routes. Test an unresolved selection in an isolated copy; the exporter must reject it.
4. **Implementation:** for an implementation change, follow applicable native intent into actual IaC,
   policy, consumers and operating paths. Run checks that exercise the relevant acceptance criteria.
   A source inspection cannot establish a successful login during loss of a service.
5. **Site verification:** separately authorize disruptive experiments; record inputs, environment,
   procedure, newest verdict and observations. No unrecorded or unexecuted case receives a pass.
6. **Validation:** the owner evaluates whether intended maintenance and recovery scenarios solve
   the original need. Native concern framing and traceability alone cannot establish fitness for use.

## Current requirement coverage

The native requirement constraints, subjects, `verify` objectives and case setup/action/acceptance
own the obligations and their planned assessment. The links below locate those owners; this guide
does not restate requirement text or maintain a separate trace inventory.

| Native scope | Requirement source | Assessment source | Current evidence |
| --- | --- | --- | --- |
| Operating independence | [System specification](../../architecture/models/HomelabSystemSpecification.sysml) | [Homelab cases](../../architecture/models/resilience/HomelabVerificationCases.sysml), including `HL-VC-TIER0-INDEPENDENCE` | Not executed; site Identity probes and loss window unresolved |
| Lower-tier operation, `HL-REQ-TIER-INDEPENDENCE` | [Rebuild scenario](../../architecture/models/HomelabSystemSpecification.sysml) | [HL-VC-TIER-INDEPENDENCE](../../architecture/models/resilience/HomelabVerificationCases.sysml) | Planned. Check use, startup and administration for Tier 0 without 1 and 2, and Tier 1 without 2. Agree service probes and observation windows first. |
| Commercial use, `HL-REQ-SOLUTION-RIGHTS` | [Selection criterion](../../architecture/models/HomelabSystemSpecification.sysml) | [HL-VC-SOLUTION-RIGHTS](../../architecture/models/resilience/HomelabVerificationCases.sysml) | Open. Review the required features, edition, dependencies, use limits and terms for each selected version. Recheck on substitution or growth. |
| Tier recovery | [Recovery requirements](../../architecture/models/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-TIER0-RECOVERY` and `HL-VC-TIER1-RECOVERY` | Not executed; commissioned subjects, independent inputs and accepted recovery procedures remain unqualified |
| Control write durability, `HL-REQ-CONTROL-WRITES` | [Recovery requirements](../../architecture/models/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-WRITES` | Not executed; complete dataset/success-boundary coverage, durable flushes and safe promotion/fencing remain unqualified |
| Independent receipt for audit-required Control writes, `HL-REQ-CONTROL-AUDIT-RECEIPT` | [Recovery requirements](../../architecture/models/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-AUDIT-RECEIPT` | Planned; observe the durable state, corresponding independent logging receipt and subsequent client success across host loss, retries and recovery |
| KaaS host loss, `HL-REQ-KAAS-HOST-LOSS` | [Recovery requirements](../../architecture/models/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-KAAS-HOST-LOSS` | Not executed; placement, endpoints, surviving capacity and numeric timing acceptance remain open |
| Control/Lab independence, `HL-REQ-CONTROL-LAB-INDEPENDENCE` | [Recovery requirements](../../architecture/models/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-LAB-LOSS` | Not executed; commissioned Control probes and independent startup/recovery inputs remain unqualified |
| Avoid repeated downloads, `HL-REQ-INTAKE-REUSE` | [Intake requirements](../../architecture/models/software-intake/SoftwareIntakeRequirements.sysml) | [HL-VC-INTAKE-HIT](../../architecture/models/software-intake/SoftwareIntakeVerificationCases.sysml) | [Isolated Squid check](../../tests/test_tier_cache_policy.py) passed for eligible HTTP variants on one member. Site savings remain unmeasured. |
| Other intake guardrails | [Intake requirements](../../architecture/models/software-intake/SoftwareIntakeRequirements.sysml) | [Intake cases](../../architecture/models/software-intake/SoftwareIntakeVerificationCases.sysml) | Site egress, custody, consumer verification and successful TLS routes need separate evidence. |

Site assessments remain **not executed**. Model capture, source inspection and a native
verification objective do not establish fulfillment. No migration adds a satisfaction assertion.

Older software-intake assessments belong to the retired model and their original revisions. They
are historical evidence, not fresh passes for these new identities or for live operation. Preserve
them with provenance outside the new active model path; do not relabel or aggregate them as current.

## Configuration screening

`HL-VC-CONFIGURATION` in the [recovery cases](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml)
assesses the [reusable configuration predicates](../../architecture/models/platform/PlatformConfiguration.sysml).
Its native baseline-coverage dependency identifies
[ThreeHostBaseline](../../architecture/models/configurations/ThreeHostBaseline.sysml). This is an
analytical configuration assessment with its own subject, not a requirement `verify` claim or a
runtime host-loss/write-durability result.

Use the actual native predicates with recorded input vectors: the illustrative twenty-host case
keeps three voters and a selected three-host storage subset, while two-host cases are ineligible
for the stated one-host-loss guards. These inputs are analytical examples, not additional accepted
deployments. Selected baseline worker/OSD counts remain unknown; illustrative positive OSD values
cannot fill those gaps. Canonical ascending storage-host indices and aligned OSD/copy vectors are
part of the input contract; unsorted input is noncanonical, not proof of unsafe physical topology.

Historically, all 20 maintained predicate examples passed in two fresh-process runs (18 plus two added count
variations), each with zero native diagnostics. This is not a single 20-case execution. The retained
`.tmp/skyview/configuration-checks/verified-18-plus-2-union.json` checks every observed input/outcome
against the current case file and records both runs, input hashes, driver identity and policy source
SHA256 `8e1fe69db41878e13697e2f33283dcdea424cab59c3492a1aebe6be8764933bb`.
The additional cases exercise five voters over three hosts and five replicas over twenty storage
hosts. Preserve evaluator, model and input revisions, expected/observed results and failed attempts.
Native parsing, binding inspection and predicate evaluation are separate checks; none qualifies
capacity, real CRUSH placement, media flushes, fencing or service recovery.

The [configuration checker](../../scripts/skyview/check_configurations.py) now has two distinct modes.
`selected` loads the complete native project and invokes its actual predicates on selected feature
paths; a read-only official-AST adapter inspects collection membership and allocations. It compares
the declared KaaS/monitor vectors with their resolved physical-host slots and checks the named
three-host stateful placements. The physical-host tuple is ordered; a vector alone cannot prove
actual placement. Publication invokes this selected gate and refuses failed/unavailable assessment
before writing exports. It records the bounded result in the generated manifest.

Worker/OSD inputs still unselected are reported explicitly. A passing specified-input/placement
screen is partial qualification, not acceptance of those unknown fields, capacity, real Ceph copies,
arbitrary configured deployments or runtime resilience. Materially different parameter configurations
are analytical unless their actual populations and assignments have also been assessed.

Run the maintained checker in Linux. Reuse `SKYVIEW_BIN` and `SKYVIEW_SYSML_HOME` from the
[publication setup](publication.md#publish-and-check), and select the exact pinned native adapter:

```sh
export SKYVIEW_NATIVE_ADAPTER=/path/to/pinned/SkyViewValidator.java
python3 scripts/skyview/check_configurations.py --mode selected
python3 scripts/skyview/check_configurations.py --mode examples
```

[configuration-cases.json](../../scripts/skyview/configuration-cases.json) supplies 20 separate argument/expected
outcome vectors; the owning SysML supplies every formula. The checker verifies the launcher,
standards and adapter pins, uses a fresh official evaluator process per case, and writes
`.tmp/skyview/configuration-checks/<run>/report.json` with input/model/tool hashes and actual results.
It rejects unavailable, non-Boolean or unexpected evaluation; a passing report does not validate
the complete project or fill the baseline's unknown worker/OSD inputs.

Selected reports are retained under ignored `.tmp/skyview/selected-configuration/`, with the newest
attempt at `.tmp/skyview/selected-configuration.json`. The owned Java adapter reads the official AST
and delegates predicate evaluation to the exact pinned native adapter; it contains no copied policy
formula or alternate SysML parser. Preserve meaningful negative controls: invalid selected values,
vectors that disagree with actual allocations and refusal by the publication entry point. The
[readiness review](readiness-review.md) records current results and their scope.

The factored policy's 20 literal examples passed again in one fresh run, each with zero native
diagnostics and unchanged policy input. Evidence:
`.tmp/skyview/configuration-checks/20261205T211029.157816Z/report.json`, policy SHA256
`2bb7856f6c4f68f6017b29ea370f541af539e40d310ef4adf2023b65ec189dc6`.
This current regression result remains separate from the selected-baseline assessment.

## Scenario coverage

The [published service access case](../../architecture/models/service-access/HomelabServiceAccess.sysml)
covers scoped entry, identity validation and service-local authorization, including refusal. The
[artifact supply case](../../architecture/models/software-delivery/HomelabArtifactSupply.sysml)
covers scoped publication/pull and retrieval of the same approved artifact identity. Both are
planned assessments. They select neither a commissioned listener nor a live registry result.

The [migration cases](legacy-migration.md#migration-coverage-review) add planned observations for
network admission, tenant isolation, exact release outcomes, certificate enrollment, scoped secret
access and loss of the monitor itself. The architecture links each case to its implementation
owners. Site configuration, credential and fault observations remain open.

The [Control write coverage](../../architecture/models/resilience/HomelabControlWriteCoverage.sysml)
maps reference owners and successful-write observations into `HL-VC-CONTROL-WRITES`. Its directory,
issuer, infrastructure state and logging entries expose the cases the PostgreSQL/Vault proposal
cannot cover by itself. [Reference state backing](../../architecture/generated/resilience/HomelabControlStateBacking.svg)
locates the Talos, FreeIPA and OpenXPKI runtime and storage scopes named by the case. Site inventory, storage
and failover evidence remain open. The existing
bounded-loss logging profile is explicit and cannot establish the zero acknowledged-loss target.
The [logging contract](../../architecture/models/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml)
defines a separate durable receipt for the committed terminal outcome. The planned audit case
correlates it with the original operation and checks recovery of a committed outcome still waiting
for a receipt. The current logging pipeline has no qualified end-to-end receipt.

The [change scenarios](../../architecture/models/change-management/HomelabChangeUseCases.sysml) connect
capacity/create/resize, Tier 0 baseline publication, consumer node maintenance and target release
to the same [native guarded functions](../../architecture/models/change-management/HomelabChangeFunctionalArchitecture.sysml).
The [change assessments](../../architecture/models/change-management/HomelabChangeVerification.sysml)
target exact-operation authority, state custody, protected baseline and independent change-state
recovery. They are planned; no delegated interface or privileged enforcement is qualified here.

The [trust/evidence assessments](../../architecture/models/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml)
cover public-object freshness/retrieval, protected originals versus approved copies, independently
readable checkpoints, compatible recovery sets and role-specific runtime separation. Their typed
subjects and contract dependencies do not manufacture a requirement `verify` target or a passing
result. The bounded-loss logging profile remains an implementation gap against the broader accepted
Control durability obligation; no partial service/checkpoint result closes whole-platform coverage.

The system [foundation scenario](../../architecture/models/HomelabSystemSpecification.sysml)
and [assessment](../../architecture/models/resilience/HomelabVerificationCases.sysml),
`HL-UC-FOUNDATION` and `HL-VC-FOUNDATION`, capture initial/recovery bootstrap and its connected/offline
variants. This is planned scenario coverage with independent provider/input and handoff choices still
open. It adds neither a new requirement nor an executed commissioning or recovery result.

The same system specification owns `HL-UC-HOST-LOSS`; its native links identify the host-loss and
write-durability obligations above. The
[platform allocations](../../architecture/models/platform/PlatformProductArchitecture.sysml)
and [Control persistence proposal](../../architecture/models/control-services/ControlServicesProductArchitecture.sysml)
identify the design under assessment, not its results. The accepted timing direction permits a few
minutes of interruption, with no agreed numeric deadline; report measured times without inventing
a timing pass. PostgreSQL/Vault checks alone cannot close coverage of all commissioned Control data.

[Intake scenarios](../../architecture/models/software-intake/SoftwareIntakeUseCases.sysml) reference
the bounded HTTP/CONNECT activities in the [functional model](../../architecture/models/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
They describe intended branches and expected observations, not executed action performances or a simulation result.

`HL-VC-INTAKE-HIT` verifies `HL-REQ-INTAKE-REUSE`. On 2026-12-13, the source and generated
policies passed the [offline proxy tests](../../tests/test_tier_cache_policy.py) with Squid 6.10
and ansible-core 2.16.14. Two clients requested two representations keyed by `Vary: X-Architecture`.
Each eligible representation reached the origin once. Disabling storage in an isolated negative
control caused an extra fetch and the check failed as expected. This covers one member, fresh
shareable HTTP responses and a controlled origin. Opaque tunnels and site throughput are outside
the measured scope.

The native cases `HL-VC-INTAKE-MISS`, `HL-VC-INTAKE-FAILURE` and
`HL-VC-INTAKE-CONNECT` deliberately assess scenario behavior without a requirement `verify` target.
Their native dependency links identify the scenarios covered. Do not add a false guardrail trace to
make those cases appear to verify a different obligation. Successful reuse or CONNECT relay does
not establish the separate denial/authenticity cases; denied-CONNECT fixtures do not prove a successful tunnel.

The management-computer clone use case and Homelab owner walkthrough also remain validation intent.
A dependency recording scenario coverage is not validation evidence. Preserve these distinctions when
adding executable bindings or reporting coverage.

### Control audit receipt predicate

The [synthetic SysML probe](../../tests/fixtures/ControlAuditReceiptProbe.sysml) calls
`HL-CONTROL-AUDIT-SUCCESS-GATE`. It accepts a matching receipt and checks refusal when the
receipt, authority or durable service state is missing, or when the operation, terminal event,
terminal content, producer or receiver scope differs. The existing pinned publication check
records the result and fixture digest in the generated manifest.

`HL-VC-CONTROL-AUDIT-RECEIPT` still owns the planned observations of the service's durable
commit, independent receiver authentication, durable receipt issuance, lost replies and
client-visible acknowledgment during host loss and recovery.

### Trust authorization and custody

For `HL-VC-BOOT-INTEGRITY`, follow the [native boot and recovery model](../../architecture/models/platform/PlatformBootIntegrity.sysml).
It binds the selected chain and enrolled UEFI trust to a particular machine, relates the optional
volume and TPM to that same machine, and distinguishes original recovery from replacement. The
[synthetic SysML fixture](../../tests/fixtures/BootProtectionProbe.sysml) exercises the startup and
unlock findings plus refusal of mismatched machine/TPM identities, missing enrollment, unenforced
signatures, and recovery without independent access. These cases are run by the publication gate.
Actual acceptance still requires the installed-disk cold boot, observed firmware enforcement and
selected volume behavior, and an isolated restore of the original compatible recovery set.

For `HL-VC-INFRASTRUCTURE-TRUST-CHAIN`, use the
[infrastructure trust-chain model](../../architecture/models/trust/HomelabInfrastructureTrustChain.sysml)
to compare the accepted public ceremony output with independently qualified issuer and trust-anchor
fingerprints and the exact installed leaf observed by the relying party. The publication check runs
the [synthetic SysML fixture](../../tests/fixtures/InfrastructureTrustChainProbe.sysml) through the
pinned native evaluator and records its scope in the manifest. The fixture accepts matching public
observations and rejects a different root, sibling issuer, wrong published issuer, empty identities,
a failed peer check or an unverified publication. It exercises the predicate over synthetic evidence.
The native verification case still calls for a controlled TLS demonstration with an independent trust
store, appropriate evidence freshness, the actual installed leaf and authorization/refusal checks.

The native cases own the assessment intent. Record the selected endpoint or issuer, trust identity,
procedure and exact outcome when exercising these cases. Fixture results cover only their declared inputs.

| Scope | Native case | Planned acceptance evidence |
| --- | --- | --- |
| Restricted PKCS#11 access | [`HL-VC-HSM-REMOTE-ACCESS`](../../architecture/models/trust/HomelabHsmAccess.sysml) | Qualify the declared endpoint, host pin, token and original key. Observe rejection of a wrong identity or key, and the client's response to an uncertain operation after disconnect. For the selected consumer, measure end-to-end latency and successful rate at the declared load, with session establishment and reuse recorded separately. When alternates are required, observe safe reconnect and surviving capacity under the selected failure. The [vendor figures](../08-reference/yubihsm-performance.md) provide planning context. |
| Optional signing API | [`HL-VC-USB-SIGNING-API`](../../architecture/models/trust/HomelabUsbHsm.sysml) | For the selected API, observe authorized signing, denial without signature, and audit correlation to the exact caller, key and operation. Qualify state recovery separately from device key custody. |
| Offline subordinate ceremony | [`HL-VC-OFFLINE-CA-CEREMONY`](../../architecture/models/trust/HomelabOfflineCertificateAuthority.sysml) | Exercise the selected issuer's CSR and approved root, swap issuer/request or returned chain, and observe refusal before installation. Verify the public handoff and independent trust and custody. |
| Service TLS identity | [`HL-VC-TLS-SERVICE-PEER`](../../architecture/models/service-access/HomelabRuntimeTrust.sysml) | Correlate the issued leaf, active endpoint and peer finding with the same access request and session. Observe refusal for stale or mismatched evidence and for untrusted peers. Verify that pending/refused enrollment supplies no candidate active leaf. |

The [implementation bindings](implementation-binding.md#initial-bindings) locate configuration,
operating checks and candidate fixtures. Site acceptance for these cases is planned.

### Optional Vault Transit startup

The [Transit startup probe](../../tests/fixtures/VaultTransitStartupProbe.sysml) exercises
synthetic independence, verified provider identity, scoped credentials, provider readiness,
and completion of the same accepted operation. It is separate from the
[planned Transit qualification case](../../architecture/models/control-services/VaultTransitUnsealRealization.sysml),
which requires actual provider, original-key recovery and restart evidence for the proposed option.

### VMID allocation format and observed reservation

The [VMID format probe](../../tests/fixtures/VmidAllocationFormatProbe.sysml) screens synthetic
guest and template number combinations. The [allocation model](../../architecture/models/change-management/HomelabVmidAllocationReference.sysml)
keeps format separate from booked cluster-wide uniqueness and retained identity. Apply the
site review and approved cutover case when an existing ID is affected.

### Proxmox guest recovery and cluster maintenance

The [Proxmox HA boundary](../../architecture/models/resilience/ProxmoxHaBehavior.sysml)
separates positive fencing, failed-start retry budgets, target eligibility and observed
protection during maintenance. Publication evaluates the
[synthetic probe](../../tests/fixtures/ProxmoxHaBoundaryProbe.sysml) and records its result in
the manifest. The operational case `HL-VC-PROXMOX-HA-BOUNDARY` remains planned. Record
the writer, durable state and client acknowledgment separately for any Control recovery claim.

## Evidence and baselines

Keep reports under ignored `.tmp/` during local work. A reviewed release may retain selected evidence
under `artifacts/` with model/input hashes, tool revision, check identity, environment, scope and verdict.
The generated view manifest fingerprints design publication, not runtime verification.
The earlier refactored 23-file snapshot passed native validation with zero project/library findings;
its publication and stale-output checks passed. Four existing manual integration/navigation tests and
243 relative targets/anchors passed against a byte-copied current Linux source tree, with no
source changes during that run. See ignored `.tmp/skyview/linux-manual-checks.json` for inputs
and actual output. The Windows-filesystem attempt was canceled after excessive file-access delay;
it is not counted as a pass. These checks do not execute any operational resilience case.

Statuses are planned, not executed, passed for stated scope, failed, blocked, skipped, stale or
uncovered. The newest attempt owns the current verdict. An interrupted or skipped check cannot fall
back to an older pass. A changed material model/configuration/tool input invalidates affected evidence.
Store sensitive site observations privately; publish only reviewed non-secret summaries.

## Next validation increment

Review candidate fixture coverage against the exact native case subjects and acceptance variants,
then add an executable binding and retain its fresh result. Existing test names or historical passes
cannot substitute for that review.

For site work, agree the Identity boundary, probes and loss window for the operating case. Qualify
commissioned recovery subjects, independent inputs and procedures before exercising recovery cases.
Bind each selected case to an authorized procedure and record normal, failure and restoration observations.
For host-loss work, qualify the three-host placement and surviving pair, reconcile the product
model's implementation gaps, and bind the native fault matrix to an independent acknowledgment
observer. Agree timing criteria before assigning a timing verdict. Lab-isolation assessment keeps
shared providers available and requires its own observations.
Have the owner walk context -> overall -> capability -> implementation and assess whether the connected
model explains the task. Extend coverage from the resulting evidence.
