# Verification and validation strategy

Model validity, design credibility, implementation verification and fitness for use are separate
claims. This foundation supplies design intent and a verification plan; it does not certify a site.

## Contents

- [Gates](#gates)
- [Stakeholder validation](#stakeholder-validation)
- [Current requirement coverage](#current-requirement-coverage)
  - [Foundation handoff](#foundation-handoff)
  - [Platform guest handoff](#platform-guest-handoff)
  - [Reusable VM templates](#reusable-vm-templates)
  - [Template changes and cache guests](#template-changes-and-cache-guests)
  - [VM and host loss](#vm-and-host-loss)
  - [Software Intake during isolation](#software-intake-during-isolation)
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

## Stakeholder validation

Plan verification and validation together in each owner's `VerificationCases.sysml`.
Verification compares the subject with a specified obligation. Validation asks whether the
result lets the stakeholder accomplish the intended task under representative conditions.
One exercise can supply evidence for both. Keep the two conclusions separate.

| Owner and native cases | Requirement check | Stakeholder decision still open |
| --- | --- | --- |
| [Foundation](../../architecture/model/cloud-service-management/foundation/FoundationVerificationCases.sysml) | `HL-VC-FOUNDATION` checks the preconditions for handing over to Stage 1. | `HL-VAL-FOUNDATION` asks whether the administrator can regain control without the failed execution path. |
| [Bootstrap](../../architecture/model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml) | `HL-VC-BOOTSTRAP-ACCESS` checks the selected execution host and acquisition route. | Supply the results to `HL-VAL-FOUNDATION` for the same recovery walkthrough. |
| [Certificate lifecycle](../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml) | `HL-VC-TRUST-LEAF-LIFECYCLE` checks distinct renewal, failed cutover, expiry, revocation and observed rejection per profile. | For `HL-VAL-TRUST-LEAF-LIFECYCLE`, can the owner and operator withdraw an unsafe identity and explain when service may resume? |
| [Protected originals](../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml) | Check coverage from first use through collection. For `HL-VC-PL-PRODUCER`, compare [source and replay evidence](operations-evidence.md#producer-interruption-and-recovery) for every selected stream. Qualify custody and source release separately. | During the trust and logging handoff, can the owner identify a missing audit stream despite a healthy journal, preserve the affected interval and decide when protection has returned? |
| [Observability](../../architecture/model/cloud-service-management/operations/ObservabilityVerificationCases.sysml) | Check query coverage per copy and restriction of Tier 0 projections separately. | For `HL-VAL-OBS-READS`, can an investigator recognize a gap and decide which conclusions the remaining history supports? |
| [Trust and protected logging](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml) | `HL-VC-TRUST-LOGGING` checks the reviewed workflow, installed identity, authenticated source and retained original. | For `HL-VAL-TRUST-LOGGING`, can the owner account for early evidence and distinguish a pending write from an accepted one? |
| [Operations visibility](../../architecture/model/cloud-service-management/operations/OperationsVisibilityVerificationCases.sysml) | Check [independent response and workload visibility](operations-evidence.md) separately, including refusal and recovery. | For `HL-VAL-OPS-VISIBILITY`, can the responder act without Tier 1 and can the workload owner investigate within the permitted scope? |
| [Guest provisioning](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | Check [guest handoff](#platform-guest-handoff) and [disk independence](#reusable-vm-templates) separately. | `HL-VAL-PLATFORM` asks whether a service owner can use new capacity while existing services and authority boundaries survive a baseline change. |
| [Kubernetes](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesVerificationCases.sysml) | Apply `HL-VC-K8S-AUTHORITY` to Lab, Services and Control separately. | For `HL-VAL-K8S`, can each operator use the accepted API, correct a refused change and recover access without taking another tier's authority? Walk through Control recovery with Lab unavailable. |
| [Identity](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | Check granted and refused operations, withdrawal and [independent administrator access](../deployment/stage-05-identity/README.md#step-23-accept-api-outage-and-independent-recovery). | For `HL-VAL-IDENTITY-ACCESS`, can the owner recognize a remaining grant and judge its withdrawal delay? Can the administrator recover without normal sign-in? |
| [Secrets](../../architecture/model/platform-services/trust/HomelabSecretAccess.sysml) | [Qualify one consumer](../deployment/stage-06-secrets/README.md#qualify-one-consumer) through scoped read, replacement, retirement and recovery. | For `HL-VAL-SECRET-LIFECYCLE`, can the owner and operator contain an exposure and resume an interrupted rotation without reviving a retired grant? |
| [Workload execution](workload-execution.md) | Apply `HL-VC-K8S-WORKLOAD-EXECUTION` to the selected controller, ready Pods and Service targets. | For `HL-VAL-K8S`, can the owner identify a stale serving revision on a healthy cluster? |
| [Service routes](../../architecture/model/security-and-privacy/service-access/ServiceRouteVerificationCases.sysml) | `HL-VC-SERVICE-ROUTE` checks [network admission](../../architecture/model/cloud-infrastructure/shared-platform/networking/HomelabNetworkPolicy.sysml) and [service access](../../architecture/model/security-and-privacy/service-access/HomelabServiceAccess.sysml) at their respective boundaries. | For `HL-VAL-SERVICE-ROUTE`, can the consumer identify the intended endpoint and distinguish a denial from an outage? |
| [Control applications](../../architecture/model/application-services/applications/ControlApplicationsVerificationCases.sysml) | `HL-VC-CONTROL-APPLICATION-SERVICE` checks each [selected service obligation](../../architecture/model/application-services/applications/ControlApplicationsRequirements.sysml) against its own operation and refusal. | For `HL-VAL-CONTROL-APPLICATION-SERVICE`, can the operator use the intended service and recognize a wrong result after recovery? |
| [Persistence](../../architecture/model/resilience/PersistenceRecoveryVerificationCases.sysml) | `HL-VC-PERSISTENCE-RECOVERY` checks Tier 0 recovery with separate Keycloak and NetBox cases. Qualify the [point and recovered data](../operations/06-resilience/backups/recovery-set.md#control-database-point) separately. | For `HL-VAL-PERSISTENCE-RECOVERY`, can the owner identify missing or inconsistent records and decide whether the loss is tolerable? |
| [Application handoff](../../architecture/model/platform-services/software-supply/software-delivery/DeliveryVerificationCases.sysml) | Follow the [private Lab release](../deployment/stage-10-lab-environments/step-3a-application.md#verify-the-application-release) through delivery, refusal and authorized rollback. | For `HL-VAL-APPLICATION-HANDOFF`, can the owner demonstrate the intended result and can the operator identify the active release, writer and safe recovery path? |
| [Protected capacity](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | `HL-VC-PLATFORM-VM-PROTECTION` checks [group membership and placement](#vm-and-host-loss). | `HL-VAL-PROTECTED-CAPACITY` asks whether the owner and operator can identify the surviving service, choose a safe recovery action and tell when protection returns. |
| [Software Intake](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | `HL-VC-INTAKE-HIT` checks one eligible repeated request. | `HL-VAL-INTAKE` asks whether reuse helps the operator's actual workload on the constrained link. |

Each validation case binds its subject and actors, frames the
[operating need](../../architecture/model/HomelabConcept.sysml) and references the scenario and
supporting checks. Use a walkthrough to challenge the design early. For operational acceptance,
record the actual environment, task, observations, exceptions, affected stakeholders and their
decision with reasons against the tested revisions. Reopen the assessment if the task or environment
changes materially. Leave a missing decision open even if every supporting check passes.

The [pinned SYSMOD method](../../architecture/model/libraries/sysmod/SYSMOD.sysml)
addresses both purposes in `VerifyAndValidateRequirements`. Homelab uses a general `case`
for a distinct stakeholder objective and a `verification` with `verify` for a requirement
verdict under [SysML v2 §§7.22 and 7.24](https://www.omg.org/spec/SysML/2.0/Language/PDF).
This is the project's tailoring. No stakeholder decision is inferred from a dependency,
an inherited library context, a parser result or an isolated fixture.

## Current requirement coverage

Follow [the service review](service-continuity.md) for a cross-owner assessment.
The [synthetic lifecycle cases](../../tests/fixtures/ServiceLifecycleProbe.sysml)
exercise `HL-SERVICE-LIFECYCLE-CRITERION`. They supply no site or owner verdict.

The native requirement constraints, subjects, `verify` objectives and case setup/action/acceptance
own the obligations and their planned assessment. The links below locate those owners; this guide
does not restate requirement text or maintain a separate trace inventory.

| Native scope | Requirement source | Assessment source | Current evidence |
| --- | --- | --- | --- |
| Operating independence | [System specification](../../architecture/model/HomelabSystemSpecification.sysml) | [Homelab cases](../../architecture/model/resilience/HomelabVerificationCases.sysml), including `HL-VC-TIER0-INDEPENDENCE` | Not executed; site Identity probes and loss window unresolved |
| Human access and independent recovery | [Identity requirements](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-IDENTITY-ACCESS` and `HL-VC-IDENTITY-RECOVERY`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | [Synthetic decisions](../../tests/fixtures/IdentityAccessProbe.sysml) cover permissions and withdrawal. Actual session expiry, direct and normal API access and restored federation need site evidence. |
| Workstation and Keycloak enrollment | [Ordinary user and two independent keys](../../architecture/model/platform-services/identity/IdentityUseCases.sysml) | [`HL-VC-IDENTITY-FACTORS`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | [Native decisions](../../tests/fixtures/HumanEnrollmentProbe.sysml) cover acceptance and individual refusals. [Local tests](../../tests/test_tier_workstation_fido2.py) redirect Ansible writes and exercise Linux-PAM control flags with permit and deny modules in a [private policy directory](https://man7.org/linux/man-pages/man3/pam_start.3.html). [Client tests](../../tests/test_tier_keycloak_passwordless.py) use a loopback TLS API. Confirm both real keys, denial, recovery and owner acceptance separately in [Stage 5](../deployment/stage-05-identity/README.md#20a-enroll-the-ordinary-user-and-both-keys). |
| Workstation and SSH issuance | [`HL-REQ-IDENTITY-ISSUE`](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-IDENTITY-ISSUE`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | [Model cases](../../tests/fixtures/WorkstationIssuanceProbe.sysml), [workstation fixtures](../../tests/test_tier_workstation_ssh.py), [issuer integration](../../tests/test_ssh_issuer.py) and [OpenSSH output](../../tests/test_ssh_crypto.py) check binding, timing, one-use proof and route limits. Confirm actual TPM evidence, current Keycloak claims, listener refusal, revocation and active session closure separately. |
| Passwordless entry and privileged work | [Identity requirements](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-IDENTITY-FACTORS`, `-HOST`, `-TRANSITION`, `-CREDENTIAL-RECOVERY` and `HL-VAL-IDENTITY-HOST`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | [Host predicates](../../tests/fixtures/HostAdministrationProbe.sysml), [review records](privileged-access-checks.md) and [listener tests](../development/passwordless-ssh.md) cover ordinary and paired users, direct and relayed routes, scope, command and shell refusals. Hardware, session closure, independent recovery and owner validation require separate evidence. |
| [Administrator switch and diagnostic dispatch](../deployment/stage-05-identity/procedures/administrator-elevation.md) | [`HL-REQ-IDENTITY-HOST`](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-IDENTITY-HOST`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | [Native cases](../../tests/fixtures/AdministratorElevationProbe.sysml) compare session, operation, freshness and command identities. Exercise [WebAuthn](../../tests/test_admin_webauthn.py), [one-use decisions](../../tests/test_elevation.py) and [Linux enforcement fixtures](../../tests/test_linux_elevation.py) separately. Require live evidence of enrollment, authenticated exchange, session provenance, actual UID change, exact command result, refusal and withdrawal. A root assessment grants no executable shell. |
| [Human access withdrawal](../operations/identity-withdrawal.md) | [`HL-REQ-IDENTITY-WITHDRAWAL`](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-IDENTITY-WITHDRAWAL` and `HL-VC-IDENTITY-CREDENTIAL-RECOVERY`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | Compare [native scenarios](../../tests/fixtures/IdentityWithdrawalProbe.sysml) with [case assessment](../../tests/test_identity_withdrawal.py), [federation](../../tests/test_keycloak_withdrawal.py), [administrator retirement](../../tests/test_elevation.py) and [Linux session](../../tests/test_terminate_session.py) fixtures. Include selective and complete withdrawal, missing or late evidence, unrelated access, and independent restoration deadlines. Require live inventory, actual denials, termination and recovery evidence separately. |
| [Trust and Identity events](operations-evidence.md#trust-and-identity-event-correlation) | [`HL-REQ-TRUST-EVENTS`](../../architecture/model/platform-services/trust/CryptographicTrustRequirements.sysml) and [`HL-REQ-ID-EVENTS`](../../architecture/model/platform-services/identity/IdentityRequirements.sysml) | [`HL-VC-TRUST-EVENTS`](../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml) and [`HL-VC-ID-EVENTS`](../../architecture/model/platform-services/identity/IdentityVerificationCases.sysml) | Compare [native scenarios](../../tests/fixtures/ProtectedEventProbe.sysml) with [local marker tests](../../tests/test_identity_event.py) and [protected original checks](../../tests/test_operations_evidence.py). Require coverage of expected decisions and refusals, correct scope, time, identity and content. Qualify actual sources, placement, replay, independent receipts and operator acceptance separately. |
| Credential lifecycle, `HL-REQ-SECRET-LIFECYCLE` | [Secret boundary](../../architecture/model/platform-services/trust/HomelabSecretAccess.sysml) | `HL-VC-SECRET-LIFECYCLE` | Verify exact consumer identities, target refusal of retired material and safe restore. Removing permission to read the old value cannot establish its retirement. |
| Serving revision, `HL-REQ-K8S-WORKLOAD-EXECUTION` | [Kubernetes requirements](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesRequirements.sysml) | [`HL-VC-LAB-CHECK-SERVING`](../../architecture/model/application-services/lab-environments/LabWorkloadProductArchitecture.sysml) | [Compare the live serving set](workload-execution.md) with the approved scope and revision. Physical placement and failure protection remain separate checks. |
| Release authority and state, `HL-REQ-CHANGE-AUTHORITY` and `HL-REQ-CHANGE-STATE` | [System specification](../../architecture/model/HomelabSystemSpecification.sysml) | [`HL-VC-APPLICATION-HANDOFF`](../../architecture/model/platform-services/software-supply/software-delivery/DeliveryVerificationCases.sysml) | The recipe checks image syntax and waits for resources. Effective authorization, private HTTPS response and recovery require independent evidence. |
| Lower-tier operation, `HL-REQ-TIER-INDEPENDENCE` | [Rebuild scenario](../../architecture/model/HomelabSystemSpecification.sysml) | [HL-VC-TIER-INDEPENDENCE](../../architecture/model/resilience/HomelabVerificationCases.sysml) | Planned. Check use, startup and administration for Tier 0 without 1 and 2, and Tier 1 without 2. Agree service probes and observation windows first. |
| Commercial use, `HL-REQ-SOLUTION-RIGHTS` | [Selection criterion](../../architecture/model/HomelabSystemSpecification.sysml) | [HL-VC-SOLUTION-RIGHTS](../../architecture/model/resilience/HomelabVerificationCases.sysml) | Open. Review the required features, edition, dependencies, use limits and terms for each selected version. Recheck on substitution or growth. |
| Tier recovery | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-TIER0-RECOVERY` and `HL-VC-TIER1-RECOVERY` | Not executed; commissioned subjects, independent inputs and accepted recovery procedures remain unqualified |
| Control write durability, `HL-REQ-CONTROL-WRITES` | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-WRITES` | Not executed; complete dataset/success-boundary coverage, durable flushes and safe promotion/fencing remain unqualified |
| Independent receipt for audit-required Control writes, `HL-REQ-CONTROL-AUDIT-RECEIPT` | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-AUDIT-RECEIPT` | [Administrator retirement reference](audit-receipts.md) with offline checks. Observe durable owner state, independent receipt and subsequent client success across actual loss, retries and recovery. |
| Cluster authority, `HL-REQ-K8S-AUTHORITY` | [Kubernetes requirements](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesRequirements.sysml) | [Lab, Services and Control](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesVerificationCases.sysml) | [Isolated plan and observation cases](../../tests/test_control_plan.py) check each role's [topology and bootstrap target](implementation-binding.md#verify-the-selected-control-kaas-topology). Credentials, state isolation, API access and recovery need separate site checks. |
| KaaS host loss, `HL-REQ-KAAS-HOST-LOSS` | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-KAAS-HOST-LOSS` | Not executed; placement, endpoints, surviving capacity and numeric timing acceptance remain open |
| Control/Lab independence, `HL-REQ-CONTROL-LAB-INDEPENDENCE` | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [Recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml), `HL-VC-CONTROL-LAB-LOSS` | Not executed; commissioned Control probes and independent startup/recovery inputs remain unqualified |
| Foundation handoff, `HL-REQ-FOUNDATION-HANDOFF` | [Foundation requirements](../../architecture/model/cloud-service-management/foundation/FoundationRequirements.sysml) | [HL-VC-FOUNDATION](../../architecture/model/cloud-service-management/foundation/FoundationVerificationCases.sysml) | [Synthetic decisions](#foundation-handoff) exercise readiness logic. Independent recovery and site handoff remain open. |
| Bootstrap access, `HL-REQ-BOOTSTRAP-ACCESS` | [Bootstrap requirements](../../architecture/model/cloud-service-management/bootstrap/BootstrapRequirements.sysml) | [HL-VC-BOOTSTRAP-ACCESS](../../architecture/model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml) | The [handoff fixture](#foundation-handoff) checks route selection. Actual host access and recovery remain open. |
| Guest handoff, `HL-REQ-PLATFORM-GUEST-HANDOFF` | [Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) | [HL-VC-PLATFORM-GUEST-HANDOFF](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | [Synthetic findings](#platform-guest-handoff) exercise release and refusal. Provider observations and enforced handoff remain open. |
| Delegated provisioning, `HL-REQ-PLATFORM-DELEGATION` | [Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) | [HL-VC-PLATFORM-DELEGATION](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | [Generated writer and handoff](#from-a-request-to-service-checks) cover both selected roots. Authenticating the requester, preventing bypass and enforcing exclusive provider writes remain site work. |
| Independent guest disks, `HL-REQ-INDEPENDENT-CLONE` | [Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) | [HL-VC-INDEPENDENT-CLONE](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | Check [each selected guest](#reusable-vm-templates). Disk backing and independence at the site remain open. |
| Reusable VM templates, `HL-REQ-REUSABLE-TEMPLATES` | [System specification](../../architecture/model/HomelabSystemSpecification.sysml) | [HL-VC-REUSABLE-TEMPLATES](../../architecture/model/cloud-service-management/change-management/HomelabChangeVerification.sysml) | [Cross-tier checks](#reusable-vm-templates) cover separate steps. Site approval, observed reuse and benefits remain open. |
| Avoid repeated downloads, `HL-REQ-INTAKE-REUSE` | [Intake requirements](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml) | [HL-VC-INTAKE-HIT](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | [Isolated Squid check](../../tests/test_tier_cache_policy.py) passed for eligible HTTP variants on one member. Site savings remain unmeasured. |
| Other intake guardrails | [Intake requirements](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeRequirements.sysml) | [Intake cases](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | Site egress, custody, consumer verification and successful TLS routes need separate evidence. |
| Separate physical hosts, `HL-REQ-VM-HOST-SEPARATION` | [Recovery requirements](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) | [HL-VC-CACHE-HOST-LOSS](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | Check [initial and observed placement](implementation-binding.md#cache-host-separation). Host-loss, cold service return and restoration against the approved SLA remain untested at the site. |
| Mandatory VM group protection, `HL-REQ-PLATFORM-VM-PROTECTION` | [Platform requirements](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) | [HL-VC-PLATFORM-VM-PROTECTION](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) | Apply the [same check](implementation-binding.md#platform-vm-protection) per protected function. Site enrollment, effective placement and restoration remain open. |

Site assessments remain **not executed**. Model capture, source inspection and a native
verification objective do not establish fulfillment. The satisfaction assertions on
the [reference pair](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
describe its design for VM loss, host separation and listener identity.

### Foundation handoff

Both [commissioning paths](../../architecture/model/deployment/HomelabDeploymentLifecycle.sysml)
use the same [readiness decision](../../architecture/model/cloud-service-management/foundation/FoundationFunctionalArchitecture.sysml).
The [handoff requirement and predicate](../../architecture/model/cloud-service-management/foundation/FoundationRequirements.sysml)
define when the operator must withhold Stage 1.
Apply the [operator checklist](../deployment/foundation/README.md#foundation-ready) for the
selected execution host and acquisition route. Record findings with the current installation
and source revision. The [native fixture](../../tests/fixtures/FoundationHandoffProbe.sysml)
checks 31 decisions. These include both host choices, connected and offline supply,
a different revision at the same VMID, withdrawn approval and conflicting state history.
Use the [private handoff check](foundation-handoff.md) for each receiving root. A fresh
root needs evidence of absence and a recovery rehearsal. An existing root requires
recovery of its original state. The operator verifies the actual template, workspace,
state custody and each prerequisite at the site.
The model does not authorize or run a deployment.

For [network commissioning](../../architecture/model/cloud-infrastructure/shared-platform/networking/FoundationNetworkCommissioning.sysml)
check the fabric and storage paths separately. Verify each selected VNet on every eligible
destination before attaching a template or guest. Check the applied VNet ID, the fabric
trunk and VLAN, and a guest NIC with no additional tag. Exercise missing VNets or trunks,
an extra NIC tag and two VNets claiming the same bridge and VLAN across zones as refusal
cases. Verify effective routes, DNS, approved listeners and expected denials separately.

The [Bootstrap access criteria](../../architecture/model/cloud-service-management/bootstrap/BootstrapRequirements.sysml)
apply to the selected host and acquisition route. Foundation uses the same `BootstrapAccessAllowed`
predicate within its handoff decision. A working connected source cannot qualify an offline bundle.
Use the [Bootstrap cases](../../architecture/model/cloud-service-management/bootstrap/BootstrapVerificationCases.sysml)
to check access on either host. Check the source disk and independent full copy only when the
manual VM is selected. On host loss, apply the service and protection deadlines to regained
control and independent recovery respectively.

### Baseline publication and delegated capacity

Follow the [Shared Platform review](shared-platform-review.md) from System Overall to the two
Software Intake requests and back through their providers. The
[native lifecycle probe](../../tests/fixtures/PlatformLifecycleProbe.sysml) exercises eight
qualification cases, five source selections and eleven delegated writes. Check the
`platformLifecycleAssessment` result and fixture digest in the published manifest. A complete
mask is 16777215. The predicates distinguish approval of a candidate from permission to create
a VM, and a new clone from a guest retaining its original approval.

| Boundary | Isolated check | Site evidence still needed |
| --- | --- | --- |
| [Managed baseline](../operations/01-hosting/templates/template-lifecycle.md) | [Registry and lifecycle tests](../../tests/test_tier_template_baseline.py) exercise a scoped qualification, invalid evidence, supersession, withdrawal and historical identity. | Observe the artifact, disposable full clone and rollback. Compare the earlier guest before and after the successor. Apply `HL-VC-INDEPENDENT-CLONE` to each guest. |
| [Delegated capacity](delegated-capacity.md) | [Generated writer tests](../../tests/test_delegated_capacity.py) exercise both tiers, stale or cross-scope grants, quota and reserve, altered plans, lost state, interrupted writes and replay. | For [HL-VC-PLATFORM-DELEGATION](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) qualify the authenticated ingress, ownership, effective permissions, exclusive state, actual plan and readback. Confirm refusal cannot be bypassed. |
| [Intended use](shared-platform-review.md) | Trace a new request, retained guest, refusal and recovery across the same provider contracts. | Have each consuming owner assess the workflow and resulting service. Record that decision separately from the requirement verdicts. |

### Platform guest handoff

For `HL-VC-PLATFORM-GUEST-HANDOFF`, compare a newly created guest with the accepted request.
The [native probe](../../tests/fixtures/PlatformGuestHandoffProbe.sysml) exercises three
[platform decisions](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml).
Publication records all 21 synthetic cases in `platformGuestHandoffAssessment`.

| Decision | Expected outcome |
| --- | --- |
| `GuestCreationAllowed` (8) | Accept one authorized full copy. Refuse missing authority, profile rejection, unavailable providers, empty or mismatched source identity, a linked copy and an unknown copy mode. |
| `GuestEvidenceCurrent` (6) | Accept current evidence for the same change and guest. Refuse stale findings, an empty change identifier or guest key, an earlier change for `intake-1` and the other cache member's evidence. |
| `GuestHandoffAllowed` (7) | Release when the evidence is current and identity, placement, disks, attachment and protected profile match. Withhold release when any one finding fails. |

The [three selected guests](../reference/capabilities/04-hosting/02-provisioning.md#guest-provisioning-examples)
use the same action definition. Check the two evidence sources independently. A guest release
does not qualify the cache group or confirm a publication.

For the [cache and publication handoff](guest-handoff.md), exercise the following checks offline.

| Native decision | Implementation and negative case |
| --- | --- |
| `GuestCreationAllowed` | [Request and plan tests](../../tests/test_guest_plan.py) check full clones, template identity, boot hardware, disk inputs and network. Refuse an unqualified source or unknown required value. |
| `GuestEvidenceCurrent` | [Handoff tests](../../tests/test_guest_handoff.py) bind both observations to the applied operation and individual key. Reject the other guest's data, mixed revisions and evidence from before a previous release. |
| `GuestHandoffAllowed` | [Target checks](../../tests/test_guest_targets.py) compare the actual inventory and variables. [Deployment tests](../../tests/test_tier_ci_execution.py) with simulated tools check that a refusal blocks configuration and a fresh retry can resume without another apply. |

At the site, inspect the [actual guest and providers](implementation-binding.md#platform-guest-handoff).
For a mismatch after creation, check that the writer preserves the result for reconciliation
and withholds configuration. The probe tests the predicates in isolation. It leaves enforcement,
service readiness and the [owner's assessment](#stakeholder-validation) open.

#### From a request to service checks

Run the [integrated regression](../../tests/test_delegated_capacity_handoff.py) in a Linux
test environment with the [publication job's dependencies](../../.github/workflows/skyview-publication.yml).

```bash
PYTHONPATH=tests python3 -m unittest -v test_delegated_capacity_handoff
```

For each generated tier, follow the same request through the Tier 0 writer and the owning
tier's configuration wrapper. The test uses command doubles for infrastructure and Ansible.
The selection, plan comparison, applied receipt, handoff and service decisions use the
repository's implementation. Check the cache pair together and the publication worker alone.

| Boundary | Required outcome |
| --- | --- |
| Before apply | A linked or unknown copy and a withdrawn approval must stop the write. A requalified successor can support a new full clone. |
| After apply | Use the resulting receipt and separate synthetic provider and guest samples. Reject the wrong change, backing disk, agent state or configuration target. Even matching receipt and observation revisions must agree with the approved profile. |
| Correction | Keep state and the original receipt intact. Fresh matching evidence releases only the intended play. Confirm exactly one simulated apply. A later source change cannot relabel a retained guest. |
| Service check | Withhold cache service or protection on failed cold retrieval or lost host separation. Withhold fresh publication on stale output. Guest release alone proves none of these outcomes. |

### Reusable VM templates

For `HL-VC-INDEPENDENT-CLONE`, follow the same request through the capacity writer and
[guest provisioning](../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml).
With an authorized request and unknown copy mode, expect no provider write and no new
committed revision. If inspection fails after creation, retain the actual state for
reconciliation and withhold the guest from the consumer. Compare the writer's recorded
outcome with the guest and disk observations. The [integrated regression](#from-a-request-to-service-checks)
covers this decision with synthetic observations. Actual backing chains, restart without the
original source and retained data after replacement remain open.

Follow the [managed Linux profile](implementation-binding.md#reusable-vm-templates) from Tier 0
through Shared to new Tier 1 and Tier 2 guests. The [publication](../../tests/test_tier_template_publication.py),
[policy](../../tests/test_tier_template_policy.py) and [catalog sync](../../tests/test_tier_template_catalog_sync.py)
fixtures exercise separate steps. The [intake](../../tests/test_tier_intake_compute.py) and
[cache](../../tests/test_tier_cache_compute.py) tests use mocked providers. None records site approval.

In the selected configuration report, compare `placementConsistency.manualLinuxClone`
with `placementConsistency.managedLinuxReuse`. The two managed consumers resolve to one
approved platform item. The manual VM resolves to its earlier source. Each source owns
its refinement of the same template disk role. All guests inherit the same full-clone
selection. Only the managed profile requires the running agent and enabled channel.
The [negative tests](../../tests/test_selected_configuration_assessment.py) reject a
bootstrap dependency on later publication, a local clone override, a substituted managed
source and a copied agent.
Inspect the [saved Platform view](../deployment/foundation/proxmox/templates.md#shared-managed-linux-profile)
for the image import, package and channel.

For `HL-VC-REUSABLE-TEMPLATES`, use one approved revision for both consumers on authorized
test capacity. Use each plan's source VMID and node to find the Tier 0 publication record.
Check the digest, profile, approval and disposable-clone results there.
Check refusal of altered, incompatible or unapproved candidates. Inspect the source for
retained credentials and machine identities. Compare both guests' OS, protected settings
and device defaults against the revision. Reject unexplained protected drift or shared
identity. Verify distinct boot disks and fresh TPM state. Check the agent package, running
service and provider response separately. After rotation, compare new and retained guests
using the [clone checks](#template-changes-and-cache-guests).

Measure time from an approved request to the same readiness probe on comparable deployments.
Record template preparation time separately. Count unexpected deviations per guest at the same
observation interval, excluding approved role and site differences. Compare with a per-guest
build under equivalent conditions before claiming faster provisioning or less drift.
No timing target has been set.

### Template changes and cache guests

The [native assessment](../../tests/test_selected_configuration_assessment.py) resolves both
members of `referenceExample.members`. The check compares the actual inherited features to
the declarations owned by `VirtualCacheGuest`. A temporary change adds a disk once to the
definition. Both keys must inherit it. A member-local copy or a linked-clone selection must
fail the reference check. The [view tests](../../tests/test_tier_deployment_views.py) follow
the two guest paths to the same template and the shared OS-to-volume connection.

The [Terraform test](../../tests/test_tier_cache_compute.py) provisions two mocked guests from
one catalog entry, removes that entry and adds a third guest with a new default. Only the
third key must request a full copy of the successor. The two existing keys plan no changes. Verify service access, guest identity,
boot volume independence and retained data with separate [site evidence](software-intake-readback.md).
A successful plan cannot prove the backing chain.

### VM and host loss

| Review path | Evidence required |
| --- | --- |
| [VM-loss scenario](../../architecture/model/HomelabSystemSpecification.sysml) → [shared requirement](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml) → [shared case](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml) | Select the function, VM population and redundancy target. Verify continuity through survivors for each one-VM loss. Assess standalone restoration separately. |
| [Full-clone independence](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) → [two cache selections](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml) | Apply [HL-VC-INDEPENDENT-CLONE](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml) per key. Compare the effective creation request, retained disk identity and backing chain. Verify independent restart after source withdrawal only on separately authorized isolated capacity. |
| [Sole publication worker](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml) → [HL-VC-PUBLISHER-RETURN](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | Confirm new publication stops on worker loss. Check the restored workspace, writer and a new accepted version. Verify refusal and the ability to recover the single worker again. |
| [Cache member realization](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml) → [cache case](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml) | Compare exact VM keys, the VIP and member addresses. Test loss of the owner and of a standby separately, followed by recovery, retrieval and independent refusal checks. |
| [Host loss and recovery](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml) | Verify quorum, placement, safe writes and restored protection. Check the residual service margin independently of the degraded host count. |
| [Three-host baseline](../../architecture/model/configurations/ThreeHostBaseline.sysml) | Apply `checkHostLoss` and `checkRestoration` separately to each host from healthy state. Trace each affected service, OSD backing, remaining capacity, network eligibility and post-rejoin placement. Withdraw HA at two hosts and verify each service's residual margin. |
| [Every failure and affected service](../operations/06-resilience/recovery/README.md#plan-for-every-failure) | Check coverage and authority, the approved SLA revision and both timestamped milestones. Escalate a missed deadline even if later recovery succeeds. |

The [native fixture](../../tests/fixtures/AvailabilityProbe.sysml) checks standalone,
reference and expanded populations, invalid selections, host and voter margins and
synthetic time limits. Three separated VMs fit three eligible hosts and exceed two.
A single VM retains the endpoint without an affinity group. The selected negative rule
rejects co-location. With five voters and a majority of three, a distribution of
`(2, 2, 1)` preserves quorum on host loss but violates Platform separation. Five distinct
hosts pass the separation check. The [native placement checks](../../tests/test_selected_configuration_assessment.py)
also reject shared physical backing, a missing group binding or a consumer-owned copy. The fixture includes
a late service return, a late repair despite continuity,
missing evidence and missing SLA. The example seconds apply only to these tests.

#### Protected capacity lifecycle

For the [physical inventory](workload-capacity.md#capture-the-physical-inventory), compare
the [native host checks](../../tests/fixtures/HardwareInventoryProbe.sysml) with the
[offline capture and comparison cases](../../tests/test_check_inventory.py).
Check a heterogeneous pool and refuse substituted servers, changed adapters, reused media,
insufficient usable RAM, stale inputs and mismatched storage membership. Bind fresh samples
after a change. Record the site's evidence for the OSD-to-device mapping, reserved space,
usable paths, fencing and service recovery separately. A matching inventory cannot close those checks.

For [observed storage](workload-capacity.md#qualify-observed-storage), run the
[native boundaries](../../tests/fixtures/StorageQualificationProbe.sysml) and
[combined storage checks](../../tests/test_storage_qualification.py). Match each host's
local dataset and shared pool, stable OSD UUIDs, optional metadata devices and replica
hosts. Refuse a changed pool ID under the same name or free space one byte below the
allocation floor. Check reserve exhaustion independently on a single disk and across
the surviving pool. Keep the arithmetic verdict separate from a timed backfill exercise.

For `HL-VC-PLATFORM-COMBINED-CAPACITY`, run the [private sizing check](workload-capacity.md#check-a-private-design)
on all exported VM commitments and the approved physical inventory. The [native fixture](../../tests/fixtures/HardwareSizingProbe.sysml)
checks equal quantities, wrong totals, minimum survivors, RAM at and below the floor, independent
CPU limits and replica loss. Compare the [outage cases](../../tests/test_outage_analysis.py)
with [native population constraints](../../tests/fixtures/CombinedCapacityProbe.sysml).
At four hosts with the selected storage policy expect twelve interrupted refusals.
At five with four copies, three manager hosts and three required votes, expect the
twenty interruptions to pass for the fixture's workload at first failed-host return.
Three copies block those interruptions independently of quorum. A pair of managers
fails in both orders of losing their hosts, regardless of pool size.
Run the [fixed-workload comparison](../../tests/test_protected_topology.py)
and [private comparison tests](../../tests/test_topology_comparison.py). Check all 21, 31 and
43 cases per copy policy against the [expected results](workload-capacity.md#compare-maintenance-topologies).
Require the native four-copy storage verdict to refuse four and accept five hosts
at first return. Requiring space before any return raises that minimum to six.
Withhold the minimum on incomplete coverage or a changed comparison input.
Use the [recovery tests](../../tests/test_manager_recovery.py) to distinguish a
surviving manager from verified continuity and test return evidence independently.
The [integrated cases](../../tests/test_workload_pool.py)
include six guests totalling 24 vCPUs, 40,960 MiB and 760 GiB. With five hosts and one
drain plus one outage, a three-copy pool requiring two copies must fail. Four copies and five
monitor voters meet those two floors in the fixture. Verify actual placement, safe peering,
remaining space, replica restoration and elapsed time independently at the site.

For renewed host protection, [replay the affected pool](protected-capacity.md) with the
receipt and observed inventory. The [renewal cases](../../tests/test_requalification.py)
separate usable service, the first safely returned host and the complete protection claim.
Keep the configured voter denominator through degradation. Missing placement evidence
leaves protection open even when service has returned.

Use the [private capacity and incident checks](protected-capacity.md) for all three examples.
The [plan and readback tests](../../tests/test_capacity.py) exercise a standalone guest, the
pair and an expanded cache group. They reject shared hosts, unknown placement and stale evidence.
The [SLA tests](../../tests/test_restoration.py) separate both inclusive limits and retain prior
misses. The [wrapper](../../tests/test_tier_ci_execution.py) and [HA role tests](../../tests/test_tier_proxmox_ha.py)
use isolated inputs and simulated providers. They establish refusal paths only within those fixtures.
Keep actual site commissioning, failure exercises and stakeholder decisions open until evidenced.

Follow [the shared behavior](../reference/capabilities/04-hosting/README.md#protected-capacity-lifecycle)
through the [three losses](../operations/06-resilience/README.md#remaining-protection).
The [native capacity fixture](../../tests/fixtures/ProtectedCapacityProbe.sysml) reads the selected
counts and remaining units from the same actions used in those scenarios. Expect `intake-1` to go
from one to zero, the cache pair from two to one and the hosts from three to two. These counts
bound the surviving population. Only a service probe can establish a working path.

Publication also evaluates four separated guests on five eligible hosts and a twenty-host
population. Reject a group with one eligible host, an HA selection of two hosts, a missing
member and stale, co-located or unhealthy observations. Require both the guest request decision and separate Tier 0 authority to change the group.
Withhold repair without approval,
authority or a safe path. Check [fencing and original resources](../../tests/fixtures/ProxmoxHaBoundaryProbe.sysml)
separately for a restart elsewhere.

The [milestone fixture](../../tests/fixtures/RestorationMilestoneProbe.sysml) uses synthetic
limits of 30 and 300 seconds. Equality passes. An observation for another incident, service,
probe or SLA revision leaves that milestone open. Reject future completion times. An overdue milestone confirmed outstanding fails even if the other
result is unknown. A later successful repair cannot clear a recorded miss. Require a plan
with a named owner before admission. The [system case](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
and [owner walkthrough](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml)
remain separate. No site SLA, service observation or stakeholder decision is supplied here.

Older software-intake assessments belong to the retired model and their original revisions. They
are historical evidence, not fresh passes for these new identities or for live operation. Preserve
them with provenance outside the new active model path; do not relabel or aggregate them as current.

### Software Intake during isolation

Start with [the operator decisions](../operations/02-software-intake/README.md#operating-without-tier-2)
and record one result per service and path. The [system case](../../architecture/model/resilience/HomelabVerificationCases.sysml)
requires coverage of every commissioned service. The [intake case](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeVerificationCases.sysml)
covers the acquisition dependency within that larger claim.

| Subject | Acceptance or refusal evidence | Limit |
| --- | --- | --- |
| Existing service | For normal use, startup and authorized administration, list required inputs and their transitive providers. Apply `IndependentLowerTierInputs` to each path. Tier 0 excludes Tier 1 and Tier 2. Tier 1 excludes Tier 2. | Unknown dependencies cannot pass. A service probe and agreed observation window are required for an operating verdict. |
| Recovery writer | For every required artifact, match the independently approved target, revision and digest to actual retained bytes. Check independent access to trust and tools. The [native fixture](../../tests/fixtures/IntakeContinuityProbe.sysml) exercises eligible and ineligible inputs. | Successful comparisons alone cannot prove set completeness, permission, compatibility of other state or a working restore. |
| Tier 2 transport | The [Squid fixture](../../tests/test_tier_cache_policy.py) uses a loopback peer for CONNECT. It checks two origin reads, rejection of an untrusted certificate and rejection of a hostname mismatch. HTTP uses separate cold, warm, expiry and denial cases. | The client authenticates the peer. Neither the tunnel nor its success attests to the publisher of a package. |
| Tier 1 publication | [Receipt checks](../../tests/test_tier_intake_runtime_gates.py) exercise the production assertion. [Reader and recovery checks](../../tests/test_tier_intake_recovery.py) exercise signed content, unavailable acquisition, rejected replacement, pinned retrieval and offline rechecking. A reporting error after selection must preserve the actual selected version. | These isolated checks use fixture input and a TLS reader. They leave live scanning, Nginx, service accounts, durability and independent custody open. |
| Guest and route | Compare the [guest selectors and addresses](implementation-binding.md#software-intake-guest-networks) and [cache plan and readback](software-intake-readback.md). | The VM pair can match and still lack end-to-end admission, denial, failover or recovery evidence. |

For each trial retain the service and tier, model and IaC revisions, independent starting state,
observed calls, the operation attempted, expected and actual outcomes, time window and evidence
owner. A blocked or skipped trial stays open. Use the incident procedure for any unexpected
change in authority, discovery or installed content. Never test a failure on a live installation
as part of architecture publication.

For the isolated checks below, use the test modules' stated Linux prerequisites and a disposable
working environment. Set `HOMELAB_SQUID` to the prepared native Squid binary. Run the first
two suites as an ordinary user. The third uses a private user namespace for publication of
read-only directories and creates disposable signing material. Run from the repository root.

```bash
(
  set -e
  python3 -B -m unittest discover -s tests -p test_tier_cache_policy.py -v
  cd tests
  python3 -B -m unittest -v test_tier_intake_runtime_gates.NativeRuntimeGates
  unshare --user --map-root-user env USER=root LOGNAME=root python3 -B -m unittest -v test_tier_intake_recovery
)
```

Inspect skipped classes and failures separately. The reader fixture enters the verification
and publication tasks with prepared payloads. Test sealing and scanning under the full pipeline
fixture before claiming those stages. Keep the latest attempt with the [review record](readiness-review.md#current-native-and-figure-verification).

## Configuration screening

`HL-VC-CONFIGURATION` in the [recovery cases](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
assesses the [reusable configuration predicates](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformConfiguration.sysml).
Its native baseline-coverage dependency identifies
[ThreeHostBaseline](../../architecture/model/configurations/ThreeHostBaseline.sysml). This is an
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

The three-host example reports its unselected worker and OSD counts explicitly. A passing specified-input/placement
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
outcome vectors. The owning SysML supplies every formula. The checker loads the same complete
model snapshot for each example so the policy can resolve its dependencies on Platform protection
and Proxmox HA. It checks the number of sources evaluated and rejects a changing snapshot.
It verifies the launcher, standards and adapter pins, uses a fresh official evaluator process
per case, and writes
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

The [published service access case](../../architecture/model/security-and-privacy/service-access/HomelabServiceAccess.sysml)
covers scoped entry, identity validation and service-local authorization, including refusal. The
[artifact supply case](../../architecture/model/platform-services/software-supply/software-delivery/HomelabArtifactSupply.sysml)
covers scoped publication/pull and retrieval of the same approved artifact identity. Both are
planned assessments. They select neither a commissioned listener nor a live registry result.

The [migration cases](legacy-migration.md#migration-coverage-review) add planned observations for
network admission, tenant isolation, exact release outcomes, certificate enrollment, scoped secret
access and loss of the monitor itself. The architecture links each case to its implementation
owners. Site configuration, credential and fault observations remain open.

The [Control write coverage](../../architecture/model/resilience/HomelabControlWriteCoverage.sysml)
maps reference owners and successful-write observations into `HL-VC-CONTROL-WRITES`. Its directory,
issuer, infrastructure state and logging entries expose the cases the PostgreSQL/Vault proposal
cannot cover by itself. [Reference state backing](../../architecture/generated/resilience/HomelabControlStateBacking.svg)
locates the Talos, FreeIPA and OpenXPKI runtime and storage scopes named by the case. Site inventory, storage
and failover evidence remain open. The existing
bounded-loss logging profile is explicit and cannot establish the zero acknowledged-loss target.
The [logging contract](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml)
defines a separate durable receipt for the committed terminal outcome. The planned audit case
correlates it with the original operation and checks recovery of a committed outcome still waiting
for a receipt. The current logging pipeline has no qualified end-to-end receipt.

The [change scenarios](../../architecture/model/cloud-service-management/change-management/HomelabChangeUseCases.sysml) connect
capacity/create/resize, Tier 0 baseline publication, consumer node maintenance and target release
to the same [native guarded functions](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml).
The [change assessments](../../architecture/model/cloud-service-management/change-management/HomelabChangeVerification.sysml)
target exact-operation authority, state custody, protected baseline and independent change-state
recovery. The [bounded writer](delegated-capacity.md) exercises the cache and intake path
in isolation. Live enforcement and the other change paths still need qualification.

The [trust/evidence assessments](../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml)
cover public-object freshness/retrieval, protected originals versus approved copies, independently
readable checkpoints, compatible recovery sets and role-specific runtime separation. Their typed
subjects and contract dependencies do not manufacture a requirement `verify` target or a passing
result. The bounded-loss logging profile remains an implementation gap against the broader accepted
Control durability obligation; no partial service/checkpoint result closes whole-platform coverage.

The [Foundation use case](../../architecture/model/cloud-service-management/foundation/FoundationUseCases.sysml)
covers first commissioning and recovery through connected or offline acquisition.
Its [assessment](../../architecture/model/cloud-service-management/foundation/FoundationVerificationCases.sysml)
checks `HL-REQ-FOUNDATION-HANDOFF` for each applicable route. Site evidence and the
operator's independent recovery assessment remain open.

The [system specification](../../architecture/model/HomelabSystemSpecification.sysml)
owns `HL-UC-HOST-LOSS`. Its native links identify the host-loss and
write-durability obligations above. The
[platform allocations](../../architecture/model/cloud-infrastructure/shared-platform/PlatformProductArchitecture.sysml)
and [Control persistence proposal](../../architecture/model/application-services/applications/ControlServicesProductArchitecture.sysml)
identify the design under assessment, not its results. The accepted timing direction permits a few
minutes of interruption, with no agreed numeric deadline; report measured times without inventing
a timing pass. PostgreSQL/Vault checks alone cannot close coverage of all commissioned Control data.

[Intake scenarios](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeUseCases.sysml) reference
the bounded HTTP/CONNECT activities in the [functional model](../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeFunctionalArchitecture.sysml).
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

For [`HL-VC-PL-AUDIT-CONTINUITY`](../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml)
review the [native cases](../../tests/fixtures/AuditContinuityProbe.sysml) for the
selected three voters, a five-voter alternative and invalid boundaries.
Run the four joined suites in the [publication workflow](../../.github/workflows/skyview-publication.yml)
with the pinned issuer schema, disposable MariaDB and PostgreSQL tools and an
unprivileged Linux account. All four must run without skips.

| Exercise | Evidence and limits |
| --- | --- |
| [Authority matrix](../../tests/test_receipt_authority_matrix.py) | All twelve selected kinds across six client identities, every individual voter loss, lost replies, minority refusal, rejoin, indexes and conflicts. The real client and Go handler use mTLS with three simulated storage endpoints sharing one backing store. |
| [Access chain](../../tests/test_access_receipt_chain.py) | Enrollment, direct and paired issuance, approval, target decisions and overlapping withdrawals use temporary registries. Verify PAM, sudo, process and session effects separately on the enrolled target. |
| [Issuer and withdrawal chain](../../tests/test_owner_receipt_chain.py) | Original issuer and realm database transactions and workstation mapping changes share one receiver. The workflow, administration API, users and witnesses are fixtures. |
| [Offline comparison](../../tests/test_audit_continuity.py) | Synthetic complete and conflicting reports exercise the [review contract](audit-receipts.md#verify-audit-continuity). The records demonstrate input checks only. |

Review current observations from each real entry point, including alternate
writers and release channels. The isolated suites leave physical quorum,
durability, privilege boundaries and observed restoration times open. Record
the operator's decision about recognizing and closing the incident separately.

For `HL-VC-ID-TARGET-RECEIPTS`, the [20 native cases](../../tests/fixtures/TargetReceiptProbe.sysml)
use the selected target operations. Require one live release for a switch or
permitted command. Reject the root route, an exchanged operation, stale inputs,
missing proof and release on replay. Confirm closure only with the original
committed observation, exact frozen scope, absence and live receipt.

Run [authorization](../../tests/test_target_authorization.py),
[termination](../../tests/test_terminate_session.py) and [target interoperability](../../tests/test_target_receipt.py)
with the Linux adapter and existing receipt suites. Exercise a failed owner
commit, concurrent consumption, withdrawal during witness review, a lost reply,
minority storage and a later check of the same original. The loopback handler
uses test certificates and simulated storage peers. OS identities, dispatch
and logind observations are simulated. Require separate site evidence of the
actual login, effective policy, original store survival, live command result,
absence of remaining access and SLA timing. Record operator acceptance separately.

For `HL-VC-ID-WITHDRAW-RECEIPTS`, exercise the [withdrawal predicate](../../tests/fixtures/WithdrawalReceiptProbe.sysml)
with the selected realm and workstation, missing or mismatched effects and
pending recovery. Run the [database](../../tests/test_realm_receipt_database.py)
and [realm worker](../../tests/test_realm_receipt.py) as an unprivileged user
with PostgreSQL 16 `initdb`, `pg_ctl`, `psql` and psycopg 3. These tests use
private sockets, selected table projections and a simulated Admin API.
The [workstation exercises](../../tests/test_workstation_receipt.py) use
disposable mapping generations. Check both producers against the
[receipt API](../../tests/test_audit_receipt.py) as well. A skipped case
leaves its scope open. On the selected site verify the real administrator
events, session persistence, both PAM services, independent storage and
witness, denied alternate routes, loss and restoration before admission.
Review successful containment, spared access and timely recovery with the
Identity owner separately from each receipt result.

For `HL-VC-TRUST-RECEIPTS`, the [issuer probe](../../tests/fixtures/IssuerReceiptProbe.sysml)
uses the native issue and revoke selections, tests both normal and pending
outcomes and checks changed generation, serial, workflow and leaf. Review the
[workflow](../../tests/test_openxpki_workflow_receipt.py),
[installer](../../tests/test_openxpki_receipt_install.py),
[permissions and socket](../../tests/test_issuer_receipt.py) and
[database exercises](../../tests/test_openxpki_receipt_database.py) together.
Use unprivileged Linux with an isolated MariaDB 10.11 installation, PyMySQL,
the pinned configuration checkout, Perl and the controller dependencies.
Database tests create private socket-only instances. Use `mariadb-dump` to
exercise the same single-transaction, hex-blob export options as the backup role.
After import on a second empty installation, compare the original operation and
event identifiers, confirm that the leaf remains withheld and refuse a missing
generation. The permission test uses disposable logins with the installed SQL
grants. Verify OS peer authentication on the commissioned guest. A skipped fixture leaves
its scope open. Use the actual Debian packages and independent receiver to
qualify the five entry paths, denied alternatives, direct reads, CRL completion,
restart, host loss, backup and recovery. Obtain operator acceptance separately.

For `HL-VC-PL-SENSITIVE`, review the [operation fixture](../../tests/fixtures/SensitiveOperationProbe.sysml)
and [coverage checker tests](../../tests/test_sensitive_operations.py). Inspect
`sensitiveOperationAssessment` for the selected two issuer and ten Identity kinds,
alternative route order, missing owner and route, bypass, mismatched terminal
decision, pending denial and evidence-only recovery. Require [current owner evidence](audit-receipts.md)
at each route separately. `HL-VC-TRUST-RECEIPTS` and `HL-VC-ID-RECEIPTS` retain
the site and stakeholder exercises.

The [synthetic SysML probe](../../tests/fixtures/ControlAuditReceiptProbe.sysml) calls
`HL-CONTROL-AUDIT-SUCCESS-GATE`. It accepts a matching receipt and checks refusal when the
receipt, authority or durable service state is missing, or when the operation, terminal event,
terminal content, producer or receiver scope differs. The existing pinned publication check
records the result and fixture digest in the generated manifest.

`HL-VC-CONTROL-AUDIT-RECEIPT` still owns the planned observations of the service's durable
commit, independent receiver authentication, durable receipt issuance, lost replies and
client-visible acknowledgment during host loss and recovery.

For `HL-VC-PL-RECEIPT`, the [independent receipt probe](../../tests/fixtures/IndependentReceiptProbe.sysml)
checks the three selected members and their host bindings, a five-voter alternative on
six hosts and refusals including colocated voters and a two-voter group. Check
`independentReceiptAssessment` in the publication manifest. These 31 cases also cover
quorum, conflicting or missing evidence and retry. The [broker exercise](../../tests/test_audit_receipt.py)
uses synthetic state evidence and simulated store peers over loopback. Apply the
[site and operator criteria](audit-receipts.md#acceptance-and-recovery) separately.

### Trust authorization and custody

For `HL-VC-BOOT-INTEGRITY`, follow the [native boot and recovery model](../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformBootIntegrity.sysml).
It binds the selected chain and enrolled UEFI trust to a particular machine, relates the optional
volume and TPM to that same machine, and distinguishes original recovery from replacement. The
[synthetic SysML fixture](../../tests/fixtures/BootProtectionProbe.sysml) exercises the startup and
unlock findings plus refusal of mismatched machine/TPM identities, missing enrollment, unenforced
signatures, and recovery without independent access. These cases are run by the publication gate.
Actual acceptance still requires the installed-disk cold boot, observed firmware enforcement and
selected volume behavior, and an isolated restore of the original compatible recovery set.

For `HL-VC-TRUST-ISSUER-READINESS`, start with the
[issuer starter comparison](implementation-binding.md#infrastructure-issuer-starter).
Publication checks direct native ownership of the guest, its devices, OS, services and
mounts against the [placement view](../../architecture/generated/trust/HomelabIssuerProductArchitecture.svg).
The [native fixture](../../tests/fixtures/InfrastructureTrustChainProbe.sysml) also exercises
seven activation scenarios. Two different examples with matching public key fingerprints qualify.
An empty identity, a different key, unavailable offline custody, dependent startup or
missing retained records must each prevent release. These inputs exercise the scalar
predicate only. The [activation review](../../architecture/model/platform-services/trust/CryptographicTrustFunctionalArchitecture.sysml)
additionally requires a current finding for the same authority, provider and accepted
infrastructure return. Test absent or substituted objects during qualification.

Use the [readiness and recovery matrix](../reference/capabilities/08-cryptography/01-certificate-authority.md#issuer-readiness-and-recovery)
to plan the authorized trials. For `HL-VC-TRUST-ISSUER-RETURN`, record the outage start,
responsible owner, SLA deadlines, original history and key continuity, exclusion of the
former writer and separate times for service return and requalification. Record
`HL-VAL-TRUST-ISSUER-HANDOFF` as an owner decision in the
[same native package](../../architecture/model/platform-services/trust/CryptographicTrustVerificationCases.sysml).
The pinned SkyView presentation renderer omits generic cases from the saved technical view.
Keep the validation decision in the native case and the reader's matrix.

The same native fixture exercises 14 leaf decisions. It admits a matching first
issue and a distinct renewal and refuses an incomplete outcome, a mismatch or reuse
of an operation or leaf. It checks continued use against validity, revocation and
suspected compromise. For revocation, require the exact serial, issuer verification,
freshness and observed rejection. Confirm the cause with an otherwise valid target
and a working unrevoked control in the planned client trial. The synthetic answers
cannot establish client behavior.

For the [first issuer handoff](operations-evidence.md#issuer-handoff), the
[logging fixture](../../tests/fixtures/TrustLoggingProbe.sysml) evaluates coverage
and permission to release early records separately. The [visibility fixture](../../tests/fixtures/OperationsVisibilityProbe.sysml)
tests exact and wider coverage, short or gapped intervals, refusal and projection
scope. Neither fixture reads a site log or configures a live route. Compare the
latest private observations with each declared scope and keep untested scopes open.

For `HL-VC-INFRASTRUCTURE-TRUST-CHAIN`, use the
[infrastructure trust-chain model](../../architecture/model/platform-services/trust/HomelabInfrastructureTrustChain.sysml)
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
| Restricted PKCS#11 access | [`HL-VC-HSM-REMOTE-ACCESS`](../../architecture/model/platform-services/trust/HomelabHsmAccess.sysml) | Qualify the declared endpoint, host pin, token and original key. Observe rejection of a wrong identity or key, and the client's response to an uncertain operation after disconnect. For the selected consumer, measure end-to-end latency and successful rate at the declared load, with session establishment and reuse recorded separately. When alternates are required, observe safe reconnect and surviving capacity under the selected failure. The [vendor figures](../reference/yubihsm-performance.md) provide planning context. |
| Optional signing API | [`HL-VC-USB-SIGNING-API`](../../architecture/model/platform-services/trust/HomelabUsbHsm.sysml) | For the selected API, observe authorized signing, denial without signature, and audit correlation to the exact caller, key and operation. Qualify state recovery separately from device key custody. |
| Offline subordinate ceremony | [`HL-VC-OFFLINE-CA-CEREMONY`](../../architecture/model/platform-services/trust/HomelabOfflineCertificateAuthority.sysml) | Exercise the selected issuer's CSR and approved root, swap issuer/request or returned chain, and observe refusal before installation. Verify the public handoff and independent trust and custody. |
| Service TLS identity | [`HL-VC-TLS-SERVICE-PEER`](../../architecture/model/security-and-privacy/service-access/HomelabRuntimeTrust.sysml) | Correlate the issued leaf, active endpoint and peer finding with the same access request and session. Observe refusal for stale or mismatched evidence and for untrusted peers. Verify that pending/refused enrollment supplies no candidate active leaf. |

The [implementation bindings](implementation-binding.md#initial-bindings) locate configuration,
operating checks and candidate fixtures. Site acceptance for these cases is planned.

### Optional Vault Transit startup

The [Transit startup probe](../../tests/fixtures/VaultTransitStartupProbe.sysml) exercises
synthetic independence, verified provider identity, scoped credentials, provider readiness,
and completion of the same accepted operation. It is separate from the
[planned Transit qualification case](../../architecture/model/platform-services/trust/VaultTransitUnsealRealization.sysml),
which requires actual provider, original-key recovery and restart evidence for the proposed option.

### VMID allocation format and observed reservation

The [VMID format probe](../../tests/fixtures/VmidAllocationFormatProbe.sysml) screens synthetic
guest and template number combinations. The [allocation model](../../architecture/model/cloud-service-management/change-management/HomelabVmidAllocationReference.sysml)
keeps format separate from booked cluster-wide uniqueness and retained identity. Apply the
site review and approved cutover case when an existing ID is affected.

### Planned host maintenance

The [system case](../../architecture/model/HomelabSystemSpecification.sysml) derives
[`HL-REQ-HOST-MAINTENANCE`](../../architecture/model/resilience/HomelabRecoveryRequirements.sysml).
The [native probe](../../tests/fixtures/HostMaintenanceProbe.sysml) checks that the ordinary
three-host baseline meets the HA population rule and fails the maintenance rule. Two also
fails. Four, five, ten and one hundred pass the maintenance population check. Publication
records these seven cases and thirteen recovery checks in `hostMaintenanceAssessment`.
The selection gate
also checks the actual count bindings, membership and runtime allocations in
[FourHostMaintenance](../../architecture/model/configurations/FourHostMaintenance.sysml).

For the [Ceph deployment](../deployment/foundation/proxmox/README.md#ceph-deployment-by-host),
check that each runtime owns one Ceph service with one monitor and two OSDs. Expect a
manager only on `pve01` and `pve02`. The [storage cases](../../tests/test_ceph_capacity.py)
check the two-host manager selection, missing or duplicate hosts and independent loss limits.
One absent host leaves at least three monitors, one manager and two copies. For a drain
plus another loss, check both refusals independently. Two monitors cannot form the
required quorum of three, and losing two replica hosts can leave only one copy.

For [VM disk storage](implementation-binding.md#ceph-device-backing-and-protected-execution),
verify the paired [Linux and Talos starters](../../tests/test_tier_platform_inputs.py)
against the selected datastore. The [combined workload test](../../tests/test_workload_pool.py)
charges a default 30 GiB Linux disk and four 40 GiB Talos disks to `vm-data` and
keeps 30 GiB local. Use a distinct synthetic pool name. Refuse generic shared backing,
a missing pool identity and a changed pool on readback. The [template tests](../../tests/test_tier_template_publication.py)
exercise both Import locations with the same target disk datastore. These checks leave
site pool identity, CephFS readiness, disk accessibility and data recovery open.

The [native selection tests](../../tests/test_selected_configuration_assessment.py)
also apply `CanLoseOneUnit` to equal votes with the original majority threshold.
Four votes can lose one and keep three. With one already offline, the remaining three
cannot lose another and still meet that threshold. Five votes leave four after a drain
and can lose one further vote if the surviving paths are qualified. These cases are
independent of the published population result.

For [`HL-VC-PLATFORM-COMBINED-CAPACITY`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformVerificationCases.sysml),
use the [complete selection, plan and observation checks](workload-capacity.md). Retain the
joint placement for each case. Record the owner's decision under `HL-VAL-PLATFORM-TOPOLOGY`
separately from the evaluator result and observed placement.

For [`HL-VC-HOST-MAINTENANCE`](../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml),
review each target from a fully qualified pool. Check all moves together and each covered
loss with the target still absent. The [pair calculation](implementation-binding.md#screen-a-maintenance-window)
covers a bounded placement question. Actual votes, fencing, storage, network paths, capacity,
health and the ability to meet each restoration SLA require separate evidence. Refuse work
on a missing check or an existing degradation. After an unexpected loss stop the rollout,
invoke recovery, and record service return and restoration of protection separately.

Use the [interrupted window](../operations/01-hosting/proxmox-ha.md#interrupted-host-maintenance)
to distinguish the two decisions. For a selected population of `N`, assume a planned
drain and one unexpected failure on a different host. Keep each SLA's original clock
and preserve any missed deadline across retries.
The following exercise assumes a separately qualified storage and voting design.
The four-host Ceph selection above fails preflight for this window.

| Observed state | Four-host example | Decision |
| --- | --- | --- |
| One host drained | `pve04` excluded, three qualified | Start authorized work only if the preflight and drain checks pass. |
| A second host fails | `pve02` fails, two remain | Suspend work. Withdraw the HA claim. Verify each survivor path and prioritize safe recovery of `pve02`. |
| The failed host returns | `pve02` rejoins, three qualified | [`MaintenanceResumeAllowed`](../../architecture/model/cloud-infrastructure/shared-platform/PlatformRequirements.sysml) requires the correct returning host, the original target still excluded, a qualified `N − 1` selection, service confirmation and renewed authority. Resume only this window. |
| The target returns | `pve04` rejoins, four qualified | Require all `N` identities and full protection before a fresh admission decision for any other host. |

Reject a return of the wrong host, an unknown identity, stale protection evidence or the
original authorization alone. Repeat at five hosts. Three survivors after the loss still
meet the ordinary HA population minimum, yet the interrupted selection requires four to
resume and five before another drain. Keep the service owner's observations and approval
separate from the result of the synthetic checks.

For `HL-VAL-HOST-MAINTENANCE`, the operator and affected service owners review a permitted
window, a refusal and an interruption against their intended use. Require fresh evidence
that the full selection is healthy before considering the next host. Record their decision
separately from the verification result.

### Proxmox guest recovery and cluster maintenance

The [Proxmox HA boundary](../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHaBehavior.sysml)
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
