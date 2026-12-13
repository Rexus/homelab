# Log archive and retention choices

Protected logging keeps evidence outside the collector's destruction boundary.
An independent NAS is a valid storage target; cloud storage is not required.
The selected retention model determines which administrators remain trusted.
The parent [security-logging design](01-protected-logging.md) owns intake, source
identity, segmented reads and the accepted-record durability contract.

## Choose the protection boundary


<a id="reference-choose-the-protection-boundary"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  subgraph T0["Tier 0"]
    direction LR
    subgraph Intake["Collector runtime / outside Kubernetes"]
      direction TB
      Receiver["Authenticated append intake"]
      Local[("Local evidence disk")]
      Receiver --> Local
    end
    subgraph Protection["Independent storage and recovery custody"]
      direction TB
      subgraph Storage["A / NAS archive custody"]
        direction TB
        NAS[("A: NAS archive<br/>Storage-owned snapshots")]
      end
      subgraph Recovery["Independent recovery custody"]
        Copies["Off-device / off-site copies<br/>Portable reader kit<br/>Separately held keys"]
      end
      Storage -->|Backup| Recovery
    end
    Intake -->|Verified checkpoints| Protection
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef custody fill:#fff2d1,stroke:#926820,color:#584013
  class Storage,Protection boundary
  class Local,NAS data
  class Recovery,Copies custody
  classDef kubernetes fill:#e8eef6,stroke:#6b83a3,color:#263d59
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  class Intake runtime
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
```

*Figure: Choice A publishes verified checkpoints left-to-right into independent NAS custody.
The backup branch preserves a recovery copy under separate custody beneath the archive.*

The receiver publishes portable records to an archive outside its own runtime.
In the pictured NAS choice, storage-owned snapshots preserve checkpoints against
the share writer's changes; an independently executed backup preserves selected
verified files outside the source NAS failure domain. Transfer, snapshot and backup
complete at different times, as the [checkpoint sequence](01-protected-logging.md#durability-and-availability)
shows. NAS and backup administrators remain trusted under this choice.

Tier 1 scoped investigation receives only [approved projections](03-observability.md#flow-and-interfaces)
for read-only application views, with no raw archive authority. That separate publication
path does not change the retention flow pictured here.

Choice B instead uses a qualified storage-enforced retention lock. The choices can
coexist, but are not mandatory duplicate destinations. Storage custody remains
Tier 0-owned even when a NAS serves other datasets. Copy approval and read authorization
do not grant archive deletion or retention control.

The supplied [archive role](../../../../tier-0/ansible/roles/logging_archive/tasks/main.yml)
and [backup inputs](../../../../tier-0/ansible/group_vars/logging_backup.yml.example)
realize the pictured NAS path; the separate retention-lock procedure below owns B.

| Choice | A: NAS snapshots and independent backups | B: Storage-enforced retention locks |
| --- | --- | --- |
| Suitable starting point | Homelab or small trusted operator team | Environments requiring protection from privileged deletion |
| Archive | Dedicated NAS dataset/share outside the collector VM | Qualified WORM target, such as an S3 Object Lock service |
| Protection | Storage-owned snapshots plus an independently recoverable backup | Locked object versions for an approved retention period, plus independent recovery copies |
| Trusted authority | NAS/backup administrators can ultimately delete their copies | Depends on lock mode, storage operator and key/account custody |
| Principal limit | Not immutable against NAS/backup administration; snapshot/backup lag exposes a tail | Does not protect unavailable/deleted keys, every provider failure or records not yet committed |
| Reference deployment | [15a: NAS-backed archive](../../../03-deployment/stage-03-logging/step-7a-nas-archive.md) | [15b: Retention-locked archive](../../../03-deployment/stage-03-logging/step-7b-retention-lock.md) |

**Recommendation:** use A when trusted storage administration and a measured
recovery-point objective are acceptable. Use B when deletion by a privileged
operator must be prevented during retention. Both can coexist: a NAS can provide
local recovery while locked copies provide a stronger deletion boundary.
More users do not automatically require S3 or a cloud dependency.

For example, UniFi Drive documents snapshots that administrators can delete. [1]
They are recovery points, not evidence of WORM enforcement. S3 Object Lock instead
protects individual versions: governance mode permits an authorized bypass;
compliance mode prevents version deletion or retention shortening during its
term, subject to provider/account and key-custody limits. [3]
An S3-compatible API alone does not establish those guarantees.

## Contents

- [Choose the protection boundary](#choose-the-protection-boundary)
- [Roles and growth](#roles-and-growth)
- [Durability and recovery](#durability-and-recovery)
- [Review triggers](#review-triggers)
- [Realization](#realization)
- [References](#references)

## Roles and growth

| Role | Small homelab | Growing team or business |
| --- | --- | --- |
| Producer | Append to intake; no NAS/archive credentials | Same boundary, separately registered sources |
| Collector/archive writer | Dedicated service account, not the NAS owner | Per-writer scope; no snapshot, backup or retention administration |
| Reader | Explicit security-reader role; no general family/developer access | Named read scopes and independently retained access records |
| Storage/retention custodian | Same person may hold this role, using separate admin credentials | Separate administrative role/person and approval for destructive changes |
| Recovery custodian | Independently held keys and offline reader kit | Tested delegated recovery; no sole dependence on one employee or SSO |

One person holding several roles is acceptable under A's declared trust model.
Separate credentials still reduce accidental deletion and exposure through the
collector or a daily workstation. They do not protect against that person's
fully privileged actions. Ordinary user/application roles never inherit those powers.

The archive dataset and its administration remain Tier 0-owned even on a NAS that
also hosts unrelated data. General shares, developer analytics and Tier 1 search
administration receive no authority over retained security evidence.
Reader actions require an access-recording mechanism appropriate to the selected
storage; a read-only share alone does not audit its reads.

## Durability and recovery

| Boundary | Required distinction |
| --- | --- |
| Collector to NAS | A successful transfer is not proof of a completed storage snapshot or independent backup |
| Snapshot | Protects a checkpoint from share-writer changes only if that writer cannot remove the snapshot; storage administrators remain trusted under A |
| Retention lock | A completed, verified locked version is not proof that a required replica has committed |
| Independent copy | Another directory, snapshot or RAID member in the same storage pool is not a separate device/site failure domain |
| Source release | NAS main path releases native queue items on transport submission, not protected commit; retain original journals/files for the declared replay window and measure the exposed tail. A stronger replicated-intake path must explicitly gate release on its durable acknowledgement |
| Recovery | Portable records, source catalogue, integrity references and separately held keys/tools remain usable without identity services or Kubernetes |

Record checkpoint lag and the exposed unprotected tail, not only the configured
schedule. Storage snapshots do not establish zero-RPO logging, and a NAS shared
with VM disks is not independent of those disks' storage failure. UniFi Drive
supports external backup destinations; that is a separate copy, not an automatic
consequence of enabling snapshots. [2]

## Review triggers

Revisit A's trusted-admin assumption when administrator numbers, external access,
sensitive data or contractual requirements change. Split privileges before granting
new access; select B if the revised threat model includes malicious retention
administrators. Preserve old copies through migration and verify historical
coverage rather than assuming a new lock protects previously mutable records.

## Realization

Select A or B at [Stage 3, Step 7](../../../03-deployment/stage-03-logging/README.md#step-7-protect-retained-records).
[Logging administration](../../../05-operations/06-resilience/protected-logging.md) owns recurring
checks; the [fault/restore drill](../../../05-operations/06-resilience/logging-drill.md) records the
chosen protection boundary and its demonstrated limits. Implementation coverage
is recorded in the [support map](../../implementation-support.md).

## References

Sources checked 2026-10-19.

1. [UniFi Drive snapshots and administrator deletion](https://help.ui.com/hc/en-us/articles/33317752912919-Understanding-System-Data-Others-in-UniFi-Drive)
2. [UniFi Drive independent backup destinations](https://help.ui.com/hc/en-us/articles/30961935781655-Troubleshooting-UNAS-Backup-Issues)
3. [S3 Object Lock modes and version protection](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
