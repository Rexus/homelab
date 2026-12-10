# Legacy migration and source provenance

This foundation replaces the previous architecture on `codex/fresh-mbse-foundation` only.
It preserves the deployment kit and uses the existing Homelab repository as the semantic owner.

## Contents

- [Preserved baseline and local work](#preserved-baseline-and-local-work)
- [Retirement audit](#retirement-audit)
- [Recovered model coverage](#recovered-model-coverage)
- [System Overall review](#system-overall-review)
- [Migration coverage review](#migration-coverage-review)
- [Facts and decisions carried forward](#facts-and-decisions-carried-forward)
- [Limits and follow-up](#limits-and-follow-up)

## Preserved baseline and local work

The inspected base is `feat/private-cloud-instance-model` at
`f69366a60e9c97d07e34c0b159f9cf1ca28b3915`, matching its origin branch on 2026-12-05.
The original checkout, `C:/Users/vhaka/source/homelab`, remains untouched on that branch.
The new branch has a separate worktree at `C:/Users/vhaka/Documents/ChatGPT/Homelab/foundation`.
No existing branch was reset, rewritten or deleted.

Before replacement, all 64 dirty paths were recorded: 63 files preserved and one existing deletion
recorded. Their exact files, SHA-256 manifest and working-tree patch are retained outside this repository
at `C:/Users/vhaka/Documents/ChatGPT/Homelab/preserved-f69366a`. This is a local preservation copy,
not a published backup. Committed predecessors remain accessible through Git history, for example
the [previous architecture entry](https://github.com/Rexus/homelab/blob/f69366a60e9c97d07e34c0b159f9cf1ca28b3915/architecture/README.md).
Uncommitted architecture edits are preserved in that snapshot and original checkout, not in the base commit.

The existing cache policy/preflight changes, APT fixture changes, source-policy assertions and
deployment adoption instructions were carried into this worktree. No infrastructure was applied.

## Retirement audit

| Area | Action and reason |
| --- | --- |
| Previous 15 native model files under `architecture/models/` | Removed by exact path after baseline-object and dirty-snapshot checks. New concept/specification/functional/logical/product/verification/view packages replace the former intake-centric ownership. |
| Previous `architecture/generated/` views | Retired; only views produced from the new native baseline belong here. Deployment and operations now refer to the current logical overview with an accurate scope caption. |
| `scripts/architecture/` custom renderer, SysON adapters, model indexes and manifests | Retired with their exclusive tests. The pinned SkyView workflow owns current native validation and view publication; no second model engine remains active. |
| Previous `artifacts/architecture/` outputs and evidence | Retired from this branch after Git/snapshot checks. Their old model identities and dated results do not verify the new baseline. They remain in Git or the exact local snapshot. |
| `docs/01-architecture/model-map.md` and old software-intake MBSE walkthrough, execution, comparison and verification pages | Retired. Current engineering guidance lives in this directory; old pages remain in history. |
| Substantive former `docs/01-architecture/` capability chapters | Moved into [implementation capability references](../08-reference/capabilities/README.md). Their procedure context and alternatives remain available; the old source tree and active entry are removed. |
| Deployment, development, operations, IaC and shared automation | Preserved. Link repairs and captions distinguish new logical views from existing implementation details. |
| Former development SysON/change/reporter/colour guides and historical design-coverage index | Removed after their durable working rules and option links were checked against current engineering guidance and owning capability references. Git and the local snapshot preserve their predecessors. |
| `docs/08-reference/diagrams/` implementation figures | Preserved when still used by a procedure. Old model-specific rendering/navigation scripts and their runbook were retired. |
| Old `.gitlab-ci.yml` architecture job and preparation/check scripts | Removed because they invoked the retired model and requirement engine. The [publication guide](publication.md) pins a released tool and documents the manual gate. Hosted CI remains unconfigured. |
| Repository generator | Copies the current native model/views, notices and implementation references. Versioned migration targets preserve project-owned links; compatibility routes are generated adapters, not another active source tree. |

Real Squid/APT implementation tests remain in `tests/test_tier_intake_product.py`. Their six synthetic
retrieval expectations now live in a small test fixture, preserving source/cache rejection, denied
destinations and uncached/expired source-refusal assertions without reading the retired model index.
These are implementation regression checks; they do not establish coverage of the new Tier 0
independence requirement. All other policy, storage, pipeline and repository checks remain owned
by their existing implementation tests.

The generated-manual integration exposed and fixed an export-copy defect: universal-newline
reading normalized CRLF inside SkyView's embedded SVG stylesheet. The copy path now preserves
exported bytes when links do not need relocation, retaining the original output hashes. Native
model sources, the license, library pin and compatibility patch are also copied without editing.
The focused foundation-documentation test checks that reference snapshot and its read-only navigation.
It also protects the current model entry from legacy compatibility aliases: `docs/auto-docs/architecture/README.md`
must contain the copied model front door, rather than a redirect to the retained capability chapter.
Real model asset paths are reserved before compatibility routes are written.

## Recovered model coverage

The comparison against the preserved sources identified meaning missing from the first small
foundation. Only those gaps were captured. This table locates the native owners and migration
status; constraints, behavior and relationships remain authored solely in those linked files.
This also includes optional file/object/relational access roles (`HL-DATA-ACCESS`) with actual
consumer ownership, and privileged infrastructure control (`HL-INFRASTRUCTURE-CONTROL`). Neither
guest-disk provisioning nor a general build runner substitutes for those distinct responsibilities.

| Preserved source scope | Current native owner and representative IDs | Capture status and limit |
| --- | --- | --- |
| Overall, Trust/Access, Delivery/Workloads and Operations boundaries | [Overall](../../architecture/models/architecture/logical/HomelabLogicalArchitecture.sysml), [capability types](../../architecture/models/architecture/logical/HomelabCapabilityArchitecture.sysml): `HL-IDENTITY`, `HL-TRUST`, `HL-DELIVERY`, `HL-OPERATIONS` | Existing identities refined with source-backed responsibilities; no duplicate deployed populations or complete product qualification |
| Intake logical boundary, proxy/cache roles and four old guardrails | [Logical intake](../../architecture/models/architecture/logical/tier2/SoftwareIntakeLogicalArchitecture.sysml), [intake requirements](../../architecture/models/specification/SoftwareIntakeRequirements.sysml): `HL-INTAKE`, `HL-INTAKE-PROXY`, `HL-INTAKE-CACHE` | Recovered intended contracts and native assessment targets; independent enforcement/custody and fresh runtime evidence remain open |
| HTTP/CONNECT behavior and retrieval-analysis intent | [Functional model](../../architecture/models/architecture/functional/SoftwareIntakeFunctionalArchitecture.sysml), [scenarios](../../architecture/models/specification/SoftwareIntakeUseCases.sysml), [cases](../../architecture/models/verification/SoftwareIntakeVerificationCases.sysml): `HL-BEHAVIOR-HTTP`, `HL-BEHAVIOR-CONNECT` | Bounded branches and observable assessment intent captured; no current execution engine or simulation verdict |
| Hosting model's operator-led HTTPS clone | [Use cases](../../architecture/models/specification/SoftwareIntakeUseCases.sysml): `HL-UC-BOOTSTRAP-CLONE` | Management-computer scenario recovered without introducing a managed bootstrap VM or claiming Git/TLS execution |
| Shared platform, hosting, networking and data backing | [Logical platform](../../architecture/models/architecture/logical/platform/PlatformLogicalArchitecture.sysml), [product platform](../../architecture/models/architecture/product/platform/PlatformProductArchitecture.sysml): `HL-PLATFORM`, `HL-HARDWARE`, `HL-PRODUCT-PROXMOX` | Provider/equipment distinctions and repository selection captured; actual devices, placement and failure domains unverified |
| Intake solution example and separately verified publication path | [Product intake](../../architecture/models/architecture/product/SoftwareIntakeProductArchitecture.sysml): `HL-PRODUCT-SQUID`, `HL-PRODUCT-CACHE-EXAMPLE`, `HL-PRODUCT-PUBLICATION` | Generic selection identity retained; example members and Tier 1 worker are separate contexts, with no inherited instance count or runtime result |
| Existing tier recovery dependency rule | [Recovery requirements](../../architecture/models/specification/HomelabRecoveryRequirements.sysml), [recovery cases](../../architecture/models/verification/HomelabRecoveryVerificationCases.sysml): `HL-REQ-TIER0-RECOVERY`, `HL-REQ-TIER1-RECOVERY` | Missing inherited obligations restored as intent; commissioned-service acceptance, independent inputs and execution remain open |

The former boolean admission calculation and six counter runs are represented by recovered behavior,
scenario/case intent and the retained synthetic fixture oracles in `tests/intake_retrieval_expectations.py`.
Their old solver adapter and dated computed results are retired. This does not create another DSL,
an unmodeled runtime obligation, or a fresh simulation claim. Capability alternatives remain with their
implementation guides; old price comparisons and product rankings were not promoted into the model.

## System Overall review

The 2026-12-05 follow-up compared the current overall selection and complete native model against
the previous overall/platform models, retained capability chapters and their implementation owners.
Hosting, storage and guest-attachment backing already existed through native product allocations;
those routes were retained rather than duplicated. The review recovered these remaining gaps:

| Gap in the first overall baseline | Native home and stable identities | Review limit |
| --- | --- | --- |
| KaaS authority and shared-resource contracts | [Overall logical model](../../architecture/models/architecture/logical/HomelabLogicalArchitecture.sysml): `HL-KAAS-API`, `HL-KAAS-STATE`, `HL-KAAS-CREDENTIALS`, `HL-KAAS-*-RESOURCES` | Independent contextual authority, not a count of deployed clusters or HA evidence |
| Disconnected offline custody | Same owner: `HL-TRUST-CUSTODY`, `HL-RECOVERY-CUSTODY` | Authorized offline handoffs and retained inputs; no routed custody service |
| Initial and recovery bootstrap prerequisites | [Platform types](../../architecture/models/architecture/logical/platform/PlatformLogicalArchitecture.sysml), [system scenario](../../architecture/models/specification/HomelabSystemSpecification.sysml), [planned assessment](../../architecture/models/verification/HomelabVerificationCases.sysml) | DNS/time/input providers, selected access and supply routes require site qualification; no new runtime verdict |
| Independent network enforcement responsibility | [Platform types](../../architecture/models/architecture/logical/platform/PlatformLogicalArchitecture.sysml): `HL-NETWORK-ENFORCEMENT`; [existing intake obligation](../../architecture/models/specification/SoftwareIntakeRequirements.sysml): `HL-INTAKE-ENFORCEMENT-RESPONSIBILITY` | Host/gateway/workload controls require actual endpoint bindings and acceptance; attachments and proxy settings do not prove enforcement |
| Inventory/address records and trust-recovery specificity | [Capability types](../../architecture/models/architecture/logical/HomelabCapabilityArchitecture.sysml) | Repository-observed responsibility and intended authority boundaries; commissioned population and recovery remain unverified |
| Selected platform evidence and independent-health targets | [Overall logical model](../../architecture/models/architecture/logical/HomelabLogicalArchitecture.sysml): `HL-PLATFORM-LOGGING`, `HL-PLATFORM-HEALTH` | Role-level paths for approved producers and virtualization targets, not blanket host configuration or hardware-sensor coverage |
| Logical fabric backing | [Overall logical model](../../architecture/models/architecture/logical/HomelabLogicalArchitecture.sysml): `HL-FABRIC-EQUIPMENT` | Equipment-kind dependency, not discovered cabling or device allocation |

System Overall now selects the three KaaS resource relations, both custody relations and the existing
intake-resource and delivery-identity dependencies. Detailed bootstrap, inventory, enforcement and
trust contracts remain with their native owners instead of expanding the overall into a deployment map.
External clients, administrators, publishers and the management computer remain in System Context.
Their absence from the overall selection is deliberate, not missing model content.

The source owners are the retained [Kubernetes authority](../08-reference/capabilities/04-hosting/03-kubernetes.md),
[network/firewall](../08-reference/capabilities/05-networking/01-firewall-policy.md),
[identity](../08-reference/capabilities/09-identity/README.md),
[bootstrap](../03-deployment/foundation/bootstrap/README.md) and
[offline-root](../03-deployment/stage-02-trust/procedures/offline-root.md) guides, together with the
implementation bindings. Their provenance supports the captured scope; it does not establish a
complete live inventory, tested isolation, issuer recovery or owner acceptance of every service.

## Migration coverage review

The migration census compared the 15 tracked predecessor models, 324 tracked documentation paths
and the tracked Tier 0, Tier 1, Tier 2 and Shared files at the deployment base. It found all 63
preserved files matched their recorded hashes and confirmed the existing deletion entry. The
original checkout's Git status command could not enumerate a working tree. This census compares
tracked paths and the preservation snapshot. Nine tracked paths in the inspected source scope
differed from the base; the original checkout remains the owner of its working changes.
The inventory is retained under `.tmp/skyview/migration-source-census.json`.

All deployment, operations and tracked IaC paths are present on the foundation worktree. Of the 49
former architecture chapters, 39 have corresponding paths in
[capability references](../08-reference/capabilities/README.md). Historical connected-model,
analysis, comparison and verification pages are accounted for in the retirement audit above.
Operator procedures and reference illustrations retain their own paths. Project-specific source,
credentials, addresses, catalogues and runbook steps remain with their current implementation
owners. The model captures the decisions those inputs must respect.

| Retained source | Native owner | Recovered meaning |
| --- | --- | --- |
| [Lab design](../08-reference/capabilities/04-hosting/04-lab-environments.md), [Stage 10](../03-deployment/stage-10-lab-environments/README.md) | [Lab environment specification](../../architecture/models/specification/HomelabLabEnvironmentSpecification.sysml) | Scoped tenant access, qualified allocations and protected lifecycle execution, with explicit retirement and retention authorization |
| [Firewall policy](../08-reference/capabilities/05-networking/01-firewall-policy.md), [rollout](../03-deployment/foundation/network/firewall.md) | [Network policy](../../architecture/models/architecture/logical/platform/HomelabNetworkPolicy.sysml) | Protection zones separate from tier ownership, exact listener admission, established replies and independent enforcement observations |
| [D-041](../07-decisions/README.md#d-041), [Tier 1 delivery](../08-reference/tier-1-delivery.md) | [Delivery integration](../../architecture/models/architecture/functional/HomelabDeliveryIntegration.sysml) | Disjoint application and protected source authority, exact observed release acceptance and the unselected direct trusted-CI alternative |
| [Certificate authority](../08-reference/capabilities/08-cryptography/01-certificate-authority.md), [secret consumption](../08-reference/capabilities/08-cryptography/08-secrets.md) | [Certificate enrollment](../../architecture/models/architecture/functional/HomelabCertificateEnrollment.sysml), [secret access](../../architecture/models/architecture/functional/HomelabSecretAccess.sysml) | Scoped certificate enrollment and secret retrieval with separate refusal paths |
| [Windows compatibility](../08-reference/capabilities/09-identity/01-windows-integration.md) | [Identity capability](../../architecture/models/architecture/logical/HomelabCapabilityArchitecture.sysml) | Optional service interoperability and domain extension preserve primary directory authority and independent Control startup |
| [Independent monitoring](../03-deployment/stage-06-secrets/procedures/independent-monitoring.md) | [Independent health capability](../../architecture/models/architecture/logical/HomelabCapabilityArchitecture.sysml), [planned notification assessment](../../architecture/models/verification/HomelabTrustAndEvidenceVerification.sysml) | Target alerts and an independently observed detector heartbeat |

The intake audit located native owners for source admission, consumer authenticity, recovery,
non-bypass enforcement, HTTP and CONNECT outcomes, the HTTPS bootstrap clone, the reference cache
pair and the verified publication worker. Current site routing, recovery custody and proxy behavior
remain separate acceptance work. Earlier dated verification results continue to identify the inputs
on which they were observed.

## Facts and decisions carried forward

| Claim | Provenance and status |
| --- | --- |
| The kit selects Proxmox, Terraform and Ansible; its Kubernetes node-OS implementation is Talos | [Repository front door](../../README.md), [code layout](../04-development/code-layout.md), and tier-local Kubernetes Terraform roots. Repository implementation selection; no claim of a commissioned live site. |
| The ordinary policy proxy/cache is owned by Tier 2 | [Tier 2 cache root](../../tier-2/terraform/deployments/cache/main.tf), [cache role](../../tier-2/ansible/roles/cache_proxy/tasks/main.yml). Source-backed ownership and implementation binding. |
| The Squid policy combines consumer, domain and port restrictions, then denies unmatched access | [Squid template](../../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2). Source inspection establishes the configured policy shape, not independent firewall enforcement. |
| CONNECT preserves end-to-end TLS and does not provide content scanning/cache inspection | [Proxy/cache reference](../08-reference/proxy-cache.md) and template. Retained implementation behavior, distinct from optional staged publication. |
| Publisher/package trust remains a consumer obligation | [Package policy](../../shared/ansible/roles/baseline/tasks/package_policy.yml) and [implementation checks](../../tests/test_tier_cache_policy.py). Source-backed controls; no site test result inferred. |
| Tier 0 operating/recovery independence | User-authorized intent and [tier ownership reference](../08-reference/capabilities/02-organization/01-tier-ownership.md#dependency-rule). Native operating and recovery scopes are captured; commissioned-site fulfillment remains unverified. |
| Lab, Services and Control are desired KaaS role names | User-authorized to-be convention. Existing input names such as `platform` were not renamed or represented as deployed role names. |
| Offline root and recovery custody is separate from connected service runtimes | [Existing custody procedures](../03-deployment/stage-02-trust/README.md) and [offline root script](../../tier-0/scripts/offline-root.sh). Retained procedure boundary; no physical custody acceptance claimed. |

## Limits and follow-up

No old satisfaction assertion or dated pass was imported as proof of the new design. The brownfield
slice is repository-observed; deployed inventory, running topology and service independence remain
unverified. Recovered intake scenarios now have native owners and planned assessment; further detail
requires current sources, typed traces and applicable checks, rather than restoring the retired tooling.

The connected native baseline and real exported system views are deliberately modest. Follow
[verification](verification.md) for missing acceptance inputs and [publication](publication.md) for
browser/CLI parity, graphical proposal and hosted-CI gaps.

The focused retained-diagram runs also found existing failed test methods in
`tests/test_tier_deployment_views.py`:

- `DeploymentViews.test_deployment_resource_views_account_for_the_selected_starter_hosts`:
  Stage 2's illustrated issuer text occurs twice, and Stage 5's optional directory examples are
  commented in the fresh foundation inputs. The old inventory/figure count assertion disagrees.
- `DeploymentViews.test_operating_reference_aggregates_keep_the_owned_guest_names`:
  the protected-logging figure repeats `log-1` in its descriptive text, while the test counts one.
- `DeploymentViews.test_every_deployment_diagram_declares_scope_and_traceable_links`:
  Stage 3 figures 2/3 lack implementation-source links in their first caption paragraphs. The checker
  now recognizes explicit ceremony/integration/approval scope labels but retains its source-link gate.

These failures remain visible. Before the capability-reference relocation, eight relevant
guide/SVG/input/inventory files and both retained assertion bodies matched the original checkout's
normalized LF SHA-256 hashes. The relocation repairs paths, not those underlying deployment assertions.
Only retired cache-view selections were removed from those methods. The local run
artifact `.tmp/retained-failure-provenance.json` records that comparison; it is not published evidence.
No unrelated trust, Identity or protected-logging procedure was rewritten to make the tests pass.

Runtime rechecks are incomplete: the cached Linux Squid executable cannot start because
`libnettle.so.8` is unavailable, and the existing AlmaLinux environment lacks APT/dpkg tooling.
The preserved native Squid/APT scenario tests are therefore blocked/skipped, not passed. No site,
hardware, authentication-under-outage or recovery experiment was performed.
