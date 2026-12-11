# Publish architecture views

[Architecture entry](../../architecture/README.md) · [Engineering profile](methodology.md)

The [readiness review](readiness-review.md#current-verification-gates) records current model
validation, configuration screening, view regeneration and the live snapshot evidence. Earlier
refresh records are retained for comparison.

## Contents

- [Ownership and stable links](#ownership-and-stable-links)
- [Publish and check](#publish-and-check)
- [Use SkyView](#use-skyview)
- [Supported scope and remaining work](#supported-scope-and-remaining-work)

## Ownership and stable links

Native files under `architecture/models/` own design intent and typed relationships. The versioned
[overview layout](../../scripts/skyview/Homelab.views.json),
[placement layout](../../scripts/skyview/HomelabPlacement.views.json),
[configuration layout](../../scripts/skyview/HomelabConfiguration.views.json),
[logical intake layout](../../scripts/skyview/SoftwareIntakeLogicalView.views.json) and
[proxy-pair layout](../../scripts/skyview/SoftwareIntakeProxyPair.views.json) select those same native identities.
They may position elements and add tier frames; they must not invent relationships or duplicate obligations.
Native view usages record viewpoints and exposed subjects. SkyView uses its default colours and
standard saved-view files for concrete selection and geometry. Its renderer does not execute all
native view filters.

| Stable view ID | Native view ID | Published file | Primary question |
| --- | --- | --- | --- |
| `system-context` | `HL-VIEW-CONTEXT` | [HomelabSystemContext.svg](../../architecture/generated/HomelabSystemContext.svg) | Which external roles interact with Homelab? |
| `system-overall` | `HL-VIEW-OVERALL` | [HomelabSystemOverall.svg](../../architecture/generated/HomelabSystemOverall.svg) | How do the modeled capabilities and controlled supply relate? |
| `three-host-placement` | `HL-VIEW-PLACEMENT` | [HomelabThreeHostPlacement.svg](../../architecture/generated/HomelabThreeHostPlacement.svg) | Where are the declared KaaS and selected Control stateful members allocated across the three hosts? |
| `configuration-design` | `HL-VIEW-CONFIGURATION` | [HomelabConfigurationDesign.svg](../../architecture/generated/HomelabConfigurationDesign.svg) | Which independent counts, placement vectors and resilience predicates define an eligible configuration? |
| `software-intake-logical` | `HL-VIEW-SOFTWARE-INTAKE-LOGICAL` | [SoftwareIntakeLogicalView.svg](../../architecture/generated/software-intake/SoftwareIntakeLogicalView.svg) | Which reusable roles and interfaces provide controlled retrieval? |
| `controlled-proxy-pair` | `HL-VIEW-CONTROLLED-PROXY-PAIR` | [SoftwareIntakeControlledProxyPair.svg](../../architecture/generated/software-intake/SoftwareIntakeControlledProxyPair.svg) | How do clients reach the Cache VIP, and where do Squid, keepalived and the local cache volumes run in the Stage 1 example? |
| `hsm-client-path` | `HL-VIEW-HSM-CLIENT-PATH` | [HomelabHsmAccess.svg](../../architecture/generated/trust/HomelabHsmAccess.svg) | How does an authorized client reach a host-bound PKCS#11 provider? |
| `usb-hsm-internals` | `HL-VIEW-USB-HSM-INTERNALS` | [HomelabUsbHsm.svg](../../architecture/generated/trust/HomelabUsbHsm.svg) | Where do the signing API, hardware provider and protected key operations sit in the USB HSM design? |
| `offline-ca-ceremony` | `HL-VIEW-OFFLINE-CA-CEREMONY` | [HomelabOfflineCertificateAuthority.svg](../../architecture/generated/trust/HomelabOfflineCertificateAuthority.svg) | What crosses the offline root boundary during subordinate enrollment? |
| `runtime-service-trust` | `HL-VIEW-RUNTIME-SERVICE-TRUST` | [HomelabRuntimeTrust.svg](../../architecture/generated/service-access/HomelabRuntimeTrust.svg) | How does the client verify the identity presented by the serving endpoint after enrollment? |
| `shared-platform-providers` | `HL-VIEW-PLATFORM-PROVIDERS` | [Shared platform providers](../../architecture/generated/platform/SharedPlatformProviders.svg) | Which execution, storage, network and physical backing roles serve the tiers? |
| `delegated-provisioning` | `HL-VIEW-DELEGATED-PROVISIONING` | [Delegated provisioning](../../architecture/generated/platform/DelegatedProvisioning.svg) | Who controls the baseline, guest lifecycle and capacity for each tier? |
| `control-write-coverage` | `HL-VIEW-CONTROL-WRITE-COVERAGE` | [Control write coverage](../../architecture/generated/resilience/HomelabControlWriteCoverage.svg) | Which eight datasets have distinct successful-write boundaries? |
| `protected-evidence-receipt` | `HL-VIEW-PROTECTED-EVIDENCE-RECEIPT` | [Protected evidence receipt](../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg) | Which terminal event and correlated receipt cross the independent logging boundary? |
| `logging-and-telemetry` | `HL-VIEW-LOGGING-AND-TELEMETRY` | [Logging and telemetry](../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg) | Who owns protected originals, derived queries and compatible recovery copies? |
| `verified-software-publication` | `HL-VIEW-VERIFIED-SOFTWARE-PUBLICATION` | [Verified software publication](../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg) | Where does Tier 1 qualify and publish content, and who verifies it independently? |
| `approved-artifact-delivery` | `HL-VIEW-APPROVED-ARTIFACT-DELIVERY` | [Approved artifact delivery](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg) | Which authorities publish, authorize and retrieve an approved OCI digest? |
| `identity-reference-deployment` | `HL-VIEW-IDENTITY-REFERENCE-DEPLOYMENT` | [Identity Reference Deployment](../../architecture/generated/control-services/IdentityReferenceDeployment.svg) | Where do the reference directory, identity provider and its database run, and which paths join them? |
| `private-kubernetes-api-endpoint` | `HL-VIEW-PRIVATE-KUBERNETES-API-ENDPOINT` | [Private Control Kubernetes API Endpoint](../../architecture/generated/platform/HomelabPrivateApiEndpoint.svg) | How does the private Control API VIP reach Control KaaS through independent gateways? |
| `published-service-reference` | `HL-VIEW-PUBLISHED-SERVICE-REFERENCE` | [Public Edge Reference Deployment](../../architecture/generated/service-access/PublicEdgeReference.svg) | How do a configured VIP and the Tier 2 edge pool publish one approved application origin? |
| `lab-application-access` | `HL-VIEW-LAB-APPLICATION-ACCESS` | [Private Lab Application](../../architecture/generated/service-access/PrivateLabApplication.svg) | Which ingress, release and isolation boundaries apply to the reference Lab application? |
| `public-certificate-distribution` | `HL-VIEW-PUBLIC-CERTIFICATE-DISTRIBUTION` | [Optional Public Certificate Distribution](../../architecture/generated/service-access/PublicCertificateDistribution.svg) | Where does the Tier 2 controller order and deploy the public leaf, and where does the public challenge arrive? |
| `delivery-flux-authority` | `HL-VIEW-DELIVERY-FLUX-AUTHORITY` | [Tier 1 delivery authority](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) | Which Tier 1 actor can advance each source and reconcile the accepted revision? |
| `delivery-gitlab-runtime` | `HL-VIEW-DELIVERY-GITLAB-RUNTIME` | [GitLab reference placement](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) | Where does GitLab run, and which independently operated data and identity services does it use? |
| `delivery-ci-execution` | `HL-VIEW-DELIVERY-CI-EXECUTION` | [Build execution boundaries](../../architecture/generated/software-delivery/BuildExecutionBoundaries.svg) | How are general CI jobs and optional privileged infrastructure execution separated? |
| `delivery-spinnaker-recovery` | `HL-VIEW-DELIVERY-SPINNAKER-RECOVERY` | [Spinnaker runtime and recovery](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) | Where does Spinnaker retain its state, and how does the file-backup path recover it? |
| `delivery-harbor-runtime` | `HL-VIEW-DELIVERY-HARBOR-RUNTIME` | [Harbor registry reference](../../architecture/generated/software-delivery/HarborRegistryReference.svg) | Which endpoint, services and retained datasets support scoped OCI access? |
| `delivery-boot-image-publication` | `HL-VIEW-DELIVERY-BOOT-IMAGE-PUBLICATION` | [Boot image publication](../../architecture/generated/software-delivery/BootImagePublication.svg) | How does a candidate bootable disk become an approved Tier 0 template? |
| `observability-signal-paths` | `HL-VIEW-OBSERVABILITY-SIGNAL-PATHS` | [Approved signal paths](../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) | Where do approved operational signals go, and where does protected evidence retain separate authority? |
| `observability-reader-paths` | `HL-VIEW-OBSERVABILITY-READER-PATHS` | [Authorized observability readers](../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) | Which authorization and query paths serve metrics readers and search readers? |
| `observability-workload-export` | `HL-VIEW-OBSERVABILITY-WORKLOAD-EXPORT` | [Lab workload telemetry](../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg) | How do scoped Lab signals pass through the namespace collector to central Tier 1 ingestion? |
| `independent-health-runtime` | `HL-VIEW-INDEPENDENT-HEALTH-RUNTIME` | [Independent health runtime](../../architecture/generated/trust-and-evidence/IndependentHealthRuntime.svg) | How do target alerts and detector-liveness alerts reach an operator when ordinary telemetry is unavailable? |
| `protected-logging-reference-path` | `HL-VIEW-PROTECTED-LOGGING-REFERENCE-PATH` | [Protected logging reference path](../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg) | Where are protected originals retained in the reference, and how do completed checkpoint copies cross to the NAS? |
| `authorized-recovery-path` | `HL-VIEW-AUTHORIZED-RECOVERY-PATH` | [Authorized recovery inputs](../../architecture/generated/resilience/AuthorizedRecoveryPath.svg) | How does the affected tier’s approved writer obtain a compatible independent copy and verify an isolated restore? |
| `control-application-reference` | `HL-VIEW-CONTROL-APPLICATION-REFERENCE` | [Control application reference placement](../../architecture/generated/control-services/ControlApplicationReference.svg) | Which named product roles share Control KaaS, and which depend on separate Tier 0 runtime and protected logging? |
| `observability-approved-side-paths` | `HL-VIEW-OBSERVABILITY-APPROVED-SIDE-PATHS` | [Approved Tier 0 telemetry exports](../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) | Which protected projections and independent health measurements may cross to Tier 1, and who retains the originals? |

Embed the scoped SVG in its reader-facing guide. Make it clickable to the full-size SVG. Keep
the caption's explanation, link the exact SysML render input and give the saved SkyView title.
The source and selection in the manifest identify the diagram independently of its output filename.
For example, from a file directly under `docs/04-development/`:

```markdown
[![Homelab system context](../../architecture/generated/HomelabSystemContext.svg)](../../architecture/generated/HomelabSystemContext.svg)

*Figure: External roles interact with Homelab through scoped interfaces.*
In SkyView, open [HomelabLogicalArchitecture.sysml](../../architecture/models/HomelabLogicalArchitecture.sysml)
and select **Homelab | System context — to-be logical foundation**.
```

Use the correct relative depth for the consuming document. Do not copy the SVG into documentation
folders. Renaming a view or semantic identity requires reviewing all incoming links and selectors.
Do not hand-edit generated files. The [generated manifest](../../architecture/generated/manifest.json)
records normalized source hashes, saved-view hashes, deployment baseline, exact renderer
revision and executable hash, native checker identity, selected subjects and output hashes.
The manifest describes design-view generation; it is not operational verification evidence.

## Publish and check

Run from the repository root in Linux, using the existing AlmaLinux WSL environment on this laptop.
The executable and standards lock are pinned in [toolchain.lock.json](../../scripts/skyview/toolchain.lock.json).
Use the official Linux amd64 executable from the [SkyView v0.9.0 release](https://github.com/Rexus/SkyView/releases/tag/v0.9.0).
The release archive SHA-256 is `dadfbfd6a965b83e8ad3c30cb1bf78dadf5022a20cf4bb8db12895abb05eb9fc`.
The verifier uses the [adapter at the same source revision](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/internal/standards/SkyViewValidator.java).
Set these to the installed Linux paths:

```sh
export SKYVIEW_BIN=/path/to/pinned/linux/skyview
export SKYVIEW_SYSML_HOME=/path/to/verified/sysml-2026-04
export SKYVIEW_NATIVE_ADAPTER=/path/to/the/exact/pinned/SkyViewValidator.java
"$SKYVIEW_BIN" standards-info -toolchain "$SKYVIEW_SYSML_HOME"
python3 scripts/skyview/workflow.py publish
python3 scripts/skyview/workflow.py publish --check
```

For a Windows checkout mounted in WSL, set `HOMELAB_BUNDLE_GIT` to an available Windows Git
executable if Linux Git times out scanning the checkout. For example, use
`export HOMELAB_BUNDLE_GIT='/mnt/c/Program Files/Git/cmd/git.exe'`. Validation and rendering still
run through the pinned Linux toolchain.

For a fresh Linux environment, use the release's documented JDK and
`"$SKYVIEW_BIN" standards-setup -toolchain "$SKYVIEW_SYSML_HOME"` to provision its pinned standards
bundle before verifying it. See the [standards setup guide](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/docs/standards.md).

Publication first verifies the executable and standards installation, then runs the actual native
project validator on every `.sysml`/`.kerml` input under `architecture/models/`, including SYSMOD.
It validates an exact normalized temporary copy on Linux storage and rejects changed source inputs
before publication. This avoids slow validator I/O on the Windows-mounted checkout; the copy is
temporary tool input, and native source authority stays in Git. Native validation has a bounded
ten-minute budget; a timeout remains a failed/unavailable gate.
SYSMOD is pinned with a disclosed local compatibility patch; see its
[provenance](../../third-party/sysmod/source.json) and
[patch](../../third-party/sysmod/PercentageReferentialConstraint.patch). This is not an unmodified
upstream library claim.
A failed, unavailable or timed-out check stops publication. Current attempt reports and logs stay in
ignored `.tmp/skyview/`; a previous pass is never substituted for a failed new attempt.
Publication also runs the [selected native configuration gate](verification.md#configuration-screening)
against the actual selected values and resolved baseline placements before exporting views. The
manifest records its bounded result and unselected fields separately from static validity. Literal
predicate regression examples remain a separate command; neither gate establishes site resilience.
The evaluator adapter must match the standards installation's adapter hash. Use the exact source
revision above and preserve its LF bytes. The official executable reports adapter SHA-256
`210c447e2d8583c37129e6aaaa933fe9393336fde9b62ce5960b5bf643991f7c`.
The upstream pull-request workflow in `.github/workflows/skyview-publication.yml` installs the pinned
Linux toolchain and runs both the guide check and `publish --check`.

SkyView's offline CLI accepts a single source input. Context and Overall select native elements from
`architecture/models/HomelabLogicalArchitecture.sysml`, so that exact file is
the rendering input for both CLI and browser. The published boundary explicitly refines its inherited
public supply port; the complete project retains the owning capability definitions in separate files.
Trust similarly refines the same inherited `offlinePublicObjects` interface. Without that native
refinement, the live project shows its port markers while the single-file CLI omits them. This is
the original interface with an explicit redefinition, not another port or a weaker authority boundary;
its signed-public-object/manual-custody contract remains unchanged.
Definition inheritance uses the standard `specializes` spelling because this pinned projection parser
skips the equivalent `:>` shorthand. This is a source-spelling compatibility choice, not a change to
SysML semantics, a relaxed native gate or a SkyView source modification. [4]
Role configuration references use local binding feature values inside their existing usages.
The equivalent outer `bind 'Lab KaaS'.configuration = configuration.lab;` form causes the pinned
projection parser to invent a duplicate role and lose dependency endpoints. Local bindings retain
the same native targets, types and semantic identities; they add no view-only system elements.
See the [backlog handover](skyview-backlog-handover.md) for reproduction and native/projection evidence.

The placement view uses [HomelabPlacementViews.sysml](../../architecture/models/views/HomelabPlacementViews.sysml)
as its single rendering input, with subject `HL-PLACEMENT-CONTEXT`. Its typed references and volume
redefinitions bind existing contextual occurrences across the logical/product files; they do not
create another host, member or operational volume. Complete native validation resolves those bindings.
The publication manifest records each view's actual input and selection file separately.

Configuration design uses
[PlatformConfiguration.sysml](../../architecture/models/platform/PlatformConfiguration.sysml),
subject `HL-CFG-PLATFORM-TYPE`, as its rendering input. It shows reusable contracts, while
[ThreeHostBaseline.sysml](../../architecture/models/configurations/ThreeHostBaseline.sysml) selects
concrete values and named subsets. It is not another host inventory or a picture of runtime state.

The real SkyView renderer resolves the saved
selectors and relationships, rejects invalid routes/selections and writes the registered SVGs. `--check`
regenerates into scratch and compares the SVGs and manifest without modifying published files.
It also prepares `.tmp/skyview/Homelab.skyview.zip`, rooted at Homelab with reviewable
Git-tracked sources, guides, code and IaC. It keeps the original repository paths, includes the
freshly rendered outputs and manifest, and places editable saved selections alongside their
owning model files in the ZIP. Git metadata and untracked local files are outside the ZIP.
The project contains only the validated native files from `architecture/models/`. Native evaluation
fixtures under `tests/` remain available in the checkout for the tests that own them.

These exports are the publication baseline. The pinned Linux check verifies native SysML, screens
the selected three-host configuration, and compares regenerated SVGs and the manifest byte for byte.
The guide check separately verifies that all published views are embedded in their guides and that
their captions link to the current native inputs and name the selected SkyView views.

## Use SkyView

Open the local [SkyView workbench](http://127.0.0.1:8081), choose **Add project → Upload ZIP**, and import
`.tmp/skyview/Homelab.skyview.zip`. The upload defaults to **Homelab architecture** and opens System
Overall. Give a review import a descriptive name so it is easy to distinguish from earlier snapshots.
The [project-tree guide](../04-development/skyview.md) locates the saved views at their repository
paths. Keep earlier snapshots while they are useful for comparison or recovering a proposal.

Use the logical intake view in capability references and the realization view in deployment and
operations. When replacing an earlier figure, compare its reading order, named elements, connections
and navigation. Link the historical figure from the owning guide when the current SkyView export
cannot carry forward its annotations or drill-down links.

Save layout changes through SkyView and export its sidecar. Reconcile only the proposed layout into
the owning selection file, review model identity/relationship fidelity, then republish. Exported source
edits are proposals against the imported baseline: compare them with Git, reconcile the owning native
files, revalidate the complete model and review affected implementation/verification bindings.
Source-byte preservation alone does not establish safe graphical editing or bidirectional synchronization.

The imported project is a local snapshot of the validated Git sources. The
[current verification record](readiness-review.md#current-verification-gates) covers the full
36-file publication check and the completed in-place refresh with default colours and preserved
saved layouts. The earlier whole-system snapshot contained 28 byte-preserved native files and
the same eight non-model project files. It passed complete native validation,
actual selected-baseline assessment and regeneration/check. All four API/CLI views agreed on
selected content, ports, geometry, text and endpoints. Strict byte parity failed for the
characterized 176 bytes of unused allocation/succession CSS. Before the receipt refresh, the live
v0.12.0 build also displayed the existing multiplicity and ordering on two Ceph configuration
attributes that the pinned export omits. The receipt refresh checks the actual live SVGs directly
against its own pre-refresh snapshot. Earlier evidence:
`.tmp/skyview/whole-system-port-refinement/report.json`, with the full publication/check reports under
`.tmp/skyview/whole-system-refresh-20261205T204601.241999Z/`.

Historical snapshots follow. The
earlier reusable-configuration increment passed complete native validation of 23 files with zero
project or library findings and published four real SVGs. Regeneration/check passed against that
source/tool manifest. At that refresh the project exported all 23 native files byte for byte as
published; all previous metadata, saved layouts and the palette were unchanged. Only the new
configuration sidecar was added. The refresh report and before/after exports are retained under ignored
`.tmp/skyview/configuration-source-refresh-20261205T173842.379257Z/`.
Visual review then compacted only this increment's new configuration view to omit incorrectly
assigned documentation. The final sidecar update preserved all 23 sources and every other project
file. Its read-only verification is retained at
`.tmp/skyview/configuration-view-compact-20261205T175758.369166Z/readonly-verification.json`.
The original write report retains its failed checker attempt; no write was retried. The follow-up
corrects that check's unused-CSS detection by inspecting XML element attributes.

**Strict API/CLI SVG byte parity failed and remains recorded as failed.** In that earlier comparison,
each live API SVG added the same 67-byte CSS selector for succession relationship lines. None of
the four selected views had a succession edge. Selected identities, relationships/endpoints, geometry, text, source/view
metadata and all remaining bytes agree with the pinned CLI. This bounded comparison does not
rewrite either SVG or turn the strict check into a pass. The live app had changed externally before
that refresh: v0.10.1, revision `824d4ba6e0c64e299f6165d974920c3d0d355e5b`, modified executable
`ce964d95461384fbdfdb14fcaa5d2e2091d7654059ae01a6c9037a053c52bacb`.
Its identity stayed unchanged during refresh; this task did not update the application. Retain the
publication pin in `toolchain.lock.json`; exact byte parity needs a coordinated common renderer
baseline, not altered architecture or discarded relationships.

The subsequent consumer-authority refresh preserved all 23 sources and the eight other project
files, including layouts and palette. Its then-live server was v0.11.0 at revision `b428c0b`;
strict parity still failed, with 176 bytes of unused allocation/succession CSS differing from the
pinned CLI. Selected identities, endpoints, geometry, text and metadata agreed. Evidence is retained
at `.tmp/skyview/consumer-authority-refresh-20261205T200418.896042Z/report.json`.
That published source fingerprint is
`2f5bce18bdf70366e09f1a7d3ddad6b70fadac8074bc050f211ba791dfe6c02c`.
The later capacity clarification is present only in the working source; it is not part of that snapshot.
This task did not update either live application version.

Prior evidence remains under ignored `.tmp/skyview/`: `api-verification-refreshed.json` records the
19-file overview snapshot; `resilience-source-refresh-20261205T160329.367075Z/` records the 20-file
source refresh; `placement-finalization-20261205T162954.579066Z/` records the 21-file native pass,
source preservation and all three API/CLI SVG matches. That last live server was v0.10.1, clean
revision `824d4ba6e0c64e299f6165d974920c3d0d355e5b`, executable hash
`6f2a2de0bd7e7046f277ae66fadaa3488481fae9ad421b884bca3d3214bcd2f8`.
Those records retain before/after exports and failed attempts, including the inherited-port parity
failure corrected by typed references to the original ports. None establishes runtime host-loss,
write durability or general graphical edit synchronization.

The [SkyView backlog handover](skyview-backlog-handover.md) records each verified projection or
presentation limitation encountered in this increment, its reproduction and acceptance criteria.

## Supported scope and remaining work

SkyView supports project ZIP import/export, separate native source files, cross-file project reference
resolution, native project validation, saved selection/layout and real offline SVG export. Its shared
renderer supports a structural subset: native part/package/item selections and supported binary
dependencies, connections and projected flows. Typed interface usages have a projection gap in the
pinned renderer; the supply paths use native connections with typed ports. Tier/zone frames are
presentation annotations, not composition, network permission or deployment evidence.
Supply connections do not specify protocol behavior or directional item flows. Review the saved
tier groups against the native `tier` attributes; SkyView's geometry/ownership checks do not enforce
that Homelab classification. No automatic tier-classification checker is claimed.

The configuration view is a compact entry to the three parameter contracts. The renderer caps its
attribute list and cannot faithfully display every vector, assertion or documentation owner; open
the native source for complete parameters and guards. This new view omits documentation compartments
whose text the parser assigns to the wrong type. The source retains every annotation and constraint.
Passing an illustrative configuration screen is analytical evidence only. Twenty physical hosts
need not mean twenty voters, storage hosts or OSDs. Two-host boundaries can be ineligible for the
stated one-host-loss contract. Selected worker and OSD values remain unknown; see
[configuration assessment](verification.md#configuration-screening) before claiming completeness.

The placement view selects 36 native elements: nine KaaS members, nine selected Control stateful
members, nine exclusive volumes and three each of Ceph host services, Proxmox runtimes and physical
hosts. The renderer cannot draw native allocation edges. Those allocations stay authoritative in
the [platform product](../../architecture/models/platform/PlatformProductArchitecture.sysml)
and [Control product](../../architecture/models/control-services/ControlServicesProductArchitecture.sysml)
models; host frames are presentation annotations, not composition or new allocation semantics.
Tier bands repeat inside each host because overlapping cross-cutting frames are unsupported.
Ceph remains proposed, and PostgreSQL primary/Vault leader authority is dynamic. Each selected
stateful member owns its volume; KaaS boot disks may remain local. This bounded solution view does
not cover every Control dataset or establish commissioned placement, storage or failure behavior.

The bounded content/geometry agreement is scoped to these selected views and this source/layout/tool snapshot. The
project API resolves sibling files; the offline CLI does not load them automatically. Current published
selections use the root's declared roles and explicit public boundary ports. Before expanding a view
to inherited detail or moving a selected contract between files, compare actual complete-project API
and CLI exports again. Source preservation and matching selected SVGs do not establish complete
language projection or safe graphical editing of every model element.

Compact overview cards select identity, tier attributes and boundary ports where space permits;
they do not publish every native documentation annotation. The pinned renderer can associate an
annotation with the following element when it appears after another member in a body. The native
source and native validation retain the correct ownership. Compact card heights suppress those
documentation compartments in the overview; read the authoritative `.sysml` for annotation text.
No complete documentation-annotation projection is claimed.

The context SVG selects external human roles as labeled part references because the shared renderer
does not provide human actor glyphs. Acquisition and commissioning/recovery dependencies use native
black-box Homelab endpoints; they do not imply a detailed internal request path. The overall SVG is
a bounded to-be logical selection, not a complete
capability inventory or an as-is deployment assertion. DMZ → Services → Control orientation applies
when those zones are actually modeled in a selected view; this baseline does not invent zone placement.

Future work includes qualifying focused-view navigation and graphical editing, exercising a proposed
contract change through its consumers, and reviewing the first hosted check result.
Add focused views when a review question needs one. The exports cover the selected native elements
and relationships. Complete graphical support, OMG conformance, Git synchronization and site
behavior require separate evidence.

## References

1. [SkyView source-preserving exchange and shared views](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/docs/model-exchange.md).
2. [SkyView native validation and project bundles](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/docs/standards.md).
3. [SkyView portable project format](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/docs/projects.md).
4. [SkyView projection parser](https://github.com/Rexus/SkyView/blob/4e362c6193861f718708cecd30b8d4bfd583b672/internal/sysml/parser.go).
