# Model bindings and versioned baselines

SysML owns accepted intent; IaC and configuration own realization; checks own observed evidence.
A binding connects those owners without generating expected design from the implementation.

For `HL-REQ-IDENTITY-PASSWORDLESS`, compare the [workstation role](../../shared/ansible/roles/workstation_fido2/tasks/main.yml)
inputs `workstation_fido2.host`, `uids` and `reviewed_sha256` with the local origin,
root-owned registration file and effective PAM services. Compare the
[Keycloak selection](../../tier-0/ansible/group_vars/identity_passwordless.yml.example)
with the [role's readback](../../tier-0/ansible/roles/keycloak_passwordless/tasks/main.yml)
of the realm policy, selected client UUID, browser execution, federated subjects and
credential IDs. The roster defines the checks. The application still owns authorization.
Keep the [Stage 5](../deployment/stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys)
operator checks for physical key separation, live refusal and independent recovery.

For `HL-REQ-IDENTITY-ISSUE`, bind the [local proof helper](../../shared/ansible/roles/workstation_ssh/files/workstation-ssh-proof.py)
to the approved workstation UID, host and public key. The
[issuer play](../../tier-0/ansible/playbooks/deployment/ssh-issuer.yml) consumes the
same `human_ssh` targets, jump and grants as the listener renderer, the verified
`keycloak_passwordless_users` IDs and [device approvals](../../tier-0/ansible/group_vars/ssh_issuer.yml.example).
Compare `HL-PW-ISSUE` with the [local issuer](../../tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py)
and [signer](../../tier-0/ansible/roles/ssh_issuer/files/ssh_crypto.py). Challenge
validity is capped at 120 seconds. Check the selected lifetime against the 300-second
ceiling and all earlier expiries. Compare every signed principal, source and extension
against the effective client and listener settings. Keep the SSH agent, registry,
OIDC callback, approval evidence and private trust inputs with the authorized issuer.

The [passwordless host access selection](../reference/capabilities/09-identity/02-passwordless-access.md)
binds `HL-PW-ACCESS` to [review-only SSH inputs](../development/passwordless-ssh.md).
Trace `human_ssh.audience`, `jump`, `targets` and `grants` to the rendered source
restrictions, principals and forwarding rules. Compare effective `sshd -T` output for
each user and source. [Bound decision records](privileged-access-checks.md) cover
the person, client, route, target, paired identity and exact operation separately.
Neither check establishes live MFA, broker enrollment, revocation or PAM enforcement.

For `HL-REQ-IDENTITY-HOST`, follow [Stage 5, step 20c](../deployment/stage-05-identity/README.md#20c-authorize-administrator-actions-on-the-target)
from one admitted SSH session through the following checks.

| Model owner | Implementation | Compare against independent inputs |
| --- | --- | --- |
| `HL-PW-APPROVAL` | [Tier 0 play](../../tier-0/ansible/playbooks/deployment/admin-approval.yml), [broker](../../tier-0/ansible/roles/admin_approval/files/admin_approval.py) and [WebAuthn verifier](../../tier-0/ansible/roles/admin_approval/files/admin_webauthn.py) | Check the device binding, personal UID and administrator pair against the admitted session, directory and supervised primary and spare registrations. Verify the approved origin, credential ID, user handle, counter, presence and user verification. Pin the dedicated decision signer separately from the SSH user CA. |
| `HL-PW-SESSION`, `HL-PW-GATE` | [Shared play](../../shared/ansible/playbooks/host-elevation.yml) and [target state](../../shared/ansible/roles/host_elevation/files/elevation_state.py) | Match the original user, Linux audit session, tier, target, operation and grant to protected target records. Never extend a permit beyond admission, session or grant expiry. Check consumption on replay and refusal after withdrawal. |
| `HL-PW-SU`, `HL-PW-SUDO`, `HL-PW-SHELL` | [Linux gate](../../shared/ansible/roles/host_elevation/files/linux_elevation.py) and [command catalog](../../shared/ansible/roles/host_elevation/files/elevation_commands.py) | Compare both PAM services and the effective sudo rule with the target owner's assignment. Check the executable and every argument of the dispatched diagnostic against the approved request. Require a second fresh approval for an unrestricted assessment and verify that no shell runs. |

Compare `host_elevation_admins` with the approved target roster. Trace the target's
`policy.json` grants by ordinary UID to `admin`, `subject`, `admin_subject`, `paired`, `commands`,
`root_shell` and `until`. Match `session-<id>.json` to the observed boot, audit
session, device key ID and certificate serial. Check `broker.pub` against the
independently held signing identity. Review the
[paired switch](../../shared/ansible/roles/host_elevation/templates/paired-su.pam.j2)
and [sudoers candidate](../../shared/ansible/roles/host_elevation/templates/diagnostics.sudoers.j2)
together. The [PAM environment](https://man7.org/linux/man-pages/man8/pam_exec.8.html)
can include caller-controlled values. Verify the kernel audit identity and session
independently. Preserve the [empty argument restriction](https://man7.org/linux/man-pages/man5/sudoers.5.html)
and exclude broader inherited rules. The [verification plan](verification.md)
separates isolated policy checks from live enforcement and recovery evidence.

For `HL-REQ-IDENTITY-WITHDRAWAL`, the [Tier 0 assessment](../../tier-0/ansible/playbooks/deployment/identity-withdrawal.yml)
runs the [shared checker](../../shared/scripts/check_identity_withdrawal.py) locally.
Bind `HL-PW-PLAN` to an independently approved case and path inventory. Compare
`HL-PW-EVIDENCE` with that inventory owner by owner. Match identifiers as well as
counts. For every path compare the last observed required effect with the approved
decision time plus that owner's limit. The following actions require separate
authorization under [Identity operations](../operations/identity-withdrawal.md).

| Model owner | Enforcement input and check |
| --- | --- |
| `HL-PW-MAP` | Compare the [reduced PAM mapping](../../shared/ansible/roles/workstation_fido2/files/withdraw_mapping.py) with the active digest and ordered survivor roster. Use the existing two-key activation checks. Confirm the removed user is refused by both services. |
| `HL-PW-IDP-CLOSE` | Bind the [Keycloak tool](../../tier-0/ansible/roles/identity_withdrawal/files/keycloak_withdrawal.py) to the issuer, federation ID, immutable subject, selected credential and online session IDs. Recheck inventory after each change. Departure requires the entire online set. Check offline and application-held credentials with their owners. |
| `HL-PW-ISSUE`, `HL-PW-APPROVAL` | Check [issuer withdrawal](../../tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py) for each affected audience. For [administrator retirement](../../tier-0/ansible/roles/admin_approval/files/admin_approval.py), bind `retire` to the case, both immutable subjects, paired account, primary or spare registration and credential ID digest. Test pending approvals, new issuance, prior certificates and listener revocation independently. |
| `HL-PW-SESSION`, `HL-PW-LOGIND` | Match `session-<id>.json` with `termination-<id>.json` at the [Linux target](../../shared/ansible/roles/host_elevation/files/terminate_session.py). Compare boot, login, subject, audit session, logind ID, leader and start ticks. Check retired permits and actual session absence separately, then recheck relays and consumers. |

Use the [Keycloak administration API](https://www.keycloak.org/docs-api/latest/rest-api/index.html)
and [loginctl session operations](https://www.freedesktop.org/software/systemd/man/latest/loginctl.html)
to qualify the selected site versions. For loss scenarios, apply the
[restoration assessment](../../shared/scripts/check_restoration.py) to the approved
incident start, service probe and protection probe. Match the `startEventIdentity`
and SLA revision on both observations. Preserve `priorMiss` when current service
returns. A later successful repair cannot change a proven missed deadline.

## Trust and Identity event sources

The [owner correlation check](operations-evidence.md#trust-and-identity-event-correlation)
compares a private plan to the effective producer catalogue, local events and receiver
originals. Keep each `owner.operation` with its service. A shared producer handles
capture and transport independently of the decision.

| Selection | Configuration and verification boundary |
| --- | --- |
| `HL-TRUST-EVENTS` | Read the deployed OpenXPKI audit appender path. Resolve `logging_producer_hosts.ca-1.streams` in the [Tier 0 catalogue](../../tier-0/ansible/group_vars/logging_producers.yml.example) to the enrolled file reader. A reviewer must bind each line to the workflow. Preserve history before the first protected record. |
| `HL-PW-JOURNALS` | The [shared play](../../shared/ansible/playbooks/identity-event.yml) selects one `identity_event_hosts` member. The [adapter](../../shared/ansible/roles/identity_event/files/identity_event.py) accepts only known decision triples. The OS owns the journal. Resolve the host to its [journal reader](../../shared/ansible/roles/log_forwarder/templates/sender.conf.j2) and receiver approval separately. Missing, ambiguous or timed-out output leaves the decision unconfirmed. |
| `HL-PW-NODE-READERS` | Trace [realm events](../../tier-0/ansible/roles/control_applications/tasks/keycloak.yml) through [console settings](../../tier-0/ansible/roles/control_applications/templates/keycloak-values.yml.j2), actual pod placement and `HL-LOG-CONTROL-NODE-COLLECTION`. Verify effective log levels, privacy, local collection and each retained outcome after any rescheduling. |

Use the [operations map](../operations/04-identity.md#where-is-the-protected-original-for-an-access-decision)
to separate marker checks from native PAM, listener and realm evidence. Marker
delivery cannot authorize, certify execution or satisfy a required durable receipt.

For `HL-RC-RETIRE`, the broker pins either `policy.json.retirement` on an earlier
retirement-only registry or `policy.json.audit` on the full selection at initialization.
The [owner and authority binding](audit-receipts.md) traces the pending outbox,
state witness, authenticated request and original receipt to `HL-RC-AUTHORITY`.
Compare actual `etcd.memberIds`, endpoints and voter disks with `HL-RC-NODE-1`
through `HL-RC-NODE-3`. The [offline review play](../../tier-0/ansible/playbooks/deployment/audit-receipt.yml)
builds the API only. VM provisioning, admission and a qualified owner store remain open.

### Security-sensitive operation coverage

The [native inspector](../../scripts/skyview/InspectConfiguration.java) reads each
selected item under `HL-OP-ISSUER` and `HL-OP-ACCESS`. Publication checks native
ownership, membership and unique kinds before exporting the operation contracts.
Use the [coverage comparison](audit-receipts.md#compare-coverage-with-the-selected-model)
against each effective intake policy. It compares all selected rights and observations.
For `HL-VC-PL-AUDIT-CONTINUITY` the inspector also exports voter names, count
and quorum from `HL-RC-AUTHORITY` under `configurationAssessment.receiptAuthority`.
The [continuity comparison](audit-receipts.md#verify-audit-continuity) joins these
to the native withdrawal and required refusal selections, fresh owner records,
authority rights, rejoin history and independently reviewed bypass results.
Check actual member identities, privileges and failure domains at the site.

| Model selection | Input and enforcing responsibility |
| --- | --- |
| `HL-OP-SSH-CLIENT` | The [issuer play](../../tier-0/ansible/roles/ssh_issuer/tasks/main.yml) projects `ssh_issuer_audit` to `policy.json.audit`. The [issuer](../../tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py) pins that profile in a new registry and checks enrollment and target serial receipts. |
| `HL-RC-ADAPTER` | The [verifier](../../tier-0/ansible/roles/admin_approval/files/admin_approval.py) pins `policy.json.audit`, requires the upstream issuer selection and reuses the [receipt client](../../tier-0/ansible/roles/audit_receipt/files/audit_receipt.py) for its own decisions. |
| `HL-OP-CA-GATE`, `HL-CA-GATE` | [Bundle selection](../../tier-0/ansible/roles/openxpki_bundle/tasks/receipts.yml) binds the native CSR and CRR transitions to the [receipt activity](../../tier-0/ansible/roles/openxpki/files/Receipt.pm). The [enrollment adapter](../../tier-0/ansible/roles/logging_pki/files/enroll.py) only observes a pending workflow. |
| `HL-CA-OUTBOX`, `HL-CA-ESCROW` | [InnoDB triggers](../../tier-0/ansible/roles/openxpki/files/issuer_receipt.sql) commit the original and retain pending leaf bytes. The [installer](../../tier-0/ansible/roles/openxpki/files/install_receipt.py) checks the schema, direct grants, trigger bodies and public identity binding. |
| `HL-CA-SERVICE` | [Issuer worker](../../tier-0/ansible/roles/openxpki/files/issuer_receipt.py) binds `openxpki_audit.profile` and the selected generation to the original. It calls the shared receipt client outside the SQL lock, then rechecks the owner and live witness inside the release transaction. [Commissioning and site evidence](../reference/openxpki.md#select-independent-issuer-receipts) remain separate. |
| `HL-OP-REALM`, `HL-WD-REALM-OUTBOX`, `HL-PW-REALM-CLIENT` | The [controller](../../tier-0/ansible/roles/identity_withdrawal/files/keycloak_withdrawal.py) binds `authority.json.audit` to the [database policy and capture triggers](../../tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.sql). Check the committed targets, actor evidence and final [worker](../../tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.py) readback. |
| `HL-OP-PAM`, `HL-PW-MAP-STATE`, `HL-PW-MAP-CLIENT` | The [role](../../shared/ansible/roles/workstation_fido2/tasks/main.yml) binds `workstation_fido2.audit` at enrollment. Verify `withdraw.approved_sha256`, retained UIDs and both PAM paths against the [active generation](../../shared/ansible/roles/workstation_fido2/files/mapping_receipt.py). The generated Shared repository receives the same receipt client from Tier 0. |
| `HL-PW-TARGET-CLIENT`, `HL-PW-TARGET-OUTBOX` | [Shared](../../shared/ansible/roles/host_elevation/tasks/main.yml) validates `host_elevation_audit` as `audit.json`. [The target adapter](../../shared/ansible/roles/host_elevation/files/target_receipt.py) pins it during initialization of `elevation.db`. Compare its hash, receipt authority rights and current witness per host. [Loopback checks](../../tests/test_target_receipt.py) use disposable producer credentials and simulated storage. |
| `HL-OP-PERMIT` | [Host authorization](../../shared/ansible/roles/host_elevation/files/elevation_state.py) consumes one request, commits authorization with its terminal, then checks the session and grant after the live reply. [Dispatch checks](../../tests/test_target_authorization.py) cover refusal, one use and recovery. Verify actual [PAM and sudo enforcement](../deployment/stage-05-identity/procedures/administrator-elevation.md#5-qualify-the-linux-boundary) and process results separately. |
| `HL-OP-END`, `HL-PW-CLOSURE` | [The session verifier](../../shared/ansible/roles/host_elevation/files/terminate_session.py) binds `termination-<sid>.json` to the original admission, reservation and observed closure. [Fault checks](../../tests/test_terminate_session.py) simulate OS state. Verify [actual closure and timing](../operations/identity-withdrawal.md#end-a-target-session), independent storage and all surviving connections on site. |

## Certificate profiles and rejoin checks

[Reference certificate profile qualification](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml)
ties `HL-ENROLL-SELECTED-CRYPTO-PROFILE` to enrollment acceptance. Compare the effective
issuer realm and public certificates with the [reference policy and source owners](../reference/capabilities/08-cryptography/02-algorithm-selection.md#apply-the-baseline).
The CSR signature, the subject keys and the certificate signature profiles are separate readbacks.

[Post-rejoin placement qualification](../../architecture/model/resilience/PlatformAvailabilityScenarios.sysml)
combines installed-version checks and actual Proxmox resource, affinity and CRS readback.
The [hosting operation](../operations/01-hosting/proxmox-ha.md#scheduling) owns the exact
procedure and the selected operating configuration owns its values.

## Contents

- [Initial bindings](#initial-bindings)
- [Reusable VM templates](#reusable-vm-templates)
- [Platform guest handoff](#platform-guest-handoff)
- [Platform VM protection](#platform-vm-protection)
  - [Verify multiple protected pairs](#verify-multiple-protected-pairs)
- [Cache host separation](#cache-host-separation)
- [Software Intake guest networks](#software-intake-guest-networks)
- [Verify each selected KaaS topology](#verify-the-selected-control-kaas-topology)
- [Project the Control database count into Ansible](#project-the-control-database-count-into-ansible)
- [Verify rendered Control database counts](#verify-rendered-control-database-counts)
- [Check the NetBox workload and network paths](#check-the-netbox-workload-and-network-paths)
- [Ceph device backing and protected execution](#ceph-device-backing-and-protected-execution)
  - [Check the runner's management NIC](#check-the-runners-management-nic)
- [Edge boot disk](#edge-boot-disk)
- [Product backups and independent recovery](#product-backups-and-independent-recovery)
- [Independent monitor, dedicated telemetry and offline custody](#independent-monitor-dedicated-telemetry-and-offline-custody)
- [Baseline contract](#baseline-contract)
- [Change review](#change-review)

## Initial bindings

| Model identity | Implementation owner | What the binding establishes |
| --- | --- | --- |
| `HL-FN-PRIVATE-LAB-ROUTE` | [Lab manifest template](../../tier-2/ansible/roles/lab_environment/templates/environment.yml.j2) | The [optional route comparison](workload-execution.md#private-lab-route) follows the selected host, TLS Secret reference, Ingress class and Service port through to the namespace policies. Verify DNS, intervening network enforcement and client results separately. |
| `HL-REQ-CONTROL-APPLICATION-SERVICE` | [Control application inputs](../../tier-0/ansible/roles/control_applications/defaults/main.yml) and [task selection](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | Follow `control_applications_components` and the selected hosts, namespaces and identity bindings into the [product operations](../../architecture/model/application-services/applications/ControlApplicationsProductArchitecture.sysml). Verify only the selected applications and record omissions. |
| `HL-VC-KEYCLOAK-PERSISTENCE`, `HL-VC-NETBOX-PERSISTENCE` | [Control database counts](../../scripts/skyview/check_control_database_counts.py) and [recovery inputs](../operations/06-resilience/backups/recovery-set.md#control-database-point) | Resolve `control_applications_database_storage_class`, media class and `control_applications_backup_mode` independently. Match the actual PV, provider and physical failure domains to the source and recovery target. A matching instance count leaves recovery open. |
| `HL-VC-SERVICE-LIFECYCLE` | [Private review and findings](service-continuity.md#screen-the-required-paths) | Bind the service roster, path prerequisites, incident records and two independent milestone findings to a published manifest and IaC revision. The operator verifies the source and completeness of the observations. |
| `HL-PRODUCT-SQUID` | [cache_proxy role](../../tier-2/ansible/roles/cache_proxy/tasks/main.yml), [Squid template](../../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2) | Repository-selected policy proxy; not proof of running instances or complete logical intake realization |
| `HL-INTAKE` | [Software Intake deployment](../deployment/stage-01-software-intake/README.md), [consumer package policy](../../shared/ansible/roles/baseline/tasks/package_policy.yml) | Procedure and consumer-control owners; source defaults do not prove every client's accepted policy or enforcement |
| `HL-PRODUCT-CACHE-EXAMPLE`, `HL-PRODUCT-CACHE-LISTENER` | [Example VM inputs](../../tier-2/terraform/deployments/cache/terraform.tfvars.example), [cache settings](../../tier-2/ansible/group_vars/cache.yml.example), [listener](../../tier-2/ansible/roles/cache_proxy/tasks/keepalived.yml), [storage lifecycle](../../tier-2/ansible/roles/cache_proxy/tasks/storage.yml) | Selected example membership, active-owner listener and optional dedicated disks; no fixed system-wide count, replicated cache data or measured failover |
| `HL-PRODUCT-PUBLICATION` | Tier 1 [acquisition](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/source.yml), [scan](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/scan.yml), [publication](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/publish.yml) and [quarantine](../../tier-1/ansible/roles/software_intake/files/runtime/tasks/quarantine.yml) | Distinct optional verified-publication implementation; its gates are not features of the Tier 2 proxy or proof of current malware-definition qualification |
| `HL-PLATFORM`, `HL-PRODUCT-PROXMOX`, `HL-HARDWARE` | [Guest VM module](../../tier-2/terraform/modules/vm/main.tf), [foundation procedure](../deployment/foundation/README.md) | Repository-selected execution, disk and attachment owners; the native accepted three-host allocation is to-be intent, not discovered devices, commissioned capacity or failure-domain proof |
| `HL-KAAS-LAB`, `HL-KAAS-SERVICES`, `HL-KAAS-CONTROL` | [Kubernetes authority](../reference/capabilities/04-hosting/03-kubernetes.md), tier-local node roots in [Tier 0](../../tier-0/terraform/deployments/kubernetes/machines.tf), [Tier 1](../../tier-1/terraform/deployments/kubernetes/machines.tf) and [Tier 2](../../tier-2/terraform/deployments/kubernetes/machines.tf) | Existing separate-authority inputs support the accepted three-member topology; native placement allocates nine members across three hosts, while migration enforcement, endpoints and surviving capacity remain unqualified |
| `HL-CFG-PLATFORM-TYPE`, `HL-THREE-HOST-CONFIGURATION` | [Configuration contract](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml), [selected baseline](../../architecture/model/configurations/ThreeHostBaseline.sysml), [Tier 0 example](../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example) | Check [Lab, Services and Control](#verify-the-selected-control-kaas-topology) against each tier's own Terraform plan. [PostgreSQL counts](#project-the-control-database-count-into-ansible) feed Ansible. Worker and OSD selections remain open. |
| `HL-PRODUCT-CEPH` | [RBD CSI profile](../../shared/ansible/roles/cluster_platform/templates/ceph-rbd.yml.j2), [storage qualification](../../shared/ansible/roles/cluster_platform/tasks/storage.yml) | Consumers of an existing Ceph pool; they do not commission the proposed replicated block service or establish its pool settings, host placement, durable flushes or degraded capacity |
| `HL-PRODUCT-IDP-DB`, `HL-PRODUCT-INVENTORY-DB` | [Control CNPG template](../../tier-0/ansible/roles/control_applications/templates/database.yml.j2), [defaults](../../tier-0/ansible/roles/control_applications/defaults/main.yml) | Per-product databases share a generated count default. The template sets Kubernetes-host anti-affinity. Synchronous durability, failover quorum, physical placement, fencing and client commit behavior remain unqualified. |
| `HL-PRODUCT-VAULT-RAFT` | [Control Vault values](../../tier-0/ansible/roles/control_applications/templates/vault-values.yml.j2), [seal guards](../../tier-0/ansible/roles/control_applications/tasks/vault-seal.yml) | Existing Raft and three-replica defaults with selectable seal inputs; dedicated member volumes, physical separation, flush/quorum behavior and independent unseal still require qualification; no seal migration is selected |
| `HL-MANAGEMENT`, `HL-UC-FOUNDATION`, `HL-REQ-FOUNDATION-HANDOFF`, `HL-VC-FOUNDATION` | [Host-security health](../../shared/ansible/roles/host_security/tasks/health.yml), [handoff checks](verification.md#foundation-handoff) | The operator owns the [readiness checklist](../deployment/foundation/README.md#foundation-ready). Bootstrap access is one input to the Stage 1 decision. |
| `HL-UC-BOOTSTRAP`, `HL-REQ-BOOTSTRAP-ACCESS`, `HL-VC-BOOTSTRAP-ACCESS` | [Execution host](../deployment/foundation/bootstrap/README.md), [offline alternative](../deployment/foundation/bootstrap/step-3e-bootstrap-offline.md), [access checks](../../architecture/model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml) | The operator verifies the chosen host and acquisition route. Independent DNS, time, retained inputs, access and recovery still require site qualification. |
| `HL-NETWORK-ENFORCEMENT` | [Endpoint policy](../reference/capabilities/05-networking/01-firewall-policy.md), [foundation acceptance](../deployment/foundation/network/firewall.md), [host policy](../../shared/ansible/roles/host_security/tasks/main.yml) | Scoped enforcement responsibility; no claim that guest attachment, host configuration or proxy ACLs establish complete gateway/workload/no-bypass coverage |
| `HL-NET-COMMISSIONING-REFERENCE`, `HL-VC-FOUNDATION-NETWORK-COMMISSIONING` | [Foundation network commissioning](../deployment/foundation/network/unifi.md), [platform network inputs](../../shared/config/platform.tfvars) | The operator owns gateway and switch commissioning. Guest infrastructure consumes prepared networks. Verify the retained management path, port roles and network admission at the site. |
| `HL-VMID-CUTOVER`, `HL-VC-VMID-CUTOVER` | [Full-clone runbook](../operations/01-hosting/change-vmid.md), [attached disk choices](../operations/01-hosting/vmid-data-disks.md) | The original and replacement use one selected host. Verify copying, NIC settings, boot, intact state and approved ownership before starting or resuming the relevant operation. Physical assignments and downtime remain site evidence. |
| `HL-REQ-NETWORK-ADMISSION` | [Firewall rules and tests](../reference/capabilities/05-networking/01-firewall-policy.md), [foundation rollout](../deployment/foundation/network/firewall.md) | Actual zone paths, listeners, enforcement points, address families and negative observations are selected and checked for the commissioned site |
| `HL-UC-LAB-ENVIRONMENT` | [Stage 10](../deployment/stage-10-lab-environments/README.md), [Tier 2 lab root](../../tier-2/terraform/deployments/lab), [workload-cluster root](../../tier-2/terraform/deployments/kubernetes) | Existing distinct operator paths. Allocator scope, tenant isolation, protected execution and retirement remain to be qualified for a chosen runtime |
| `HL-DIRECTORY`, `HL-IDP` | [Identity deployment](../deployment/stage-05-identity/README.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | Separate directory/provider responsibilities and source owners; per-site authorization, TLS and member-loss acceptance remain open |
| `HL-UC-SERVICE-ACCESS` | [Service access design](../reference/capabilities/09-identity/README.md#service-access), [firewall policy](../reference/capabilities/05-networking/01-firewall-policy.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | The named listener, identity validation and service-local authorization have separate owners. Actual endpoints, route enforcement and allow/deny evidence remain site work |
| `HL-CERTIFICATES`, `HL-SECRETS`, `HL-KEY-PROTECTION` | [Issuer](../../tier-0/ansible/roles/openxpki/tasks/main.yml), [secret service](../../tier-0/ansible/roles/vault/tasks/main.yml), [key-provider procedure](../deployment/stage-02-trust/README.md) | Existing implementation and custody choices to reconcile with logical roles; no universal HSM selection or proof of independent recovery |
| `HL-HSM-REMOTE-EXAMPLE` | [Provider VM inputs](../../tier-0/terraform/deployments/hsm/terraform.tfvars.example), [remoting role](../../tier-0/ansible/roles/hsm_remote), [remoting procedure](../deployment/stage-02-trust/procedures/pkcs11-remoting.md) | Optional reference endpoints, restricted pinned SSH and host-local tokens. Accepted key identity, commissioning and observed recovery remain site evidence |
| `HL-USB-HSM-SERVICES`, `HL-VC-USB-SIGNING-API` | [USB key services](../reference/capabilities/08-cryptography/04-usb-hsm.md), [optional OpenBao signing](../deployment/stage-06-secrets/step-11b-openbao.md), [scoped policy template](../../tier-0/ansible/roles/vault/templates/openbao-signing-policy.hcl.j2), [OpenBao fixtures](../../tests/test_tier_openbao_signing.py) | The optional API has its own authorization, audit and state recovery. The policy template and isolated fixtures cover bounded behavior. Device and original-key recovery and commissioned API acceptance remain separate checks |
| `HL-OFFLINE-CA-CEREMONY`, `HL-VC-OFFLINE-CA-CEREMONY` | [Offline root procedure](../deployment/stage-02-trust/procedures/offline-root.md#sign-a-subordinate), [external directory CA](../reference/capabilities/08-cryptography/01-certificate-authority.md#trust-hierarchy), [offline-root fixtures](../../tests/test_tier_offline_root.py) | The selected issuer's CSR, approval, returned chain and original trust anchor have separate checks. Root and issuer private keys retain their separate owners |
| `HL-RUNTIME-TRUST`, `HL-VC-TLS-SERVICE-PEER` | [Hosting runtime trust](../reference/capabilities/04-hosting/01-runtime.md#figure-runtime-service-trust), [CA acceptance evidence](../operations/03-cryptography/certificate-authority.md#acceptance-evidence), [Control application health tasks](../../tier-0/ansible/roles/control_applications/tasks/health.yml) | Follow an issued leaf into the selected TLS endpoint and its scoped peer check. Application health observations cover the configured probes. Correlation, refused peers and pending/refused enrollment require the native case's evidence |
| `HL-SOURCE-REVIEW`, `HL-RECONCILIATION` | [Development platform](../../tier-1/ansible/roles/development_platform/tasks/main.yml), [delivery platform](../../tier-1/ansible/roles/delivery_platform/tasks/main.yml) | Implementation owners for recovered logical delivery responsibilities; commissioning and writer-authority acceptance remain site work |
| `HL-GITLAB-VM-REFERENCE`, `HL-VC-GITLAB-STANDALONE-VM` | [VM inputs](../../tier-1/terraform/deployments/development/terraform.tfvars.example), [GitLab role entry point](../../tier-1/ansible/playbooks/deployment/source-control-vm.yml) | Tier 1 owns the selected standalone VM and service. Check the client interfaces, qualified bind mounts and an isolated matching-image restore. |
| `HL-ARTIFACT-REGISTRY` | [Artifact supply design](../reference/capabilities/10-delivery/01-artifact-supply.md), [Harbor installer](../../tier-1/ansible/roles/delivery_platform/tasks/harbor.yml) | Registry custody and scoped retrieval are separate from release approval. The repository has a single-instance Harbor installer. Site qualification and distribution acceleration remain open |
| `HL-DELIVERY-SOURCE-BOUNDARIES`, `HL-FN-ASSESS-RELEASE` | [D-041](../decisions/README.md#d-041), [promotion authority](../../tier-1/scripts/promotion_authority.py), [Flux observation](../../tier-1/scripts/promotion_flux.py) | The accepted application revision, observed target and its service probes are separate from publication. Site source and writer separation require actual credential and policy checks |
| `HL-FN-SELECT-PROMOTION-WRITE`, `HL-FN-OBSERVE-PROMOTION-WRITE`, `HL-VC-SELECTED-APPLICATION-PROMOTION` | [Selected approval](../reference/spinnaker-approval.md), [client admission](../../tier-1/ansible/roles/delivery_promotion/templates/resources.yml.j2), [judgment and ticket](../../tier-1/scripts/promotion_authority.py), [branch fencing](../../tier-1/scripts/promotion_git.py), [isolated fixtures](../../tests/test_tier_delivery_promotions.py) | The isolated publisher checks the actual active execution and judgment, reconstructs the exact candidate, and atomically compares the accepted branch base. An exact-candidate retry observes the existing write. Commissioned identity and target convergence are separate checks. |
| `HL-UC-CERTIFICATE-ENROLLMENT`, `HL-UC-SCOPED-SECRET-ACCESS` | [Certificate authority](../reference/capabilities/08-cryptography/01-certificate-authority.md), [secret consumption](../reference/capabilities/08-cryptography/08-secrets.md), [issuer](../../tier-0/ansible/roles/openxpki/tasks/main.yml) | Configured clients, enrollment policy, scoped access and verified refusal paths remain implementation and site checks |
| `HL-PROTECTED-LOGGING`, `HL-RECOVERY`, `HL-INDEPENDENT-HEALTH`, `HL-TELEMETRY` | [Receiver](../../tier-0/ansible/roles/syslog_ng/tasks/main.yml), [independent backup](../../tier-0/ansible/roles/logging_backup/tasks/main.yml), [health](../../tier-0/ansible/roles/infrastructure_monitoring/tasks/main.yml), [telemetry](../../tier-1/ansible/roles/observability_platform/tasks/main.yml) | Source-backed responsibilities; protected originals, approved copies, failure independence and clean-target recovery require their own acceptance |
| `HL-HEALTH-HEARTBEAT` | [Independent monitoring](../deployment/stage-06-secrets/procedures/independent-monitoring.md), [heartbeat role](../../tier-0/ansible/roles/infrastructure_monitoring/tasks/heartbeat.yml) | Qualify the observer, notification route and acknowledgment owner for target failures and detector loss |
| `HL-VC-TRUST-LEAF-LIFECYCLE` | [Service renewal and revocation](../operations/03-cryptography/certificate-authority.md#how-is-a-service-certificate-renewed), [producer renewal](../deployment/stage-03-logging/procedures/producer-trust.md) | Verify operation, request, certificate and peer per profile. Current publication and actual client enforcement need distinct observations. |
| `HL-VC-PL-HANDOFF`, `HL-VC-PL-CUSTODY` | [First producer](../deployment/stage-03-logging/README.md#check-one-producer), [private handoff check](operations-evidence.md#issuer-handoff), [NAS protection](../deployment/stage-03-logging/step-7a-nas-archive.md) | Compare the first retained event with both early ranges. Separately qualify the protected copy, recovery and release authorization. No automatic replay, deletion or receipt follows from this check. |
| `HL-VC-OBS-RESTORE-READS`, `HL-VC-OBS-RESTRICTED-COPY` | [Telemetry pipeline and reader policy](../../tier-1/ansible/roles/observability_platform/templates), [Stage 8 checks](../deployment/stage-08-observability/README.md#step-15-verify-readers-continuity-and-recovery) | Inspect every effective read target, source interval and gap, then verify the approved exporter fields and isolation of originals. Automatic catch-up exclusion and live policy enforcement remain to be demonstrated. |
| `HL-VC-TRUST-LOGGING`, `HL-VC-OPS-INDEPENDENT-RESPONSE`, `HL-VC-OPS-WORKLOAD-VISIBILITY` | [Producer enrollment](../../tier-0/ansible/roles/logging_pki/files/enroll.py), [marker reconciliation](../../shared/scripts/log-evidence.py), [offline checker](../../scripts/skyview/check_operations.py) | Compare [private records](operations-evidence.md) per attempt. Source progress, receipt of an independent alert and a scoped query require separate evidence. Audit-required success remains open. |
| `HL-REQ-CONTROL-AUDIT-RECEIPT` | [Logging pipeline](../reference/logging-pipeline.md#commit-and-failure-boundaries), [Vault audit configuration](../../tier-0/ansible/roles/control_applications/tasks/vault.yml) | The existing transport-release and asynchronous checkpoint path lacks a producer-visible durable receipt. Each applicable API needs a qualified terminal outcome, protected intake receipt and gate on its actual success response. The repository's local Vault audit configuration does not establish that gate. |
| `HL-ALLOC-TELEMETRY-INGEST-SERVICES`, `HL-ALLOC-TELEMETRY-ANALYSIS-SERVICES` | [Observability design](../reference/capabilities/11-operations/03-observability.md), [Tier 1 observability role](../../tier-1/ansible/roles/observability_platform/tasks/main.yml) | The normal Services KaaS profile hosts central ingestion and analysis. The dedicated VM alternative realizes the same responsibilities when selected. Both profiles preserve tier-local collection and independent Tier 0 logging and health |
| `HL-OBS-SIGNALS`, `HL-VC-KAAS-SIGNAL-PATHS` | [Stage 08 pipeline view](../deployment/stage-08-observability/README.md#figure-signal-pipelines), [gateway chart values](../../tier-1/ansible/roles/observability_platform/templates/collector-values.yml.j2), [collector pipelines](../../tier-1/ansible/roles/observability_platform/templates/collector-config.yml.j2), [Data Prepper pipelines](../../tier-1/ansible/roles/observability_platform/templates/prepper-pipelines.yml.j2), [configuration and native chart fixtures](../../tests/test_tier_observability_platform.py) | IaC selects effective replica counts, storage and TLS material. Commissioned queues, scoped delivery, failure behavior and replay remain open. |
| `HL-INVENTORY` | [Integrated reference](../reference/capabilities/03-reference-platform.md), [control applications](../../tier-0/ansible/roles/control_applications/tasks/main.yml) | Repository-observed inventory/IPAM authority in Tier 0; records are not live discovery, firewall configuration or an independent recovery copy |
| `HL-UC-CAPACITY`, `HL-UC-PLATFORM-BASELINE`, `HL-UC-NODE-MAINTENANCE` | [Provisioning authority](../reference/capabilities/04-hosting/02-provisioning.md), [cluster authority](../reference/capabilities/04-hosting/03-kubernetes.md), [Tier 1 node root](../../tier-1/terraform/deployments/kubernetes/machines.tf) | Source-backed change responsibilities plus accepted consumer sizing and protected-baseline boundaries. The [delegated writer](delegated-capacity.md) covers the two Software Intake selections. Combined VM/Talos roots remain operator paths. Site enforcement and restricted credentials require separate qualification |
| `HL-UC-RELEASE`, `HL-REQ-CHANGE-AUTHORITY`, `HL-REQ-CHANGE-STATE` | [Controller responsibilities](../reference/capabilities/10-delivery/02-controllers.md), [approval binding](../reference/capabilities/10-delivery/04-approval-controls.md) | Exact-content/target/base/identity authorization, single writer and accepted-state custody are design contracts; the reference procedure does not prove commissioned enforcement or an executed denial/recovery test |
| `HL-TRUST-PUBLICATION` | [Public trust publication](../reference/capabilities/08-cryptography/01-certificate-authority.md#revocation-and-publication-availability), [issuer role](../../tier-0/ansible/roles/openxpki/tasks/main.yml) | Separate issuance and signed-public-object availability/freshness responsibilities; no new CA, qualified public endpoint or runtime result is inferred |
| `HL-ISSUER-ROUTINE-CA-PUBLICATION`, `HL-ISSUER-ROUTINE-CRL-PUBLICATION` | [Native workflow selection](../../tier-0/ansible/roles/openxpki/tasks/token.yml), [public write configuration](../../tier-0/ansible/roles/openxpki_bundle/templates/publishing.yaml.j2), [Apache reader configuration](../../tier-0/ansible/roles/openxpki/templates/apache.conf.j2), [public trust assessment](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml) | Configured same-host supply to the existing publication role. Actual workflow completion, expected bytes, stable retrieval, reader enforcement, freshness and any independent publication availability require site evidence. |

These are external navigation bindings, not another semantic inventory. Native allocations own the
function/logical/product mappings. The preserved `HL-PRODUCT-SQUID` is a generic selected-product role;
its separate reference-example context does not create an additional commissioned proxy or change
that role's identity. Do not combine those selection contexts into a claimed running inventory.

The [platform product model](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
owns host/member allocations and the Ceph proposal; the
[Control product model](../../architecture/model/application-services/applications/ControlServicesProductArchitecture.sysml)
owns the per-service persistence realization and its gaps. Existing local guest-disk observations
remain distinct from that proposal. Neither a shared volume backend nor the Tier 1 Grafana database's
settings establish the Control databases' native commit contract.

Generic logical/product populations consume native parameters rather than A/B/C constants.
[ThreeHostBaseline](../../architecture/model/configurations/ThreeHostBaseline.sysml) owns the
selected counts, named subsets and baseline stateful placements; product allocations preserve their
existing identities. Ceph host selection uses ascending `storageHostIndices`, with aligned OSD/copy
vectors and per-host OSD collections. The three-host example leaves its OSD and worker counts
open. The [four-host configuration](../../architecture/model/configurations/FourHostMaintenance.sysml)
selects two OSDs per host. The twenty-host eligibility and two-host rejection examples test
the selection rules. Site commissioning and Terraform or Ansible coverage require separate evidence.

For [`HL-REQ-INTAKE-REUSE`](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml),
`HL-VC-INTAKE-HIT` names the policy proxy as subject. In the [proxy policy tests](../../tests/test_tier_cache_policy.py),
`NativeCachePolicy.test_source_policy` and `test_generated_policy` exercise the
[Squid template](../../tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2) with
`cache_squid_refresh_patterns`, two clients on the same member and distinct `Vary` variants.
Site traffic and bandwidth savings still need measurement.
Related fixtures cover [Squid/APT retrieval](../../tests/test_tier_intake_product.py)
and [package policy](../../tests/test_tier_package_policy.py).
The [native cases](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) own
their subjects, objectives and acceptance variants. Fixture paths do not establish an executable
case binding or a fresh result. [Publication-worker fixtures](../../tests/test_tier_intake_pipeline.py)
and [repository fixtures](../../tests/test_tier_intake_repositories.py) similarly exercise a bounded
implementation scope, not deployed isolation, general malware coverage or the complete logical supply chain.

The [operating](../../architecture/model/resilience/HomelabVerificationCases.sysml) and
[recovery](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml) case families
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

## Reusable VM templates

Tier 0 owns [`publishPlatformBaseline`](../../architecture/model/cloud-service-management/change-management/HomelabChangeUseCases.sysml)
for [HL-REQ-REUSABLE-TEMPLATES](../../architecture/model/HomelabSystemSpecification.sysml).
The [platform](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml) defines
`LinuxScsiTemplate.sourceDisk` and `TemplateDerivedLinuxGuest.fullClone` once.
The [bootstrap VM](../../architecture/model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml)
binds its source to the manually qualified template before catalog publication.
An approved existing Linux execution host skips cloning entirely.

Both [Software Intake selections](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
reference one [Approved managed Linux template](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml).
`ManagedLinuxTemplate` supplies the image, agent package and device defaults.
`ManagedLinuxGuestOperatingSystem` owns the running agent in each guest.
The cache and publication worker can use different approved revisions of this profile.

1. **Tier 0 prepares the candidate.** The [template module](../../tier-0/terraform/modules/proxmox_templates/main.tf)
   checks the local image against the [build catalog](../../tier-0/templates/proxmox.yml.example)
   SHA-256, imports it into `scsi0` and configures the virtual devices.
   Retain the approved image digest, build revision and resulting VMID
   together. Enabling the QEMU channel cannot install the agent inside the image.
2. **Shared distributes references.** After policy checks and state refresh, the
   [publisher](../../tier-0/scripts/proxmox-templates.sh) can [synchronize](../../tier-0/scripts/lib/template-catalog.py)
   the VMID, source node, boot settings and TPM evidence. The [catalog](../../shared/templates/proxmox-catalog.tfvars)
   starts empty. Synchronization preserves the default. The publisher's `verify` checks
   only fixed RAM and cleared CloudInit accounts. [Test disposable clones](../operations/01-hosting/templates/template-lifecycle.md#how-is-a-tested-image-promoted-or-rolled-back)
   before promoting a new default.
3. **Each tier selects a source.** The [deploy helper](../../shared/scripts/deploy.sh) loads
   Shared before tier and setup overrides. In [Tier 1 intake](../../tier-1/terraform/deployments/intake/main.tf)
   and [Tier 2 cache](../../tier-2/terraform/deployments/cache/main.tf), compare the effective
   `template_vm_id` or Linux default with the approved revision. The
   [tag alias](../../tier-1/terraform/modules/environment_guests/template-catalog.tf) cannot select
   the clone source. Fresh guest TPMs require `tpm_state_present = false` on that source.
   [Intake](../../tier-1/terraform/deployments/intake/variables.tf) and
   [cache](../../tier-2/terraform/deployments/cache/variables.tf) default to full clones
   and reject `full_clone = false`. Both modules preserve the original clone on updates.
   A corrected input cannot establish disk independence for an existing guest.

Use the [cross-tier assessment](verification.md#reusable-vm-templates) to check actual reuse.

### Other service owners

The [independent clone requirement](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
applies to **every template-derived VM**. All three VM modules now validate `full_clone`
before creation. The default is true. An explicit false or a null reaching the module
is refused. A root may resolve an omitted optional value to its full-copy default.
In the upstream Homelab checkout, run `terraform test` from each tier's `terraform/modules/vm`
with the provider installed. The upstream `tests/placement.tftest.hcl` cases check refusal,
creation and a later source change while retaining the original clone. Generated tiers
include the [VM implementation](../../tier-0/terraform/modules/vm/main.tf) and omit the test fixtures.
For older installations, [migrate linked disks](../operations/01-hosting/templates/linked-clones.md)
before withdrawing the old source. The validation cannot inspect or convert those disks.

Follow [the service owners](shared-platform-review.md#other-platform-consumers) to their
specific OS and recovery needs. The publication field `placementConsistency.serviceCloneExamples`
checks named source bindings through the native parser. Its keys are model occurrences,
including optional choices. The [negative case](../../tests/test_selected_configuration_assessment.py)
substitutes the directory image for the issuer image. Both can be valid Linux templates,
but their qualifications are different. Profiles without a selected image retain that
decision with the site. Granting access to a service's own play does not grant infrastructure
write access. Only the two [delegated roots](delegated-capacity.md) implement that workflow.
Catalog membership alone cannot establish approval or guest compliance.

### Publication and delegated execution

The [template registry](../../tier-0/scripts/lib/template_baseline.py) binds an applied source,
provider endpoint, image checksum, consumer catalog fields, plan and qualification evidence
to a revision. The approved profile maps to `securityProfileRevision`.
[HL-LINUX-RELEASE](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
controls eligibility for new guests. Keep a retained guest's original revision and state.
The [lifecycle procedure](../operations/01-hosting/templates/template-lifecycle.md) separates
catalog synchronization, qualification and withdrawal.

[HL-PLATFORM-DELEGATED-CLI](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
realizes `HL-REQ-PLATFORM-DELEGATION` for the two Software Intake selections.
The [Tier 0 writer](../../tier-0/scripts/delegated-capacity.py) translates `cores`, `memoryMiB`
and `disksGiB` into `vm_instances` fields `cores`, `memory`, `disk_size_gb` and
`extra_disks[].size_gb`. It checks the full selected population against the request,
resolved resources, original state and private [policy and grant](delegated-capacity.md).
The [verification plan](verification.md#baseline-publication-and-delegated-capacity)
records the remaining enforcement and site checks.

## Platform guest handoff

For [`HL-REQ-PLATFORM-GUEST-HANDOFF`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml),
compare the approved guest request with fresh provider and guest observations before
releasing the VM for configuration. On a mismatch, retain the owning tier's original state
bindings, approved plan and partial result for reconciliation.
Use [the configuration handoff](../../architecture/generated/deployment/LinuxGuestDeploymentState.svg)
to identify the safe retry point.

For example, the [Tier 2 cache root](../../tier-2/terraform/deployments/cache/main.tf) applies
`cache_vm_defaults` to missing member settings. The [guest resolver](../../tier-2/terraform/modules/environment_guests/main.tf)
feeds each `vm_instances` key into the [VM module](../../tier-2/terraform/modules/vm/main.tf).
Compare `vm_id`, initial `node_name`, `bridge` and `vlan_id` with that guest's actual identity,
placement and NIC. Trace each disk's `storage_class` and any datastore override to its backing
volume. Check the effective firmware and TPM settings against
the [selected boot profile](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformBootIntegrity.sysml).

Apply the [shared provisioning behavior](../reference/capabilities/04-hosting/02-provisioning.md#guest-provisioning-and-acceptance)
to each selected key in the [Software Intake product architecture](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml).
Keep each result with the approved operation, owning state and guest key.

| Reviewed selection | Platform action and evidence scope |
| --- | --- |
| [Tier 2 cache](../../tier-2/terraform/deployments/cache/terraform.tfvars.example) | `provisionFirstCache` and `provisionSecondCache` use the same `cacheCapacity` request. Match `cache-1` and `cache-2` separately. Then check [group membership and placement](#cache-host-separation). |
| [Tier 1 publication](../../tier-1/terraform/deployments/intake/terraform.tfvars.example) | `provisionPublisher` uses `publicationCapacity`. Follow `intake-1` through the [intake root](../../tier-1/terraform/deployments/intake/main.tf) and its [own VM module](../../tier-1/terraform/modules/vm/main.tf). Check its full clone, OS and data volumes, NIC and profile. Verify the [mount and publication](../deployment/stage-02-trust/step-15b-verified-intake.md#figure-2-intake-worker-and-disks) separately. |

The [deployment helper](../../shared/scripts/deploy.sh) checks [the guest handoff](guest-handoff.md)
for both roots before resetting SSH trust or configuring guests. The [plan comparison](../../shared/scripts/guest_plan.py)
resolves the selected profile, disk mappings and network. The [readback](../../shared/scripts/check_guest_handoff.py)
compares both sources with the applied change. The [target check](../../shared/scripts/guest_targets.py)
resolves actual inventory groups and effective destinations with the play's variable files.
A saved-plan checkpoint retains the retry path. Releasing configuration again needs fresh evidence.

The [cache observations](software-intake-readback.md#interpret-the-result) also check the running
services after configuration. Other roots, credential isolation and enforcement of delegated
authority require separate work. The [handoff assessment](verification.md#platform-guest-handoff)
remains open at the site.

## Platform VM protection

A single host loss may remove at most one VM providing a protected function.
[Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
apply this obligation to every Proxmox consumer claiming redundancy or HA. The
[virtualization provider](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
owns `protectedGroups`. Each consumer uses a `ref part` that selects its rule from that
collection. The [Proxmox policy](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml)
specifies the settings once. Tier 0 owns [enrollment and enforcement](../deployment/foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms).
The service owner provides the complete population, tests the surviving function and
owns its [SLA restoration plan](../operations/06-resilience/recovery/README.md#plan-for-every-failure).

[Capacity qualification](../reference/capabilities/04-hosting/README.md#protected-capacity-lifecycle)
uses the selected service population and the same rule membership. The
[three loss examples](../operations/06-resilience/README.md#remaining-protection) illustrate
the different evidence needed for a standalone worker, a VM group and a host cluster.
The [deployment and observation checks](protected-capacity.md) bind `HL-CAPACITY-FITS` to the
effective cache and intake plans. The wrapper refuses colocated redundant guests even when
the shared node default would place them together. Tier 0 checks approved VMIDs and current
physical separation before changing a protected group. The guest receipt is an input to
`HL-CAPACITY-QUALIFIED`. Current provider, safeguard and service evidence remains necessary.
The host cluster uses its own selected inventory and loss budget. Other guest roots still
require an independent complete plan comparison.

| Consumer | Group supplied to Platform |
| --- | --- |
| [Software Intake](#cache-host-separation) | All cache members in the redundant selection. A standalone cache retains its VIP. |
| [Control](../../architecture/model/platform-services/workload-execution/kubernetes/ControlKaasTalosReference.sysml), [Services and Lab](../../architecture/model/platform-services/workload-execution/kubernetes/TalosKaasMemberRealization.sysml) | One voter group per cluster. Preserve each quorum and check [control-plane placement](#verify-the-selected-control-kaas-topology). Workers and scheduled workloads have separate roles. |
| [API gateways](../../architecture/model/platform-services/workload-execution/kubernetes/HomelabPrivateApiEndpoint.sysml), [directory](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml) and [public edge](../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml) | One group per function. Prove endpoint continuity or directory replication separately. |
| [Dedicated observability](../../architecture/model/cloud-service-management/operations/ObservabilityVmRealization.sysml) | Separate collector, metrics and search groups wherever the function claims protection. A lone Grafana instance gains no replica. |

### Verify multiple protected pairs

The [platform verification case](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml)
uses [SeparateVmPlacement and BalancedPairLoad](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml).
Publication evaluates [ten native examples](../../tests/fixtures/VmPairSpreadProbe.sysml) for the
per-group and aggregate conditions. The [automated placement tests](../../tests/test_vm_pairs.py)
also check whether competing restarts can all use distinct eligible slots.

From the upstream checkout, run the offline [placement check](../../scripts/skyview/check_vm_pairs.py)
against the [published selection](../../architecture/generated/manifest.json). It constructs a
balanced example for independent VM pairs and evaluates every single-host loss. The
[worked example](../reference/capabilities/04-hosting/05-availability.md#balance-independent-vm-pairs)
explains why the surviving members and the restart destinations need separate checks.

```bash
python3 scripts/skyview/check_vm_pairs.py --selection architecture/generated/manifest.json --pairs 3 --slots-per-host 3
```

With the three-host baseline, expect two members of different groups and one free slot per host.

| Result | What to check |
| --- | --- |
| `balanced` | Host loads differ by at most one VM and use of any two-host combination differs by at most one pair. |
| `survivesEveryLoss` | Each pair retains at least one member after each single-host loss. |
| `canRestoreEveryPair` | For each loss, all displaced members fit simultaneously on eligible survivors without moving their peers. |

Repeat with `--slots-per-host 2`. Each pair still has a survivor, but neither missing
member fits. Expect `canRestoreEveryPair` to be false and a nonzero exit.

For a synthetic host population, replace `--selection architecture/generated/manifest.json`
with `--hosts N`, substituting the desired count for `N`. The command assumes equally sized
VMs eligible on all hosts. It does not configure hosts, write Terraform inputs or predict
a scheduler's choices.
Use the following check on each real group and verify the combined resource budget,
storage, network access, service behavior and [recovery deadlines](protected-capacity.md)
at the site.

### Screen a maintenance window

Add `--maintenance` to use the published [four-host selection](../../architecture/model/configurations/FourHostMaintenance.sysml).
The ordinary pair screen uses the three-host baseline. For a selected deployment, use
[topology and whole-pool admission](workload-capacity.md) to check the actual host map
and complete Terraform demand across roots.
For `HL-REQ-PLATFORM-COMBINED-CAPACITY`, reconcile each selected `HL-PROXMOX-VM`
with its [profile and overrides](../../shared/scripts/guest_sizes.py) and provider devices.
The [VM catalog](../../shared/config/guest-sizes.json) owns `vm.<size>.cores` and
`vm.<size>.memory`. Export the resolved values with [workload_plan.py](../../shared/scripts/workload_plan.py).
Bind `HL-HOST-CAPACITY` to the approved physical ID in `limits` and `HL-HOST-LOSS-SLA`
to `restorationPlan.sla`. Check the declared [OSD, device and Fabric map](workload-capacity.md#qualify-ceph-backing)
against each replicated datastore. The [private assessment](../../scripts/skyview/check_sizing.py)
evaluates the native sums and floors before a site decision. Apply-time admission uses the
reviewed pool and [full placement check](../../shared/scripts/check_workload.py).
Changing the selection does not add a Proxmox host to a site or change a Terraform input.

For [hardware discovery](workload-capacity.md#capture-the-physical-inventory), follow
[`ServerEquipment`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
through `physicalHostId` to the private `hardware` record. Its `HL-SERVER-DISK` and
`HL-SERVER-NIC` occurrences correspond to `disks` and `nics` on that asset.
[Host readings](../../shared/scripts/host_inventory.py) supply the online core count and
usable MiB for [`HL-HOST-CAPACITY-MATCH`](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml).
[Cluster readings](../../shared/scripts/cluster_inventory.py) check the selected datastore,
pool and daemon hosts. [Bind](workload-capacity.md#bind-the-observations) both to the
same topology and repeat the comparison with fresh observations after apply.

`HL-MAINTENANCE-DRAIN-ASSESSMENT` ties the maintenance decision to
`HL-FN-PLATFORM-COMBINED-CAPACITY`. For the [outage report](workload-capacity.md#read-the-outage-report)
the [placement search](../../shared/scripts/workload_capacity.py) fixes the evacuation.
The [outage analysis](../../shared/scripts/outage_analysis.py) removes those exact node identities
from each provider. [Private sizing](../../scripts/skyview/check_sizing.py) evaluates
`HL-OUTAGE-POPULATION` for every distinct count combination and `HL-CFG-QUORUM-RETAINED`
at the lowest observed vote count per configured denominator and floor. These share
the native `survivors` result. The private report preserves each individual domain.
`HL-CEPH-MANAGER-RETAINED` checks the smallest surviving manager population in
`survivors`. For each store, `HL-REBUILD-MILESTONE` and `HL-SIZE-REBUILD` check
the host count and lowest logical capacity at each applicable recovery point.
Require space at first failed-host return with the drain still excluded, or earlier
if `requireRebuildWhileDown` is set. `replicatedStorage` also retains the independent
immediate I/O and observed space checks. Verify [continuity and return evidence](protected-capacity.md#ceph-management-and-first-return) separately.
The [comparison](../../scripts/skyview/topology_comparison.py) checks matching assumptions
and reports the [smallest passing candidate per copy count](workload-capacity.md#compare-maintenance-topologies).
The [incident check](../../shared/scripts/check_capacity.py) evaluates the actual first
host return separately from the projected population and the decision to resume work.

```bash
python3 scripts/skyview/check_vm_pairs.py --selection architecture/generated/manifest.json --maintenance --pairs 3 --slots-per-host 3
```

Inspect `maintenance.drains` for all four targets. For each drain the checker moves every
displaced member together, keeps its peer in place and tries each additional single-host
loss on the resulting placement. Three slots per host allow six members to fit on the
last two hosts. Repeat with two slots. Evacuation fits but simultaneous restoration
fails. Expect `canMaintainHA` to be false and the command to exit nonzero. Add
`--unavailable pve01` to the first command to check refusal from a degraded pool.

With `--hosts N`, the same check uses exactly N synthetic hosts. The alternate placement
search stops after 1,024 assignments per drain. Treat `evacuation-search-limit` as
inconclusive. All outcomes concern equal VM slots only. Check actual voting, fencing,
storage, network, guest compatibility and service recovery under the
[maintenance procedure](../operations/01-hosting/proxmox-ha.md#node-maintenance).
After an unexpected loss, keep planned work suspended. A successful placement
calculation supplies no evidence that the failed host has returned or that service
has recovered. Apply the [separate release checks](verification.md#planned-host-maintenance)
before resuming the interrupted window or admitting another drain.

### Check a protected VM group

Use [the Platform checker](../../scripts/skyview/check_proxmox_separation.py) once per function.
Keep the input and evidence private. Start with the complete reviewed plan for that owner.
Record `plannedAt` with its UTC offset, lowercase SHA-256 digests `planSHA256` and
`bindingSHA256`, and `members` as an array of integer `vmid` and planned `node` pairs.
Confirm the projection covers every expected VM. The generic checker accepts this reviewed
projection and its digest references. The [cache checker](software-intake-readback.md)
derives it directly from the saved plan and calls the same checks.

Use `redundant` or `ha` according to the agreed claim. The check covers the VM group only.
Cluster HA still needs three independent hosts, quorum, fencing and service-specific evidence.
A `standalone` selection has one VM and no separation claim. Omit the final two options for
a plan-only check. Set `AGE_SECONDS` from the approved observation window.

```bash
python3 scripts/skyview/check_proxmox_separation.py \
  --claim redundant --selection "$EVIDENCE/group.json" \
  --observation "$EVIDENCE/observed.json" --max-observation-age "$AGE_SECONDS"
```

For independent readback, retain the two digests, `observedAt` with offset and a `proxmox`
array with each actual `vmid`, `node`, `type: "qemu"`, `template: false` and `status: "running"`.
For protected groups include the fields below. Take one consistent sample after the plan.
Use the oldest HA reading for `ha.observedAt`. Repeat the full comparison after any move,
restart, replacement or change in membership.

| Field | Required independent evidence |
| --- | --- |
| `hosts` | Array of `nodeName` and `physicalHostId` pairs from the current node-to-asset inventory. Include exactly the nodes running these VMs. Different aliases for the same hardware fail. |
| `ha` | Object with `observedAt` including offset, `quorate: true`, `crm: "active"` and `fencing: "armed"`. Confirm cluster quorum, active resource manager and protection from [Tier 0 HA observations](../operations/01-hosting/proxmox-ha.md). |
| `ha.resources` | Array covering exactly the selected HA service IDs. For each, record `sid` as `vm:<VMID>`, requested `state`, observed `status` and current controller `node`. Both states must be `started`. The assignment must match running VM inventory. |
| `ha.rules` | Array of all resource-affinity rules touching any selected VMID. The reviewed group uses one rule. Record its `rule` ID, `type: "resource-affinity"`, `affinity: "negative"`, `disable: false`, `effective: true` and `resources` array of all selected `vm:<VMID>` strings. |

These are normalized evidence fields. Capture the effective controller state and any conflicts,
including constraints from other rule types, alongside the raw configuration. Only set
`effective` after reconciling both. Do not copy the [desired HA inputs](../deployment/foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms)
into observed fields. Keep partial or inconsistent evidence open.

Distinct planned node names alone leave physical placement open. Observed separation
cannot prove safe restart. Verify fencing, destination capacity, networks and access to
all required volumes separately. Retain the survivor and keep the affected VM down if
the only target already runs a peer. Record service return and restored protection separately.

## Cache host separation

The [product selection](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
binds `HL-CACHE-HA-RULE` to the same `members` and `memberCount` as the service. Publication
assesses the requested rule, its multiplicity and membership bindings, and resolves
`HL-CACHE-INITIAL-1` and `HL-CACHE-INITIAL-2` through the selected runtimes to independent
physical servers. The host-count check is an upper bound on possible placements.

| Owner | Binding and evidence |
| --- | --- |
| Tier 2 creation | [Cache inputs](../../tier-2/terraform/deployments/cache/terraform.tfvars.example) select `vm_instances[key].proxmox_node_name` or inherit a common default through the [guest resolver](../../tier-2/terraform/modules/environment_guests/main.tf). Reject duplicate planned nodes. |
| Tier 0 placement | The [VM module](../../tier-2/terraform/modules/vm/main.tf) ignores later node moves. Use the [HA resource and rule maps](../../tier-0/ansible/group_vars/proxmox_ha.yml.example) for the actual VMIDs and [one negative resource rule](../deployment/foundation/proxmox/step-1b-cluster-ha.md#separate-redundant-vms). The maps are empty by default. |
| Service owner | Reconcile [controller, provider and physical identities](software-intake-readback.md#record-current-observations). Use [HL-VC-CACHE-HOST-LOSS](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) for the separate host-loss, survival and repair trial. |

## Software Intake guest networks

The [VM loss scenario](../../architecture/model/HomelabSystemSpecification.sysml)
leads to the shared [VM deployment rule](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml).
The selected `referenceExample` binds exactly two named occurrences of `VirtualCacheGuest`
to `CacheService.members[memberCount]`. Publication checks the resolved collection, IDs,
keys, count, redundancy selection and nesting. Only the reference uses those two fixed keys.
Both the solution and the [full-clone deployment](../deployment/stage-01-software-intake/README.md#cache-full-clone-deployment)
show the same two guests. Change `VirtualCacheGuest` for their shared structure.
The [guest detail](../deployment/stage-01-software-intake/README.md#cache-guest-realization)
shows boot, health and I/O once on the definition. The pinned renderer loses the guest
context of inherited connections ([SkyView #157](https://github.com/Rexus/SkyView/issues/157)).
Check each member's own OS and disk against the native source and plan.

[HL-REQ-INDEPENDENT-CLONE](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml)
applies to template-derived VMs. The selected cache profile sets `fullClone = true`. Cases
`HL-VC-CACHE-CLONE-1` and `HL-VC-CACHE-CLONE-2` apply the same platform test to the two keys.

[Guest provisioning](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml)
uses the proposal and permission from the [capacity change](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml).
Permission alone cannot release a guest. The guest action checks the source, copy mode and
providers before creation and requires inspection before release. The generic change model
does not bind its commit result to those outcomes. Check that agreement at the
[writer boundary](verification.md#reusable-vm-templates) before claiming end-to-end coverage.

| Decision | Authoritative input and consumer | Check |
| --- | --- | --- |
| Approved source | `vm_instances[key].template_vm_id` overrides `default_linux_vm_template_id`. The [resolver](../../tier-2/terraform/modules/environment_guests/main.tf) uses the Shared catalog for the source node. | Match the reviewed source on creation. Check the original creation record separately for retained guests. |
| Copy mode | [Cache variables](../../tier-2/terraform/deployments/cache/variables.tf) reject false in both the group and individual inputs. The [VM module](../../tier-2/terraform/modules/vm/main.tf) passes the resolved `full_clone` to `clone.full`. | [Offline tests](../../tests/test_tier_cache_compute.py) check refusal and a template change. [Plan and readback](software-intake-readback.md) cover each selected key. |
| Boot and service state | The template's imported OS disk supplies a full copy for each guest. Terraform attaches separate data storage. Ansible configures Squid and keepalived. | Prove distinct guest disks with no parent dependency. Check the UUID mount and preservation of existing data separately. |

The VM lifecycle ignores later clone changes. Source rotation alone cannot recopy the OS,
patch a running guest or repair a linked clone. Other VM roots need their own enforcement
review before claiming platform-wide conformance.

The [cache root](../../tier-2/terraform/deployments/cache/main.tf) applies
`cache_vm_defaults` under each explicit guest override before iterating the same VM module.
Keep VMIDs, guest addresses, placement and storage settings with their IaC owners.
The [group](../../tier-2/ansible/inventory/hosts.yml.example) drives one cache role
and [peer enumeration](../../shared/ansible/roles/shared/templates/keepalived.conf.j2).
For a different population, provide the independent reviewed keys to the binding
and [readback checks](software-intake-readback.md#capture-and-check-the-plan).
Both compare exact membership. Neither creates resources or resizes the reference diagram.

Follow the [selected guests](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
to the [owning networks](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml).
Both networks belong to Edge / DMZ. A guest's tier controls administration independently of that membership.

| Consumer and guest reference | Provider and selector | Owners of concrete inputs |
| --- | --- | --- |
| Tier 2 cache pair, `HL-CACHE-EXTERNAL-EDGE` | `HL-NET-EXTERNAL-EDGE`, `external_edge` → `edge` | [Cache deployment](../../tier-2/terraform/deployments/cache/terraform.tfvars.example), [tier networks](../../tier-2/terraform/common.tfvars.example), [addresses and VIP](../../tier-2/ansible/group_vars/cache.yml.example), [inventory](../../tier-2/ansible/inventory/hosts.yml.example) |
| Tier 1 publication worker, `HL-VERIFIED-PUBLICATION-NETWORK` | `HL-NET-DELIVERY-EDGE`, `delivery_edge` → `build` | [Intake deployment](../../tier-1/terraform/deployments/intake/terraform.tfvars.example), [tier networks](../../tier-1/terraform/common.tfvars.example), [address](../../tier-1/ansible/group_vars/intake.yml.example), [inventory](../../tier-1/ansible/inventory/hosts.yml.example) |

The [binding check](../../scripts/skyview/check_edge_disk_binding.py) resolves the VM selector
or deployment default, then compares it with both native `inputKey` values. For the checked-in
examples, compare `bridge` with the provider's `vnetName` and require an absent or null
guest tag. A tier override replaces a complete [shared entry](../../shared/config/platform.tfvars).
The selected CIDR supplies the prefix. Trace the Ansible target into the guest module,
NIC and cloud-init arguments. Site overrides retain the logical key. Check actual attachment
and tagging against the reviewed site mapping, plan and provider inventory.

For the [cache pair](../deployment/stage-01-software-intake/README.md#cache-guest-realization),
`HL-CACHE-EXTERNAL-EDGE` references `HL-NET-EXTERNAL-EDGE`. Its subnet supplies the settings
for both `platform_host_ips` entries. The service and both keepalived processes refer to
`HL-PRODUCT-CACHE-LISTENER` under that network. Check `cache_proxy_vip_cidr` separately
from the member addresses and retain its own prefix, including a site-selected `/32`.

Both members use `VirtualCacheGuest`, which specializes `CacheGuestOnPreparedEdge`.
That shared definition connects its NIC to the [prepared VNet](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml).
The VNet exposes the network's guest port by binding. Each overview connection binds
to its member's inherited attachment. Verify a single NIC path through `edge` with
no guest VLAN tag. Check the [guest route, DNS and service endpoint](software-intake-readback.md)
independently.

Use the [pinned publication environment](publication.md#publish-and-check) and the Python
dependencies in the [workflow](../../.github/workflows/skyview-publication.yml) from the upstream root.

```bash
python3 scripts/skyview/check_edge_disk_binding.py --profile all --native
python3 scripts/skyview/check_issuer.py --native
python3 -m unittest discover -s tests -p test_issuer_binding.py
python3 -m unittest discover -s tests -p test_guest_iac_bindings.py
python3 -m unittest discover -s tests -p test_cache_readback.py
```

`all` includes the edge boot disk and the runner, cache and intake network checks. For an
initialized base deployment, use `--profile cache` or `--profile intake`, `--native`,
`--initialized`, `--tier-root` and `--shared-inputs`. For the cache pair, compare the
[saved plan and independent observations](software-intake-readback.md) with the same binding.
Provider-resolved addresses, DHCP leases, overlays and effective site routing need their
own evidence. A valid attachment never establishes firewall permission.

### Infrastructure issuer starter

The [issuer check](../../scripts/skyview/check_issuer.py) covers the public starter portion of
`HL-VC-TRUST-ISSUER-READINESS`. It reads [Tier 0 foundation](../../tier-0/terraform/deployments/foundation/terraform.tfvars.example)
and follows the environment and VM modules to the declaration of the Proxmox guest.
Use `--native` for the additional selected model comparisons. The
[issuer product](../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml)
owns `HL-ISSUER-PRODUCT-VM` and uses the [four-host runtime](../../architecture/model/configurations/FourHostMaintenance.sysml).

| Input and owner | Resolution and check |
| --- | --- |
| `vm_instances["ca-1"]` and [template recipe](../../tier-0/templates/proxmox.yml.example) | Compare `template_vm_id`, Debian build, full clone, enabled agent channel and fresh guest TPM. Confirm image promotion independently in the applied catalogue. |
| `size` and [guest profiles](../../shared/config/guest-sizes.json) | Compare the profile key to `HL-ISSUER-PRODUCT-SIZE`. Resolve sockets, cores and dedicated memory without overrides. Account for the deployed guest once in the combined plan. |
| [Network example](../../tier-0/terraform/common.tfvars.example) and [host IP map](../../tier-0/ansible/group_vars/foundation.yml.example) | Compare the network input key and VNet ID to the model. Check the static address against the selected subnet and gateway and reject an extra guest tag. Confirm actual name resolution at handoff. |
| `storage_class`, `extra_disks`, [platform mapping](../../shared/config/platform.tfvars) and [issuer group](../../tier-0/ansible/group_vars/issuer.yml.example) | Check both explicit local disks, inherited initialization and TPM storage, the model class and example datastore. Follow `scsi1` to the required device and mount point. Verify disk identity, UUID, filesystem, bind mount and original state separately on the selected guest. |

The Tier 0 operator records the [guest release before configuration](../deployment/stage-02-trust/README.md#step-4-provision-the-issuer-and-attached-storage).
The automatic handoff for the cache and intake roots does not cover the Tier 0 foundation root.
The check also requires the dedicated issuer and an empty connected root group in the
[example inventory](../../tier-0/ansible/inventory/hosts.yml.example). It cannot qualify site
overrides, placement, isolation, usable keys or recovery. The [deployment guide](../deployment/stage-02-trust/README.md)
owns the operator checks and [acceptance evidence](../operations/03-cryptography/certificate-authority.md#acceptance-evidence).

For the optional generated-repository cross-check, install Terraform and `ansible-playbook`
and set `HOMELAB_TF_MIRROR` to an absolute filesystem mirror of the locked `hashicorp/external`
provider. The guest tests run `terraform console -plan` on each generated resolver without
managed resources or Proxmox configuration and compare controller-only Ansible assertions.
The standard publication job leaves this separate tool check out.

<a id="verify-the-selected-control-kaas-topology"></a>

## Verify each selected KaaS topology

After cluster qualification, follow [the workload execution check](workload-execution.md)
for a selected Deployment. `HL-VC-K8S-WORKLOAD-EXECUTION` checks the controller and
backend identities for one revision. `HL-VC-APPLICATION-HANDOFF` also needs an accepted
source, an authorized writer, independent service checks and recovery evidence.

The [selected native configuration](../../architecture/model/configurations/ThreeHostBaseline.sysml)
supplies the voter count, quorum, one-host failure budget and voter distribution across
physical slots for Lab, Services and Control. Each tier's Terraform root supplies the
resource keys, VMIDs and concrete site settings.
Apply the comparison to the full final resource set from the saved plan. A plan with no changes can
satisfy the design. A count of three by itself leaves open whether the voters share a failure domain.

The owning operator uses `bash scripts/kubernetes-cluster.sh plan` and
`bash scripts/kubernetes-cluster.sh export-plan` to prepare a private review. Retain the exact
export under protected custody before apply, as the wrapper removes the working export.
Run the [topology check](../../scripts/skyview/check_control_plan.py) from the source checkout.
Use `--cluster-role lab` for Tier 2, `services` for Tier 1 or `control` for Tier 0 (the default).
Select the matching tier's plan, host mapping and observation for each run.

```bash
python3 scripts/skyview/check_control_plan.py \
  --cluster-role control \
  --selection architecture/generated/manifest.json \
  --terraform-plan path/to/tier-0/secrets/talos/plan.json \
  --host-slots path/to/control-host-slots.json
```

For a [larger pool](workload-capacity.md), keep the three selected voter slots here.
Map them to the same three physical identities used by those voters in the full pool.
The combined check covers all eligible hosts, including worker-only and spare nodes.
The private host mapping contains `hosts`, an array in native slot order. Each row has the verified
Proxmox `nodeName` and independently established `physicalHostId`. The checker joins the full
planned Proxmox and Talos populations by resource key, validates each required identity and role,
checks the selected tier tag, Talos targets, bootstrap voter and scheduling path,
compares that role's voter distribution with the native vector, and evaluates the minimum quorum
after losing any one host. It reports planned VM creates, replacements and deletes separately from
that end-state result. Keep the saved binary plan and its JSON private. The JSON can contain secrets.
[Terraform plan JSON format](https://developer.hashicorp.com/terraform/internals/json-format)

For a deployed site, add `--observation path/to/control-observation.json` and
`--max-observation-age` with the approved age in seconds. Supply `planSHA256`, `clusterName`, and a
timezone-aware `observedAt`. Include `proxmoxGuests` from current provider inventory with `name`,
`vmId`, `nodeName`, `resourceType`, and `template`, and `talosVotingMembers` from observed etcd
membership joined to those guest identities. Record only non-template QEMU VMs for the expected
guests and only confirmed voters. Preserve the acquisition provenance with the private evidence.
An observation can then show which voters exist and how they are spread across the current physical
hosts. A controlled host-loss rehearsal separately qualifies availability and acknowledged writes.

## Project the Control database count into Ansible

[ThreeHostBaseline](../../architecture/model/configurations/ThreeHostBaseline.sysml) owns
`postgresMemberCount`. [Publication](publication.md) checks both logical databases, the selected
PostgreSQL instances and their separate host allocations. A count change without matching members
fails that assessment. The [Tier 0 role](../../tier-0/ansible/roles/control_applications/defaults/main.yml)
accepts one shared `control_applications_database_instances` default. Unequal selections need
a revised role interface. Its [preflight](../../tier-0/ansible/roles/control_applications/tasks/preflight.yml)
requires an odd count of at least three.

After publishing the reviewed model, run this from the source checkout with PyYAML and Jinja2.

```bash
python3 scripts/skyview/check_control_database_counts.py \
  --selection architecture/generated/manifest.json --check-defaults
python3 -m unittest discover -s tests -p 'test_control_*.py'
```

If the check reports a new count after a design change, review membership and placement.
To update the default, replace `--check-defaults` with `--write-defaults` in the first
command. Review the diff and repeat both checks.
Only the marked scalar in the source role is generated. The adapter refuses a stale source or
assessment tool, duplicate YAML keys, a missing marker or a failed selection. The
[collection refresh](../development/generated-repositories.md#refresh-and-local-ownership) carries the reviewed default into Tier 0.
Retain local settings and check for overrides in group variables and playbook arguments.
The [release template](../../tier-0/ansible/roles/control_applications/templates/releases.yml.j2)
passes the effective count into each product's [database manifest](../../tier-0/ansible/roles/control_applications/templates/database.yml.j2).
Review the actual instance change and data protection before any authorized rollout.

## Verify rendered Control database counts

The selected [Control product model](../../architecture/model/application-services/applications/ControlServicesProductArchitecture.sysml)
supplies the member counts for `HL-PRODUCT-IDP-DB` (Keycloak) and `HL-PRODUCT-INVENTORY-DB` (NetBox).
The [Stage 6 Control Applications procedure](../deployment/stage-06-secrets/procedures/control-applications.md#render-and-apply)
links to the owning render steps for each product. Use the `keycloak-before.yml` and `netbox-before.yml`
generated from the same intended Tier 0 configuration. The role writes them under the private
`control_applications_output` directory, which defaults to `secrets/control-applications/`.

From the Homelab source checkout, use the [database count check](../../scripts/skyview/check_control_database_counts.py)
with PyYAML available and paths to the actual render outputs.

```bash
python3 scripts/skyview/check_control_database_counts.py \
  --selection architecture/generated/manifest.json \
  --manifest path/to/tier-0/secrets/control-applications/keycloak-before.yml \
             path/to/tier-0/secrets/control-applications/netbox-before.yml
```

The checker verifies the current model source hashes and native tool pins, then joins each namespaced
CloudNativePG `Cluster` to its modeled database. Each rendered `spec.instances` must match that database's
selected members. Keep the rendered manifests private. The result covers the rendered desired state.
Site evidence separately records live members, placement, readiness and recovery of acknowledged writes.

## Check the NetBox workload and network paths

The [selected Control workload model](../../architecture/model/application-services/applications/kubernetes/ControlWorkloadArchitecture.sysml)
links NetBox to its namespaces, cache Pods, Service DNS, private ingress and the cluster's platform providers.
Run the [role render contracts](../../tests/test_tier_control_applications.py) to compare the authored
cache Service and StatefulSet selectors, TLS port and data mount, and the declared ingress and CNPG writer inputs.
The Helm chart publishes the web Deployment and Service. Compare the selected manifest with the private
ingress using the same namespace, backend port and the web Pod selector. Keep the chart render status separate.

The Ingress consumes `control_applications_hosts.netbox` and the selected private ingress class and TLS secret.
The site's private DNS and routing must reach Traefik. Same-namespace client settings use `netbox-cache`
and `netbox-db-rw`. The role renders the headless cache Service and CNPG Cluster. The CNPG operator
reconciles the writer Service. Read back DNS, TLS, ready endpoints and the actual current writer separately.

Check effective Talos machine configurations where the selected Cilium values use the local KubePrism
endpoint. This is Kubernetes management traffic. The NetBox workload's TLS database/cache requests and
the private client HTTPS ingress have separate acceptance paths.

## Ceph device backing and protected execution

Follow [VM disk storage](../reference/platform-inputs.md#vm-disk-storage) through the
[four-host selection](../../architecture/model/configurations/FourHostMaintenance.sysml).
The selected configuration assessment records the resolved identifiers in
`placementConsistency.vmDiskBacking`. Compare each planned disk with the effective
site inputs, then check its volume on the node. An ID alone cannot establish the storage type.

| Model identity | IaC selection | Check |
| --- | --- | --- |
| `HL-VM-DISK-DEFAULT` → `HL-PROXMOX-SHARED-STORE` → `HL-MAINT-STORAGE` | [Linux class map](../../shared/config/platform.tfvars) → [VM disk](../../tier-1/terraform/modules/vm/main.tf). Default `shared` resolves to `vm-data`. | Check [class and disk overrides](../../shared/scripts/guest_plan.py) and [all planned workloads](../../shared/scripts/workload_plan.py). Compare the [approved site pool](workload-capacity.md#qualify-ceph-backing) with the actual Ceph registration and readback. |
| `HL-TALOS-REFERENCE-SHARED-STORE` | [Talos node inputs](../../tier-0/terraform/deployments/kubernetes/terraform.tfvars.example) select `vm-data` directly. | Match OS, EFI, TPM and seed disks where present. Check ISO media separately. |
| `HL-VM-DISK-LOCAL-ID` | Explicit `local` selects `local-zfs`, including [cache](../../tier-2/terraform/deployments/cache/terraform.tfvars.example) and [intake](../../tier-1/terraform/deployments/intake/terraform.tfvars.example). | Check the hosting node and the actual volume. Another node with the same storage ID cannot establish accessibility. |
| `HL-TEMPLATE-IMAGE-STORE` → `HL-PROXMOX-CEPHFS-IMPORT` | [Template catalog](../../tier-0/templates/proxmox.yml.example) or [immutable publication](../../tier-0/ansible/group_vars/immutable_template.yml.example) selects `cephfs` for `image_datastore_id`. | Verify Import content and the authorized image on the publishing node. The explicit `local` fallback changes staging only. Check the target template disk independently. |

- The [Ceph product model](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
  defines an optional `ceph` part (`HL-PROXMOX-CEPH`) of type `CephHostServices` on `ProxmoxHostRuntime`.
  The four-host configuration selects that part on every host. Its `managersByHost` vector
  makes `managerEnabled` true only on `pve01` and `pve02`. Compare those
  assignments with the [private manager placement](workload-capacity.md#qualify-ceph-backing)
  and observed daemon hosts. Check the active role separately because either manager can take it.
  The checked-in
  [RBD CSI profile](../../shared/ansible/roles/cluster_platform/templates/ceph-rbd.yml.j2)
  consumes an existing pool. Use selected site inventory, OSD-to-device mappings, CRUSH rule and
  [failure capacity qualification](../deployment/foundation/proxmox/step-1b-cluster-ha.md#make-guests-movable)
  as independent evidence for the host, device and remaining-capacity assignments.
  The native publication gate exercises multi-device extents, shared media, and refusal of a
  foreign backing device using the model’s own host-membership rule.
  For [observed storage](workload-capacity.md#qualify-observed-storage), follow
  `HL-CEPH-OSD-DATA-EXTENT` and the optional DB/WAL roles to `HL-CEPH-EXTENT-PHYSICAL-BACKING`.
  [Storage qualification](../../shared/scripts/storage_qualification.py) joins the selected
  per-host disk IDs, pool and OSD UUIDs with the physical samples and current placement.
  The plan supplies pending VM disk demand. [Private sizing](../../scripts/skyview/check_sizing.py)
  passes each free-space budget to `HL-STORAGE-HEADROOM` under the combined capacity case.
- The [protected runner model](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml)
  binds the runner's storage, management network, original workspace and scoped secret interface.
  The [Tier 0 runner starter](../../tier-0/terraform/deployments/infrastructure-runner/terraform.tfvars.example)
  supplies the `scsi0` capacity and the NIC's `network_zone_key`. The
  [Tier 0 network inputs](../../tier-0/terraform/common.tfvars.example) select `admin` as
  the VNet ID, with no guest tag and explicit IPv4 CIDR and gateway. An optional subnet
  lookup can supply addressing independently of that attachment.
  The [guest binding check](../../scripts/skyview/check_edge_disk_binding.py) reads the actual
  inputs and checks the Proxmox NIC and disk arguments. Its source comparisons cover checked-in
  inputs and isolated alternatives. Site qualification uses the resolved plan and network records.
  The [handover role](../../tier-0/ansible/roles/infrastructure_runner/tasks/handover.yml)
  owns transfer of the original workspace. The
  [credential procedure](../deployment/stage-09-development/procedures/vault-ci.md)
  supplies the approved project and policy inputs. Site acceptance includes the authorized operation,
  a rejected out-of-scope operation, one state writer and a verified independent recovery.

### Check the runner's management NIC

Follow `HL-NET-VM-ADMINISTRATION` under Control in the
[network plan](../../architecture/model/cloud-infrastructure/shared-platform/networking/PlatformNetworkArchitecture.sysml).
The runner selects `management`. Its NIC uses the `admin` VNet on VLAN 14. Host management
stays on the VLAN 10 underlay in Fabric. Terraform merges shared inputs with tier overrides.
[Group variables](../../tier-0/ansible/group_vars/infrastructure_runner.yml.example) supply
`platform_host_ips["iac-1"]` to the [inventory](../../tier-0/ansible/inventory/hosts.yml.example).
The checked-in static example must resolve `ansible_host` to that address. The address and gateway
must be distinct usable hosts in the selected CIDR. The CIDR supplies the prefix. There is no
architecture-owned numeric prefix constraint for this network.

After [native validation](publication.md#publish-and-check), keep the same three SkyView environment
variables. Run from the root with python-hcl2, PyYAML and Jinja2 as pinned in
[the publication workflow](../../.github/workflows/skyview-publication.yml).

```sh
python3 scripts/skyview/check_edge_disk_binding.py --profile infrastructure-runner --native
python3 -m unittest discover -s tests -p test_guest_iac_bindings.py
```

With `--native`, the pinned evaluator compares the Terraform key with `inputKey` on both
the runner's network reference (`HL-IAC-RUNNER-MANAGEMENT`) and its shared provider.
For the public starter, also check the VNet ID against `vnetName` and reject a guest tag.
Without that flag the command checks only implementation inputs. The check follows the
starter's explicit inventory expression and module arguments through
the Proxmox NIC and cloud-init IPv4 inputs. It rejects a conflicting address or guest tag on an
SDN lookup. Provider-supplied prefixes and gateways need a resolved plan. DHCP needs a lease
and route check. For site overrides, compare effective Ansible variables, the plan and the
actual NIC, address and route before accepting the attachment.

## Edge boot disk

The [edge guest model](../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
identifies `HL-EDGE-GUEST-OS-DISK` and its deployment input. Tier 2 owns the selected size in
`vm_instances[*].disk_size_gb` in the
[Edge starter](../../tier-2/terraform/deployments/edge/terraform.tfvars.example).
The [environment module](../../tier-2/terraform/modules/environment_guests/main.tf) carries it into the
[Edge VM call](../../tier-2/terraform/deployments/edge/main.tf), and the
[VM module](../../tier-2/terraform/modules/vm/main.tf) supplies the size of `scsi0`.

The [guest binding check](../../scripts/skyview/check_edge_disk_binding.py) checks that the
starter supplies a valid provider size and that it reaches the named disk argument. A specific site
uses its resolved plan and the provisioned disk when accepting live capacity. Any workload or
approved template minimum needs a separately owned criterion.

## Product backups and independent recovery

- `HL-REC-ACCESS-OFFSITE` supplies the additional retained copy for the selected failure boundary.
  The [recovery design](../reference/capabilities/11-operations/04-backup-recovery.md) owns
  independence, version compatibility and custody. The
  [recovery-set checks](../operations/06-resilience/backups/recovery-set.md) require the complete
  selected set and independently accessible recovery material. Provisioning and actual recovery
  rely on the site's approved transport and evidence.
- The [GitLab component model](../../architecture/model/platform-services/software-supply/software-delivery/GitLabDataBackupRealization.sysml)
  references the existing PostgreSQL, Redis and Gitaly instances. The
  [Tier 1 backup inputs](../../tier-1/ansible/group_vars/development_data.yml.example) own destination,
  schedule and approved settings. The
  [backup job](../../tier-1/ansible/roles/development_data/templates/backup.sh.j2) checks selected
  repository identity, quiesces one live component, creates its encrypted snapshot, requests
  restart and verifies the repository. The independently owned NAS export belongs to the optional
  filesystem mode. Restore evidence must cover the selected component and compatible application set.
- `HL-KEYCLOAK-FILES` connects `HL-CTRL-APPS-KEYDB` to the Tier 0
  [files backup inputs](../../tier-0/ansible/group_vars/control_applications.yml.example) and
  [shared job and claim bindings](../../shared/ansible/roles/postgresql_file_backup/templates/resources.yml.j2).
  The live database selects its own qualified block class. The backup job mounts the backup-only
  NFS claim and verifies the completed file set. The
  [file restore inputs](../operations/06-resilience/recovery/cnpg-files.md) specify the exact
  completed set, source image, read-only claim, fresh staging and verified target. Actual recovery
  requires observations of original identities, compatible records, elapsed time and writer handoff.

## Independent monitor, dedicated telemetry and offline custody

| Model concern | Implementation and evidence owners |
| --- | --- |
| Managed independent monitor | [Tier 0 foundation inputs](../../tier-0/terraform/deployments/foundation/terraform.tfvars.example) select the optional managed VM. The [monitoring role](../../tier-0/ansible/roles/infrastructure_monitoring) owns Netdata and its bounded history. The [guide](../deployment/stage-06-secrets/procedures/independent-monitoring.md) distinguishes an approved existing host and site failure domains. |
| Dedicated observability VM reference | [Tier 1 VM inputs](../../tier-1/terraform/deployments/observability/terraform.tfvars.example) own the seven guest selectors and their storage/network inputs. The [service role](../../tier-1/ansible/roles/observability_vm) realizes scoping, dual metrics destinations, search, frontends and Netdata. [Existing fixtures](../../tests/test_tier_observability_vm.py) check local source/rendered configuration, while the planned native case still needs commissioned behavior and recovery evidence. |
| ORCA original-state custody | The [ceremony deployment](../../tier-0/terraform/deployments/ceremony) owns the optional local ISO guest and physical media passthrough. The [offline wrapper](../../tier-0/scripts/offline-root.sh), [volume guide](../deployment/stage-02-trust/procedures/orca-disk-unlock.md) and [restore procedure](../operations/03-cryptography/offline-root.md#restore-and-test-a-copy) own the distinct local unlock, signing and archival recovery paths. Site device and original-key evidence stay with the custodian. |

## Bootstrap, general Podman execution, enrollment and HA

The [bootstrap guest model](../../architecture/model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml)
binds a manually created guest and its approved existing-host alternative to the same execution
role. The [procedure](../deployment/foundation/bootstrap/README.md#figure-1-bootstrap-execution-host)
owns the guest inputs, retained files and independent access. Tier 0 deployment roots run from
this workspace without owning its VM.

The [general Podman runner model](../../architecture/model/platform-services/software-supply/software-delivery/PodmanRunnerVmRealization.sysml)
binds `runner-1` to the Tier 1 guest root and tagged Delivery edge attachment. The
[runner procedure](../deployment/stage-09-development/step-14b-podman-runner.md)
owns registration, scope and output checks. The [logging enrollment model](../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml)
binds its producer path to the [Stage 3 enrollment procedure](../deployment/stage-03-logging/README.md#figure-4-logging-enrollment)
and the [logging PKI role](../../tier-0/ansible/roles/logging_pki/tasks/main.yml).

For `HL-REQ-PL-PRODUCER`, trace the [issuer selection](../deployment/stage-03-logging/README.md#step-3-select-producers)
to the following inputs. The [producer design](../../architecture/model/security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml)
is reusable. The [issuer](../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml)
selects the two members under `HL-ISSUER-PRODUCT-SENDER` when enrolled.
The [receiver guest](../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
uses the same type under `HL-OPS-LOG-SENDER` for `log-1-os`. This path shares the receiver's
failure domain. Its marker cannot establish delivery from the issuer's network.

| Model selection | Implementation owner and check |
| --- | --- |
| `HL-LOG-FORWARDER-TYPE` and `HL-LOG-STREAM-COUNT` | Resolve [logging_producer_hosts](../../tier-0/ansible/group_vars/logging_producers.yml.example) against existing inventory and the [tier catalog](../../shared/ansible/roles/log_forwarder/tasks/catalog.yml). An explicit `streams` list replaces the implicit journal. Compare names and count with the selected members. The upstream active entry is `log-1` alone. |
| `HL-LOG-INPUT-CHOICE` | [Validate each selection](../../shared/ansible/roles/log_forwarder/tasks/streams.yml) before preparation. Match journal or file input, separate state directory and peer in each [sender configuration](../../shared/ansible/roles/log_forwarder/templates/sender.conf.j2). Read the appender path from the installed issuer configuration. |
| `HL-PL-SUBMISSION` and `HL-PL-ACCEPT` | Resolve the approved `logs` name to the chosen receiver and check the permitted network path separately. Match both TLS enrollments against the [receiver template](../../tier-0/ansible/roles/syslog_ng/templates/receiver.conf.j2), source catalog and retained originals. The peer address is the address observed at intake. |

The [catalog tests](../../tests/test_tier_logging_catalog.py) and [workflow tests](../../tests/test_tier_logging_workflow.py)
exercise starter selection, rendered inputs and refusal. The [per-stream evidence check](operations-evidence.md#producer-interruption-and-recovery)
requires private observations. Check the full set against the same approved configuration before accepting the producer.

[Proxmox HA behavior](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml) uses live
enrollment, resource ownership, retry settings and protection readback as inputs. The
[operations guide](../operations/01-hosting/proxmox-ha.md) identifies selected IaC inputs and
controller evidence. The synthetic predicate probe does not set site values.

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
