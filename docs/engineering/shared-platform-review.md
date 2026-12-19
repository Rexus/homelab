# Shared Platform review against Software Intake

**Decision for the cache pair and `intake-1`.** Both owners answer the same six design
questions. Keep guest creation, protection and recovery reusable in Shared Platform. Software
Intake selects the guests and defines what usable service means. This design review covers those
two selections. Site readiness, broader delegation and owner acceptance remain open.

Start at [System Overall](connected-architecture.md#from-system-overall).
Follow [`HL-NEED-CAPACITY`](../../architecture/model/HomelabConcept.sysml) to the
[capacity change scenario](../../architecture/model/cloud-service-management/change-management/HomelabChangeUseCases.sysml).
Check the [system obligations](../../architecture/model/HomelabSystemSpecification.sysml)
for change authority, state custody, reusable templates and guest security. In the
[logical architecture](../../architecture/model/HomelabLogicalArchitecture.sysml),
`HL-INTAKE-RESOURCES` leads from Software Intake to Shared Platform. Follow
`HL-PLATFORM-BACKING` to Hardware, then trace a failed provider back to each affected service.

## Compare the six responsibilities

| Question | Shared Platform | Software Intake |
| --- | --- | --- |
| Who needs what? | [Request a guest, maintain and restore capacity](../../architecture/model/cloud-infrastructure/shared-platform/PlatformUseCases.sysml) | [Retrieve and verify software or continue with intake withheld](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml) |
| What must hold? | [Independent clones, confirmed handoff and protected groups](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) | [Stable listener, admission, client verification and no bypass](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml) |
| What happens on refusal? | [Hold a mismatched guest for reconciliation](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml) | [Deny a disallowed retrieval and preserve client verification](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml) |
| Who supplies the capability? | [Infrastructure control, execution, storage and network providers](../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml) | [Shared listener, policy proxy and disposable cache](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeLogicalArchitecture.sysml) |
| What realizes it? | [Proxmox hosts, guest devices and attachment choices](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml) | [Two Squid and keepalived guests and a separate publication worker](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml) |
| What would demonstrate success? | [Check each guest and group, then assess operator and owner needs](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | [Probe loss, refusal and publication return, then assess shared updates](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) |

## Walk the selected design in both directions

Start with the [Platform solution](../deployment/foundation/proxmox/README.md#figure-platform-solution).
Check its [placement behavior across independent VM pairs](implementation-binding.md#verify-multiple-protected-pairs)
before tracing one consumer through the [Cache solution](../deployment/stage-01-software-intake/README.md#figure-1-controlled-proxy-pair).
The [guest examples](../reference/capabilities/04-hosting/02-provisioning.md#guest-provisioning-examples)
apply `TemplateGuestProvisioning` to three distinct guests from the same
[managed Linux definition](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml).
Each VM owns its OS, boot disk and NIC. Check the [guest handoff](guest-handoff.md) per key
before configuration. Then check each service independently.

- **Tier 2 retrieval.** `cacheCapacity` covers both `cache-1` and `cache-2`. Follow the
  [guest NIC](../deployment/stage-01-software-intake/README.md#cache-guest-realization) to External
  edge through the prepared `edge` VNet. Check one VIP owner, an allowed cold
  retrieval, denial and independent egress enforcement. A disposable `scsi1` can start cold.
- **Tier 1 publication.** `publicationCapacity` covers only `intake-1`. Follow the
  [worker and disks](../deployment/stage-02-trust/step-15b-verified-intake.md#figure-2-intake-worker-and-disks)
  to Delivery edge and the local disk provider. Require the qualified `scsi1` UUID at
  `/srv/intake`, an authorized fresh publication, reader verification and rejection of invalid input.
- **Physical loss.** Trace [placement and physical backing](connected-architecture.md#physical-backing).
  The cache pair starts on `pve01` and `pve02` on distinct servers. Resolve the worker's destination,
  actual media, NICs and switch paths at the site. A host failure can affect both services.
  Recheck every affected VM and its storage access before counting a recovery destination.

## Review change authority and independent recovery

1. **Publish a successor.** Follow the [template lifecycle](../operations/01-hosting/templates/template-lifecycle.md).
   Tier 0 qualifies an immutable revision for new full clones. For same-ID disk replacement,
   [verify withdrawal before mutation](../../architecture/model/cloud-service-management/change-management/HomelabChangeVerification.sysml)
   and requalification before reuse. Compare retained `scsi0` identities and backing chains
   before and after the change. Preserve the old creation record. Withhold
   `HL-VC-INDEPENDENT-CLONE` until retained guests have restarted without their original source
   and a new clone has used the successor. A guest rollout needs its own change.
2. **Delegate a request.** Follow `HL-REQ-PLATFORM-DELEGATION` to `HL-VC-PLATFORM-DELEGATION`.
   [Select the topology and assess combined demand](workload-capacity.md) before committing
   resources shared by multiple roots. Verify each consumer against that same approved pool.
   The [delegated capacity path](delegated-capacity.md) limits each tier to approved slots,
   CPU, memory and disk growth. Tier 0 must authenticate the requester, recheck the resolved
   plan before writing and protect credentials, code and the tier's original state. Refuse
   cross-tier targets, stale grants and replay. A permitted guest change grants no
   [HA write](protected-capacity.md#hand-off-a-protected-group-to-tier-0).
3. **Lose a provider.** Use the [degradation view](../operations/06-resilience/README.md#remaining-protection).
   Three hosts reduced to two need a fresh quorum and safety check and lose the HA claim.
   Two caches reduced to one must serve the same VIP while redundancy is lost. Loss of the sole
   publisher stops fresh publication. [Recover Tier 0 independently](verification.md#software-intake-during-isolation)
   with retained inputs and a trusted execution path while both services are unavailable.
   For every loss, record the owner, original start event and separate [SLA milestones](../operations/06-resilience/recovery/README.md#plan-for-every-failure)
   for service return and restored protection. Preserve earlier misses.

## Commissioning before Software Intake

[Bootstrap](../deployment/foundation/bootstrap/README.md) supplies the management computer.
[Foundation](../deployment/foundation/README.md#foundation-ready) decides whether Stage 1 may
begin. Neither needs the future cache, publication worker or delegated writer to get started.

| Decision | Trace and check |
| --- | --- |
| Establish execution | Follow [the Bootstrap cases](../../architecture/model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml) through either approved host and its selected acquisition route. Only `boot-1` needs the manual full clone. Retain its original approval, boot disk and workspace when the template changes. An existing host stays under its own owner. |
| Admit Stage 1 | Both [installation paths](../../architecture/model/deployment/HomelabDeploymentLifecycle.sysml) use the [Foundation decision](../../architecture/model/cloud-service-management/foundation/FoundationFunctionalArchitecture.sysml). Match Shared's default VMID and the current Tier 0 approval to the disposable clone's record. A changed revision at the same VMID needs a new trial. Each [consumer request](guest-handoff.md) still checks its effective selection and observations separately. |
| Recover control | [Recover the original writer and state](../operations/06-resilience/recovery/bootstrap.md) without the failed host. Keep guest restore and state recovery as distinct checks. Reassess after changing the host, acquisition route, selected source or recovery set. |

The [Foundation fixture](verification.md#foundation-handoff) checks the readiness decision
with supplied findings. Site access, actual disk independence, guest restore,
[state custody for the selected root](foundation-handoff.md#verify-state-custody) and the
owner's [recovery assessment](../../architecture/model/cloud-service-management/foundation/FoundationVerificationCases.sysml)
remain open.

## Other platform consumers

Start with the service's execution choice. A template-derived VM inherits the
[independent copy contract](implementation-binding.md#other-service-owners).
An installed node, an existing execution host and a workload inside a Kubernetes
namespace each have different creation and recovery paths. The current delegated writer
accepts only `cache` and `intake`. Keep the original operator, state and installation
procedure everywhere else.

| Consumer and provider | What must match before release or recovery |
| --- | --- |
| [Directory](../../architecture/model/platform-services/identity/IdentityProductArchitecture.sysml) and [issuer](../../architecture/model/platform-services/trust/HomelabIssuerProductArchitecture.sysml) | The Tier 0 `foundation` root can hold both FreeIPA members and `ca-1` in the same state. Keep the directory's qualified Enterprise Linux source separate from the issuer's Debian source. Check replication, authentication and issuer identity separately. A new clone cannot replace signing custody. |
| [Protected logging and independent monitoring](../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml) | Check the `syslog` receiver's protected data mount and delivery. A second receiver needs its own enrollment and failure test. Check `mon-1` only for the managed VM option of `foundation`. Test visibility with the monitored service unavailable. |
| [Observability](../../architecture/model/cloud-service-management/operations/ObservabilityVmRealization.sysml) | Each Tier 1 `observability` VM inherits the same full-copy setting. Qualify its effective source, boot disk and separate telemetry volume per key. A missing data mount must stop writes. Verify ingestion and queries independently of protected logging. |
| [Secrets](../../architecture/model/platform-services/trust/VaultServerDeploymentProfiles.sysml) | Apply the VM check to `vault-1` in `vault` only for that profile. A Control KaaS workload uses cluster access and storage instead. Verify unseal and recovery against the selected custody path. |
| [Delivery](connected-architecture.md#software-delivery) | Review `infrastructure-runner`, `development`, `development-data` and `podman-runner` in their owning tiers. Verify the trusted runner's scoped authority separately from build execution. Retain the application and data restore points together. |
| [Edge and applications](connected-architecture.md#public-edge-and-applications) | Check each selected `edge` member, Control API gateway in `cluster-endpoint` and Linux VM in `lab` against its own source. Test VIP ownership, routes and independent policy enforcement. A container in the same inventory has no VM boot disk. |
| [Kubernetes](connected-architecture.md#the-three-kubernetes-roles) | Each tier's `kubernetes` root combines VMs and Talos. Check the selected template copy or fresh media path, placement, membership and API separately. Delegating VM writes would also expose cluster initialization and state unless a narrower authority is established. |

Withhold the affected service when any required check fails. Preserve the last accepted
state and the attempted result. Reconcile under its original owner before another write.
On loss, reassess shared host and storage dependencies for every affected consumer and use
the [two restoration milestones](../operations/06-resilience/recovery/README.md#plan-for-every-failure).
Repeat this review when an execution option, source, authority or failure domain changes.

## Evidence and review triggers

| Scope | Decision and reason to reopen |
| --- | --- |
| Design | The two paths share definitions and retain separate authority and service checks. Repeat this walk for a new consumer, template contract, provider or failure unit. |
| Repository | Check [selected configuration](verification.md#configuration-screening), [plan and receipt](protected-capacity.md), [target matching](guest-handoff.md) and [cache readback](software-intake-readback.md) on the same revision. Repeat after module, provider, policy or inventory changes. Isolated fixtures cover the supplied cases only. |
| Site | Open until authenticated request and refusal records, independent guest and provider observations, enforced placement, service probes and timed recovery evidence exist. Recheck after drift, migration or repair. The combined Talos and VM roots require their own authority and state review before delegation. |
| Intended use | Record [stakeholder decisions](verification.md#stakeholder-validation) for `HL-VAL-PLATFORM`, `HL-VAL-PROTECTED-CAPACITY` and `HL-VAL-INTAKE` separately. Revisit when responsibilities, service needs or SLA terms change. |
