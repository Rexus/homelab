# PostgreSQL backups to NAS

Push verified full physical backups of `keycloak-db`, `netbox-db` and `grafana-db` to private NAS file
areas. Live database data/WAL stay on commissioned Proxmox CSI or Ceph RBD disks. Short-lived native
Jobs use PostgreSQL's replication protocol; no object gateway or permanent backup server is installed.
This option provides scheduled recovery points, **not continuous WAL archiving or PITR**. [1][2]

<a id="selected-realization"></a>

## What runs in the selected backup path?

Scope: Keycloak's files-mode backup after database-only preparation. NetBox and
Grafana reuse the same code with their owning tier's inputs; they are not extra
databases created by this figure. Storage is commissioned independently.


<a id="reference-what-runs-in-the-selected-backup-path"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":24,"padding":10,"wrappingWidth":390,"subGraphTitleMargin":{"top":8,"bottom":16}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T0["Tier 0"]
    direction TB
    subgraph Cluster["Tier 0 Kubernetes / keycloak"]
      direction LR
      Backup["File-backup resources<br/>keycloak-db-files<br/>ConfigMap + CronJob<br/>keycloak-db-files-first-&lt;revision&gt;<br/>Initial verification Job<br/>Existing PVC: keycloak-db-backups"]
      Database[("keycloak-db / PostgreSQL x3<br/>Prepared live block PVCs<br/>Not NAS storage")]
      Backup -->|Request base backup / mTLS| Database
    end
    NAS[("Existing NAS / private backup export<br/>pending / completed file sets")]
    PVE["Existing Proxmox/Ceph<br/>Live database block volumes"]
    Backup -->|Verified files / NFS CSI mount| NAS
    Database -. Live volume attachment .-> PVE
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class Backup,PVE control
  class Database,NAS data
  classDef kubernetes fill:#e8eef6,stroke:#6b83a3,color:#263d59
  class Cluster kubernetes
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
```

*Figure: A scheduled backup Job reads the existing database over mTLS and writes verified files
to a separate NAS claim. Live database volumes stay on Proxmox/Ceph block storage.*

[![Keycloak PostgreSQL backup to a backup-only NAS claim apart from live database block storage](../../../../architecture/generated/control-services/KeycloakFilesBackup.svg)](../../../../architecture/generated/control-services/KeycloakFilesBackup.svg)

**Design view:** *Figure: The file-mode job reads Keycloak’s existing PostgreSQL database over scoped mTLS and writes verified complete sets through the backup-only NFS claim. Live data stays on block storage. For recovery the approved writer selects one complete verified backup set and qualifies an isolated target.*
In SkyView, open [ControlApplicationsReference.sysml](../../../../architecture/model/application-services/applications/ControlApplicationsReference.sysml)
and select **Control | Keycloak database file backup**.

**IaC + commissioned storage:** Tier 0 [product inputs](../../../../tier-0/ansible/group_vars/control_applications.yml.example)
and [backup invocation](../../../../tier-0/ansible/roles/control_applications/tasks/database-files.yml)
call Shared's [resource template](../../../../shared/ansible/roles/postgresql_file_backup/templates/resources.yml.j2).
The configured database has three instances; this is not an HA acceptance claim.
The existing NAS claim is mounted only by backup jobs, never by database pods.
The initial Job suffix is a code-derived revision, not an operator-assigned host name.

**Prerequisites:** accepted CNPG operator, PostgreSQL 17 image/tools, independently retained credentials,
commissioned database block CSI class, NFS CSI for separate backup-only claims, and NAS custodian access.
The source fixtures use CNPG chart `0.26.0` / operator `1.27.0` and PostgreSQL image `17.6`. Production
operator versions remain explicit inputs; CNPG 1.27 is outside current community support. Qualify current
supported pins separately. The file job deliberately supports PostgreSQL 17 and no additional tablespaces.

<a id="contents"></a>

## Operator tasks

- [How are storage and credential fields selected?](#storage-and-credentials)
- [What runs in the selected backup path?](#selected-realization)
- [How to prepare the database before enabling backups?](#prepare-the-database)
- [How to commission the backup-only NAS area?](#commission-the-nas)
- [How to enable, run and check scheduled backups?](#enable-and-operate)
- [When to stop, restore or change backup mode?](#recovery-limits-and-mode-changes)
- [References](#references)

<a id="prepare-the-database"></a>

## How to prepare the database before enabling backups?

Work from the owning generated Tier 0 or Tier 1 root. Complete the product's configuration/TLS
prerequisites first. Preparation creates only DB resources, not application charts, file Jobs or NAS markers.

1. Edit the existing local product inputs before running the installer:

   | Owner | File | Preparation settings |
   | --- | --- | --- |
   | Tier 0 / Keycloak and NetBox | `ansible/group_vars/control_applications.yml` | `control_applications_backup_mode: files`, `control_applications_backup_files_phase: prepare`, qualified database block class and accepted storage |
   | Tier 1 / Grafana | `ansible/group_vars/observability_platform.yml` | `observability_backup_mode: files`, `observability_backup_files_phase: prepare`, qualified database block class and accepted storage |

2. Supply matching private credentials through `control_applications_secrets.yml` (Tier 0)
   or `observability_platform_secrets.yml` (Tier 1). Keep NAS identifiers/markers empty and
   backup acceptance false until commissioning. Set storage acceptance true only after qualification.
3. Render using **only the owning tier's command**. Tier 0:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/control-applications.yml \
  -e @ansible/group_vars/control_applications.yml -e @ansible/group_vars/control_applications_secrets.yml \
  -e control_applications_action=render
```

