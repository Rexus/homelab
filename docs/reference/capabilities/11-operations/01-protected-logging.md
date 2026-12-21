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

Follow [Control write coverage](../../../../architecture/generated/resilience/HomelabControlWriteCoverage.svg)
and the [independent audit receipt](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)
for a persistent Control write classified as audit-required. Its success depends on a durable terminal
outcome and the matching receipt. A missing or untrusted receipt leaves the result pending or uncertain.
Reconcile the same operation and event after a timeout. The
[native guard](../../../../architecture/model/resilience/HomelabRecoveryRequirements.sysml)
and [planned verification](../../../../architecture/model/resilience/HomelabRecoveryVerificationCases.sysml)
own the exact correlation and host-loss cases. The authority map below still shows the producer,
reader and retention-custodian scopes. In the model view, the dependencies point from the consumer
of an approved copy or checkpoint to its evidence provider. The retained figures explain delivery direction.
In SkyView, open [HomelabCapabilityArchitecture.sysml](../../../../architecture/model/HomelabCapabilityArchitecture.sysml)
and select **Operations | Evidence, telemetry and recovery**.


<a id="reference-authority-and-flow"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":20,"padding":10,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T2["Tier 2"]
    direction LR
    Sources["Local producers<br/>Queued submissions"]
    Developer["Application owner<br/>Approved app view only"]
    Sources ~~~ Developer
  end
  subgraph T1["Tier 1"]
    direction LR
    Search["Scoped searchable<br/>copies"]
    Query["Authorized queries<br/>No raw-evidence authority"]
    Query ~~~ Search
  end
  subgraph T0["Tier 0"]
    direction LR
    subgraph Access["Evidence access"]
      direction LR
      Readers["Audited readers<br/>Producers submit only"]
      Logging["Protected intake<br/>Original evidence"]
      Readers ~~~ Logging
    end
    subgraph Preservation["Retention"]
      direction TB
      Retention["Independent<br/>retained copies"]
      Custodians["Separate retention<br/>custody"]
      Retention ~~~ Custodians
    end
    Access ~~~ Preservation
  end
  T2 ~~~ T1 ~~~ T0
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  class Sources,Developer,Query,Readers actor
  class Logging control
  class Retention data
  class Custodians custody
  class Search services
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  class Access,Preservation group
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  class T1 tier1
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  class T2 tier2
```

*Figure: Producers submit, application owners read approved copies, and security readers
investigate originals. Independent retention custody remains inside Tier 0 ownership.*

[![Terminal operation event and durable receipt from independent protected logging](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)](../../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)

*Figure: An audit-required Control write waits for a matching terminal-event receipt from independent
protected logging.*
In SkyView, open [HomelabTrustAndEvidenceContracts.sysml](../../../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml)
and select **Control | Independent audit receipt**.

Review the [Trust and Identity selection](../../../operations/06-resilience/protected-logging.md#which-security-operations-need-an-independent-receipt)
before accepting any operation. Follow [administrator registration retirement](../../../operations/06-resilience/protected-logging.md#how-is-an-audit-required-retirement-reconciled)
from the broker's committed change to the dedicated Tier 0 voters. The
[receipt contract](../../../engineering/audit-receipts.md) identifies which
operations are covered and which still require an owner integration.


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

[Backup policy](../../../operations/06-resilience/backups/virtual-machines.md#backup-policy) owns independent
copies and recovery objectives. [Offline investigation](../../../operations/06-resilience/protected-logging.md#offline-investigation)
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

```mermaid
sequenceDiagram
  participant Producer as Producer / local queue
  participant Receiver as Protected receiver
  participant Recovery as Independent backup host
  participant NAS as Independent NAS archive
  Producer->>Receiver: Submit authenticated records
  Note over Producer,Receiver: Native queue releases<br/>on transport submission
  Receiver->>Receiver: Write portable local records / fsync
  Receiver->>NAS: Publish complete chunks and checkpoint
  NAS-->>Receiver: Filesystem write / flush returns
  Note over Receiver,NAS: Qualify actual NAS persistence separately
  par Commissioned storage schedule
    NAS->>NAS: Complete storage-owned snapshot
  and Independent backup schedule
    Recovery->>NAS: Read and verify checkpoint files
    NAS-->>Recovery: Records, manifests and catalogue
    Recovery->>Recovery: Encrypted restic<br/>backup and check
  end
  Note over NAS,Recovery: Protected acceptance covers only<br/>the required snapshot / copy
```

*Figure: Sender release, local persistence, NAS publication and protected acceptance are
different boundaries. Independently scheduled snapshots and backups expose a measurable tail.*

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

[Foundational syslog](../../../deployment/stage-03-logging/README.md) owns
bootstrap, receiver integration and acceptance. The initial implementation is a
dedicated syslog-ng OSE network receiver, alongside the untouched OS logger, with
independent trust, raw messages and portable local JSON records. rsyslog is a valid
alternative under the same contract; the choice does not establish reliability superiority.
The [receiver contract](../../syslog-receiver.md) and
[pipeline contract](../../logging-pipeline.md) distinguish local collection,
asynchronous NAS custody and stronger HA integration. [Monitoring](../../../deployment/stage-06-secrets/procedures/independent-monitoring.md)
adds critical health and alerts; [Observability](../../../deployment/stage-08-observability/README.md)
adds approved search copies. [Logging administration](../../../operations/06-resilience/protected-logging.md)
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

Use the [collection and custody overview](../../../deployment/stage-03-logging/README.md)
to follow the selected producer and the [handoff case](../../../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml)
to check what survives. Distinguish the first authenticated journal record from
continuous coverage of the journal and application audit files. Keep the originals
if either interval is unknown. The retention owner decides when a verified copy
qualifies for release. Neither forwarding nor later search grants that authority.

## Reuse a producer

The producer owner selects the records that must reach intake. On a Linux guest the
forwarder runs one sender for each approved stream. A journal-only host needs one.
The [issuer example](../../../deployment/stage-03-logging/README.md#step-3-select-producers)
needs two because OpenXPKI writes its own audit file. A new file reader can use the
same sender design while keeping its own identity, position and disk queue.

The receiver owner approves the stream identity and observed origin. An authorized
reader checks the retained original. If the journal resumes while an audit file has
rotated out of reach, keep the missing interval open and preserve the available records.
Use the [recovery findings](../../../engineering/operations-evidence.md#producer-interruption-and-recovery)
for each stream to distinguish restored collection from restored protection.

## References

Sources checked 2026-10-16.

1. [OpenSearch users, roles and index/document permissions](https://docs.opensearch.org/latest/security/access-control/users-roles/)
2. [OpenSearch Dashboards tenant scope](https://docs.opensearch.org/latest/security/multi-tenancy/tenant-index/)
3. [RFC 5426: UDP syslog reliability](https://www.rfc-editor.org/info/rfc5426/)
4. [rsyslog reliable forwarding and crash-durability limits](https://docs.rsyslog.com/doc/tutorials/reliable_forwarding.html)
5. [S3 Object Lock retention modes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
6. [rsyslog text/JSON templates and safe encoding](https://docs.rsyslog.com/doc/configuration/templates.html)
