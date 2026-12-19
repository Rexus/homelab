# Security logging operations

Receive authenticated streams, retain NAS checkpoints and keep an independent recovery copy.
Each tier owns its producers; Tier 0 owns protected evidence.

<a id="figure-protected-logging-operations"></a>

![Protected logging from TLS intake to NAS archive, independent backup and offline custody](../../reference/diagrams/protected-logging.svg)

**IaC / Manual:** *Figure: The NAS-retention path reads left to right: receiver, archive and
independent backup. The recovery host requests the NAS read-only; its encrypted repository stays
outside the source NAS failure domain. Offline tools and keys sit below connected services.
The dashed arrow is a manual restore. [Health checks](#figure-logging-health) have their own view.*
[Editable figure](../../reference/diagrams/protected-logging.svg).
Tier 0 producers, including the receiver OS, use the same authenticated intake.
The producer aggregate retains each source's tier ownership; the outer box scopes the retention service.

[![Protected evidence on log-1 and completed checkpoints on the qualified NAS](../../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg)

**IaC / Manual:** *Figure: Enrolled sources submit authenticated records to log-1. Completed checkpoints move
asynchronously to the qualified NAS.*
In SkyView, open [IndependentOperationsProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
and select **Protected logging | Retained reference path**.


**Design:** [security logging](../../reference/capabilities/11-operations/01-protected-logging.md)
and [evidence, telemetry and recovery](../../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg).
This operational NAS path retains completed checkpoints. Its exposed tail and transport submission
boundary are distinct from the
[planned Control audit receipt](../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg).
**Prerequisites:** accepted [receiver/archive integration](../../deployment/stage-03-logging/README.md)
and recorded failure, retention, access and recovery contracts.

In **`<prefix>-tier-0/`**, [receiver VM inputs](../../../tier-0/terraform/deployments/syslog/terraform.tfvars.example),
[receiver configuration](../../../tier-0/ansible/group_vars/syslog.yml.example) and the
[receiver workflow](../../../tier-0/ansible/playbooks/deployment/logging-workflow.yml) own `log-1` and local intake.
[Archive inputs](../../../tier-0/ansible/group_vars/logging_archive.yml.example) and the
[archive recipe](../../../tier-0/ansible/playbooks/deployment/logging-archive.yml) own checkpoint publication;
[backup inputs](../../../tier-0/ansible/group_vars/logging_backup.yml.example) and the
[backup recipe](../../../tier-0/ansible/playbooks/deployment/logging-backup.yml) own the independent pull job.
NAS permissions/snapshots remain commissioned prerequisites. External source heartbeats are optional until their independent monitor exists.
[Optional second intake](../../deployment/stage-03-logging/step-6b-redundant-intake.md),
[retention locks](../../deployment/stage-03-logging/step-7b-retention-lock.md) and
[approved search projections](../../deployment/stage-08-observability/step-14b-protected-log-search.md)
retain their separate selection and acceptance contracts.

<a id="table-of-contents"></a>

## Find a task

- [How is logging health checked?](#routine-checks)
- [What happens during an outage or maintenance window?](#maintenance-and-incidents)
- [How is fault survival demonstrated?](#fault-and-restore-evidence)
- [Can evidence be read with the platform shut down?](#offline-investigation)
- [How is receiver configuration reapplied?](#automation-boundary)
- [How is an existing logging DNS name changed?](../01-hosting/service-domain-cutover.md#4-update-the-logging-service)
- [How is an independent NAS backup restored?](#nas-backup-restoration)

<a id="routine-checks"></a>

## How is logging health checked?

**Work on:** the Tier 0 receiver, the separate recovery host and an authorized evidence-reading path.
**Prerequisites:** the accepted source catalogue, archive/backup schedule and external watchdog.

<a id="figure-logging-health"></a>


<a id="reference-how-is-logging-health-checked"></a>

```mermaid
sequenceDiagram
  participant Archive as Checkpoint job
  participant Backup as Independent backup job
  participant NAS as NAS archive
  participant Watchdog as External watchdog
  Archive->>NAS: Publish completed checkpoint
  Archive->>Watchdog: Checkpoint success ping
  Backup->>NAS: Read and verify checkpoint with read-only access
  NAS-->>Backup: Selected committed files
  Backup->>Backup: Encrypted restic backup and repository check
  Backup->>Watchdog: Backup success ping
  Note over Archive,Watchdog: Independent schedules<br/>Pings do not certify NAS snapshots
```

**IaC / Integration:** *Figure: A successful checkpoint and backup send separate health pings.
The backup validates its source and repository before reporting success.*
The [checkpoint writer](../../../tier-0/ansible/roles/logging_archive/files/logging_checkpoint.py),
[health check](../../../tier-0/ansible/roles/logging_archive/files/logging_health.py) and
[backup job](../../../tier-0/ansible/roles/logging_backup/templates/backup.sh.j2) own these interactions.

[![Separate protected logging checkpoint and backup health paths](../../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingJobHealth.svg)

**Design view:** The receiver publishes a completed checkpoint; the later health checks
can suppress its success ping without discarding the checkpoint. A separate recovery host
verifies the read-only source, creates the encrypted backup and checks the repository
before reporting its own success. An external watchdog tracks the two deadlines.
NAS snapshots, restored evidence and Control write acknowledgments have separate checks.
In SkyView, open [ProtectedLoggingJobHealth.sysml](../../../architecture/model/cloud-service-management/operations/ProtectedLoggingJobHealth.sysml)
and select **Protected logging | Checkpoint and backup health**.

1. On the receiver, inspect the dedicated service and archive timer; the OS logger is separate:

   Run on **the Tier 0 log receiver**.

   ```bash
   sudo systemctl status syslog-ng-receiver.service --no-pager
   sudo systemctl list-timers --all security-log-archive.timer
   sudo journalctl -u syslog-ng-receiver.service -u security-log-archive.service --since '-1 hour' --no-pager
   ```

2. On the **independent `logging_recovery` host**, inspect backup execution:

   Run on **the independent logging_recovery host**.

   ```bash
   sudo systemctl list-timers --all security-log-backup.timer
   sudo journalctl -u security-log-backup.service --since '-1 day' --no-pager
   ```

3. Check external missed-success alerts and the evidence/permissions checks below.
   Treat raw journal output as security-sensitive; do not publish it in ordinary CI artifacts.

| Check | Operator action |
| --- | --- |
| Source coverage | Compare expected sources/heartbeats with received sequence/time ranges; investigate missing streams and clock skew |
| Queues and capacity | Review rate, backlog age, disk/retention headroom, rejected traffic and archive replication; alert before exhaustion |
| Receiver and archive health | Verify durable writes, redundant paths and independent notification delivery, not only port/process health |
| Reader scopes | Review explicit security-reader/system-administrator groups; test that developers can read only their approved application copies |
| Destructive permissions | Test direct update/delete, delete-by-query, index administration and backup deletion as a query user; all must be denied |
| Investigation | Audit raw-evidence reads and exports; preserve original records and chain-of-custody metadata |
| Retention | Verify the [selected archive model](../../reference/capabilities/11-operations/02-log-retention.md): NAS snapshot/backup coverage and custody, or effective version locks; collector credentials cannot administer either protection |
| Keys and certificates | Rotate under a tested continuity plan; preserve trust, archived-data decryption and break-glass access |

**Expected:** current sources, bounded queues, completed independent copies and tested read denials.
**Stop:** investigate missing/stale success even when a process is running. A checkpoint ping
does not prove a NAS snapshot or independent backup completed.

<a id="maintenance-and-incidents"></a>

## What happens during an outage or maintenance window?

**Work from:** Tier 0 operations with the archive/storage custodian.
**Prerequisites:** independent recovery copies, queue/capacity budget and an approved undo procedure.

On NAS loss, the receiver retains its local data-disk path; checkpoint publication fails rather
than falling back to a local archive directory. Restore the commissioned NAS path/identity with
its custodian, then verify checkpoint progress and independent backup catch-up. Do not redirect
intake onto the NAS or delete queues to clear the incident.

1. Check independent copies, queue headroom and the active failure budget before
   draining one receiver or storage member. Do not simultaneously remove all required copies.
2. During downstream outages, preserve sender spools and retained evidence. Do not
   delete backlog, shorten retention or silently discard events to clear capacity alarms.
3. Reconcile numbered events after failover/replay. Account for duplicates and
   document gaps; do not rewrite originals to make counts appear complete.
4. Test an unauthorized source, forged ownership label, cross-application read,
   overwrite/delete request and raw-archive access by an ordinary platform operator.
5. Restore protected records from an independent copy and verify integrity, reader
   scope and key availability without Tier 1, the control cluster or normal SSO.

When outage duration exceeds the declared buffer/failure envelope, follow the
approved backpressure or fail-closed policy and record the incident. No finite
buffer makes all sources lossless indefinitely.

Under the NAS model, one homelab operator may hold reader and storage-administrator
roles using separate credentials. Keep ordinary work and collector services out of
the administrative role. Reassess this trust when granting another person access;
separate storage/retention custody if needed, and use retention locks when privileged
deletion itself must be prevented. Review snapshot lag, external backup completion
and access-recording gaps explicitly; a read-only share does not audit its reads.

**Stop/rollback:** stop the maintenance change if its failure budget is exceeded. Restore the
approved service/storage path; preserve spools and originals. No query user may erase protected
records, and no automated queue/evidence cleanup is supplied.

<a id="fault-and-restore-evidence"></a>

## How is fault survival demonstrated?

Use the [fault and restore drill](logging-drill.md) for numbered test batches,
controlled failures, independent restoration and the project-owned acceptance record.
Record reconciliation alone does not prove fault survival or archive protection.

[![Follow a protected source from enrollment through independent alerting](../../../architecture/generated/trust-and-evidence/ProtectedSourceResponse.svg)](../../../architecture/generated/trust-and-evidence/ProtectedSourceResponse.svg)

**Design view:** Follow the enrolled source to its retained original and the operator
who needs to hear about a loss of progress. The links show what each check depends on.
An audit-required write needs a separate durable receipt. If the detector stops
reporting, investigate the detector before attributing silence to the source.
Use the [offline evidence check](../../engineering/operations-evidence.md) to compare
the enrollment and restore records, then assess independent notification separately.
In SkyView, open [OperationsVisibilityVerificationCases.sysml](../../../architecture/model/cloud-service-management/operations/OperationsVisibilityVerificationCases.sysml)
and select **Protected logging | From producer trust to an independent alert**.

<a id="offline-investigation"></a>

## Can evidence be read with the platform shut down?

**Prerequisites:** authorized recovery custodian, trusted isolated recovery host,
surviving data volume or backup, and the independently held reader/key kit.
Rehearse with a copy; do not test failure recovery on the only surviving evidence.

1. Preserve surviving disks, local source logs and archive copies before rebuilding.
   Record identifiers, time and custody; image the media where practical and verify
   the image. Do not boot the old collector or run repair/rotation against originals.
2. Retrieve the documented volume layout, reader tools and separately protected keys.
   Unlock and attach a working copy using the selected filesystem's tested read-only,
   no-journal-replay procedure. For example, ext4 can replay its journal even on a
   read-only mount. [1] If recovery needs replay/repair, use a separate disposable copy.
3. Read the retained text/JSON Lines with offline tools. Use the local source catalogue
   and source/receive timestamps to reconstruct events without SSO, an inventory service,
   Vault, Kubernetes or a search database. Verify manifests where available; document
   truncated final segments, clock uncertainty and gaps rather than repairing originals.
4. Record access and findings in a separate protected case log. Keep decryption keys and
   exports off ordinary workstations, shared query accounts and Git repositories.
5. Restore into a clean environment using the [tier recovery order](README.md#recovery-order).
   Rebuild Tier 1 indexes from approved copies only; never let reindexing modify originals.

Acceptance is a useful investigation with normal infrastructure shut down, followed
by the same test from an independent backup. Record the recovery time and recoverable
event range against the [backup objectives](backups/virtual-machines.md#backup-policy).
This verifies readability, not live-collector HA or protection against every physical loss.

<a id="automation-boundary"></a>

## How is receiver configuration reapplied?

**Work in:** **`<prefix>-tier-0/`** on the approved bootstrap/controller.

1. Edit **`ansible/group_vars/syslog.yml`** for receiver/storage/authority settings and
   **`ansible/group_vars/logging_producers.yml`** for the selected hosts and streams.
   Keep existing data UUIDs, issued stream names, keys and queue/cursor state.
2. Reapply the selected workflow without Terraform:

   Run in **`<prefix>-tier-0/`**:

   ```bash
   bash scripts/deploy.sh syslog --ansible-only
   ```

   It reuses the protected workspace and existing setup addresses, resumes any CA approval,
   extends the source bindings, and reconciles receiver/producer configuration.
3. Repeat the automated retained-event check:

   Run in **`<prefix>-tier-0/`**:

   ```bash
   bash scripts/deploy.sh syslog --ansible-only --playbook deployment/logging-verify.yml
   ```

**Expected:** configured journal sources reach the active receiver with their exact certificate/source
binding. Explicit file-stream tests cover TLS ingestion; qualify capture with a real application event.
No new keys, directory prompts or per-host configuration files are required for routine retry.

The [authority guide](../../deployment/stage-03-logging/procedures/producer-trust.md) covers
renewal, external issuance and encrypted credential/Vault custody. Existing direct TLS handoffs can
still use the explicit `deployment/foundation-logging.yml` receiver recipe; preserve that original
trust and path selection until a reviewed cutover.

Reapply [NAS/backup recipes](../../reference/logging-pipeline.md#ownership-and-entry-points)
separately. Source health checks without an external URL provide local checks only, with no
independent missed-heartbeat alert. Archive/backup pings and NAS snapshots have separate contracts.
A recent ping does not prove HA or independent recoverability.

**Stop/rollback:** retain diagnostics and restore reviewed inputs through independent access.
Never clear data, queues, cursors or original authority material to force a retry.

<a id="nas-backup-restoration"></a>

[![Local protected originals, asynchronous NAS checkpoints, and independent restic recovery](../../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg)

**Design view:** *Figure: Log-1 retains the originals. The qualified NAS receives completed asynchronous checkpoints, and the independent restic receiver pulls those copies. The separate Control receipt requirement applies before audit-required write success.*
In SkyView, open [IndependentOperationsProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
and select **Protected logging | Original custody and checkpoint recovery**.

## How is an independent NAS backup restored?

**Work on:** an isolated recovery host, not the live receiver or live NAS share.
**Prerequisites:** verified restic and Python 3, independently held repository/password and recorded
repository/snapshot IDs, the offline reader kit and private encrypted recovery storage.

1. On an authorized, isolated recovery host, retrieve the independent restic
   repository, separately held password, and the offline reader kit containing
   `logging_checkpoint.py`, `logging_io.py`, `logging_health.py` and `logging_projection.py`.
   Keep all four files from the same accepted revision together; verification imports the
   projection module even when no search projections are selected. Preserve the
   source repository; select a new empty restore directory, never the live share.
2. Select the protected paths and inspect the recorded snapshots:

   Run on **the independent isolated recovery workstation**.

   ```bash
   read -r -e -p 'Independent restic repository path: ' RESTIC_REPOSITORY
   read -r -e -p 'Recovery password file path: ' RESTIC_PASSWORD_FILE
   export RESTIC_REPOSITORY RESTIC_PASSWORD_FILE
   restic cat config
   restic snapshots --tag security-logging --json
   restic check --read-data
   ```

   JSON lists the full snapshot `id` required by the restore guard; the short table ID is insufficient.
   Compare the repository ID with the independent custody record. Require readable snapshots and a
   completed integrity check; stop on mismatched identity, corruption or missing credentials. [2]

3. Choose the incident's known-good snapshot and an empty disposable target:

   Run on **the independent isolated recovery workstation**.

   ```bash
   set -euo pipefail
   umask 077
   read -r -p 'Full approved 64-character snapshot ID: ' LOGGING_SNAPSHOT
   read -r -e -p 'NEW absolute restore directory under a private existing parent: ' LOGGING_RESTORE
   [[ "$LOGGING_SNAPSHOT" =~ ^[a-f0-9]{64}$ ]]
   case "$LOGGING_RESTORE" in /*) ;; *) exit 1 ;; esac
   test "$(realpath -e "$(dirname "$LOGGING_RESTORE")")" = "$(dirname "$LOGGING_RESTORE")"
   mkdir -m 0700 "$LOGGING_RESTORE"
   restic restore "$LOGGING_SNAPSHOT" --target "$LOGGING_RESTORE" --verify
   ```

   `mkdir` must succeed on a new path outside the original archive. A failed attempt is retained for
   diagnosis; choose another new target rather than merging a retry into it. Restore keeps the saved path tree. [3]

   Restic preserves the original path tree beneath that target. Locate the restored
   archive root containing `<collector>/checkpoints/` and `<collector>/chunks/`, then
   verify using the kit's script from its own directory:

   Run on **the isolated recovery host from the retained reader kit's script directory**.

   ```bash
   read -r -e -p 'Restored archive root containing collector directories: ' LOGGING_ARCHIVE_ROOT
   python3 logging_checkpoint.py verify --root "$LOGGING_ARCHIVE_ROOT"
   ```

4. Reconcile the covered numbered batches using the [logging drill](logging-drill.md),
   inspect the source catalogue in manifests and read JSONL without a search service.
   Record the last independently protected checkpoint, missing tail, duplicates and
   measured RPO/RTO. Hash verification alone does not prove coverage or authorized custody.

The default backup job does not initialize existing repositories, delete snapshots,
prune, or restore automatically. NAS snapshot restoration is a separate custodian
operation; perform it on a copy and verify with the same reader kit.

## References

Restic command references checked 2026-11-08; filesystem guidance checked 2026-10-16.

1. [Linux ext4 read-only mounting and journal-replay behavior](https://www.kernel.org/doc/html/latest/admin-guide/ext4.html#options)
2. [Restic snapshot inspection and repository integrity checks](https://restic.readthedocs.io/en/stable/045_working_with_repos.html).
3. [Restic clean-target restoration and path layout](https://restic.readthedocs.io/en/stable/050_restore.html).