For Tier 1 instead, run from **`<prefix>-tier-1/`**:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/observability-platform.yml \
  -e @ansible/group_vars/observability_platform.yml -e @ansible/group_vars/observability_platform_secrets.yml \
  -e observability_action=render
```

4. Inspect `*-database-prepare.yml`; it must contain only the selected database preparation.
   Render outputs contain private configuration. After review, apply with **only the matching command**.
   For Tier 0:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/control-applications.yml \
  -e @ansible/group_vars/control_applications.yml -e @ansible/group_vars/control_applications_secrets.yml \
  -e control_applications_action=apply
```

For **Tier 1 with Flux ownership**, review the database-only graph and encrypted Secrets, include
its component in the authored platform root and
[approve/reconcile the exact revision](../../../deployment/stage-07-delivery/procedures/flux-platform.md#approve-a-platform-revision).
Wait for `grafana-db` readiness, then continue at action 5 below.

For **Tier 1 with the retained Ansible owner**, use direct apply.

Run from **`<prefix>-tier-1/`** on the protected execution host.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/observability-platform.yml \
  -e @ansible/group_vars/observability_platform.yml -e @ansible/group_vars/observability_platform_secrets.yml \
  -e observability_action=apply
```
All ordinary product configuration prerequisites still apply.

5. After Ready, independently confirm the reported database identity:

Run on **the authorized Kubernetes execution host with the selected source context**.

```bash
read -r -p "Source Kubernetes context: " SOURCE_CONTEXT
read -r -p "Product namespace (keycloak, netbox or selected observability namespace): " PRODUCT_NAMESPACE
read -r -p "CNPG cluster (keycloak-db, netbox-db or grafana-db): " CLUSTER
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" get cluster "$CLUSTER" -o jsonpath='{.status.systemID}{"\n"}'
```

<a id="commission-the-nas"></a>

## How to commission the backup-only NAS area?

The custodian supplies a private, retained, **backup-only** export for each product. Select
`storage.mode: static_nfs` in that product's `*_backup_files` destination to let its installer render/create
the dedicated PV/PVC; set `server`, `share` and `size`, retaining the destination's `volume_handle`.
The accepted `nfs.csi.k8s.io` driver is required. With `storage: {mode: existing}`, the custodian supplies
the Bound PV/PVC and automation only qualifies it. Managed resources use `Retain`, exact prebinding and
ownership/source guards; the installer does not adopt an unrelated volume or change an existing source.
Use separate exports/credentials or enforce equivalent server-side per-database isolation; a claim name
or NFS AUTH_SYS UID alone is not a security boundary. No NAS administrator credential enters the Job.
Prepare ownership for container UID/GID `26:26`, restrictive directory permissions and qualified
root-squash/fsGroup behavior. The role never provisions a NAS, changes live DB storage or initializes
an arbitrary destination. Existing CNPG-labelled claims are rejected as destinations. [5]

For each destination map, set:

| Key | Value |
| --- | --- |
| `claim` | Namespace-local backup PVC, e.g. `keycloak-db-backups`; managed or accepted existing |
| `volume_handle` | Exact bound PV `spec.csi.volumeHandle`; provisioner must be `nfs.csi.k8s.io`, reclaim policy `Retain` |
| `system_identifier` | Actual source `status.systemID`, quoted as a string |
| `marker` | Independently generated random 24-128 character alphanumeric/underscore/hyphen token |
| `schedule` | Five-field native CronJob schedule in UTC, e.g. `0 2 * * *`; not CNPG's six-field object schedule |
| `storage` | `{mode: existing}`, or `mode: static_nfs` with `server`, `share`, `size`; see [the exact schema](../../../../shared/ansible/roles/backup_repository_storage/tasks/preflight.yml) |

On the verified **new empty authorized NAS directory**, as its custodian, create `pending/`, `completed/`
and `.postgresql-backup-source`. The marker is exactly three LF-terminated lines:

```text
tier-0/keycloak/keycloak-db
ACTUAL_SYSTEM_IDENTIFIER
ACTUAL_RANDOM_MARKER
```

Source IDs are `tier-0/keycloak/keycloak-db`, `tier-0/netbox/netbox-db` and
`tier-1/<observability_namespace>/grafana-db`. For example, with reviewed custodian variables:

Run on **the NAS custodian's authorized mount host**.

```bash
set -euo pipefail
read -r -p "NEW empty authorized NAS directory: " NAS_DIRECTORY
read -r -p "Recorded source ID (for example tier-0/keycloak/keycloak-db): " SOURCE_ID
read -r -p "Actual source database system identifier: " SYSTEM_IDENTIFIER
read -r -p "Custodian-generated destination marker: " MARKER
test -d "$NAS_DIRECTORY" && test ! -L "$NAS_DIRECTORY"
test -z "$(find "$NAS_DIRECTORY" -mindepth 1 -maxdepth 1 -print -quit)"
umask 077
mkdir "$NAS_DIRECTORY/pending" "$NAS_DIRECTORY/completed"
(set -o noclobber; printf '%s\n%s\n%s\n' "$SOURCE_ID" "$SYSTEM_IDENTIFIER" "$MARKER" \
  > "$NAS_DIRECTORY/.postgresql-backup-source")
```

Never replace a mismatching marker to make a Job pass. Diagnose the source/PV/custody mismatch first.

<a id="enable-and-operate"></a>

## How to enable, run and check scheduled backups?

On the owning execution host, select the source cluster explicitly:

Run on **the authorized Kubernetes execution host with the selected source context**.

```bash
read -r -e -p "Source kubeconfig path: " SOURCE_KUBECONFIG
export KUBECONFIG="$SOURCE_KUBECONFIG"
read -r -p "Source Kubernetes context: " SOURCE_CONTEXT
read -r -p "Product namespace: " PRODUCT_NAMESPACE
read -r -p "Database cluster name (example: keycloak-db): " CLUSTER
```

1. In the same owning product file, set `*_backup_files_phase: backup` and
   `*_backup_files_accepted: true` after the NAS contract is commissioned.
2. Render that product workflow and reconcile through its accepted owner. Tier 1 Flux exports require
   an approved platform revision. The Ansible owner uses direct apply. Expect ConfigMap/CronJob
   `<cluster>-files` and initial Job `<cluster>-files-first-<revision>`, with verified Job success
   before acceptance.
3. For another run without configuration changes, use a new manually named Job below.
   Identical convergence reuses the original revision's success; it does not take a new backup.

The revision includes the Job spec, backup script and destination handle. Changed configurations
create a new verification Job without pruning earlier Jobs or backup sets.

The schedule is the destination map's five-field UTC `schedule`. Edit that field in the
owning product input and reapply the same workflow to change it. Before an immediate run,
check that no backup of this database is active; CronJob `Forbid` does not serialize
independently created manual Jobs. [7]

Run on **the authorized Kubernetes execution host with the selected source context**.

```bash
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" get cronjob "$CLUSTER-files" -o yaml
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" get jobs
```

Inspect the listed Jobs and confirm none is backing up this database. If one is active, wait for it;
do not create a competing manual Job. After review, run on **the same execution host and source context**:

```bash
BACKUP_JOB="$CLUSTER-files-$(date -u +%Y%m%d%H%M%S)"
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" create job "$BACKUP_JOB" --from="cronjob/$CLUSTER-files"
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" wait "job/$BACKUP_JOB" --for=condition=Complete --timeout=65m
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" logs "job/$BACKUP_JOB"
```

Each attempt checks the exact persistent marker and source system identifier before streaming a full
backup plus WAL to `pending/<pod-uid>/pgdata`. Matching-major `pg_verifybackup` validates files and
required WAL before a no-clobber rename publishes `completed/<pod-uid>`. The set records image,
source identity, server version and completion time. No dumps, live PGDATA copies, fallback, deletion,
pruning or automatic marker creation occur. Failed sets remain pending; monitor them and free capacity. [1][6]

Monitor failed/missed Jobs **and age of the newest completed set** outside the failed cluster's
dependency chain. The one-hour Job deadline requests termination; hard NFS I/O can outlast it.
Streaming backups temporarily retain WAL on the live database. The job rejects a disabled
`wal_sender_timeout`; qualify the finite timeout, source WAL capacity and NAS-outage behavior
so a stalled copy cannot exhaust production storage unnoticed. [1]
The initial Job proves transport and
verification only; qualify [clean-target CNPG recovery](../recovery/cnpg-files.md) before acceptance.

### How to list completed recovery points or pause the schedule?

On the custodian's authorized NAS mount, list only completed sets; pending sets are not accepted backups:

Run on **the NAS custodian's authorized mount host**.

```bash
read -r -e -p "Authorized NAS backup directory: " NAS_DIRECTORY
find "$NAS_DIRECTORY/completed" -mindepth 1 -maxdepth 1 -type d -printf '%f\n'
read -r -p "Recorded completed set ID: " BACKUP_SET
cat "$NAS_DIRECTORY/completed/$BACKUP_SET/completed-at"
cat "$NAS_DIRECTORY/completed/$BACKUP_SET/image"
```

Use the completed ID, exact image and source identity in [clean-target recovery](../recovery/cnpg-files.md).
Pause **new scheduled** work during fault investigation:

Run on **the authorized Kubernetes execution host with the selected source context**.

```bash
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" patch cronjob "$CLUSTER-files" --type=merge -p '{"spec":{"suspend":true}}'
```

Suspending does not terminate an active Job. Preserve its logs/pending files and monitor source WAL
capacity. After correction, review missed-run behavior before resuming:

Run on **the authorized Kubernetes execution host with the selected source context**.

```bash
kubectl --context "$SOURCE_CONTEXT" -n "$PRODUCT_NAMESPACE" patch cronjob "$CLUSTER-files" --type=merge -p '{"spec":{"suspend":false}}'
```

Do not change a marker or delete failed sets to force acceptance. [7]

**Retention:** Job history keeps two successful/two failed scheduler records, not two database backups.
The role prunes no NAS sets. The storage custodian alone retires approved sets/failed staging after
independent-copy, recovery-point and hold checks; storage encryption/offsite custody remain separate.

<a id="storage-and-credentials"></a>

## How are storage and credential fields selected?

| Input | Contract |
| --- | --- |
| `control_applications_database_storage_class` | Explicit commissioned Proxmox/Ceph RBD class for live Keycloak/NetBox; no NAS class |
| `observability_database_storage_class` | Explicit commissioned Proxmox/Ceph RBD class for live Grafana |
| `control_applications_storage_class` | Other persistent services such as Vault/cache; retain qualified block storage |
| `control_applications_netbox_media_storage_class` | Separate commissioned RWX media class, such as CephFS |
| `*_backup_mode` | `files` in fresh examples; absent input defaults to legacy `object` with Barman/WAL |
| `*_backup_files_phase` | `prepare` creates only database resources; `backup` installs consumers and backup jobs |
| `*_database_storage_accepted` | False until actual block-storage durability, permissions and recovery are qualified |
| `*_backup_files_accepted` | False until per-database NAS privacy, permissions, identity, capacity and custody are commissioned |
| `control_applications_backup_files` | Map keyed by `keycloak` / `netbox` |
| `observability_backup_files` | Single Grafana destination map |

Empty database/media class overrides fall back to the old common class for legacy object-mode inputs.
Fresh files-mode deployments require explicit database classes; NetBox also requires a distinct media class.
The runtime gate checks the database provisioner and the backup PV's exact NFS CSI volume handle.
Neither class names nor CSI metadata alone establish physical backing, isolation or durability.

The backup certificate's CN is `<cluster>-file-backup`, with `clientAuth` usage, signed by that database's
client CA. Its Secret contains `tls.crt`, `tls.key` and `ca.crt`; the latter trusts the **server** CA.
The database user is `streaming_replica`; `cnpg_streaming_replica` is the certificate-name mapping,
not a role. CNPG 1.27's fixed rules permit certificate-authenticated replication and `postgres` database
connections. Jobs use `sslmode=verify-full`; the DB server leaf must cover the `<cluster>-rw` DNS name. [3][4]

Tier 0 uses existing `*-db-ca` / `*-db-replication` and adds `*-db-file-backup`. Grafana files mode uses
external `grafana-db-client-ca`, `grafana-db-replication` and `grafana-db-file-backup`; ordinary object
mode retains its existing certificate ownership. Rotate leaves through their owner; Jobs mount current
Secrets read-only with no Kubernetes API token. Never distribute client CA private keys to Jobs.

Commission pod-to-DNS and pod-to-DB TCP 5432 access. The conditional observability policy permits the
labelled backup pod to reach DNS and Grafana DB only; existing same-namespace DB ingress admits it.
Tier 0 adds no new database-selecting policy. **NFS CSI node/controller-to-NAS access is an underlay
prerequisite**, typically TCP 2049 for the commissioned NFSv4 export, not pod TLS or an object endpoint.
Validate actual routed CIDRs, root-squash behavior and CNI enforcement locally.

<a id="recovery-limits-and-mode-changes"></a>

## When to stop, restore or change backup mode?

Backups are plaintext physical files on NAS. TLS does not encrypt them at rest. Commission protected
NAS access and storage encryption separately, and retain a separately encrypted offsite copy through
an existing approved recovery transport. NAS admin access or a writable backup identity can affect
history; no immutability or independent encryption is supplied by this role.

RPO is bounded by the last **successful completed set**, not the nominal schedule. There is no PITR
between sets. RTO includes staging, WAL recovery and a second physical copy into fresh CNPG claims.
Preserve the exact compatible image/extensions, app Secrets, certificates and non-database product
state separately. `pg_verifybackup` does not replace application restore drills. [2][6]

Mode selection is not an automatic migration. The files precheck rejects an existing object archiver
or a different live storage class. For an approved object-to-files change, first preserve the last
accepted object backup/WAL coverage, explicitly suspend the old owned `ScheduledBackup`, and review
the native Cluster/plugin transition separately. Retain the ObjectStore, bucket/prefix and recovery
credentials. Files-to-object likewise needs explicit suspension of `<cluster>-files`, qualification
of the object/WAL path and preservation of all NAS sets. Neither selection deletes old schedulers,
PVCs, backup sets or recovery history.

## References

Official source/API contracts reviewed 2026-10-27; native/live qualification is recorded separately.

1. [PostgreSQL 17 pg_basebackup](https://www.postgresql.org/docs/17/app-pgbasebackup.html)
2. [PostgreSQL standalone hot backups](https://www.postgresql.org/docs/17/continuous-archiving.html#BACKUP-STANDALONE)
3. [CNPG 1.27 certificate identities and mappings](https://cloudnative-pg.io/docs/1.27/certificates/)
4. [CNPG 1.27.0 fixed authentication rules](https://github.com/cloudnative-pg/cloudnative-pg/blob/v1.27.0/pkg/postgres/configuration.go)
5. [NFS CSI storage contracts and permissions](https://github.com/kubernetes-csi/csi-driver-nfs/blob/master/docs/driver-parameters.md)
6. [PostgreSQL 17 pg_verifybackup](https://www.postgresql.org/docs/17/app-pgverifybackup.html)
7. [Kubernetes CronJob scheduling, concurrency and suspension](https://kubernetes.io/docs/tasks/job/automated-tasks-with-cron-jobs/)
