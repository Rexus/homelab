# Review service continuity across tiers

Start with the [System Overall map](connected-architecture.md#from-system-overall).
Select one approved model revision, IaC revision, service population and failure scenario.
Trace each service from the person using it to the providers needed to keep it working.
Repeat that trace for cold start, authorized change and independent recovery. A cache hit
during normal use can hide a missing resolver or a lost signing key during a restart.

Follow the [service continuity diagram](../operations/06-resilience/recovery/README.md#check-the-restored-service)
from [the system review case](../../architecture/model/resilience/HomelabVerificationCases.sysml)
to its four branches. The examples identify evidence owners. Apply the review to the
complete selected population, including services outside those examples.

## Whole-system review

The following findings concern the repository design. The selected providers, IAM grants,
recovery copies and service observations at an installation still need qualification.
Use the [32-card navigation map](connected-architecture.md#from-system-overall) for exact identities.

| Starting point | Normal use and startup | Authorized change and recovery | Remaining decision or evidence |
| --- | --- | --- | --- |
| [Operating need and stakeholders](connected-architecture.md#engineering-basis) | Define an observable service result and an explicit refusal for each client. Identify external providers and the administrator separately. | The owner agrees the failure, access limits and recovery deadlines. The administrator identifies the accepted source, writer and independent access route. | Record the intended-use decision, licensing review and site-specific SLA separately from the technical findings. |
| [Bootstrap and Foundation](foundation-handoff.md) | The management computer runs the selected tools. Foundation checks readiness, approved templates and original state. | Reconcile retained state before choosing fresh provisioning. Keep a working management route when normal federation is unavailable. | Verify actual tool and image identities, custody and clean execution at the site. |
| [Shared platform and physical backing](shared-platform-review.md) | Follow the selected guest, cluster, NIC, network and disks to the host, fabric, storage and failure domains. | A delegated request needs a bounded writer, a matching plan and state. Recheck the combined load, quorum and storage before promising protection. | A placement example cannot close the physical inventory, fencing, Ceph health or restoration checks. |
| [Software Intake](connected-architecture.md#software-intake) | Tier 2 can supply approved updates. Existing lower-tier services need independent startup inputs. | Delay acquisition during isolation. Restore from independently retained software and verify the accepted version. | Demonstrate a cold start with no dependency on the proxy, publisher or online credentials for missing artifacts. |
| [Access and trust](connected-architecture.md#boot-cryptography-and-service-trust) | Trace DNS, effective policy, peer identity, authentication and authorization to the actual recipient. | Rotate or withdraw a grant, certificate or secret. Test retained sessions and old credentials after restoration. Keep offline custody independent. | Confirm each enforcement point, withdrawal delay and retained authority. An HTTP response alone leaves the permission check open. |
| [Control applications](../deployment/stage-06-secrets/procedures/control-applications.md#verify-the-selected-application) | Test federation, inventory and worker activity, a scoped secret operation and a namespace read independently. The [four product bindings](../../architecture/model/application-services/applications/ControlApplicationsProductArchitecture.sysml) reuse the selected Control placement. | Retain the identity realm and directory, pair NetBox records with media, recover Vault state and seal access, and rebuild Headlamp against the intended API. | Recover Tier 0 without Services or Lab. Check acknowledged writes, protected receipts and an application-specific result after recovery. |
| [Three Kubernetes roles](connected-architecture.md#the-three-kubernetes-roles) | Control, Services and Lab have separate API authorities. Follow a selected workload to its current controller, Pods, registered nodes and host placement. | Restore original cluster state through the owning tier. Reconcile controllers and writes before reopening the route. | Prove effective placement, startup and access with higher tiers unavailable. A healthy API cannot establish application readiness. |
| [Delivery and shared services](connected-architecture.md#software-delivery) | Tier 1 GitLab components and the selected reconciliation owner depend on retained data and trust. | Verify the exact approved release and current base. Recover Tier 1 with Tier 0 available and Tier 2 isolated. A rollback is a newly authorized change. | Demonstrate component compatibility and payload restoration, then prove a usable release and renewed protection. |
| [Private Lab and public edge](../deployment/stage-10-lab-environments/README.md#verify-the-private-route) | The private route terminates TLS at the Ingress and targets the selected Service. A public listener has its own DNS, policy, listener and origin checks. | Keep Lab's writer separate from the Services writer. Recreate the disposable starter from retained inputs. Recheck isolation before opening the route. | A private success cannot approve public exposure. The Lab starter has no persistent application data. A stateful selection needs its own recovery case. |
| [Operations, security and privacy](operations-evidence.md) | Distinguish original audit records, diagnostic telemetry, reader permissions and an independent alert route. | Test a missing producer and detector, recover from compatible retained evidence and check permissions on restored copies. | Verify delivery through the actual route, protected receipt where required, retention and deletion. An exported dashboard cannot prove preservation of the original. |

Review again after a change to the roster, tier owner, required dependency, writer,
storage provider, backup mode, route, authority, accepted revision or SLA. An unknown
provider remains an open finding at its consumer. A selection that is still optional
does not enter the commissioned population until the owner selects it.

## Screen the required paths

Use [the offline checker](../../scripts/skyview/check_service_continuity.py) with
private JSON exports from an authorized exercise. It only reconciles the supplied
records. It cannot discover omitted services, authenticate observers or authorize
an outage. Run one review per scenario and accepted baseline. Split the review if a
change is superseded or the required observation window changes.

```bash
python3 scripts/skyview/check_service_continuity.py \
  --review "$private/review.json" \
  --observations "$private/observations.json"
```

[The synthetic example](../../tests/test_service_continuity.py) shows a complete input
pair. Start from the approved service roster independently of the observed results.
Never include credentials, certificate keys, customer data or raw protected logs.

1. The review identifies `attempt`, `iacRevision`, `approved`, `approvedAt`,
   `maxAgeSeconds` and `manifestSHA256`. Hash the published
   [manifest](../../architecture/generated/manifest.json) with LF line endings.
   Use timezone-aware timestamps throughout.
2. In `tiers` map each service and required provider to its owning tier number. Under
   `services` key each approved [restoration plan](../../shared/scripts/check_restoration.py)
   by its exact `affectedService`. Bind the exercise's `startEventIdentity` to each plan.
   All plans share one `scenario`. Services may have different start events. When they
   share an event identity, record the same `startEvent` and `startedAt` instant.
   The scope covers Tier 0 and Tier 1. Review Tier 2 separately for release and isolation.
3. In `paths` name each service's `use`, `startup`, `change` and `recovery` paths as
   `service/phase`. Give each a `probe` and a `requires` array of other path keys.
   Include every required provider path down to explicitly confirmed leaves with
   `requires: []`. For example, `delivery/recovery` could require `identity/use`,
   which could require `trust/use`. Include the actual resolver, control plane,
   storage, retained inputs and independent administrative access where applicable.
   Each edge means the provider must already work. Keep ordinary replies, deferrable
   updates and optional diagnostics outside this prerequisite graph. Break a circular
   startup dependency only with a real independent seed and a corresponding probe.
4. In the observations bind `reviewSHA256` to the exact review bytes. Repeat
   `attempt` and `iacRevision`. Record `observedAt` and recheck `stillCurrent`.
   Supply the exact `paths` population with each observed `path`, `attempt`,
   `tier`, `probe`, `requires`, `observedAt`, `outcome` and `evidenceSHA256`.
   Only a current `passed` finding counts. Observe each selected service's recovery
   path at or after its incident start. For change, the probe must cover the
   authorized writer, refusal of a conflicting write and original state custody.
5. Under `incidents` supply one [incident record](../../tests/test_restoration.py)
   per service. Preserve earlier misses. Match `findings.service` and
   `findings.protection` to independent probe results with `affectedService`,
   `startEventIdentity`, `slaRevision`, `probe`, `verifiedAt`, `outcome` and
   `evidenceSHA256`. Use the separate result digests as milestone `evidenceRef`
   values. Keep the underlying observations with their owners for inspection.

Exit zero means the submitted path population and both milestone records match the
approved scope and timing. Any discrepancy withholds that result. Check the newest
attempt even when the previous one passed. Keep the underlying evidence for the
[Control database point](../operations/06-resilience/backups/recovery-set.md#control-database-point),
[serving revision](workload-execution.md) and each selected authority.
Site acceptance and [owner validation](verification.md#stakeholder-validation) remain separate.
