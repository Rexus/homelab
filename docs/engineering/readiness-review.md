# Architecture foundation readiness review

**The 2026-12-10 decision covers the earlier design baseline. The December 15 revision is under review.**

The baseline captures the operating contracts recovered from the old architecture, retained guides
and IaC. The owner selected `feat/private-cloud-instance-model` as the merge destination. Runtime
qualification remains open.

## Contents

- [Scope and provenance](#scope-and-provenance)
- [Recovered design contracts](#recovered-design-contracts)
- [Current verification gates](#current-verification-gates)
- [Historical configuration probe](#historical-configuration-probe)
- [Remaining boundaries and debt](#remaining-boundaries-and-debt)
- [Whole-system review and adoption](#whole-system-review-and-adoption)

## Scope and provenance

- Source branch `codex/fresh-mbse-foundation` was created at
  `f69366a60e9c97d07e34c0b159f9cf1ca28b3915`. On 2026-12-10 the selected destination
  `origin/feat/private-cloud-instance-model` still matched that base.
- Source evidence: the 15 native predecessors and `docs/01-architecture/` at `f69366a`, the
  preserved dirty snapshot in [migration](legacy-migration.md), and retained
  [capability references](../reference/capabilities/README.md). Old alternatives, counts,
  satisfaction assertions and dated passes were not automatically accepted.
- The initial 23-file review snapshot passed native static validation with zero project/library
  findings. Its review fingerprint was
  `2fb1d0ad7b9b3c29ca4f46988fdbbaad3fdc15fdfb3e983cc9aff5072f4f554a`;
  raw evidence remains under `.tmp/readiness-evidence/20261205T201421.932379Z/`.
  This is historical evidence for that snapshot. The current source count is in the publication manifest.
- Existing answers came from the provisioning/state, cluster, delivery/approval, trust and recovery
  guides. New owner decisions include exact three-host commitment, acknowledged-write-loss target,
  interruption direction and capacity/security authority. Those agreements remain intact.

## Recovered design contracts

The earlier audit's missing-contract findings have been addressed in the native draft below.
The links locate the actual semantics; this review does not duplicate their obligation text.

| Prior gap | Current native owner | Closure and remaining limit |
| --- | --- | --- |
| Operating purpose was only an engineering-project objective | [HomelabConcept](../../architecture/model/HomelabConcept.sysml) | Separate operating purpose, needs and objectives connect to existing operating/recovery guardrails. The project's engineering objective remains separate; no performance targets or new stakeholder population are invented. |
| Authorized change and state custody lacked connected workflows | [Change scenarios](../../architecture/model/cloud-service-management/change-management/HomelabChangeUseCases.sysml), [functions](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml), [system guardrails](../../architecture/model/HomelabSystemSpecification.sysml) | Capacity, platform-baseline publication, consumer maintenance and release now have typed proposals/decisions, admission/refusal, accepted-state and recovery handoffs. Existing authority/security boundaries and original state ownership remain controlling; no new controller is selected. |
| Runtime/provider relationships were mostly prose | [Capability architecture](../../architecture/model/HomelabCapabilityArchitecture.sysml), [runtime contracts](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml) | Only IdP, Inventory and Secrets are allocated to Control KaaS. Directory/issuer have dedicated VM execution references; logging/health remain outside the observed cluster. These are intended runtime boundaries, not guest counts or independent physical failure domains. |
| Signed public objects lacked a distinct publication contract | [Trust/evidence contracts](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [typed custody handoff](../../architecture/model/HomelabLogicalArchitecture.sysml) | Existing Trust now separates publication from signing and preserves public-object identity/freshness/retrieval responsibilities. The manual offline handoff carries public signed objects, not keys or a new online route. |
| Protected evidence and compatible recovery were role placeholders | [Trust/evidence contracts](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml), [existing capability usages](../../architecture/model/HomelabCapabilityArchitecture.sysml) | Authenticated submissions, originals/copies, checkpoint interpretation, custody and compatible dataset recovery sets are typed contracts. The asynchronous NAS profile remains an explicit implementation gap against the broader acknowledged-Control-write target. |

[HomelabChangeVerification](../../architecture/model/cloud-service-management/change-management/HomelabChangeVerification.sysml)
adds four **planned, unexecuted** assessments: `HL-VC-CHANGE-AUTHORITY`, `HL-VC-CHANGE-STATE`,
`HL-VC-CHANGE-MAINTENANCE` and `HL-VC-CHANGE-RECOVERY`. Native `verify` targets and scenario coverage
remain distinct; bounded change-state recovery does not claim whole-tier or data-durability coverage.

[HomelabTrustAndEvidenceVerification](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml)
adds five **planned, unexecuted** contract assessments: `HL-VC-TRUST-PUBLICATION`,
`HL-VC-PROTECTED-EVIDENCE`, `HL-VC-EVIDENCE-CHECKPOINT`, `HL-VC-COMPATIBLE-RECOVERY` and
`HL-VC-TIER0-RUNTIME-SEPARATION`. Their objectives/subjects identify the assessed contracts without
manufacturing requirements or importing old passes.

The integrated semantic review found no additional material conflict between change admission,
one-writer state custody, runtime allocations, manual public-object transfer and evidence/recovery
acceptance. Runtime enforcement requires the planned assessments.

## Current verification gates

The reader guides retain their reference diagrams alongside the published SkyView views. A SkyView
caption links the rendering SysML file and names the saved view. The figure register identifies
the native model or view and records the remaining visual coverage. A published view requires a
separate comparison with its reader figure before substitution.

The pull-request workflow checks visible figure retention and runs the pinned native publication
freshness check. Site recovery and commissioning retain their separate verification gates.

### Current native and figure verification

On 2026-12-16 the pinned native parser accepted all 100 sources with zero project or
library findings for `281ebbf4736c95d6374952a8130a8d6f6fab056f4c8c68777e21870d2d01af04`.
[Platform VM protection](implementation-binding.md#platform-vm-protection) is mandatory
for redundancy and HA claims. Native inspection found one Platform collection and
consumer references for Linux and Talos guests. The [Platform checks](../../tests/test_proxmox_separation.py)
exercise synthetic evidence. The Terraform examples and empty default HA maps alone
leave effective protection unconfirmed.
The [cache placement](../deployment/stage-01-software-intake/README.md#cache-host-separation)
resolves the selected members to physical slots A and B through their Proxmox runtimes.
The [native checks](../../tests/test_selected_configuration_assessment.py) compare that
selection with a shared host, a missing binding and a consumer-owned copy. The
[offline checks](../../tests/test_cache_readback.py) use synthetic placements and HA
readings. Obtain independent site evidence for enrollment, accessible storage, effective
separation, service survival and restored protection. The
[manifest](../../architecture/generated/manifest.json) records the generated views.

### Previous cache network and shared template checks

On 2026-12-15 the pinned native parser accepted all 100 sources with zero project or
library findings for `e61fbc49fb7cc2d744c8cad9a421fe7076350d61b9e4af80337a0177eff969df`.
The [Stage 1 cache](../deployment/stage-01-software-intake/README.md#cache-guest-realization)
references Platform's External edge. That network owns the shared VIP and the selected
member address assignments. Each OS binds its assignment to the corresponding NIC port.
The [site checks](software-intake-readback.md) for effective DNS, attachment, address
ownership and failover remain open. That revision used a tagged bridge.
The [current design](implementation-binding.md#software-intake-guest-networks) uses prepared
VNets. Earlier results do not qualify the new attachments.
[Foundation and Platform](../../architecture/README.md#foundation-and-platform) now use
the Software Intake file structure. The selected configuration passed its native assessment.
The [stakeholder cases](verification.md#stakeholder-validation) are plans. They leave independent
recovery, delegated guest use and maintenance on a constrained link open for owner assessment.
The [publication manifest](../../architecture/generated/manifest.json) identifies the rendered baseline.

### Previous managed template checks

On 2026-12-15 the pinned native parser accepted 91 sources with zero project or
library findings for `d90dff9e63a68e97b0ee9296c7b0c63ea84982feaee59e2749525e6fd78262fe`.
The selected evaluator resolved both intake references to `HL-PLATFORM-MANAGED-LINUX`.
The cache and publication OS each inherit the same agent declaration. Each guest owns
its own running instance. Both profiles now inherit the full-clone setting from Platform,
leaving nine directly declared features shared by the two cache usages.

The [mutation tests](../../tests/test_selected_configuration_assessment.py) rejected a
different template of the same type, a copied agent, a linked clone and a member-local
feature. Review the [profile and consumers](implementation-binding.md#reusable-vm-templates)
against each tier's effective plan. Site approval, running agents, disk independence,
drift and time to readiness require [separate evidence](verification.md#reusable-vm-templates).
The tested development builds rendered whole-VM clone dependencies but missed inherited
device endpoints ([SkyView #157](https://github.com/Rexus/SkyView/issues/157)).
Check the source and guest disk identities in the native bindings.

### Previous cache full-clone checks

The pinned native parser accepted 90 files with zero project or library findings for
`619bdaaf7bf0e6c25685dbba4811b5914c598053b0437e1289e43ac4d58185f6` on 2026-12-15.
The selected evaluator found the same ten declared features on both `VirtualCacheGuest`
usages, including the OS, cache I/O, boot disk and full-clone setting. The two
[solution and deployment views](../deployment/stage-01-software-intake/README.md#cache-full-clone-deployment)
use distinct member paths. [Guest detail](../deployment/stage-01-software-intake/README.md#cache-guest-realization)
draws local connections once. The v0.14.0 and v0.16.0 renderers showed both members' OS
and disk but rejected their inherited I/O connection when selected under a member.

The [five cache Terraform tests](../../tests/test_tier_cache_compute.py) passed offline
with Terraform 1.14.8 and mocked Proxmox 0.106.0 and external 2.4.2 providers. Both
guests requested full copies of fixture 9101. Removing 9101 from the catalog, selecting
9102 and adding `cache-3` left `cache-1` and `cache-2` unchanged. Only the new VM
requested a full copy of 9102. Explicit linked requests at group and
member level failed validation. The [platform requirement](verification.md#template-changes-and-cache-guests)
also needs guest-specific evidence of disk independence, restart and service after
source retirement. Enforcement outside the cache root remains open.

### Previous cache population and loss checks

On 2026-12-15 the pinned native parser accepted all 90 sources with zero findings for
`d87d4e8a5203f8a2328484d82c1ee0c118468080c1cde8f9ad3a0b04ab5dc9e2`.
The selected assessment resolved both cache keys and IDs, the member count binding,
the VM redundancy target and the three-host HA minimum. The
[new cases](verification.md#vm-and-host-loss) apply the shared VM-loss contract to the
named cache pair. Every accepted failure requires a
[restoration plan and SLA](../operations/06-resilience/recovery/README.md#plan-for-every-failure).
Site plans, deadlines, measured return times and other service implementations remain open.

| Selection or check | Expected and observed result | Limit |
| --- | --- | --- |
| Native population and timing | All 24 synthetic cases passed. The evaluator resolved one, two and three members. Zero members and a redundant singleton failed eligibility. Three hosts met the HA floor, two did not. Missing plans, missing SLA, unverified milestones and late results failed. | No site targets selected. A two-host remainder does not prove another loss is tolerable. |
| Terraform and Ansible | The reviewed singleton, reference pair and three-member inputs passed the native eligibility and network checks. The default and expanded examples kept the same resolved guest settings with shared defaults. The role generated no peers for one VM and every other peer for two and three. | Generated inputs and isolated checks only. Native keepalived, real VM loss and service restoration remain untested. |
| Binding and readback | 17 guest binding and 15 offline plan and observation tests passed. A changed membership, target or observation must be checked against the reviewed selection. | Simulated plans and observations. Physical placement, provider data and actual VIP transfer remain open. |
| Broader repository checks | VM contract checks encountered 17 roots against a fixed expectation of 16. The VMID check missed the existing `ceremony_sessions` collection. | Both are pre-existing cross-root test gaps. The full generation suite was not completed. |

### Previous intake continuity check

The intake continuity revision follows `5474f3f`. The pinned parser accepted all 90 sources
with zero findings at `446b523d7750686dbe94d8a30a52dc98a6093195b1865f1629c45b9406713043`.
The selected three-host configuration passed. The [intake case review](verification.md#software-intake-during-isolation)
separates the native checks, isolated implementations and open site trials. No service loss was
induced at a site. See [the readback procedure](software-intake-readback.md) for private plan
and inventory evidence.

The publisher produced 135 views. The guide check covered 182 captions, all 174 historical
placements and all 13 System Overall paths. Nine native fixtures passed 114 synthetic cases.
The 16 new cases cover transitive tier requirements, missing dependency evidence and the
identity and independent usability of retained software. Scope these results to the tested
predicates and the recorded fingerprint.

| What changed | Observed in the offline checks | Still needs site evidence |
| --- | --- | --- |
| Intake guest networks | The runner, cache pair and publication worker agreed with their six native guest and provider key comparisons. Selecting a different, internally consistent network failed. Generated Terraform resolver outputs and Ansible addresses agreed for four guests. | A real provider plan, any effective overlays, installed VM identities, routes and independent network enforcement. |
| Cache plan and observation | A synthetic plan and observation joined both guest MACs to provider records, with one VIP owner. Thirteen tests exercised tagged and lookup-based attachment, invalid input and readback. | Placement, time-correlated observations, client reachability and takeover. |
| Source loss and TLS | Squid 6.10 refused uncached and expired content when the peer refused TCP. Two CONNECT requests reached the loopback origin separately. The client rejected an unknown certificate and an incorrect hostname. | Deployed routes, client package-manager policy, actual publisher validation and bandwidth. |
| Tier 1 publication | The original retained-version check accepted a mismatched source or quarantined verdict. The revised assertion rejects both. Isolated Ansible and signed-file fixtures tested refusal, an unchanged prior selection, independent verification of a pinned copy and reconciliation after a discovery write reported failure. | Native scanning, repository-specific validation, service-account separation, a commissioned reader and complete restoration. |

### Previous 134-view baseline

On 2026-12-15 the pinned native validator checked 90 files with zero project or library findings.
The source fingerprint is `16801a1f2fad9606fbc29e7e246e2cc2bd8ae50d963039120903d34e164b3f24`.
The [engineering plan](methodology.md#engineering-plan) defines the decisions still required.

The selected three-host configuration passed. Eight synthetic assessments passed 98 cases.
The separate parameter suite passed 20 examples covering quorum, replica placement and disk
counts. The publisher produced 134 SkyView SVGs. The guide check covered 181 captions, 174
historical placements and all 13 System Overall paths. The link check resolved 2,094 local
references across 32 changed Markdown files.

| Question | Observed scope | Remaining boundary |
| --- | --- | --- |
| Can a reader follow the saved views? | The imported review ZIP opened at System Overall. Double-clicking Software Intake opened the logical view with the listener, proxy, cache, source and client paths. Returning to System Overall also worked. Neither view reported a projection warning or error. | This checks one round trip in the imported snapshot. The checkout and the imported project can change independently. |
| Do the selected database counts reach the role? | The Keycloak and NetBox role defaults and rendered CloudNativePG resources each matched their three selected instances. The check rejected an override of five. | Helm processing, admission, live membership and failover remain open. |
| Are the parents genuine parts? | The native ownership test accepted four network zones with 17 networks, three aligned SDN zones with ten VNets then modeled as optional, four gateway policy roles and both cache guests. Moving a selected VNet or NIC to the wrong parent failed. Changing Squid to a reference passed language validation but failed the ownership check. | The check covers these owners and selected views. Network permission, site membership and activation need separate evidence. |
| Does the runner use its intended network? | The [runner test](implementation-binding.md#check-the-runners-management-nic) passed with the starter's key, subnet and inventory. In a negative control the address and Terraform key agreed with a different network. The native evaluator rejected the key through both the runner reference and the provider. | The plan, effective site inventory, actual route and gateway policy remain open. |
| Can two clients reuse an update? | [Squid source and generated tests](verification.md#current-requirement-coverage) observed one origin request per eligible representation. | No site bandwidth, TLS tunnel, scanner or outage result follows. |
| Can a reviewer find the parts? | In the local unofficial v0.16.0 workbench, the Homelab logical scope led to Software Intake and the solution folder. The cache OS showed Squid, keepalived and the guest agent. The plan showed the three Edge networks and the Services SDN zone showed its four VNets. | The server folder exposed the default model diagram. The Git panel could not read the checkout. The workbench flagged [optional-value and null comparisons](https://github.com/Rexus/SkyView/issues/158) that passed native validation. The review ZIP included the saved layouts. |

### Previous 132-view baseline

The pinned official SkyView v0.14.0 publisher validated 90 native sources with zero project or library
findings and generated 132 SVGs. The separate publication freshness check passed. The Kubernetes
workload views show declared namespace scopes, controller ownership and endpoint dependencies,
with links to selected runtime placement. The Secrets view connects scoped retrieval, independent audit
and authorized recovery. The CloudNativePG role render matched both selected instance counts.
The five-instance override was rejected. Helm and site readback remain separate evidence. The PostgreSQL
containment view exposes the two named databases and their existing instance collections.
The Tier 1 promotion view shows the scoped client Job and separate write authority.
Eight native CNPG probes on the preceding 127-view baseline passed for class selection and claim-readback agreement.
Actual backing, endpoint readiness and Pod placement require site qualification. The selected
three-host configuration passed. Eight synthetic assessments exercised 98 cases across trust,
boot protection, storage, HA, Control audit receipts, Vault Transit startup, VMID format, and
software issuer public identity. Site qualification and the planned loss and recovery trials
remain open. The preceding 125-view candidate passed an additional 11 synthetic affinity, fenced restart
readback and complete-host-loss recovery predicate checks. Eight private API gateway
predicate cases also passed. Live gateway failure and authorized access still need site evidence.

The complete-host-loss view follows the manual recovery milestones and reuses the established
custody, replacement foundation, service and writer roles. The initial directory placement reuses the same guests and host runtimes as the post-fence case.
The model also restores function and
message-level traces, selected release and certificate gates, and backed verification criteria
from the retained guidance. The guide gate checked captions for all selected views, all 174 original figure
placements and all 13 System Overall navigation paths. Documentation links resolved.
The review package preserves all 127 previously accepted layouts. The private API backing view
traces the example gateway VMs, network and VIP recovery to separate physical hosts. Native updates
carry the approved-writer and evidence paths, optional trust scopes, the offline maintenance gate
and the Lab and Services starter member mappings. Site acceptance remains open. The
[publication manifest](../../architecture/generated/manifest.json) records the source inputs,
tool provenance, layouts and synthetic assessment scope.

### Bootstrap, build and enrollment verification

The pinned SkyView v0.13.0 publisher validated 68 native sources with zero project or library
findings and generated 81 SVGs. The selected three-host configuration and the synthetic
trust-chain, boot protection, Ceph backing and 26-case Proxmox HA assessments passed.
The guide gate checked 129 captions, retained all 174 original figure placements and followed
all 13 System Overall review paths. The documentation link check passed. The review bundle
preserves the 78 earlier saved layouts. The [manifest](../../architecture/generated/manifest.json)
records the native and rendering inputs and the assessment scope.

The bootstrap realization distinguishes the guest-owned `scsi0` copied from its approved
template from the separately attached `scsi1` used by the selected data-mount path. The current
publication also adds the focused runner and protected logging certificate enrollment views.
Site commissioning, durable acknowledgement and recovery under a real lost host still need
their planned operational evidence.

### Earlier guide restoration gate

The guide restoration retains 174 visible figure placements. The pinned SkyView v0.13.0 publisher
validated 53 native files with zero project or library findings and generated 41 SVGs. Five focused
views accompany their existing guide figures for visual review. The previous 36 views retain their
saved coordinates and selections. The [manifest](../../architecture/generated/manifest.json) records
the exact rendering inputs. The [figure register](legacy-migration.md#current-figure-disposition)
identifies retained originals where native exports could not preserve sequence or chart meaning.

### Previous figure migration gate

The initial November 27 inventory reconciled 176 source artifacts, including 131 inline Mermaid
figures, and added 19 focused native views. The [figure register](legacy-migration.md#november-27-figure-coverage)
records related views and where the reader still needs the original figure. Deployment labels and
boundaries describe selected reference designs and are traced to their native sources and IaC.

The pinned pilot validated 50 native sources with zero project or library findings. The selected
three-host check passed all nine predicates and bounded placement checks. The manifest covers 36
default-colour SVGs and records the model fingerprint
`afdaa3b20b2abd563e84dd6b846ea0cf9fd39f2a41c48a3a9e7e527a5a902579`.
WSL Git timed out during bundle packaging. The publisher resumed from fresh native and configuration
results after comparing source and tool hashes, using a Windows Git capture of the same bundle inputs.
The [publication manifest](../../architecture/generated/manifest.json) records the verified snapshot.
Site enforcement, receipt durability, commissioning and recovery still require operational evidence.

### Previous figure adoption gate

The diagram adoption pass validated all 41 native sources with zero project or library findings.
The selected three-host configuration screen passed. The pinned publisher produced all 17 SVGs
with fingerprint `196e151a399279dc6bb4c325ab2914e890aff10ebbf8e6e242edfa2ad6c148af`.
The native and configuration checks completed on the exact current sources. Rendering and ZIP
packaging resumed separately after AlmaLinux interruptions, using the matching source and tool
hashes. See the [view catalog](publication.md#ownership-and-stable-links) and
[historical figure disposition](legacy-migration.md#current-figure-disposition).

### Previous trust review gate

On 2026-12-10, the pinned v0.9.0 publication gate validated all 41 native
sources with zero project or library findings. Selected three-host screening passed and the gate
generated all 10 SVGs. The model fingerprint is `65dd194041da4006046184dc28f900018290439ecbb521f4cbdb21282652bbb2`.
The [publication manifest](../../architecture/generated/manifest.json) records the source, layout,
tool and output identities. The [reproduction gate](publication.md#publish-and-check) uses the
same pinned inputs. The local `.tmp/skyview/` reports retain the native and selected-configuration
attempts. Four isolated OpenBao/HSM source and policy tests passed on AlmaLinux.

The [trust cases](verification.md#trust-authorization-and-custody) identify the planned site checks for
TLS access, the offline CA handoff, PKCS#11 remoting and optional signing. Hosted publication CI remains
open. Site enforcement, commissioning and recovery still require their own evidence.

### Earlier publication and review snapshots

On 2026-12-06, the full `publish --check` gate passed with the pinned SkyView v0.9.0 executable.
It validated all 36 SysML files with zero project or library findings, passed all nine selected
three-host predicates and the declared placement checks, and reproduced the four default-colour
SVGs, manifest and project ZIP byte for byte. Worker counts and Ceph OSD counts per host remain
unselected. The [manifest](../../architecture/generated/manifest.json) records the source and
tool identities. The local reports are under `.tmp/skyview/portable-migration-check-20261206T181116.283004Z/`.

Earlier migration attempts found two source syntax errors, an adapter checksum mismatch and a
source edit during validation. Those attempts stopped before publication. The corrected publish
reports are retained under `.tmp/skyview/migration-validation-20261206T172548.947191Z/`.
An earlier repeat was interrupted after native validation and configuration assessment. Its
separate replay reproduced the four SVGs and matched all 43 ZIP entries to the current inputs.
The replay report is under `.tmp/skyview/migration-view-replay-20261206T173256.364876Z/`.
The generated reference test and the repository documentation check passed.

The in-place SkyView refresh completed on 2026-12-06. All 36 exported native sources matched the
validated bundle, the project used default colours, and all three saved layout files and the app
build v0.12.0/`b95ce7c` matched their pre-refresh versions. System Overall opened in the existing
project. The live and CLI exports had matching geometry across the four views. Strict byte parity
remained failed for the characterized unused CSS and two Ceph collection labels. A connection
loss interrupted the first write pass after seven source writes. The continuation verified those
bytes before adding the last file and resetting the palette. The final evidence is under
`.tmp/skyview/stock-presentation-completion-20261206T175011.598846Z/`.

SkyView's in-app checker reported a `kernel.jar` checksum mismatch. The projection parser also
reported errors on parenthesized conditionals in two focused sources; a standalone example
reproduced the diagnostic. The pinned external native check passed the full model. The scoped
projection inventory is in the refresh evidence.

The 2026-12-06 [change-model follow-up](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml)
separates the denied outcome from the newly committed revision delivered to the reconciler. It also
routes recovered state to the approved executor for the original scope. The
[planned checks](../../architecture/model/cloud-service-management/change-management/HomelabChangeVerification.sysml) cover revision
preservation, absent publication after denial and blocked resumption for a mismatched writer.

The owner accepted the independent receipt boundary for audit-required Control writes on
2026-12-06. The [requirement and success predicate](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
connect the service's durable terminal outcome to its corresponding independent Tier 0 receipt.
A short wait is acceptable. The [planned case](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
covers interruption, lost replies and reconciliation across host loss. Selecting and qualifying
durable intake, service integration and actual successful-write observations remain open.

The receipt publication recorded its model fingerprint. Complete native validation passed all
31 files in that snapshot with zero project or
library findings. The selected three-host assessment and the regeneration check passed. All
four published SVGs reproduced byte for byte against the preceding publication. Evidence is under
`.tmp/skyview/receipt-validation-20261206T130254.745978Z/`.
The pinned native evaluator exercised the actual audit acknowledgment predicate with one
matching synthetic receipt and eight negative controls for absent or untrusted receipts,
unverified state durability and mismatched operation, event, content, producer and scope.
Evidence is under `.tmp/skyview/receipt-gate-probe-20261206T130711.553026Z/`.
This checks the success predicate. Operational receipt durability, retry integration and
host-loss behavior remain subject to the planned case.

The audit-receipt SkyView refresh changed exactly four native source files. All 31 sources match
the validated bundle byte for byte. The pre-existing app v0.12.0/`b95ce7c`, all eight non-model
project files and all four live SVGs remained byte-identical across refresh. The app had changed
since the prior review. Raw API/CLI parity remains failed for the existing unused CSS and the
two pre-existing Ceph label expansions on the live configuration view. The first preflight stopped
before writes on that label difference. The successful preflight qualified the exact artifacts
and verified strict live before/after preservation. Evidence:
`.tmp/skyview/receipt-refresh-20261206T130623.824734Z/report.json`.
The generated reference test and the changed-document link/anchor checks passed.
SkyView v0.12.0 reported 15 projection warnings in the receipt contract and four additional
diagnostics in the requirements source. It skipped the comma between the two receipt supertypes.
The 31-file native check and nine synthetic receipt cases passed separately.

The preceding four-gap publication passed the same 31-file native and selected three-host
checks and reproduced all four SVGs against its prior publication. Its evidence is under
`.tmp/skyview/four-gaps-validation-20261206T121037.275644Z/`.
The generated reference test copied every model in that snapshot byte for byte and verified the
generated navigation. The link check resolved 285 relative links and anchors in the seven
changed review and reference documents.

The four-gap SkyView refresh uploaded four changed sources and added three. All 31 live native sources
matched the validated bundle byte for byte. The app identity, all eight non-model project files
and all four live SVGs were byte-identical across that refresh. Its API/CLI difference was limited
to 176 bytes of unused CSS. Evidence is under
`.tmp/skyview/four-gaps-refresh-20261206T121254.627071Z/report.json`.
SkyView v0.11.0 reported 72 warnings and one notice for service access, eight warnings
for artifacts and three new project entry warnings. Projection issues included ambiguous
allocation endpoints and missing guarded transitions. The native check passed.

The preceding change-model project refresh changed three native files and preserved all eight
non-model files, the app identity and all four live SVGs byte for byte. Evidence is under
`.tmp/skyview/change-decision-refresh-20261206T113352.157315Z/`.
The table records the earlier whole-system review results and their evidence limits.

| Gate | Preceding whole-system review and evidence limit |
| --- | --- |
| Complete native validation | Passed: all 28 files, zero project/library findings. Final fingerprint `9a29a4353af696561f2703b4633c56604b7bd52f60de4691291d542c71dbcdb6`. Publication and check each validated the exact normalized Linux snapshot. Evidence: `.tmp/skyview/whole-system-refresh-20261205T204601.241999Z/{publish,check}-native-validation.json`. Initial syntax failures, the five-minute NTFS timeout and initial6's earlier 41-second pass remain historical evidence. |
| Actual selected configuration | Passed for the specified selected predicates, native host-count binding declarations and named three-host collections/allocations. Nine evaluated predicates pass; worker/OSD inputs remain explicitly unselected and complete qualification is not established. All eight real native controls pass on the final Trust-refinement source: `.tmp/skyview/selected-assessment-tests/20261205T214340.110746Z/`. They include twenty-host parameter/multiplicity assessment, two-host rejection, membership/placement/order/context negatives and actual publication refusal preserving previous outputs. |
| Literal parameter regression | Passed: all 20 examples in one fresh run against the factored policy; zero diagnostics and unchanged policy source. Evidence: `.tmp/skyview/configuration-checks/20261205T211029.157816Z/report.json`. These remain supplied-argument regressions, separate from selected-baseline and physical-allocation assessment. |
| Publication and reproducibility | Passed: the four generated SVGs, manifest and native project bundle match final sources; regeneration/check succeeds. Evidence: `.tmp/skyview/whole-system-refresh-20261205T204601.241999Z/{publish,check}.log`. Four transaction unit tests also pass for source/layout mutation refusal, failed/unavailable selected-gate refusal and captured-input publication; native/render execution is mocked in those unit tests. |
| SkyView project refresh | All 28 native files match the validated target byte for byte. All eight existing non-model files, including layouts/palette/project metadata, remain byte unchanged; app v0.11.0/b428c0b is unchanged. All four views match selected identities, ports, geometry, text, endpoints and metadata. Strict byte parity remains failed only for the existing 176 bytes of unused stylesheet differences. Evidence: `.tmp/skyview/whole-system-port-refinement/report.json`. System Overall was opened and visually checked in Default workspace. |
| Documentation and generated references | Passed: four existing generated-manual/navigation tests and 367 relative targets/anchors across 13 documents, using a byte-copied current Linux tree with unchanged source inputs. The native reference-copy test checks every model file. Evidence: `.tmp/skyview/whole-system-docs-checks.json`. Known retained-diagram failures remain visible in [migration](legacy-migration.md#limits-and-follow-up); no repository-wide green claim is made. |
| Implementation and site assessments | The nine new change/trust/evidence cases are planned. No deployment, outage, authorization, checkpoint-read or compatible-restore experiment was performed by this design increment. |

The first refresh preserved all source/presentation bytes but exposed two inherited Trust port
markers missing from the single-file CLI view. An explicit native refinement of that same inherited
interface restores view fidelity without adding a port or changing authority; all final gates above
use that source. The failed parity report and harmless ZIP-transport newline preflight refusal are
retained, not recast as passes. The final refresh changed only the one native owning file.

SkyView's current System Overall still shows three subset-parser warnings for the valid
`Homelab::configuration.{lab,services,control}` references. These are separate from the zero-finding
native gate. The source-wide projection inventory is retained in the refresh reports (initially
126 warnings/17 errors; first closure refresh 183 warnings/the same 17 errors). Those subset results
must not be represented as native SysML failures, silently suppressed or fixed by deleting semantics.
Read-only post-UI verification also confirmed all 28 target sources, every saved project file and
the app identity remained unchanged after opening/fitting System Overall:
`.tmp/skyview/whole-system-port-refinement/post-ui-preservation.json`.

## Historical configuration probe

The initial readiness audit exposed a specific gap between static language validity and selected
configuration assessment. In a temporary copy of all 23 native files, it changed only Lab's selected
voter distribution from `(1, 1, 1)` to `(3, 0, 0)`.

- Complete native static validation still passed: 23 files, zero project/library findings.
- A fresh official-evaluator call of the unchanged actual predicate
  `EvaluateQuorumPlacement(3, 3, 2, (3, 0, 0))` returned Boolean **false**, zero diagnostics.
- Repository sources, selected baseline, app and publication were unchanged by that probe.

The result was an expected static/evaluation distinction, not a SkyView defect. The literal-example
harness could not detect changed selected values that it did not load. The exact one-value diff
and raw results remain under
`.tmp/readiness-evidence/selected-baseline-negative-20261205T202049.015228Z/`.

The new gate now rejects that inadmissible selected input while preserving a valid baseline and
the previous publication. It also checks native named collections and contextual assignments against
their vectors. Generic analytical examples still do not establish arbitrary configured-placement resilience.

## Remaining boundaries and debt

- Worker and per-host OSD counts, physical hardware/storage/network capacities, actual site service
  inventory and a precise recovery deadline remain unselected. They are not zero/default-one values.
  Twenty-host analytical examples are not an accepted alternate site configuration.
- Current binding gaps include delegated provisioning/maintenance enforcement, Control database
  synchronous durability and safe promotion, commissioned Ceph settings, independent recovery/unseal,
  public-object availability and evidence protection. [Bindings](implementation-binding.md) and
  [verification](verification.md) locate those owners; model capture does not implement them.
- The selected asynchronous logging profile must not be relabeled as zero-loss acceptance.
  Dataset-specific checkpoint/success boundaries and the newer Control obligation require honest
  reconciliation, preserving the accepted target rather than silently relaxing it.
- The pull-request workflow runs the pinned publication, figure and selected IaC checks in the
  [publication guide](publication.md). Local results leave the hosted run unverified.
- Graphical source preservation, native validity, selected-view fidelity and safe graphical editing
  are separate claims. The [publication limits](publication.md#supported-scope-and-remaining-work)
  still apply. The checks do not authorize an application change or establish automatic Git synchronization.
- All 19 deployment-view tests passed in this revision. [Migration](legacy-migration.md#limits-and-follow-up)
  records the earlier figure failures and the separate runtime fixture limits. The focused run
  leaves other repository checks unassessed.

## Whole-system review and adoption

The 2026-12-06 walkthrough reviewed the refreshed System Overall in SkyView. It showed the three
independent KaaS roles consuming Shared platform, plus Trust, operations and offline custody.
The [SkyView walkthrough](../development/skyview.md) links the owning sources and the focused
placement and configuration views.

The four gaps from the earlier System Overall review have focused native owners:

| Review path | Design closure and open evidence |
| --- | --- |
| [Ordinary service access](../../architecture/model/security-and-privacy/service-access/HomelabServiceAccess.sysml) | The named route, configured identity provider and service-local permission checks share one scenario. The planned case covers successful access and refusal at route, authentication, identity validation and permission boundaries. [Existing access design](../reference/capabilities/09-identity/README.md#service-access) |
| [Artifact distribution](../../architecture/model/platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml) | The registry retains immutable publications and the scoped consumer validates the exact revision selected by the reconciler. The single-instance Harbor installer is observed IaC. Registry HA, accelerated retrieval and site behavior remain open. [Artifact supply design](../reference/capabilities/10-delivery/01-artifact-supply.md) |
| [Telemetry placement](../../architecture/model/HomelabCapabilityArchitecture.sysml) | Central Tier 1 ingestion and analysis are allocated to Services KaaS. Tier-local collection and independent Tier 0 logging and health remain in their owning scopes. [Observability design](../reference/capabilities/11-operations/03-observability.md) |
| [Control write coverage](../../architecture/model/resilience/HomelabControlWriteCoverage.sysml) | Eight reference datasets have an owner, an acknowledgment boundary and a planned host-loss observation. The accepted audit receipt design closes the success-boundary decision. The existing asynchronous logging profile and service integration still need implementation and qualification under the zero-loss target. [Data and recovery design](../reference/capabilities/03-reference-platform.md#data-and-recovery) |

The adoption commit covers the native model, published views, supporting references and retirement
of the former architecture tooling. It keeps the deployment reference-link fixes. The preserved
Squid stale-cache behavior and its regression assertions belong to a separate implementation change.
The agreed zero loss of acknowledged Control writes remains a design obligation. The exact
failover deadline, durable receipt implementation, commissioning inputs and site fault tests remain
open under the [verification strategy](verification.md).
