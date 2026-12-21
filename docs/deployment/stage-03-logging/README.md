# Stage 3: Protected logging

Deploy an authenticated network receiver, collect selected Linux logs and protect retained records.
Complete the actions below; the normal path requires no guest SSH session or manual certificate handoff.

[![Enrolled producers, issuer records and the log-1 collection and custody paths](../../../architecture/generated/trust-and-evidence/ProtectedLoggingSolution.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingSolution.svg)

**Design view:** *Enrolled producers reach syslog-ng through the single-target logs name.
The shared platform hosts log-1, which retains originals on a separate disk. The issuer
keeps its early evidence while the journal and application audit streams are qualified separately.*
In SkyView, open [ProtectedLoggingProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml)
and select **Protected logging | Collection and custody**.

<a id="figure-1-nas-retention-and-independent-recovery"></a>

![Protected logging retention and independent recovery](../../reference/diagrams/protected-logging.svg)

**IaC / Integration:** *Figure 1: Selected producers send authenticated records to the receiver.
NAS checkpoints and independent backups are the retention choice in Step 7; they are separate from local intake.*
[Figure source](../../reference/diagrams/protected-logging-render.md).

Use the [retained logging reference path](../../../architecture/generated/trust-and-evidence/ProtectedLoggingReferencePath.svg)
to trace authenticated producers to `log-1`. The
[independent restore procedure](../../operations/06-resilience/protected-logging.md#nas-backup-restoration)
identifies the separately held credentials and reader kit. The
[Control audit receipt design](../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)
explains the distinct acceptance boundary.


The [model view of evidence, telemetry and recovery](../../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg)
locates protected originals, approved query copies and recovery. The [independent audit receipt design](../../../architecture/generated/trust-and-evidence/HomelabProtectedEvidenceReceipt.svg)
defines the additional acknowledgment boundary for audit-required Control writes. Stage 3 here uses asynchronous
NAS checkpoints with an exposed tail and supplies no independent durable operation receipt.
For operations requiring a receipt, review the [separate Tier 0 authority](../../engineering/audit-receipts.md#select-the-authority)
before admitting the writer. This stage leaves that authority unprovisioned.

**Working repository:** `<prefix>-tier-0` on the bootstrap/controller.
**Before starting:** completed [foundation](../foundation/README.md), accepted
[Stage 2 trust](../stage-02-trust/README.md), independently authenticated inventory SSH and approved
EL10 syslog-ng 4.11+ packages. [1] Keep persistent local host logs during PKI bootstrap;
network logging starts after certificate issuance. Kubernetes and Vault are not prerequisites.
An accepted existing issuer can replace Stage 2 through the [authority choices](procedures/producer-trust.md).

**Automation:** the syslog run owns storage, request derivation, enrollment/resume, receiver and producer
installation and retained-event checks. CA approval, external DNS and selected NAS/backup custody remain
explicit interfaces; [coverage and live acceptance](../../reference/implementation-support.md#stage-coverage).

[Design](../../reference/capabilities/11-operations/01-protected-logging.md) |
[Operations](../../operations/06-resilience/protected-logging.md).


> [!TIP]
> **Recovery and maintenance:**
> [Reapply receiver configuration](../../operations/06-resilience/protected-logging.md#how-is-receiver-configuration-reapplied)
> or [restore a failed logging VM](../../operations/06-resilience/recovery/virtual-machines.md). Retain the original
> archive and key identities when recovering data.

<a id="installation-order"></a>

## Follow the deployment

1. [Initialize inputs](#step-1-initialize-inputs).
2. [Configure the VM, storage and DNS](#step-2-configure-the-vm-storage-and-dns).
3. [Select producers in one file](#step-3-select-producers).
4. [Deploy and approve certificates](#step-4-deploy-and-approve-certificates).
5. [Verify collection](#step-5-verify-collection).
6. [Select receiver topology](#step-6-select-receiver-topology).
7. [Protect retained records](#step-7-protect-retained-records).
8. [Record recovery and completion](#step-8-record-recovery-and-completion).
9. [Secure the logging deployment](#step-9-secure-the-logging-deployment).


<a id="1-provision-the-bootstrap-receiver"></a>
<a id="step-1-provision-the-log-host"></a>
<a id="step-1-initialize-local-inputs"></a>

## Step 1: Initialize inputs

Run in **`<prefix>-tier-0/`**:

```bash
bash scripts/init-local-files.sh --setup syslog
```

Creates missing local syslog VM inputs and `ansible/group_vars/logging_producers.yml`.
Existing configuration and state are preserved. No `host_vars` file is required.


<a id="step-2-configure-the-vm-disk-and-package-access"></a>

## Step 2: Configure the VM, storage and DNS

<a id="figure-2-log-host-and-local-storage"></a>


<a id="reference-step-2-configure-the-vm-storage-and-dns"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  subgraph T0["Tier 0"]
    direction LR
    subgraph Infrastructure["Network Devices"]
      Devices["Gateway / switches<br/>Retain local logs"]
    end
    subgraph PVE["Proxmox Host"]
      direction TB
      Host["Hypervisor logs<br/>Retain locally"]
      Template["Approved<br/>Linux template"]
      VM["log-1<br/>New VM / OS disk"]
      Data[("scsi1 / local data disk<br/>Guarded filesystem<br/>UUID mount")]
      Template -->|Clone| VM
      VM -->|Attached disk| Data
    end
    Infrastructure ~~~ PVE
  end
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  class PVE boundary
  class Template,Data data
  class VM control
  class Devices,Host actor
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Infrastructure group
```

**IaC:** *Figure 2: Terraform attaches the data disk; Ansible validates, formats only an accepted blank disk
and persists its UUID mount. The OS disk remains separate.* [VM deployment](../../../tier-0/terraform/deployments/syslog/main.tf).

Edit these files in **Tier 0**, preserving existing entries:

| File | Edit |
| --- | --- |
| `.env.local` | Proxmox endpoint/token and approved SSH public keys |
| `terraform/common.tfvars` | `network_zones.management` → `admin` VNet, no guest tag, approved subnet and gateway |
| `terraform/deployments/syslog/terraform.tfvars` | Receiver VMID, placement, size and `scsi1` data-disk capacity |
| `ansible/inventory/hosts.yml` | Keep `log-1: {}` under `foundation_logging.hosts`; preserve inherited connection settings |
| `ansible/group_vars/all.yml` | Login, standalone `platform_internal_domain` and accepted package proxy/mirror |
| `ansible/group_vars/syslog.yml` | Receiver `platform_host_ips`, stable data device and approved package sources |

Reserve `log-1` on `admin` (example `10.10.14.30`). For package access through the
cache or verified mirror, add its approved source address (`10.10.14.30/32`) to
`cache_squid_allowed_cidrs` or `software_intake_allowed_cidrs` on the selected service.
The default admin source is `boot-1` only. Verify access before installing packages.

In **Shared**, confirm `config/platform.tfvars` selects the destination node/VM-image storage and
`templates/proxmox-catalog.tfvars` selects the approved Linux template.
For Rocky behind the restricted cache, uncomment the supplied fixed `repository_proxy_dnf_sources`
in **`syslog.yml`**; baseline applies them before installing packages.

In the site's DNS configuration, create:

| Record | Example | Target |
| --- | --- | --- |
| Machine A/AAAA | `log-1.internal.example.com` | Receiver IP from `platform_host_ips` |
| Service CNAME | `logs.internal.example.com` | `log-1.internal.example.com` |

`logs` is the stable service identity; machine names can change independently. Use the configured
internal suffix. Creating a service DNS record does not join a host to a directory.

Leave `syslog_ng_data_uuid` empty for a new blank disk. The mount becomes persistent automatically.
For an optional identity guard, save the printed UUID under `logging_workflow_receiver_options`
for that receiver; [storage adoption](procedures/receiver.md#2-prepare-the-persistent-mount) covers restored disks.

Select an EL10 receiver template here even when Shared also holds the Debian issuer template.
For a new approved RPM source, use the supplied `baseline_rpm_repositories` fields in `syslog.yml`
with its real base URL, key URL and independently verified fingerprint. Baseline installs that repository
before receiver packages. Admit its actual source/redirect hosts in Stage 1's cache policy before this run;
a stock EPEL source alone does not establish the required syslog-ng version.


<a id="2-integrate-protected-intake-and-storage"></a>
<a id="step-2-enable-protected-collection"></a>
<a id="step-2b-connect-the-first-producers"></a>
<a id="step-5-configure-the-first-producer"></a>
<a id="step-13-connect-the-existing-hosts-and-devices"></a>

[![log-1 with its guest OS, syslog-ng, management connection and separate originals disk](../../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingReceiverRealization.svg)

**Design view:** *Figure: The reference uses log-1 for authenticated intake. The VM uses the `admin` VNet for VM administration. Its OS disk and guarded originals disk have distinct roles and use selected local Proxmox storage. Verify the actual host, datastore, mount and independent access.*
In SkyView, open [IndependentOperationsProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
and select **Protected logging | Receiver guest realization**.

## Step 3: Select producers

[![Two separately enrolled streams from ca-1 to the protected originals on log-1](../../../architecture/generated/trust-and-evidence/ProtectedLoggingProducer.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingProducer.svg)

**Design view:** *Dashed arrows point to what each part needs. On ca-1 the guest
owns the journal and forwarder. OpenXPKI owns the audit file. The two senders
use separate certificates and queue state. On log-1 the
receiver checks each source before writing its original to the dedicated disk.*
In SkyView, open [ProtectedLoggingProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/ProtectedLoggingProductArchitecture.sysml)
and select **Protected logging | Issuer journal and audit streams**.

Edit **Tier 0 `ansible/group_vars/logging_producers.yml`**. The starter selects only
`log-1` for its own journal, `log-1-os`. To add the issuer shown above, first
[identify its installed audit appender](procedures/sources.md#1-prepare-tier-owned-streams).
Fill the empty list below with that absolute path before running Step 4.

```yaml
log_forwarder_peer: "logs.{{ platform_internal_domain | default(platform_domain) }}"
log_forwarder_target: "{{ log_forwarder_peer }}"
logging_producer_hosts:
  log-1: {setup: syslog}
  ca-1:
    setup: foundation
    streams:
      - {name: ca-1-os, kind: security, input: journal}
      - name: ca-1-audit
        kind: security
        input: files
        files: []  # Required here. Copy the path from the installed OpenXPKI log.conf.
```

Each key must already exist in `ansible/inventory/hosts.yml`. `setup` reuses the existing
`platform_host_ips` map in that setup's group-vars file; `{}` keeps the inventory connection.
Remove hosts that are not ready. No duplicate IP, login or per-host YAML file is needed.
An explicit `streams` list **replaces** the default. Keep both entries for the issuer.
For another journal-only host, a single entry such as `pve01: {}` selects `pve01-os`.
Use the [source guide](procedures/sources.md) before changing an enrolled identity.

**External heartbeat monitoring is optional.** A separate monitoring service supplies a unique HTTPS
check-in URL for each host and alerts when check-ins stop. Add its `watchdog_url` only when that
service exists. With no URL, local service/queue/certificate checks still run; there is no independent
missed-heartbeat alert. Multiple hosts must not share one URL because one host could conceal another's failure.


<a id="step-2a-install-the-receiver"></a>
<a id="step-3-provision-the-vm-and-attached-disk"></a>
<a id="step-4-prepare-and-verify-storage"></a>
<a id="step-6-prepare-the-receiver-key-and-request"></a>
<a id="step-7-prepare-the-first-producer-request"></a>
<a id="step-8-review-the-public-requests"></a>
<a id="step-9-sign-the-approved-identities"></a>
<a id="9a-first-installation-initialize-and-sign"></a>
<a id="9b-existing-authority-sign-without-initialization"></a>
<a id="step-10-register-the-source-and-tls-inputs"></a>
<a id="step-11-install-the-receiver"></a>

## Step 4: Deploy and approve certificates

<a id="figure-3-authenticated-source-collection"></a>


<a id="reference-step-4-deploy-and-approve-certificates"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":20,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Sources["Other approved producers<br/>Tier 1 / Tier 2 as added"]
  subgraph T0["Tier 0"]
    direction TB
    %% Keep the heading above a content-sized placement group, independent of external links.
    subgraph Layout[" "]
      direction LR
      subgraph Infrastructure["Network Access"]
        Devices["Gateway / switches<br/>Device-native export"]
      end
      subgraph Network["Management Network / management"]
        Host["Existing Proxmox hosts<br/>OS / audit logs"]
        subgraph Guest["log-1 / receiver VM"]
          VM["logs / TLS 6514<br/>syslog-ng"]
          Records[("Local data disk<br/>JSONL / delivery queues")]
          VM --> Records
        end
        Host -->|TLS| VM
      end
      Devices -->|Approved export| VM
      Infrastructure ~~~ Network
    end
  end
  Admin["Authorized security reader"]
  Sources ~~~ Devices
  Sources ~~~ Host
  Admin ~~~ Devices
  Admin ~~~ Host
  Admin -->|Read / audit| Records
  Sources -->|Approved TLS intake| VM
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef controlHeading fill:#e2f3ed,stroke:#e2f3ed,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class Guest boundary
  classDef zoneControl fill:#c9e0d5,stroke:#397366,color:#173f36
  class Sources,Devices,Host,Admin actor
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  class VM traffic
  style Layout fill:none,stroke:none
  class Records data
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef tier0Heading fill:#c8c8c8,stroke:#c8c8c8,color:#262626
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Infrastructure group
  class Network network
```

**IaC:** *Figure 3: Certificate identity and observed source address bind each stream to a receiver-owned namespace.
The run prepares keys, submits requests, installs approved TLS material and tests ingestion.* [Enrollment tasks](../../../tier-0/ansible/roles/logging_pki/tasks/main.yml).

[![Authenticated logging producer and reader scope](../../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLogProducerScope.svg)

**Design view:** Enrolled Proxmox and network-device producers submit through approved certificate
and source-address scopes. The existing `log-1` receiver routes the records into
retained originals that only authorized readers may access.
In SkyView, open [ProtectedLogProducerRealization.sysml](../../../architecture/model/security-and-privacy/trust-and-evidence/ProtectedLogProducerRealization.sysml)
and select **Protected logging | Authenticated producers and readers**.

<a id="figure-4-logging-enrollment"></a>


<a id="reference-step-4-deploy-and-approve-certificates-2"></a>

```mermaid
sequenceDiagram
  participant Run as Deployment controller
  participant Host as Selected producer
  participant PKI as Infrastructure issuer
  actor RA as Separate RA Operator
  Run->>Host: Prepare retained host key and client CSR
  Host-->>Run: Public CSR only
  Note over Run: Retain receiver key<br/>Derive names, SANs and request manifest
  Run->>PKI: Submit exact public requests
  PKI-->>Run: Workflow IDs or issued certificates
  PKI-->>RA: Await independent approval
  RA->>PKI: Review and approve permitted identities
  Run->>PKI: Resume the same workflows
  PKI-->>Run: Verified public leaves, chain and CRL
  Run->>Host: Install public identity, retain host private key
  Run->>Run: Install receiver and verify retained test event
```

**IaC / Approval:** *Figure 4: The deployment owns preparation, request submission and installation.
The separate RA Operator owns certificate approval; retries resume the printed requests.*
[Enrollment implementation](../../../tier-0/ansible/roles/logging_pki/tasks/main.yml).

[![Logging enrollment through independent RA approval](../../../architecture/generated/trust/LoggingCertificateEnrollment.svg)](../../../architecture/generated/trust/LoggingCertificateEnrollment.svg)

**Design view:** The producer keeps its private key. The controller submits the public CSR to the
existing OpenXPKI issuer. A separate RA Operator reviews the exact request. Retrying resumes
the same retained workflow. The controller installs public material only after all selected
leaves are verified. This is the infrastructure-issuer example.
In SkyView, open [HomelabCertificateEnrollment.sysml](../../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml)
and select **Trust | Logging certificate enrollment**.

Run in **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh syslog
```

Terraform displays the plan and asks for `yes`. Ansible configures package access, attached storage,
host-local producer keys, receiver keys and public requests. It reuses the active issuer's
**`issuer.yml`** settings and **`foundation.yml`** address; no copied fingerprints or directory prompts.

If enrollment reports **pending approval**, open the configured OpenXPKI portal
(`openxpki_portal_fqdn` in **`issuer.yml`**) as a **separate RA Operator**. Find the printed workflow IDs,
review the requested CN/profile/SAN and approve them. Then rerun the same command; it resumes those
requests and retains the keys. This is the CA approval decision, not a second setup procedure.

After issuance, the same run installs the receiver, producer forwarding, bounded queues and health timers.
For a pipeline, add `--auto-approve` to approve Terraform non-interactively; CA policy still applies.
`--plan-only` is an optional Terraform preview.

Private controller state is under **`~/.local/share/<actual-tier-0-repository-name>/logging/prod/`**.
The run creates receiver key directories and prints the public request manifest/output location.
Producer private keys stay on their hosts; no directories need to be created manually.
[Other authority modes and secret custody](procedures/producer-trust.md) are explicit alternatives.


<a id="step-12-install-forwarding-and-verify-the-first-event"></a>

## Step 5: Verify collection

The deployment already runs acceptance. To repeat it after a change, run in **`<prefix>-tier-0/`**:

```bash
bash scripts/deploy.sh syslog --ansible-only --playbook deployment/logging-verify.yml
```

**Expected:** each selected journal source produces a unique event retained with its certificate CN,
source address and server-owned stream name. File streams receive a TLS ingestion check; use a real
application event to qualify their file capture. No directory or file questions are asked.
External heartbeat coverage is reported separately. A port-open check alone is not acceptance.

### Check one producer

For the infrastructure issuer path, follow one [selected source](procedures/sources.md)
through the [enrollment and handoff](../../../architecture/model/platform-services/trust/HomelabCertificateEnrollment.sysml).
Repeat the check for each selected stream. For `ca-1-os`, trace a journal event.
For `ca-1-audit`, match an authorized OpenXPKI event in the actual appender file to
its receiver original. An OS audit event or a successful TLS probe leaves file capture open.

1. Reconcile the [early local records](../stage-02-trust/README.md#first-issuer-evidence)
   with the first retained event. Record where earlier records remain accessible and
   any coverage gap. Forwarding a new event does not establish historical coverage.
2. Match the retained generation, public request digest and workflow to the independent
   approval. A retry resumes that workflow. A [renewal](procedures/producer-trust.md)
   uses a new generation and workflow under the approved scope. Keep the existing
   identity on a refusal, incomplete return or failed check.
3. Compare the issued client certificate with the installed leaf and the certificate
   the receiver actually saw. Check the server identity, approved source address and
   receiver-assigned stream. Find the exact event in the protected original on `log-1`.
4. Record the [handoff finding](../../../architecture/model/security-and-privacy/trust-and-evidence/HomelabTrustAndEvidenceVerification.sysml)
   under `HL-VC-TRUST-LOGGING`. Separately ask the operator and owner to explain
   what can be recovered, what must wait and how to resume under `HL-VAL-TRUST-LOGGING`.

Retain the workflow and marker manifest for the [offline comparison](../../engineering/operations-evidence.md#logging).
Complete the restore comparison when the protected copy is available.

For `HL-VC-PL-PRODUCER`, keep a result per stream. Use the
[interruption and recovery check](../../engineering/operations-evidence.md#producer-interruption-and-recovery)
with evidence from a separately authorized exercise. Keep the two-stream verdict open
if either stream is missing, duplicated or still has an unexplained gap.

For `HL-VC-PL-HANDOFF`, compare each retained source range from first issuer use
through the first matching protected event. Identify the event from the receiver's
original and check clock agreement, source positions and gaps. The
[issuer handoff check](../../engineering/operations-evidence.md#issuer-handoff)
keeps that evidence separate from a later test marker. If either range is missing,
unreadable or incomplete, preserve the sources and record the uncovered interval.
The [custody case](../../../architecture/model/cloud-service-management/operations/ProtectedLoggingVerificationCases.sysml)
requires a verified copy, an accepted protection boundary and separate release approval.

**Keep pending outcomes separate.** A request awaiting approval has no authorized
issuance yet. A committed issuance awaiting a required receipt must be reconciled
under its original operation and event identities without signing again. Neither
this ingestion check nor the asynchronous checkpoint in Step 7 supplies that receipt.


<a id="step-14-select-the-receiver-topology"></a>

## Step 6: Select receiver topology

| Choice | Action | Continue |
| --- | --- | --- |
| **6a: one receiver** | Keep the commissioned receiver; record its host failure window | Step 7 |
| **6b: another receiver** | [Add independent intake](step-6b-redundant-intake.md) and qualify routing | Step 7 |

A second receiver installs neither a shared VIP nor sender failover or replicated archive commitment.
Keep `logs` pointing to the commissioned receiver until the routing integration is accepted.


<a id="step-15-protect-retained-records"></a>

## Step 7: Protect retained records

[![Originals on log-1, completed checkpoints on the NAS and an independent restic recovery copy](../../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg)](../../../architecture/generated/trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg)

**Design view:** *Log-1 retains the original records. Completed checkpoints travel asynchronously to the
qualified NAS. The independent recovery host pulls verified checkpoints read-only and writes its
encrypted restic copy. The separate Control receipt governs audit-required write success.*
In SkyView, open [IndependentOperationsProductArchitecture.sysml](../../../architecture/model/cloud-service-management/operations/IndependentOperationsProductArchitecture.sysml)
and select **Protected logging | Original custody and checkpoint recovery**.

Select the custody boundary in [Figure 1](#figure-1-nas-retention-and-independent-recovery).

| Choice | Action | Continue |
| --- | --- | --- |
| **7a: NAS, main** | [NAS checkpoints and independent encrypted backups](step-7a-nas-archive.md) | Step 8 |
| **7b: locked retention** | [Qualified retention-lock integration](step-7b-retention-lock.md) | Step 8 |

`deploy.sh syslog` installs local intake. Complete the selected retention recipe separately.
Include the attached data disk in the [backup policy](../../operations/06-resilience/backups/virtual-machines.md#backup-policy).
Retain bounded-queue, uncheckpointed-tail and duplicate/loss limits in the recovery record.


<a id="3-accept-the-security-logging-contract"></a>
<a id="step-3-protect-and-verify-retained-evidence"></a>
<a id="step-16-verify-recovery-and-record-completion"></a>

## Step 8: Record recovery and completion

Run the [fault/restore drill](../../operations/06-resilience/logging-drill.md).
Back up receiver data, keys and public request/issuance receipts under the protected controller workspace.
For an independent logging CA, retain its encrypted credentials and the **separate unlock file**;
[the authority guide](procedures/producer-trust.md#secret-custody-and-vault-migration) lists both locations.
Keep early local logs until their forwarding and retained copies are verified.

Update the architecture repository's [deployment checklist](../readiness.md)
and record source coverage, retention/access policy, monitoring gaps and measured recovery limits.
Complete Step 9 before continuing to Stage 4.

## Step 9: Secure the logging deployment

Complete the [common hardening checkpoint](../../operations/01-hosting/guest-hardening.md) for
receivers and selected archive/investigation hosts. Verify peer-name enforcement, producer-scoped
access, retention protections and independent certificate/queue/data recovery. Keep pinned data-volume
UUIDs and receipt custody in the operating record. Apply selected boot protection through its qualified
OS/image procedure, then repeat the logging drill after any reboot or storage change.
Record acceptance and continue to [Stage 4: Kubernetes](../stage-04-kubernetes/README.md).

## Maintain and extend

- [Receiver storage and direct certificate inputs](procedures/receiver.md).
- [Authority choices, enrollment and secret recovery](procedures/producer-trust.md).
- [Producer catalogs, file streams and other owning tiers](procedures/sources.md).
- [Operating and investigating retained logs](../../operations/06-resilience/protected-logging.md).


## References

1. [syslog-ng first-read TLS peer metadata fix](https://github.com/syslog-ng/syslog-ng/pull/5603),
   checked 2026-11-13. Qualify the selected signed EL package source against the receiver contract.
2. [RFC 2181 §10.1: a CNAME alias has one canonical target](https://www.rfc-editor.org/rfc/rfc2181.html#section-10.1),
   checked 2026-11-15.
