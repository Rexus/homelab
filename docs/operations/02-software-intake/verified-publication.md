# Verified software intake operations

Operate the optional Tier 1 `intake-1` service. The proxy/cache remains a separate transport service.
First installation belongs to the [deployment guide](../../deployment/stage-02-trust/step-15b-verified-intake.md);
the [design](../../reference/capabilities/07-software-intake/01-verification.md) explains authority and trust.

<a id="figure-reference-verified-publication"></a>

<a id="original-m118"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":12,"rankSpacing":4,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  subgraph T1["Tier 1"]
    subgraph DMZ["Delivery Edge Network / delivery_edge"]
      subgraph VM["intake-1 / worker and publication VM"]
        direction TB
          Timer["intake.timer<br/>When enabled"]
          Job["intake.service<br/>Fetch / verify / ClamAV<br/>Gated publication"]
          Web{{"Nginx / HTTPS listener<br/>GET / HEAD"}}
          Timer -->|Serialized run| Job
          OS[("OS disk<br/>Policy / TLS<br/>Scanner definitions")]
          Data[("scsi1 / /srv/intake<br/>Private work / quarantine<br/>Approved versions / receipts")]
        Job -->|Read / write<br/>intake state| Data
        Web -->|Read /public only| Data
      end
    end
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class VM runtime
  class Timer,Job services
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  class Web traffic
  classDef zoneEdge fill:#fff0f3,stroke:#9b4d67,color:#502638
  class OS,Data data
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  class T1 tier1
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class DMZ network
```

*Figure: The optional timer starts the worker. The worker verifies content and owns the private state path. Nginx serves the accepted public tree from the separate read interface.*

[![Tier 1 intake-1 with scheduled verified publication, private storage, Nginx and the selected reader](../../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg)](../../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg)

*Figure: IaC reference for the optional publication service on `delivery_edge`. One VM owns acquisition,
gating, HTTPS and its attached local disks. The optional timer schedules the same worker.
Nginx serves only the public tree.*
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 2 | Verified software publication**.

See the [typed publication arrangement](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
for acquisition, storage and reader boundaries.

**Owner:** `<prefix>-tier-1`; [VM inputs](../../../tier-1/terraform/deployments/intake/terraform.tfvars.example),
[policy inputs](../../../tier-1/ansible/group_vars/intake.yml.example),
[installer](../../../tier-1/ansible/playbooks/deployment/intake.yml) and
[worker runtime](../../../tier-1/ansible/roles/software_intake/files/runtime/intake.yml).
The [Nginx configuration](../../../tier-1/ansible/roles/software_intake/templates/nginx.conf.j2)
restricts reads to `/srv/intake/public`; private work and quarantine remain outside its document root.
The [deployment interface view](../../deployment/stage-02-trust/step-15b-verified-intake.md#figure-1-verified-publication-and-consumers)
locates existing supply and readers; trust, protected forwarding and independent backups retain their own owners.

## Contents

- [How is intake run or scheduled?](#how-is-intake-run-or-scheduled)
- [How is the data volume managed or expanded?](#how-is-the-data-volume-managed-or-expanded)
- [Why was a candidate rejected?](#why-was-a-candidate-rejected)
- [What if Tier 2 or the publisher is unavailable?](#what-if-tier-2-or-the-publisher-is-unavailable)
- [How is an incident retained or cleared?](#how-is-an-incident-retained-or-cleared)
- [How is a consumer rolled back?](#how-is-a-consumer-rolled-back)
- [What must be backed up and restored?](#what-must-be-backed-up-and-restored)
- [How is the publication gate tested?](#how-is-the-publication-gate-tested)

## How is intake run or scheduled?

1. Edit sources, trusted public-key fingerprints and limits in **Tier 1 `ansible/group_vars/intake.yml`**.
   Reinstall policy with the deployment recipe; do not edit generated `/etc/software-intake/policy.yml`.
2. Refresh [the worker observations](../../engineering/guest-handoff.md#resume-after-a-hold)
   before each configuration release. Run from **`<prefix>-tier-1/`**.

   ```bash
   bash scripts/deploy.sh intake --ansible-only
   bash scripts/deploy.sh intake --recipe maintenance
   ```

3. Inspect `latest.json` and its versioned receipt using the [deployment checks](../../deployment/stage-02-trust/step-15b-verified-intake.md#7-run-and-inspect-the-first-intake).
   To schedule accepted policy, set `software_intake_timer_enabled: true`, select
   `software_intake_schedule` and repeat the first command. There is one serialized service,
   not overlapping workers. To pause new intake, set that value to `false` and reapply.

On **`intake-1`**, inspect execution and scheduling:

```bash
sudo systemctl status intake.service intake.timer --no-pager
sudo journalctl -u intake.service -n 60 --no-pager
```

## How is the data volume managed or expanded?

Terraform owns `scsi1`; the deployment recipe uses Shared's data-volume role to manage its XFS/ext4
filesystem and UUID mount at `/srv/intake`. Only a verified new blank disk is formatted. Recognized
existing data is preserved; a missing declared volume, conflicting mount or mismatched identity fails.
Keep `software_intake_data_device`, `software_intake_data_fstype` and any `software_intake_data_uuid`
pin in **Tier 1 `ansible/group_vars/intake.yml`** aligned with the retained disk. Never clear a mount
record or UUID pin to make an unexpected replacement pass.

To expand capacity:

1. Increase `extra_disks[].size_gb` for `scsi1` in **Tier 1 `terraform/deployments/intake/terraform.tfvars`**.
   Retain its interface and storage mapping; this path grows the filesystem, not shrinks it.
2. Run from **`<prefix>-tier-1/`**:

   ```bash
   bash scripts/deploy.sh intake --terraform-only
   ```

   [Verify the guest](../../engineering/guest-handoff.md#record-the-observations) with the new
   disk size. Then run `bash scripts/deploy.sh intake --ansible-only` to grow the filesystem.

3. On **`intake-1`**, verify the retained UUID, mount restrictions and added space:

   ```bash
   findmnt --mountpoint /srv/intake -o TARGET,SOURCE,UUID,FSTYPE,OPTIONS
   df -h /srv/intake
   ```

**Expected:** the same filesystem identity and data, with increased capacity. Filesystem type changes
and partition/LVM resizing need a separate migration plan; replace lost data through recovery.

## Why was a candidate rejected?

1. Inspect the service journal and `/srv/intake/quarantine/` on **`intake-1`** using administrator access.
2. Read the incident's `intake-quarantine.json`; scanner details, when available, are in its private
   `scanner.log`. Do not copy suspected content into the served tree or execute it.
3. Fix the cause below, then rerun intake. Prior accepted content remains available.

| Cause | Action |
| --- | --- |
| Publisher/hash/metadata failure | Check the independently trusted key, expected digest, repository selection and vendor metadata; do not bypass the gate |
| Detection, encrypted/broken archive or scan limit | Retain for review; narrow the selection or qualify content support before changing policy |
| Missing/stale database or scanner error | Restore current approved definitions/engine; an engine error is not a clean result |
| Low disk space or lost mount | Recover the original data volume or grow it through the deployment inputs; inspect retained incident/history usage before retrying |
| Worker timeout/interruption | Confirm the service is stopped; private staging/publishing remnants were never served. Preserve evidence, then remove only the abandoned job directories |
| Retained receipt or payload mismatch | Keep the consumer pin unchanged. Isolate the disputed version and compare it with independent records. Preserve both the history and the private incident |
| Reporting/discovery failure | Read the actual `latest.json` and that version's receipt before retrying. Match the source, version, policy and manifest to the attempted selection |

A complete version can exist before discovery changes. If discovery still identifies the previous
version, keep that selection. If it identifies the new approved version, investigate the failed
reporting or cleanup without republishing. If discovery is unreadable or conflicts with the
receipt, leave the outcome unresolved and pause changes until the records agree.

Structured local syslog events use ident `software-intake`, facility `local6`, and sanitized
source/verdict/reason/policy fields. Commission [protected forwarding](../../deployment/stage-03-logging/procedures/sources.md)
and verify delivery to Tier 0. Nginx's local access records omit request paths and queries.
Neither a successful job nor a local journal proves independent archive delivery.
An unchanged content/policy version reuses its immutable first-acceptance receipt; subsequent
assessment times and scanner/database versions belong to the decision events.
Native logrotate retains 14 rotated Nginx logs, checking daily and at a 20 MB size threshold.
That threshold is evaluated when logrotate runs, not a hard disk quota; monitor OS capacity and
protect required records through Tier 0 forwarding before local rotation removes them.

## What if Tier 2 or the publisher is unavailable?

1. On the **affected consumer**, identify the approved immutable version in its owning inputs.
   Keep that pin. If the Tier 2 proxy or the external supplier is unavailable, pause new acquisition
   that needs it. Keep direct WAN fallback denied.
2. If **Tier 1 publication** is reachable, use the existing approved internal HTTPS route. For
   [RPM and APT consumers](../../deployment/stage-02-trust/step-15b-verified-consumers.md#2-select-native-repositories),
   check every required feed and its proxy exception. Verify metadata, package signatures and
   freshness with the consumer's native tools. For an artifact, verify the pinned digest and
   required detached signature with the independently trusted publisher key. A cached response
   or receipt alone cannot establish trust.
3. If publication is also down, use the [independent recovery set](../06-resilience/backups/recovery-set.md)
   and its retained verification tools, approved inputs and public keys. Repeat the same checks
   offline. Stop the affected update or recovery step if a required file, current trust decision
   or verification result is missing, expired or invalid. Record the gap and keep the running
   system on its current version when safe.
4. On return, confirm the approved route, retained selection and scanner readiness.
   [Run intake](#how-is-intake-run-or-scheduled) for the affected source and reconcile the
   result. Confirm the original pinned URL still serves the same bytes. A new approved version
   needs a separate [consumer cutover](../../deployment/stage-02-trust/step-15b-verified-consumers.md#1-record-the-selected-version).

## How is an incident retained or cleared?

1. On **`intake-1`**, identify the incident directory under `/srv/intake/quarantine/` and read its receipt.
2. To hold it beyond automatic expiry, create an administrator-owned `.hold` file inside that incident:

   ```bash
   read -r -p 'Incident directory name: ' INCIDENT
   sudo touch -- "/srv/intake/quarantine/$INCIDENT/.hold"
   ```

3. Archive required evidence independently before clearing a hold. Remove only that `.hold` when
   the incident can expire; ordinary incidents expire after `software_intake_quarantine_days`
   (default 14). Cleanup runs before the next intake's capacity check.

Automatic cleanup requires a recognized quarantine receipt and never deletes approved versions.
Set a smaller repository selection or expand storage when retention exhausts capacity. A hold is
an operator convention, not WORM protection against the administrator. Consult the
[protected evidence design](../../reference/capabilities/11-operations/01-protected-logging.md) for that boundary.

## How is a consumer rolled back?

1. Select the previous accepted version from its retained receipt and verify it remains valid under
   vendor signature, revocation and expiry rules.
2. Edit the **consumer's owning repository inputs**, replacing its immutable repository/artifact URL
   with that version. Keep native verification enabled; do not edit publication files or rewrite history.
3. Apply the consumer configuration, inspect its native repository refresh and verify the intended
   package/artifact selection. Package downgrades and database rollback require the product's own plan.

`latest.json` is discovery, not automatic rollout. Retaining bytes does not make expired APT metadata
or a revoked signing key acceptable. Approved history has no automatic deletion; remove a version
only after checking every consumer pin and the independent recovery copy.

## What must be backed up and restored?

1. Include the **OS and data disk** of `intake-1` in the [VM backup routine](../06-resilience/backups/virtual-machines.md).
   Retain Tier 1 policy, source keys/fingerprints, trusted TLS identity, receipts and selected publications
   in the [independent recovery set](../06-resilience/backups/recovery-set.md). Consumer recovery must also retain its
   own approved packages/tools without depending on this VM.
2. For a consistent backup, stop new intake and wait for `intake.service` to be inactive before capturing
   both disks. Protect private quarantine and the TLS key; ordinary readers receive only public content.
3. Restore to an isolated target using the [VM recovery runbook](../06-resilience/recovery/virtual-machines.md), verify
   the data-disk UUID and restore policy/trust. Select that device/filesystem and pin its UUID in
   `software_intake_data_uuid` before [releasing the worker](../../engineering/guest-handoff.md) from **`<prefix>-tier-1/`**.
   Keep the timer off, verify retained hashes and HTTPS reads,
   refresh definitions, then pass a clean and rejected test source before reconnecting consumers.

A single worker/publication VM has no service-level redundancy. Its recovery point is the last
qualified independent backup; supplier failures stop new publication. An existing native repository
service can satisfy the same interface with its own availability contract.

## How is the publication gate tested?

Use an isolated test source and test clients; never put malware test files into a production repository.
Record source/policy/receipt identities, command results and Tier 0 event IDs.

| Test | Required result |
| --- | --- |
| Clean trusted artifact and small signed RPM/APT fixtures | Same verified/scanned bytes served through a versioned URL; native consumer verification succeeds |
| Wrong trusted hash, bad/untrusted signature, tampered metadata/package | No new selection; private incident and sanitized rejection event |
| Harmless EICAR test, encrypted/oversized/unsupported input | No publication; explicit detection/limit/unsupported verdict |
| Definitions missing/expired, scanner crash or interrupted acquisition | Failure, no clean verdict and no partial public version |
| Lose mount, fill reserve or fail publication | Previous selected URL/bytes unchanged; clear failure |
| Reassess retained bytes with a mismatched source or quarantined receipt | Publication refuses reselection even when the file and policy hashes match. History and discovery stay unchanged |
| Lose Tier 2 and origin access, then Tier 1 publication, on a disposable reader | The pinned release verifies over the approved internal route, then from independent supply. A damaged copy fails verification. Restoring acquisition leaves the consumer pin unchanged |
| Fetch/scanner/web account tries to modify approved content | Denied; private/quarantine content cannot be read over HTTPS |
| Denied reader, PUT/DELETE, HTTP or direct WAN bypass | Denied by the appropriate HTTPS/network control |
| Reboot with the real systemd sandbox and EL SELinux enforcing | HTTPS and scheduled clean/rejected jobs work without weakening isolation |
| Restore both disks to a clean target without search/SSO services | Valid retained versions, current definitions and independent evidence forwarding |

Repository tests exercise local components; they do not commission Proxmox, firewall, vendor
repositories, SELinux or the site's backup target. Keep those live results in the project's
administration records before relying on the path for Tier 0 updates.
