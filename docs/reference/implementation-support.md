# Implementation support

Design options describe valid arrangements, not automatic installer coverage.
[Software intake](../deployment/stage-01-software-intake/README.md) is a separate early
capability; it grows into retained repositories and OCI supply without becoming
a foundation prerequisite installer or a dependency on later Harbor deployment.
[Foundation prerequisites](../deployment/foundation/README.md) precede the
[numbered capability stages](../deployment/README.md).
The [repository map](../deployment/README.md#repository-locations) identifies the
working checkouts; Shared helpers do not own the tier deployments they execute.

## Contents

- [Stage coverage](#stage-coverage)
- [Detailed coverage](#detailed-coverage)
- [Tier 1 Flux evidence](#tier-1-flux-evidence)

<a id="first-six-stages"></a>

## Stage coverage

**This is a staged installation, not a zero-touch appliance.** Native installers
and explicit commissioning contracts cover the selected capability paths below.
Offline tests do not accept a live installation, failover or full restore. Satisfy
each prerequisite before proceeding; empty manifests do not meet a stage gate.

| Stage | Supplied path | Commissioning, qualification and optional gaps |
| --- | --- | --- |
| [1: Software intake](../deployment/stage-01-software-intake/README.md) | Tier 2 Squid/keepalived and bootstrap/host consumers | Independent initial supply, approved client/source policy and live proxy/takeover acceptance; Windows client configuration and acceptance are manual; verified publication is Stage 2 option 15b, OCI supply is Stage 7 |
| [2: Cryptographic trust](../deployment/stage-02-trust/README.md) | Pinned offline ORCA kit and explicit root ceremonies, signed repository/package-pin preparation, software issuer/SoftHSM2, portal CSR, native USB/provider profiles for YubiHSM 2 and PicoHSM, original-key issuer operations and optional restricted PKCS#11 remoting; option 15b installs verified publication | Physical/offline custody, independently approved repository key and package set, approved middleware and original keys, matching recovery domains and live checks; application signing API is a separate Stage 6 option, ACME adapter qualification remains separate |
| [3: Protected logging](../deployment/stage-03-logging/README.md) | Receiver VM/disks, central producer catalogs, derived CSRs/source ACLs, infrastructure-PKI enrollment/resume, optional encrypted independent authority, native forwarding/acceptance, NAS checkpoints and backup recipes | Separate CA approval, qualified issuer/profile bundle, NAS/accounts/snapshots, device-native forwarding and live fault/restore evidence; missing external source heartbeats are reported as a monitoring gap |
| [4: Kubernetes](../deployment/stage-04-kubernetes/README.md) | Node bootstrap, reusable native CNI/CSI/TLS/ingress/database/Flux recipes, SOPS gates and protected cluster-source collection | Independent private API endpoint, qualified storage, approved Git/images and imported leaf certificates or qualified external enrollment; live audit/persistence/recovery tests |
| [5: Identity](../deployment/stage-05-identity/README.md) | FreeIPA pair, Keycloak/database installation, LDAP federation, workstation PAM, client-scoped WebAuthn, local TPM enrollment and SSH issuer tools, [administrator proof and diagnostic permits](../deployment/stage-05-identity/procedures/administrator-elevation.md), guarded API OIDC rollout, PKCE CLI and namespace RBAC | Offline identity-CA signing, approved software, supervised enrollment and TPM evidence, OIDC callback, administrator browser, protected exchange, signing custody, listener and revocation rollout, live session and grant integration, PAM and sudo enforcement, trusted leaf/replication credentials and real human login/denial, group removal and replica recovery tests. Root-shell requests are assessment only. |
| [6: Secrets](../deployment/stage-06-secrets/README.md) | Cluster or VM HashiCorp Vault, audit/OIDC, configurable seals, control tools/monitoring and independent backups; optional separate OpenBao external-key signing API | Protected initialization/unseal, independent key/state custody and live access/restore tests; native Vault PKCS#11 requires a qualified licensed artifact. OpenBao never migrates Vault; hardware/session failover needs separate qualification |
| [7: Delivery](../deployment/stage-07-delivery/README.md) | Independent Tier 1 Cilium/Flux bootstrap, native pinned service exports, Spinnaker/SQL/Redis lifecycle, Harbor, promotion pipeline/worker and external source maintenance; explicit Argo CD/direct alternatives | Separate sources/identities, real encrypted payloads and custody; live fresh install, adoption, approval bypass, migration, drift, upgrade and full recovery remain required |
| [8: Observability](../deployment/stage-08-observability/README.md) | Kubernetes or seven-VM native signal/query services and Netdata parents/agents; Tier 0 infrastructure polling/export remains separately owned | Qualified placement, capacity, storage/kernel settings, scoped certificates/search roles, private Netdata stream keys and administrator access; approved projections and live outage/denial/restore tests |
| [9: Development platform](../deployment/stage-09-development/README.md) | Native GitLab/runner charts and data-service VMs; standalone VM option with OIDC, encrypted scheduled backups and controller-driven initial access/recovery; Tier 0 runner/Vault CI | Qualified matching packages/images, scoped storage, approved identity clients and runner protection; live SSO, CI, state continuity and isolated restore acceptance |
| [10: Lab environments](../deployment/stage-10-lab-environments/README.md) | Tier 2 VM/cluster/platform lifecycle, bounded application/RBAC/quota/policy recipe, scoped OTel collection and opt-in public HTTPS | Approved application image/SDK, DNS/TLS and live boundary/restore tests; automatic tenant allocation, expiry and a portal remain separate integrations |

The independent cluster API endpoint and prepared storage are explicit prerequisites,
not resources silently created by the cluster root. Tier 0 supplies an optional separate
[API gateway](../deployment/stage-04-kubernetes/procedures/api-endpoint.md) setup;
existing qualified services remain valid. [Storage prerequisites](../deployment/foundation/storage/README.md)
use existing native interfaces, not an added gateway. Product configuration/renderers live in
the owning tier's Ansible recipes; Shared supplies reusable execution and Flux payload rendering.
Selected fresh Tier 1 Kubernetes services are installed by Flux from real exported payloads.
Other tiers' owned `clusters/` directories retain their stated integration scope; empty starters
are not installers.
For the VM deployments, Terraform attaches disks and Ansible prepares the guest filesystems/mounts;
intake, logging and the issuer reuse Shared's guarded data-volume role. NAS client mounts belong to
the consuming recipe; NAS-side exports, permissions, snapshots and independent backup custody
remain external storage prerequisites.
Retain one values/resource owner when transferring a release to a delivery controller.

## Detailed coverage

| Stage | Capability | Repository support |
| --- | --- | --- |
| Foundation | Proxmox, physical network, guest SDN, optional HA, firewall | Operator procedures; no complete host/network installer. Selected existing-guest HA resources and affinity rules have a [Tier 0 Ansible recipe](../operations/01-hosting/proxmox-ha.md); cluster membership, storage and fencing remain prerequisites |
| Foundation | Approved VM templates | Tier 0 publication root and local/CD commands; shared consumer references |
| 1 option 8b; reused later | Linux host controls | Shared native SSH/chrony/firewalld/audit role with tier-local guarded recipes and site-owned allowlists after the target service VMs exist; no universal egress or appliance installer |
| Foundation | Storage interfaces | Commissioned NAS/file storage and existing S3-compatible endpoints where required by consumers; qualification and handoff contracts only. No storage gateway/NAS/RGW installer or inferred HA/WORM |
| 1 | Controlled proxy/cache | Tier 2 ordinary cache VMs, Squid/keepalived with scoped ACLs, source-respecting cache policy, structured access events and native consumer verification defaults; independent bootstrap supply required |
| 2 option 15b | Verified repository/artifact supply | Tier 1 `intake` VM/disks after issuer acceptance, with persistent local audit records until Stage 3 enrollment; managed blank-disk XFS/ext4 initialization, UUID mount and filesystem growth; native reposync/debmirror acquisition, copied-content verification, bounded ClamAV assessment, private quarantine/holds, read-only Nginx publication and serialized scheduling. Existing data is preserved; missing declared volumes fail. Supplied for EL10 and Debian-family hosts; current feature-compatible tools, definitions, TLS/keys and live acceptance required. No VM guest-filesystem scanner, OCI/Trivy installer, HA or patch rollout |
| 2 | Root/issuer trust and custody A/B | Tier 0 native runtime, pinned software/PKCS#11 policy builder, encrypted-key/CSR and SoftHSM2 recipes; public ceremony live-image build and optional NIC-less sessions; optional native FIDO2/PIN/touch disk unlock with retained passphrase recovery; retained offline ORCA kit with local CRL maintenance, encrypted backup, receipt and success-only shutdown. Public-CRL deadline monitoring and separate Proxmox identities preserve the custody boundary. The issuer hosts read-only publication with an optional stable HTTP alias; independent publication replicas/HA are not provisioned. Image/hardware boot, effective permissions, independent alert delivery, ceremonies and recovery require live qualification; ACME adapter qualification remains separate |
| 2 | C: USB provider pool | Tier 0 VMs/native USB attachment, YubiHSM 2 or PicoHSM middleware, original-key issuer binding; optional native p11-kit/SSH listeners and client modules, scoped source/key access, serial/SSH/SPKI pins and sign/verify checks. Guarded same-key issuer prepare/apply/rollback supports single-device growth, including an explicit one-endpoint transition. Device backup/replication and session failover remain custody/application contracts, not automatic token clustering |
| 2 | D: Network HSM | Vendor appliance is an existing interface; selected client packages/configuration and provider inspection use the native provider role. Authenticated appliance commissioning and application HA remain product-specific |
| 3 | Protected security logging | Tier 0 VM/disk root, guarded UUID mount, central producer catalog and derived source bindings; native infrastructure-PKI enrollment/resume or an explicit independent/provided authority; Shared Linux forwarding and retained-event acceptance. Tier 0 NAS checkpoints, audited file views and independent restic backup recipes retain their own selected scope. Approved field-copy publication and scoped mTLS push feed later search without original-archive access. Separate CA approval, NAS-owned snapshots/access audit and live fault qualification remain prerequisites. Replicated intake and locked-storage enforcement remain separate variants |
| 5 | Directory authority | Tier 0 foundation VM pair and FreeIPA CSR/pause/completion recipe with explicit CA replica; offline signing, chain checks and live replica/failure acceptance remain operator work |
| 5 | Identity federation / OIDC | Tier 0 native Keycloak/database release, FreeIPA LDAP integration, consumer clients and serial Talos 1.13 API OIDC rollout from tier-owned plans; secret/certificate custody and live acceptance remain operational work |
| 5 | [Controlled host administration](../deployment/stage-05-identity/README.md#20c-authorize-administrator-actions-on-the-target) | Tier 0 verifies the administrator credential. Shared prepares PAM, sudoers and the selected [target receipt client](../engineering/audit-receipts.md#prepare-an-enforcing-target). The host gates one-use release and confirms observed session closure separately. Operator custody, actual enforcement, protected exchange, durable storage and live witness qualification remain site work. |
| 5 | [Access withdrawal and credential loss](../operations/identity-withdrawal.md) | Tier 0 assesses approved path windows and recovery evidence locally. Separately authorized tools withdraw Keycloak credentials and online sessions, retire broker approvals and terminate a selected Linux SSH login. Site owners must reconcile the full inventory, verify every consumer and tunnel, and demonstrate timely closure and restoration. |
| 4/7/10 | Independent cluster nodes/bootstrap | Each tier owns a Kubernetes Terraform root, currently Talos; retained template or fresh signed ISO/unique TPM installation, optional TPM-bound system volumes, network-only static NoCloud, native proxy/DNS/time/mirror patches and optional pool labels; no autoscaler |
| 4/7/10 | Private API gateways | Tier 0 separate `cluster-endpoint` VM pair with native HAProxy/Keepalived and per-cluster VIP/backend inputs; no public edge dependency, TLS termination, quorum or fencing claim |
| 4/5/6 | Cluster add-ons and control services | Tier-owned platform/application recipes and inputs; Shared native chart execution and product gates. Empty GitOps starters are not the executing path |
| 6 | Dedicated secret-service VM | Tier 0 Vault root/role; controller API audit/OIDC; Shamir, configured Transit or qualified Enterprise PKCS#11; no automatic seal migration |
| 6 option 11b | Independent signing API | Separate named environment/state through the existing VM root; approved OpenBao/plugin artifacts, native HSM clients, Raft/TLS, audit/OIDC, original external-key mappings, exact certificate-auth signing policies and independent snapshots. Native RSA-PSS/P-256 software-token integration tested; actual Yubi/Pico mechanisms, three-member/device failover and recovery remain target acceptance |
| 6 | Independent monitoring | Optional Tier 0 VM provisioned through the original foundation root, or accepted existing host; native Netdata, scoped Proxmox/Redfish polling and independent alerts outside observed clusters |
| 6 | Audit and recovery transport | Tier 0 GET-only retained NetBox change collection plus native Vault snapshot authentication and encrypted original-input/media copies. The accepted-plan recovery recipe restores Kubernetes Vault Shamir Raft and NetBox media through native adapters; original shares remain in controller-only external custody. Independently commissioned source shares, destinations and keys remain required |
| 7 | Delivery controller | Independent Tier 1 Flux owns selected Kubernetes services, including Flux and native Spinnaker; Spinnaker promotes separate application Git and observes read-only. Native TLS, SQL/Redis, schema, repository/backup and ingress phases remain required. Legacy Argo CD/direct Spinnaker and custom overlays retain explicit scope; no Tier 0 credentials |
| 9 | Source control and general runners | Tier 1 native Helm role renders/applies pinned official charts; separate `development-data` VMs install matching GitLab package roles for PostgreSQL/Redis/Gitaly with tenant object-storage handoff and backups. Protected Secrets and qualified hosting remain required; `development` retains the standalone VM alternative and its original state |
| 7/10 | Public edge | Tier 2 HAProxy/keepalived plus opt-in native HTTP-01, staging/production separation, verified origin TLS and controller renewal timer; real domain, SELinux/network behavior, failover/renewal and independent alert acceptance remain operator work |
| 9 option | Image lifecycle | Tier 0 native digest-pinned bootc-image-builder on a mutable builder, qcow2 verification/fetch and existing publisher catalog handoff; alternative existing bootc-native host switch/finalization. Approved source/product images, registry trust and live boot/rollback qualification remain required; general builds and registry commissioning are separate |
| 9 | Trusted infrastructure CI | Tier 0 runner installation, native Vault JWT/policy root and manual saved-plan pipeline; explicitly trusts GitLab/hosting administrators. Live denial, state continuity and recovery qualification required |
| 10 | Bounded workload requests | [Design contract](capabilities/04-hosting/02-provisioning.md) and profile examples; no allocator, portal or complete request controller |
| 8 | Observability | Tier 1 native Kubernetes releases include Netdata and OpenSearch initially; Tier 0 owns infrastructure collectors, private credentials and approved metric projections. Native values and policy bootstrap accompany the installer |
| 8 alternative | Dedicated observability VMs | Seven hosts with stable data disks and native Podman/systemd signal/query services and UIs. Netdata parents run on existing `otel-1/2`; the five metrics/search guests run children. Verified TLS, private child/peer stream keys, administrator-only diagnostics and one allowlisted native metric bridge are installed. Single Grafana SQLite instance; volatile Data Prepper buffers and live streaming/catch-up, backup and failure acceptance remain explicit |
| 10 | Workload collection | Tier 2 native scoped Collector with queue PVCs and distinct metrics/application client credentials; application-owned SDK instrumentation; security evidence follows the separate Tier 0 path |

Existing services can satisfy the same interface contract. A successful Terraform
apply proves resource provisioning, not the acceptance of every service drawn in
the architecture. Ansible maintenance reuses only supported operations.

## Tier 1 Flux evidence

[D-041](../decisions/README.md#d-041) selects the
[Tier 1 delivery implementation](tier-1-delivery.md) for the
[logical delivery roles](capabilities/10-delivery/02-controllers.md). It does not establish a
working site. The [installation/adoption path](../deployment/stage-07-delivery/procedures/flux-platform.md)
and [live acceptance matrix](../deployment/stage-07-delivery/procedures/flux-platform.md#promotion-and-acceptance)
are the required operational handoff.

| Scope | Implementing owner / evidence boundary |
| --- | --- |
| Minimum bootstrap and self-management | Shared `cluster_platform`; exact bootstrap RBAC/canary, separately pinned platform source and matching `flux2` HelmRelease in platform-base; normal Ansible stops applying adopted releases |
| Service definitions | Existing delivery/observability/development native renderers plus Shared `flux_payload`; actual pinned HelmRelease/manifests, staged health and SOPS exports. Native Spinnaker `config-sha256` automatically rolls changed common/service configuration; later stages are opt-in |
| Node security collection | Shared `cluster_security_logging` retains Talos preparation and leaf validation; Tier 1 publishes retained per-node Helm identities through Flux with exact single-node readiness. Tier 0/2 keep their existing installer owners |
| Release orchestration | Tier 1 `delivery_promotion`; secretless Jobs call an isolated authority for approved HMAC-bound Git changes and exact release observation. Native admission, TokenReview, Gate header sanitization and Orca HTTP restrictions bound access. Adoption checks converged authority/hardened Orca rollouts before retiring old credentials. Administrator/self-approval limits and live API denial qualification remain explicit. [Approval contract](spinnaker-approval.md) |
| Platform change/recovery configuration | Shared `flux_maintenance` captures selected-source consumers, controlling ancestors, descendant Kustomizations/HelmReleases and declared writers in a UID-bound scope receipt. Parent protection, operation draining, writer fencing, explicit `stage-paused` and verified dependency-ordered resume preserve previous pauses and unrelated resources. Installed reconciliation/fault behavior requires qualification. [Maintenance procedure](../operations/05-delivery.md#suspend-and-recover-applications) |
| Spinnaker data lifecycle | Tier 1 `delivery_platform` supplies separate fresh/recovery guard Jobs for each RWO claim; adoption/upgrade use native TLS SQL/Redis checks against running services. Recovery guards require the selected restore identity and product data checks. Render/API fixtures cover these contracts; separate-node CSI attachment and native database behavior require live qualification. [Guard implementation](../../tier-1/ansible/roles/delivery_platform/templates/spinnaker/flux-data-guard.yml.j2) |
| Upgrade recovery point | Tier 1 `delivery_platform` supplies accepted-current backup tooling/credentials, source-wide pause, selected writer quiescence, isolated import/read-back and source/target-bound receipts before source advancement. Its gate precedes changed database runtimes, schema and workloads. MySQL 8.4/Redis 8.2 patch transitions are supported; native runtime/CSI and recovery-point usability require qualification. [Upgrade runbook](../operations/05-delivery.md#upgrade-spinnaker), [ordered graph](../../tier-1/ansible/roles/delivery_platform/templates/spinnaker/flux-stages.yml.j2) |
| Data restoration | Tier 1's [accepted-plan recovery entry point](../operations/06-resilience/recovery/platform-recovery-contract.md) coordinates independent custody, native VM/Talos reconstruction, paused bootstrap, selected native product restores, execution cancellation, content/denial checks and explicit source/network cutover. Each recovered cluster retains its own source package and verification identities. Supported adapters and external storage/supply contracts are listed in the runbook; end-to-end recovery remains unqualified |
| GitLab recovery execution fence | Native CE APIs pause restored runner registrations, schedules and project webhooks, cancel retained pipeline/job/bridge work and verify terminal states. Isolated Sidekiq workers run only after trigger pause and stop on success or failure; native Runner managers remain stopped in the accepted source. Retained administrator authority and recovery-network isolation are required. System hooks and surviving external executor processes need separate isolation; live GitLab cancellation is unqualified |
| Existing installations | Explicit stopped-writer adoption; preserve Helm identities, storage, Secrets and authored cluster/CI inputs; refresh does not migrate live owners |

The recovery coordinator requires an accepted Spinnaker operating `adopt` payload with native network
guards, running consumers and normal ingress. It restores data while roots remain paused, then checks
service generations and restored source ownership before reconnecting selected VM interfaces.
The separate `recover` rendering keeps consumers stopped; resuming it alone does not activate service.

Fresh bootstrap, adoption, denial attempts, drift correction, product/Flux upgrades, compatible rollback,
Spinnaker/GitLab/registry outages and complete independent recovery require live recorded evidence.
Rendering and source/generated tests establish only their tested contracts. Any service still using
Ansible in a selected Flux site must be recorded as a named transition exception with reason,
migration work and acceptance criteria. No transition exception is implicitly accepted as target completion.

<a id="purpose"></a>
<a id="recommended-order"></a>
<a id="path-guides"></a>
<a id="related-docs"></a>
