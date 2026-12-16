# Step 14b: Protected-log search copies

**Branch from:** [Step 14](README.md#step-14-enroll-selected-sources), option **14b**, after the
private projection listener and its scope policy are accepted.
**Change:** export authorized copies into the existing search interface.
**Return:** [Step 15](README.md#step-15-verify-readers-continuity-and-recovery) for reader-denial, replay and recovery tests.
Application-only search skips this exporter.

<a id="figure-protected-log-copy"></a>

## Expected outcome: approved search copy

The model-derived [approved Tier 0 exports](../../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg) follows the restricted operations projection from log-1 to the fixed search index. The sequence below retains enrollment and exporter ordering.


<a id="reference-expected-outcome-approved-search-copy"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":8,"bottom":20}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T1["Tier 1"]
    subgraph ApplicationNetwork["Application Network / application"]
      subgraph K1["Tier 1 Kubernetes"]
        direction LR
        Gateway{{"otel-gateway x2<br/>Projection listener"}}
        Prepper["data-prepper x2<br/>Fixed index"]
        Search["opensearch x3<br/>Scoped reads"]
        Gateway -->|Logs / TLS| Prepper
        Prepper -->|Indexing / TLS| Search
      end
    end
  end
  subgraph T0["Tier 0"]
    subgraph ManagementNetwork["Management Network / management"]
      subgraph Host["Log Receiver / log-1"]
        direction RL
        Export["security-log-projection-<br/>operations<br/>Collector / local queue"]
        Copy[("operations<br/>Approved fields / IDs")]
        Original[("Original records<br/>Checkpoint custody")]
        Original -->|Approved projection| Copy
        Copy -->|Read-only mount| Export
      end
    end
  end
  T1 ~~~ T0
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  classDef kubernetes fill:#e8eef6,stroke:#6b83a3,color:#263d59
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class T0 tier0
  class T1 tier1
  class ManagementNetwork,ApplicationNetwork network
  class K1 kubernetes
  class Host runtime
  class Gateway traffic
  class Prepper,Search,Export services
  class Copy,Original data
```

**IaC:** *Figure: Tier 0 filters a selected checkpoint into a read-only copy, then pushes it to the authenticated Tier
1 search pipeline. Query users receive no path to mutate original evidence.*
Tier 0's [checkpoint publisher](../../../tier-0/ansible/roles/logging_archive)
creates the approved files; its [export recipe](../../../tier-0/ansible/playbooks/deployment/logging-export.yml)
installs one container per selected scope using the [local inputs](../../../tier-0/ansible/group_vars/logging_export.yml.example).
Tier 1's [existing pipeline](../../../tier-1/ansible/roles/observability_platform/templates/collector-config.yml.j2)
selects the destination by authenticated listener, never a producer-supplied scope label.
This figure covers one new `operations` export on `log-1`, not the entire logging or Observability stack.
The placement view separates Tier 0 custody from Tier 1 indexing. Its local arrows show filtering,
the read-only copy mount and indexing; the sequence below shows the cross-tier push. Query access remains in [Stage 8's reader view](README.md#step-4-publish-and-verify-read-only-views).

<details>
<summary>SkyView design view</summary>

[![Tier 0 protected log export to the fixed search index and separate allowlisted metric export](../../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg)](../../../architecture/generated/trust-and-evidence/ObservabilityApprovedSidePaths.svg)

**Design view:** *Figure: The operations projection carries a read-only copy from log-1 to the fixed search index. The
metric bridge has a separate allowlisted path.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/ObservabilityProductArchitecture.sysml)
and select **Observability | Tier 0 approved exports**.

</details>


<a id="figure-protected-projection-push"></a>


<a id="reference-expected-outcome-approved-search-copy-2"></a>

```mermaid
sequenceDiagram
  participant Export as operations exporter
  participant Files as Approved operations files
  participant Intake as Tier 1 otel-gateway
  Export->>Files: Read-only JSONL mount / persistent cursor
  Files-->>Export: Approved records
  Export->>Intake: Push-only scoped mTLS
  Intake->>Intake: Data Prepper to fixed OpenSearch index
```

**Workflow:** *Figure: The exporter reads only approved files, then pushes records to the authenticated
projection listener. Tier 1 receives no route to the original evidence.*
The [exporter configuration](../../../tier-0/ansible/roles/logging_export/templates/collector.yml.j2)
owns file reads and push-only OTLP. The existing [Tier 1 pipeline](../../../tier-1/ansible/roles/observability_platform/templates/collector-config.yml.j2)
maps that listener to its fixed scope.

**Working repositories:** `<prefix>-tier-0` publishes and exports approved copies;
`<prefix>-tier-1` owns the existing authenticated ingestion and search workloads.
Original evidence, NAS retention and backup authority remain in Tier 0.

**Prerequisites:** accepted [logging checkpoints](../stage-03-logging/step-7a-nas-archive.md),
an approved source catalogue, and [projection ingestion](procedures/observability-platform.md#approved-search-projections).
The figure shows the Kubernetes path. Dedicated VMs use the supplied `observability_vm_log_scopes`
projection listener and reader policy instead of Kubernetes chart inputs; reconcile the accepted
VM services after editing that scope. Both paths require the same authenticated endpoint contract. Tier 0's publisher and
exporter still require the compatible authenticated endpoint and the same acceptance checks.

## Contents

- [Step 1: Approve a copy](#step-1-approve-a-copy)
- [Step 2: Install the scoped exporter](#step-2-install-the-scoped-exporter)
- [Step 3: Verify access and recovery](#step-3-verify-access-and-recovery)


## Step 1: Approve a copy

Approve the source, filtered copy and destination in the [protected-copy figure](#figure-protected-log-copy).

In Tier 0's local `ansible/group_vars/logging_archive.yml`, select exact sources,
reader group, approval record and fields:

```yaml
logging_archive_projections:
  operations:
    group: log-export
    approval: SEC-001
    sources: [pve01]
    fields: [source, source_tier, received_at, reported_host]
    content_approved: false
```

Replace `pve01` with a source already registered in the receiver-owned catalogue.
`raw` and `message` are excluded unless explicitly selected with
`content_approved: true`; review their entire content, not only their field names.
This is field filtering, not automatic secret detection or semantic redaction.
Reconcile the existing publisher after this edit. Run from **`<prefix>-tier-0/`**, using the
collector's retained input/identity file (adjust the final path if the actual host file differs):

```bash
read -r -p 'Collector holding this approved copy (for example log-1): ' LOGGING_COLLECTOR
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook \
  -i ansible/inventory/hosts.yml --limit "${LOGGING_COLLECTOR:?Select the existing collector}" \
  -e @ansible/group_vars/all.yml -e @ansible/group_vars/syslog.yml \
  -e @ansible/group_vars/logging_archive.yml \
  -e "@ansible/inventory/host_vars/$LOGGING_COLLECTOR.yml" \
  ansible/playbooks/deployment/logging-archive.yml
```

The Stage 3 archive/mount is already commissioned. This reapply adds the selected projection;
it does not create a new archive or repeat its storage preparation.
Only newly checkpointed records enter a newly added scope. Historical backfill requires a separately reviewed
offline export; never reset the original checkpoint cursor to create a search copy.

Changing an existing scope's policy requires a new scope name and a new reader/ingestion review.
Create-only publication rejects conflicting content; it does not overwrite prior exports.
Each record has a stable event ID and policy hash. Retries can still produce duplicate search documents;
event IDs support reconciliation, not an exactly-once claim.
The selected Data Prepper pipeline decodes the OTLP JSON body and its approved `record`
object for field queries such as `body.record.source`. Investigate
`projection_record_parse_failure` tags; this parsing never changes the listener-selected index. [3]

## Step 2: Install the scoped exporter

1. In Tier 1's accepted Observability inputs, define a matching `kind: projection` scope with
   its dedicated client CA, NodePort and authorized `reader_backend_roles`.
2. Prepare its receiver Secret and render/review/reapply the
   [Tier 1 reconciliation](procedures/observability-platform.md#reconcile-an-accepted-installation). For an existing search
   cluster, keep `observability_search_bootstrap: false`. Verify the selected private listener,
   source-IP/firewall path and server identity before enabling an exporter.
3. Prepare a client certificate for this scope and a verified gateway hostname.
   The certificate must chain to that listener's client CA, not a general application CA.
4. Continue with the Tier 0 input creation below; approve only its selected destination in the firewall.

Switch from Tier 1 to the **Tier 0 root**, then create the settings:

Run from **`<prefix>-tier-0/`**.

```bash
cp -n ansible/group_vars/logging_export.yml.example ansible/group_vars/logging_export.yml
```

Edit in **`<prefix>-tier-0/`**.

- `ansible/group_vars/logging_export.yml`: Authorized export scopes, read-only source selection and
  destination inputs.

Edit `ansible/group_vars/logging_export.yml`: match each scope's `name`/`group` to
the approved copy, set the actual Tier 1 `endpoint` and the external certificate/key/CA
paths. Match `logging_export_root` to the publisher's `logging_archive_projection_root` if customized.
Set `logging_export_allow_egress_accepted: true` only after verifying its firewall path.

From Tier 0, after the first approved files exist:

Run from **`<prefix>-tier-0/`**.

```bash
read -r -p 'Receiver holding the approved copies (for example log-1): ' EXPORT_HOST
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i ansible/inventory/hosts.yml \
  --limit "${EXPORT_HOST:?Select the receiver holding the approved copies}" \
  ansible/playbooks/deployment/logging-export.yml \
  -e @ansible/group_vars/all.yml -e @ansible/group_vars/syslog.yml \
  -e @ansible/group_vars/logging_export.yml
```

The direct playbook needs both common SSH settings and the receiver's `platform_host_ips` map;
these setup files are not automatically loaded from `ansible/group_vars/`.
For a named environment, load its `all.<env>.yml` and `syslog.<env>.yml` overrides after their
base files. Run only against a receiver that actually holds this approved scope; adding `log-2`
does not publish the same copy there automatically.

The role installs a non-root native Collector using Podman Quadlet. Each container mounts only its
selected copy directory read-only, its own credentials and writable local queue/cursors. It cannot
mount original evidence, call a Tier 0 archive API or delete the approved files. [1][2]
No batching processor is used before the persistent exporter queue. The queue and offsets share
explicit local custody; this is bounded asynchronous delivery, not replicated intake.
SELinux relabelling applies only to the derived copy directory and the exporter's own state.

## Step 3: Verify access and recovery

After the tests below, return to the **Tier 1 root** for Stage 8 reader acceptance:

**Execution context:** `<prefix>-tier-1/`.

| Check | Expected result |
| --- | --- |
| Known source event | Original remains intact; only selected fields appear in its authorized index |
| Producer-forged scope | Cannot select another listener/index or broaden the approved fields |
| Reader denial | Another role cannot query the scope; direct original/archive access is denied |
| Gateway outage/restart | Local cursor/queue survives and replays within the measured storage budget |
| Scope removal | Reapply a nonempty retained scope list to stop/remove retired export units; revoke its client credential and firewall grant |
| Last scope removal | Select an empty scope list with `logging_export_retire_all: true`, revoke its certificate/egress and remove the publication policy; accidental empty lists fail closed |
| Restore | Restore originals independently; search copies can be rebuilt only through an approved export |

Monitor queue, disk, certificate expiry and source-to-index age independently. No original or derived
file retention/pruning is installed by the exporter. Capacity and retention remain deliberate operator work.
Removing read access cannot retract copies already indexed or downloaded: apply the selected Tier 1
retention/deletion policy separately. Tier 1 index maintenance never changes Tier 0 originals.

Return to [Stage 8, Action 15](README.md#step-15-verify-readers-continuity-and-recovery).

## References

1. [OpenTelemetry filelog receiver](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/filelogreceiver).
2. [OpenTelemetry persistent file storage](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/extension/storage/filestorage).
3. [Data Prepper native JSON parsing](https://docs.opensearch.org/latest/data-prepper/pipelines/configuration/processors/parse-json/).
