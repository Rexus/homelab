# Model bindings and versioned baselines

SysML owns accepted intent; IaC and configuration own realization; checks own observed evidence.
A binding connects those owners without generating expected design from the implementation.

## Contents

- [Initial bindings](#initial-bindings)
- [Baseline contract](#baseline-contract)
- [Change review](#change-review)

## Initial bindings

| Model identity | Implementation owner | What the binding establishes |
| --- | --- | --- |
| `HL-PRODUCT-SQUID` | [cache_proxy role](../../tier-2/ansible/roles/cache_proxy/tasks/main.yml), [Squid template](../../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2) | Repository-selected policy proxy; not proof of running instances or complete logical intake realization |
| `HL-INTAKE` | [Software Intake deployment](../03-deployment/stage-01-software-intake/README.md), [consumer package policy](../../shared/ansible/roles/baseline/tasks/package_policy.yml) | Procedure and consumer-control owners; source defaults do not prove every client's accepted policy or enforcement |
| `HL-PRODUCT-CACHE-EXAMPLE`, `HL-PRODUCT-CACHE-LISTENER` | [Example VM inputs](../../tier-2/terraform/deployments/cache/terraform.tfvars.example), [cache settings](../../tier-2/ansible/group_vars/cache.yml.example), [listener](../../tier-2/ansible/roles/cache_proxy/tasks/keepalived.yml), [storage lifecycle](../../tier-2/ansible/roles/cache_proxy/tasks/storage.yml) | Selected example membership, active-owner listener and optional dedicated disks; no fixed system-wide count, replicated cache data or measured failover |
| `HL-PRODUCT-PUBLICATION` | Tier 1 [acquisition](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/source.yml), [scan](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/scan.yml), [publication](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/publish.yml) and [quarantine](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/quarantine.yml) | Distinct optional verified-publication implementation; its gates are not features of the Tier 2 proxy or proof of current malware-definition qualification |
| `HL-PLATFORM`, `HL-PRODUCT-PROXMOX`, `HL-HARDWARE` | [Guest VM module](../../tier-2/terraform/modules/vm/main.tf), [foundation procedure](../03-deployment/foundation/README.md) | Repository-selected execution, disk and attachment owners; the native accepted three-host allocation is to-be intent, not discovered devices, commissioned capacity or failure-domain proof |
| `HL-KAAS-LAB`, `HL-KAAS-SERVICES`, `HL-KAAS-CONTROL` | [Kubernetes authority](../08-reference/capabilities/04-hosting/03-kubernetes.md), tier-local node roots in [Tier 0](../../tier-0/terraform/deployments/kubernetes/machines.tf), [Tier 1](../../tier-1/terraform/deployments/kubernetes/machines.tf) and [Tier 2](../../tier-2/terraform/deployments/kubernetes/machines.tf) | Existing separate-authority inputs support the accepted three-member topology; native placement allocates nine members across three hosts, while migration enforcement, endpoints and surviving capacity remain unqualified |
| `HL-CFG-PLATFORM-TYPE`, `HL-THREE-HOST-CONFIGURATION` | [Configuration contract](../../architecture/models/platform/PlatformConfiguration.sysml), [selected baseline](../../architecture/models/configurations/ThreeHostBaseline.sysml), existing [Tier 0 example](../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example) | Reusable native count/vector constraints and the selected three-host specialization; no automatic configuration-to-IaC synchronization or qualified worker/OSD inventory is established |
| `HL-PRODUCT-CEPH` | [RBD CSI profile](../../shared/ansible/roles/cluster_platform/templates/ceph-rbd.yml.j2), [storage qualification](../../shared/ansible/roles/cluster_platform/tasks/storage.yml) | Consumers of an existing Ceph pool; they do not commission the proposed replicated block service or establish its pool settings, host placement, durable flushes or degraded capacity |
| `HL-PRODUCT-IDP-DB`, `HL-PRODUCT-INVENTORY-DB` | [Control CNPG template](../../tier-0/ansible/roles/control_applications/templates/database.yml.j2), [defaults](../../tier-0/ansible/roles/control_applications/defaults/main.yml) | Per-product databases with three-instance defaults and Kubernetes-host anti-affinity; synchronous durability and failover-quorum settings are absent here, and physical placement, fencing and client commit behavior remain unqualified |
| `HL-PRODUCT-VAULT-RAFT` | [Control Vault values](../../tier-0/ansible/roles/control_applications/templates/vault-values.yml.j2), [seal guards](../../tier-0/ansible/roles/control_applications/tasks/vault-seal.yml) | Existing Raft and three-replica defaults with selectable seal inputs; dedicated member volumes, physical separation, flush/quorum behavior and independent unseal still require qualification; no seal migration is selected |
| `HL-MANAGEMENT`, `HL-UC-FOUNDATION`, `HL-VC-FOUNDATION` | [Bootstrap](../03-deployment/foundation/bootstrap/README.md), [offline alternative](../03-deployment/foundation/bootstrap/step-3e-bootstrap-offline.md), [host-security health](../../shared/ansible/roles/host_security/tasks/health.yml) | Procedure and time-client check owners; independently usable DNS/time, retained inputs, access and accepted handoff still require site qualification |
| `HL-NETWORK-ENFORCEMENT` | [Endpoint policy](../08-reference/capabilities/05-networking/01-firewall-policy.md), [foundation acceptance](../03-deployment/foundation/network/firewall.md), [host policy](../../shared/ansible/roles/host_security/tasks/main.yml) | Scoped enforcement responsibility; no claim that guest attachment, host configuration or proxy ACLs establish complete gateway/workload/no-bypass coverage |
| `HL-REQ-NETWORK-ADMISSION` | [Firewall rules and tests](../08-reference/capabilities/05-networking/01-firewall-policy.md), [foundation rollout](../03-deployment/foundation/network/firewall.md) | Actual zone paths, listeners, enforcement points, address families and negative observations are selected and checked for the commissioned site |
| `HL-UC-LAB-ENVIRONMENT` | [Stage 10](../03-deployment/stage-10-lab-environments/README.md), [Tier 2 lab root](../../tier-2/terraform/deployments/lab), [workload-cluster root](../../tier-2/terraform/deployments/kubernetes) | Existing distinct operator paths. Allocator scope, tenant isolation, protected execution and retirement remain to be qualified for a chosen runtime |
| `HL-DIRECTORY`, `HL-IDP` | [Identity deployment](../03-deployment/stage-05-identity/README.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | Separate directory/provider responsibilities and source owners; per-site authorization, TLS and member-loss acceptance remain open |
| `HL-UC-SERVICE-ACCESS` | [Service access design](../08-reference/capabilities/09-identity/README.md#service-access), [firewall policy](../08-reference/capabilities/05-networking/01-firewall-policy.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | The named listener, identity validation and service-local authorization have separate owners. Actual endpoints, route enforcement and allow/deny evidence remain site work |
| `HL-CERTIFICATES`, `HL-SECRETS`, `HL-KEY-PROTECTION` | [Issuer](../../tier-0/ansible/roles/openxpki/tasks/main.yml), [secret service](../../tier-0/ansible/roles/vault/tasks/main.yml), [key-provider procedure](../03-deployment/stage-02-trust/README.md) | Existing implementation and custody choices to reconcile with logical roles; no universal HSM selection or proof of independent recovery |
| `HL-HSM-REMOTE-EXAMPLE` | [Provider VM inputs](../../tier-0/terraform/deployments/hsm/terraform.tfvars.example), [remoting role](../../tier-0/ansible/roles/hsm_remote), [remoting procedure](../03-deployment/stage-02-trust/procedures/pkcs11-remoting.md) | Optional reference endpoints, restricted pinned SSH and host-local tokens. Accepted key identity, commissioning and observed recovery remain site evidence |
| `HL-USB-HSM-SERVICES`, `HL-VC-USB-SIGNING-API` | [USB key services](../08-reference/capabilities/08-cryptography/04-usb-hsm.md), [optional OpenBao signing](../03-deployment/stage-06-secrets/step-11b-openbao.md), [scoped policy template](../../tier-0/ansible/roles/vault/templates/openbao-signing-policy.hcl.j2), [OpenBao fixtures](../../tests/test_tier_openbao_signing.py) | The optional API has its own authorization, audit and state recovery. The policy template and isolated fixtures cover bounded behavior. Device and original-key recovery and commissioned API acceptance remain separate checks |
| `HL-OFFLINE-CA-CEREMONY`, `HL-VC-OFFLINE-CA-CEREMONY` | [Offline root procedure](../03-deployment/stage-02-trust/procedures/offline-root.md#sign-a-subordinate), [external directory CA](../08-reference/capabilities/08-cryptography/01-certificate-authority.md#trust-hierarchy), [offline-root fixtures](../../tests/test_tier_offline_root.py) | The selected issuer's CSR, approval, returned chain and original trust anchor have separate checks. Root and issuer private keys retain their separate owners |
| `HL-RUNTIME-TRUST`, `HL-VC-TLS-SERVICE-PEER` | [Hosting runtime trust](../08-reference/capabilities/04-hosting/01-runtime.md#figure-runtime-service-trust), [CA acceptance evidence](../05-operations/03-cryptography/certificate-authority.md#acceptance-evidence), [Control application health tasks](../../tier-0/ansible/roles/control_applications/tasks/health.yml) | Follow an issued leaf into the selected TLS endpoint and its scoped peer check. Application health observations cover the configured probes. Correlation, refused peers and pending/refused enrollment require the native case's evidence |
| `HL-SOURCE-REVIEW`, `HL-RECONCILIATION` | [Development platform](../../tier-1/ansible/roles/development_platform/tasks/main.yml), [delivery platform](../../tier-1/ansible/roles/delivery_platform/tasks/main.yml) | Implementation owners for recovered logical delivery responsibilities; commissioning and writer-authority acceptance remain site work |
| `HL-ARTIFACT-REGISTRY` | [Artifact supply design](../08-reference/capabilities/10-delivery/01-artifact-supply.md), [Harbor installer](../../tier-1/ansible/roles/delivery_platform/tasks/harbor.yml) | Registry custody and scoped retrieval are separate from release approval. The repository has a single-instance Harbor installer. Site qualification and distribution acceleration remain open |
| `HL-DELIVERY-SOURCE-BOUNDARIES`, `HL-FN-ASSESS-RELEASE` | [D-041](../07-decisions/README.md#d-041), [promotion authority](../../tier-1/scripts/promotion_authority.py), [Flux observation](../../tier-1/scripts/promotion_flux.py) | The accepted application revision, observed target and its service probes are separate from publication. Site source and writer separation require actual credential and policy checks |
| `HL-UC-CERTIFICATE-ENROLLMENT`, `HL-UC-SCOPED-SECRET-ACCESS` | [Certificate authority](../08-reference/capabilities/08-cryptography/01-certificate-authority.md), [secret consumption](../08-reference/capabilities/08-cryptography/08-secrets.md), [issuer](../../tier-0/ansible/roles/openxpki/tasks/main.yml) | Configured clients, enrollment policy, scoped access and verified refusal paths remain implementation and site checks |
| `HL-PROTECTED-LOGGING`, `HL-RECOVERY`, `HL-INDEPENDENT-HEALTH`, `HL-TELEMETRY` | [Receiver](../../tier-0/ansible/roles/syslog_ng/tasks/main.yml), [independent backup](../../tier-0/ansible/roles/logging_backup/tasks/main.yml), [health](../../tier-0/ansible/roles/infrastructure_monitoring/tasks/main.yml), [telemetry](../../tier-1/ansible/roles/observability_platform/tasks/main.yml) | Source-backed responsibilities; protected originals, approved copies, failure independence and clean-target recovery require their own acceptance |
| `HL-HEALTH-HEARTBEAT` | [Independent monitoring](../03-deployment/stage-06-secrets/procedures/independent-monitoring.md), [heartbeat role](../../tier-0/ansible/roles/infrastructure_monitoring/tasks/heartbeat.yml) | Qualify the observer, notification route and acknowledgment owner for target failures and detector loss |
| `HL-REQ-CONTROL-AUDIT-RECEIPT` | [Logging pipeline](../08-reference/logging-pipeline.md#commit-and-failure-boundaries), [Vault audit configuration](../../tier-0/ansible/roles/control_applications/tasks/vault.yml) | The existing transport-release and asynchronous checkpoint path lacks a producer-visible durable receipt. Each applicable API needs a qualified terminal outcome, protected intake receipt and gate on its actual success response. The repository's local Vault audit configuration does not establish that gate. |
| `HL-ALLOC-TELEMETRY-INGEST-SERVICES`, `HL-ALLOC-TELEMETRY-ANALYSIS-SERVICES` | [Observability design](../08-reference/capabilities/11-operations/03-observability.md), [Tier 1 observability role](../../tier-1/ansible/roles/observability_platform/tasks/main.yml) | Services KaaS hosts central ingestion and analysis. Tier-local collection and independent Tier 0 logging and health keep their own boundaries |
| `HL-INVENTORY` | [Integrated reference](../08-reference/capabilities/03-reference-platform.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | Repository-observed inventory/IPAM authority in Tier 0; records are not live discovery, firewall configuration or an independent recovery copy |
| `HL-UC-CAPACITY`, `HL-UC-PLATFORM-BASELINE`, `HL-UC-NODE-MAINTENANCE` | [Provisioning authority](../08-reference/capabilities/04-hosting/02-provisioning.md), [cluster authority](../08-reference/capabilities/04-hosting/03-kubernetes.md), [Tier 1 node root](../../tier-1/terraform/deployments/kubernetes/machines.tf) | Source-backed change responsibilities plus accepted consumer sizing and protected-baseline boundaries. Existing combined VM/Talos roots are operator paths, not a qualified delegated interface; capacity-policy enforcement and restricted credentials remain implementation work |
| `HL-UC-RELEASE`, `HL-REQ-CHANGE-AUTHORITY`, `HL-REQ-CHANGE-STATE` | [Controller responsibilities](../08-reference/capabilities/10-delivery/02-controllers.md), [approval binding](../08-reference/capabilities/10-delivery/04-approval-controls.md) | Exact-content/target/base/identity authorization, single writer and accepted-state custody are design contracts; the reference procedure does not prove commissioned enforcement or an executed denial/recovery test |
| `HL-TRUST-PUBLICATION` | [Public trust publication](../08-reference/capabilities/08-cryptography/01-certificate-authority.md#revocation-and-publication-availability), [issuer role](../../tier-0/ansible/roles/openxpki/tasks/main.yml) | Separate issuance and signed-public-object availability/freshness responsibilities; no new CA, qualified public endpoint or runtime result is inferred |

These are external navigation bindings, not another semantic inventory. Native allocations own the
function/logical/product mappings. The preserved `HL-PRODUCT-SQUID` is a generic selected-product role;
its separate reference-example context does not create an additional commissioned proxy or change
that role's identity. Do not combine those selection contexts into a claimed running inventory.

The [platform product model](../../architecture/models/platform/PlatformProductArchitecture.sysml)
owns host/member allocations and the Ceph proposal; the
[Control product model](../../architecture/models/control-services/ControlServicesProductArchitecture.sysml)
owns the per-service persistence realization and its gaps. Existing local guest-disk observations
remain distinct from that proposal. Neither a shared volume backend nor the Tier 1 Grafana database's
settings establish the Control databases' native commit contract.

Generic logical/product populations consume native parameters rather than A/B/C constants.
[ThreeHostBaseline](../../architecture/models/configurations/ThreeHostBaseline.sysml) owns the
selected counts, named subsets and baseline stateful placements; product allocations preserve their
existing identities. Ceph host selection uses ascending `storageHostIndices`, with aligned OSD/copy
vectors and per-host OSD collections. The selected OSD and worker counts remain unknown. Illustrative
twenty-host eligibility and two-host rejection are analytical screens, not commissioned alternatives
or evidence that existing Terraform/Ansible inputs implement the full configuration contract.

Candidate intake fixtures are [proxy policy](../../tests/test_tier_cache_policy.py),
[Squid/APT retrieval](../../tests/test_tier_intake_product.py) and [package policy](../../tests/test_tier_package_policy.py).
The [native cases](../../architecture/models/software-intake/SoftwareIntakeVerificationCases.sysml) own
their subjects, objectives and acceptance variants. Fixture paths do not establish an executable
case binding or a fresh result. [Publication-worker fixtures](../../tests/test_tier_intake_pipeline.py)
and [repository fixtures](../../tests/test_tier_intake_repositories.py) similarly exercise a bounded
implementation scope, not deployed isolation, general malware coverage or the complete logical supply chain.

The [operating](../../architecture/models/resilience/HomelabVerificationCases.sysml) and
[recovery](../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml) case families
remain planned site assessments without runner/evidence bindings. Introduce a machine-readable
binding only when a real check consumes it, preserving the exact native target and coverage. Do not
duplicate model allocations or acceptance text in that adapter, or treat path existence as verification.
This includes `HL-REQ-CONTROL-WRITES`, `HL-REQ-KAAS-HOST-LOSS` and
`HL-REQ-CONTROL-LAB-INDEPENDENCE`, assessed by the native `HL-VC-CONTROL-WRITES`,
`HL-VC-KAAS-HOST-LOSS` and `HL-VC-CONTROL-LAB-LOSS` cases. No implementation or outage assessment
of these new obligations is claimed; dataset-specific coverage extends beyond PostgreSQL and Vault.
`HL-VC-CONFIGURATION` and its native baseline-coverage dependency assess configuration predicates
separately through [check_configurations.py](../../scripts/skyview/check_configurations.py) and its
[input vectors](../../scripts/skyview/configuration-cases.json). The adapter invokes the native formulas;
JSON supplies examples and expected outcomes, not another policy model. Current run status belongs
in [verification](verification.md#configuration-screening), not an inferred pass from example IaC or
the generated configuration view.

## Baseline contract

The new branch begins at `f69366a60e9c97d07e34c0b159f9cf1ca28b3915` from
`feat/private-cloud-instance-model`, matching its origin ref when inspected on 2026-12-05.
The original checkout remains on that branch. Existing uncommitted changes were copied into the
new checkout and an external preservation snapshot before retirement. See [migration](legacy-migration.md).

An engineering baseline is a reviewed Git commit plus model/library/tool pins and any selected site
configuration/evidence revisions. This working foundation is uncommitted until explicitly handed off.
Do not call a dirty tree a released baseline. Publication records per-file source/layout hashes so a
dirty working tree remains distinguishable from its parent commit. Deployment records keep their
existing ownership and do not become architecture evidence merely through a new link.

## Change review

Start with affected scenarios and native identities. Inspect both consumers and providers, boundary
interfaces, allocations, verification targets and retained evidence. Update accepted intent before
changing modeled behavior; keep implementation-derived observations separate so disagreement remains
visible. Review untraced implementation as well as existing bindings. Revalidate complete imports and
republish only affected views, then execute appropriate implementation checks.

For a graphical proposal, retain its origin commit and source hashes; compare against current Git
before applying changes. Refuse stale/ambiguous replacement, preserve identity and relationship kinds,
then validate and regenerate. Source-byte preservation alone does not establish safe semantic editing.
