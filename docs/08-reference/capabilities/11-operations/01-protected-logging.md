# Protected security logging

Syslog, audit and security events are a Tier 0 evidence capability, not an ordinary
Tier 1 dashboard service. All tiers submit approved records through restricted
intake. Only explicitly authorized system-administrator/security-reader roles
can investigate raw evidence. Producers cannot read, edit or delete it.

**Security Logging and Audit** provides traceability and recoverable evidence.
[Observability](03-observability.md) diagnoses the running system using logs, metrics
and distributed traces. Request tracing is not audit traceability, and searchable
copies do not replace retained originals.

## Authority and flow

[![Tier 0 protected originals, Tier 1 approved query copies and recovery](../../../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg)](../../../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg)

*Figure: Tier 0 owns protected originals. Tier 1 readers receive only approved query copies.
Restore operators use separately retained copies.*
In SkyView, open [HomelabCapabilityArchitecture.sysml](../../../../architecture/models/HomelabCapabilityArchitecture.sysml)
and select **Operations | Evidence, telemetry and recovery**.

[![Terminal operation event and durable receipt from independent protected logging](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)

*Figure: An audit-required Control write waits for a matching terminal-event receipt from independent
protected logging.*
In SkyView, open [HomelabTrustAndEvidenceContracts.sysml](../../../../architecture/models/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml)
and select **Control | Independent audit receipt**.

Follow [Control write coverage](../../../../architecture/generated/resilience/HomelabControlWriteCoverage.svg)
and the [independent audit receipt](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)
for a persistent Control write classified as audit-required. Its success depends on a durable terminal
outcome and the matching receipt. A missing or untrusted receipt leaves the result pending or uncertain.
Reconcile the same operation and event after a timeout. The
[native guard](../../../../architecture/models/resilience/HomelabRecoveryRequirements.sysml)
and [planned verification](../../../../architecture/models/resilience/HomelabRecoveryVerificationCases.sysml)
own the exact correlation and host-loss cases. The authority map below still shows the producer,
reader and retention-custodian scopes. In the model view, the dependencies point from the consumer
of an approved copy or checkpoint to its evidence provider. The retained figures explain delivery direction.

<a id="reference-authority-and-flow"></a>

| Scope | Named elements |
| --- | --- |
| Tier 2 | Local producers · Queued submissions<br>Application owner · Approved app view only |
| Tier 1 | Scoped searchable · copies<br>Authorized queries · No raw-evidence authority |
| Tier 0 › Evidence access | Audited readers · Producers submit only<br>Protected intake · Original evidence |
| Tier 0 › Retention | Independent · retained copies<br>Separate retention · custody |

Producers submit, application owners read approved copies, and security readers
investigate originals. Independent retention custody remains inside Tier 0 ownership.

Every tier submits approved security records to Tier 0. Tier 1 receives only
approved projections; application owners read their own scope there. This is an
authority map, not a prescribed VM count, storage product or connectivity allow rule.

Submission rights are not filesystem, database or object-store credentials.
Receivers validate authenticated source identity, stamp tier/project ownership,
and reject attempts to claim another source's identity. Client-provided labels
alone never authorize a read scope. Rate/size limits and separate queues prevent
a compromised workload from exhausting the privileged evidence path.

System, authentication, infrastructure-change and audit records from every tier
follow this protected path. Application-log retention is selected per stream;
approved developer copies can be published without granting raw-archive access.
Operational logs, metrics and distributed traces use the separate [telemetry design](03-observability.md).
Offline custody has no online logging route; authorized evidence transfer is a ceremony operation.

## Table of contents

- [Authority and flow](#authority-and-flow)
- [Segmented access](#segmented-access)
- [Offline-readable evidence](#offline-readable-evidence)
- [Durability and availability](#durability-and-availability)
- [Protected retention](#protected-retention)
- [Realization](#realization)
- [References](#references)

## Segmented access

| Principal | Allowed operation | Explicitly denied |
| --- | --- | --- |
| Registered producer / local relay | Append new records to its assigned intake | Archive queries, changing existing records, deletion, another producer's namespace |
| Receiver / archive writer | Create retained records through a narrow service identity | Retention-policy administration, broad query access, modifying retained versions |
| Authorized system administrator / security reader | Read the approved security scope; export under policy | Routine modification/deletion of evidence; unlogged investigation |
| Application owner / developer | Read approved copies of that application's logs | Other applications, raw infrastructure/audit records and archive administration |
| Retention custodian | Govern approved retention/expiry under the selected custody model | Undocumented destructive authority; lock bypass where the chosen model forbids it |
| Tier 1 analytics administrator | Operate searchable copies | Authority over the Tier 0 evidence archive |

The reference publishes separately routed/indexed copies to Tier 1, with redaction
where required. [Search read boundaries](03-observability.md#read-boundaries) define the
OpenSearch permission model, dashboard separation and cross-tenant checks. [1][2]
SSO authenticates the user; application authorization grants the selected scope.

A Tier 1 administrator may damage searchable copies,
but has no credentials or storage path that can erase the Tier 0 originals or their backups.
Reader roles remain separate from retention custodians even when one person holds both roles.

## Offline-readable evidence

The evidence format must survive loss of the running environment. An intact log-data
volume and an independently held recovery kit are sufficient for authorized inspection;
FreeIPA, the identity provider, Kubernetes, Vault and OpenSearch are not required.

| Retained material | Required property |
| --- | --- |
| Records | UTF-8 JSON Lines or documented syslog text segments, preserving original messages, authenticated source identity, tier/project scope and source/receive timestamps |
| Interpretation | Schema, source catalogue, timezone/clock notes and available sequence ranges stored with the records; no inventory service required |
| Verification | Segment manifests and integrity metadata; trusted verification material retained independently of the evidence volume |
| Recovery kit | Offline runbook, filesystem/volume layout, reader/decompression tools and separately protected decryption/recovery keys |

The receiver writes this portable representation as part of its durable evidence path,
not as an occasional export from a search database. Binary queues and search indexes
are not the only retained copy. Use native text/JSON templates and supported escaping
rather than constructing records from untrusted strings. [6]

Encryption remains required where the storage policy calls for it; offline readability
does not mean an unencrypted disk or unrestricted physical access. Recovery keys cannot
exist only inside the system being recovered. The contract covers an intact logical
volume, not an arbitrary member disk from a RAID or distributed storage pool.

[Backup policy](../../../05-operations/06-resilience/backups/virtual-machines.md#backup-policy) owns independent
copies and recovery objectives. [Offline investigation](../../../05-operations/06-resilience/protected-logging.md#offline-investigation)
owns preservation and read-only inspection. Tier 1 search indexes are rebuildable projections.

## Durability and availability

The objective is **no loss of accepted records within a declared failure envelope**,
not an unconditional promise that every emitted event can always be recovered.
The contract names where an event becomes accepted and which durable copies survive
before its sender may release it. Transport acknowledgement alone does not prove
replicated archive commitment. Duplicates may occur; preservation takes priority
over claiming exactly-once delivery.

The initial NAS profile is intentionally asynchronous and bounded-loss: native
forwarders release on transport submission, while protected acceptance applies only
to the checkpoint covered by the required snapshot/independent copy. The interval
before that boundary is exposed. This simpler profile is not the replicated-intake
objective below; select that stronger contract when its residual risk is unacceptable.

The sequence follows one published checkpoint. Snapshot and independent-backup schedules
are separate operations; transport submission does not wait for either of them.

<a id="reference-durability-and-availability"></a>

1. **Producer / local queue → Protected receiver** — Submit authenticated records
1. **Note for Producer / local queue and Protected receiver** — Native queue releases<br>on transport submission
1. **Protected receiver → Protected receiver** — Write portable local records / fsync
1. **Protected receiver → Independent NAS archive** — Publish complete chunks and checkpoint
1. **Independent NAS archive ⇢ Protected receiver** — Filesystem write / flush returns
1. **Note for Protected receiver and Independent NAS archive** — Qualify actual NAS persistence separately
1. **In parallel**
   - **Commissioned storage schedule**
     1. **Independent NAS archive → Independent NAS archive** — Complete storage-owned snapshot
   - **Independent backup schedule**
     1. **Independent backup host → Independent NAS archive** — Read and verify checkpoint files
     1. **Independent NAS archive ⇢ Independent backup host** — Records, manifests and catalogue
     1. **Independent backup host → Independent backup host** — Encrypted restic<br>backup and check
1. **Note for Independent NAS archive and Independent backup host** — Protected acceptance covers only<br>the required snapshot / copy

Sender release, local persistence, NAS publication and protected acceptance are
different boundaries. Independently scheduled snapshots and backups expose a measurable tail.

The [checkpoint writer](../../../../tier-0/ansible/roles/logging_archive/files/logging_checkpoint.py)
publishes complete prefixes; the [backup job](../../../../tier-0/ansible/roles/logging_backup/templates/backup.sh.j2)
pulls verified files from an independent host. NAS snapshot commissioning remains
storage-owned work. The [pipeline contract](../../logging-pipeline.md#commit-and-failure-boundaries)
defines each completion boundary and its limits.

The following table describes that stronger objective, not the acceptance criteria for
the single-receiver NAS main path.

| Boundary | Required property |
| --- | --- |
| Producer | Durable local spool, stable identity/sequence where supported, retry and measurable gaps; no premature acknowledgement of an unprotected event |
| Receiver | Redundant hosts and independent storage/power failure domains; authenticated transport, persistent queues and tested crash recovery |
| Commit | Explicit durability/flush/replication semantics; if a required copy is unavailable, retain the upstream event or apply the declared backpressure/fail-closed policy |
| Retention | Independently protected archive copies and recovery keys; receiver failover is not a backup |
| Capacity | Spool/archive sizing for peak rate and tolerated outage; alarms before exhaustion; per-source isolation |
| Detection | Missing-source/heartbeat, queue depth, write/replication failure, clock skew and restore checks; independent alert path |

A single receiver VM is the Stage 3 main-path choice with declared failure limits;
it is **not the HA acceptance state**.
Two receivers alone are also insufficient: a VIP changes routing, not acknowledgement,
replication or storage durability. Supported source failover or dual submission needs
end-to-end sequence/count verification, including retries and duplicates.

UDP syslog cannot detect or repair datagram loss. [3] Plain TCP and disk-assisted
queues do not by themselves guarantee audit-grade crash durability; orderly-shutdown
queue persistence is distinct from protection against sudden power loss. [4]
Legacy sources use a nearby supported relay where possible, with the unprotected
first hop explicitly accepted as a residual gap. No downstream receiver can restore
an event that a source never emitted or persisted.

## Protected retention

Select [NAS-backed retention or storage-enforced locks](02-log-retention.md#choose-the-protection-boundary)
according to the trusted-administrator boundary. The archive design owns
[role separation as access grows](02-log-retention.md#roles-and-growth) and
[checkpoint and recovery limits](02-log-retention.md#durability-and-recovery).

Append-only permissions do not make a VM disk or ordinary NAS share immutable
against its administrators; the selected retention model defines privileged
deletion protection. [5] Hashes/signatures detect alteration but do not prevent deletion.
Independent backups, offline readability and denied producer/query deletion remain
required under either choice. Failure and privilege limits must be recorded explicitly.

## Realization

[Foundational syslog](../../../03-deployment/stage-03-logging/README.md) owns
bootstrap, receiver integration and acceptance. The initial implementation is a
dedicated syslog-ng OSE network receiver, alongside the untouched OS logger, with
independent trust, raw messages and portable local JSON records. rsyslog is a valid
alternative under the same contract; the choice does not establish reliability superiority.
The [receiver contract](../../syslog-receiver.md) and
[pipeline contract](../../logging-pipeline.md) distinguish local collection,
asynchronous NAS custody and stronger HA integration. [Monitoring](../../../03-deployment/stage-06-secrets/procedures/independent-monitoring.md)
adds critical health and alerts; [Observability](../../../03-deployment/stage-08-observability/README.md)
adds approved search copies. [Logging administration](../../../05-operations/06-resilience/protected-logging.md)
owns recurring access, gap, capacity and restore checks. The receiver does not
claim a lossless or immutable archive.

## Establish trust before network collection

Initial host activity remains in persistent local journal/audit records while the infrastructure
issuer is established. Network logging then enrolls each stream with that issuer and installs the
public trust chain, revocation material and a service identity. An accepted existing authority can
satisfy the same interface. A separate logging CA is an explicit independent-custody alternative.

The issuer is needed for enrollment, renewal and fresh revocation material; it is not in the event
transport path. An outage does not remove already retained evidence. Certificate/CRL validity,
clock correctness and queued-record limits still bound continued authenticated intake.
[Deployment order and authority choices](../../../03-deployment/stage-03-logging/README.md).

## References

Sources checked 2026-10-16.

1. [OpenSearch users, roles and index/document permissions](https://docs.opensearch.org/latest/security/access-control/users-roles/)
2. [OpenSearch Dashboards tenant scope](https://docs.opensearch.org/latest/security/multi-tenancy/tenant-index/)
3. [RFC 5426: UDP syslog reliability](https://www.rfc-editor.org/info/rfc5426/)
4. [rsyslog reliable forwarding and crash-durability limits](https://docs.rsyslog.com/doc/tutorials/reliable_forwarding.html)
5. [S3 Object Lock retention modes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
6. [rsyslog text/JSON templates and safe encoding](https://docs.rsyslog.com/doc/configuration/templates.html)
