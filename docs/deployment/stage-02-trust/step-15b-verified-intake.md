# Step 15b: Verified software intake

**Branch from:** [Step 15](README.md#step-15-select-additional-integrations), after issuer acceptance.
**Change:** extend Stage 1 software intake with a Tier 1 verification and publication worker.
**Return:** [Stage 2 completion](README.md#capability-available) after the selected sources and consumers pass.

Add `intake-1` to acquire RPM/APT repositories and selected artifacts, verify and scan a private
copy, then publish an identified version over read-only HTTPS. Retain the existing cache and its state;
extend its approved client/source policy in Step 2 when using that supply route.
This extension works with either Stage 1 supply route; it does not deploy Kubernetes or Harbor.

<a id="figure-1-verified-publication-and-consumers"></a>

<a id="original-m063"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":18,"rankSpacing":24,"padding":12,"subGraphTitleMargin":{"top":8,"bottom":20}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph Layout[" "]
    direction LR
    UP["Approved external<br/>publishers / definitions"]
    subgraph T2["Tier 2"]
      subgraph CacheNetwork["Edge Network / external_edge"]
        PROXY{{"cache-1 / cache-2<br/>Approved proxy route"}}
      end
    end
    UP ~~~ T2
  end
  subgraph T1["Tier 1"]
    subgraph Network["Delivery Edge Network / delivery_edge"]
      subgraph VM["intake-1 / publication VM"]
        direction LR
        WEB{{"Nginx<br/>GET / HEAD publication"}}
        JOBS["intake.service<br/>Fetch / verify / ClamAV / publish"]
        DATA[("scsi1 / /srv/intake<br/>Private work / quarantine<br/>Accepted versions")]
        WEB -->|Read public files| DATA
        JOBS -->|Gated publication| DATA
      end
    end
  end
  subgraph T0["Tier 0"]
    C["Selected repositories / artifacts<br/>Independent verification / recovery"]
  end
  Layout ~~~ T1 ~~~ T0
  style Layout fill:none,stroke:none
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  class T0 tier0
  class T1 tier1
  class T2 tier2
  class CacheNetwork,Network network
  class VM runtime
  class WEB,PROXY traffic
  class JOBS services
  class C control
  class DATA data
  class UP actor
```

**Design view:** *Figure: The Tier 1 publication VM acquires approved upstream content through the selected Tier 2 cache route. Separate consumers verify and use the accepted public output.*
[Native publication design](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml).

[![Tier 1 intake-1 with scheduled verified publication, private storage, Nginx and the selected reader](../../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg)](../../../architecture/generated/software-intake/VerifiedSoftwarePublication.svg)

**IaC:** **Figure 1: Verified publication and consumers.** Tier 1 [installer](../../../tier-1/ansible/playbooks/deployment/intake.yml),
[runtime](../../../tier-1/ansible/roles/software_intake/files/runtime/intake.yml) and
[policy inputs](../../../tier-1/ansible/group_vars/intake.yml.example).
The [intake VM](../../../tier-1/terraform/deployments/intake/terraform.tfvars.example)
uses `delivery_edge`; the existing [cache VMs](../../../tier-2/terraform/deployments/cache/terraform.tfvars.example)
use `external_edge`. These remain distinct networks across their tier boundaries.
The [connected realization](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
shows the optional Stage 1 Cache VIP route, `intake.service`, the scheduled option,
Nginx's public read scope and the Tier 0 reader's separate verification responsibility.
The job aggregates `intake-fetch`, `intake-scan` and root publication. OS storage holds policy,
TLS and ClamAV definitions, with optional native FreshClam updating them. The sequence below
shows ordering for acquisition through the proxy and for consumer retrieval.
Proxmox, selected supply, trust and firewall policy are commissioned prerequisites. Retain local logs
through commissioning; protected forwarding follows in Stage 3.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Stage 2 | Verified software publication**.

<a id="figure-verified-intake-requests"></a>


<a id="reference-step-15b-verified-software-intake"></a>

```mermaid
sequenceDiagram
  participant Client as Approved consumer
  participant Web as Nginx
  participant Worker as intake.service
  participant Proxy as Existing proxy
  participant Source as External publisher
  Worker->>Proxy: HTTPS acquisition request
  Proxy->>Source: Allowed HTTPS request
  Source-->>Proxy: Source bytes
  Proxy-->>Worker: Source bytes
  Worker->>Worker: Verify / scan and quarantine failures
  Worker->>Worker: Write accepted immutable version to public files
  Client->>Web: GET selected version / verified TLS
  Web-->>Client: Accepted content and receipt
```

**Workflow:** *Figure: The worker acquires through the existing proxy and publishes only accepted versions.
Consumers request the selected version from Nginx; this sequence creates no additional service.*
The same [runtime](../../../tier-1/ansible/roles/software_intake/files/runtime/intake.yml)
and [Nginx configuration](../../../tier-1/ansible/roles/software_intake/templates/nginx.conf.j2)
own these operations. Publication writes public files on `scsi1`; it is not an HTTP upload to Nginx.

In **Step 3**, Terraform provisions `intake-1` and both disks. After the guest passes verification,
Ansible manages the filesystem and UUID mount and installs the service.
Step 1 initializes configuration files only.

**Working repository:** `<prefix>-tier-1` owns the worker and state; Shared supplies platform references.

**Existing collection:** first [refresh the collection](../../development/generated-repositories.md#refresh-and-local-ownership)
if the selected kit update has not been adopted. Retain the original prefix, parent directory and state.
Refresh preserves the local setup registry and inventory; register this option in Step 1 below.

**Before starting:** complete [Stage 1 intake](../stage-01-software-intake/README.md)
and [issuer acceptance](README.md#step-14-accept-issuance-and-recovery).
Reserve an address on `delivery_edge` and issue its HTTPS certificate before installation.
Retain persistent local journal, intake-decision and Nginx audit records, plus independent recovery custody.
[Stage 3](../stage-03-logging/README.md) adds protected forwarding after this trust stage.
No Kubernetes, Vault, Harbor or GitLab service is required.

**Host:** a clone-tested EL10 or Debian-family systemd image. Its approved repositories must supply
the [native packages](../../../tier-1/ansible/roles/software_intake/defaults/main.yml), including
EL10 EPEL packages, and ClamAV with `--fail-if-cvd-older-than`. The installer checks the engine;
it never enables an external package repository or downloads worker collections from Galaxy.
The worker also requires curl ≥8.4, DNF 4 and the native RPM/APT verification libraries;
an older distribution's default packages may not satisfy these gates.

> [!TIP]
> **Recovery and maintenance:**
> [Operate or recover verified publication](../../operations/02-software-intake/verified-publication.md) and
> [preserve original service data](../../operations/06-resilience/README.md).

## Contents

- [1. Initialize inputs](#1-initialize-inputs)
- [2. Select sources and trust](#2-select-sources-and-trust)
- [3. Deploy the VM and service](#3-deploy-the-vm-and-service)
- [4. Supply current scanner definitions](#4-supply-current-scanner-definitions)
- [5. Run and inspect the first intake](#5-run-and-inspect-the-first-intake)
- [6. Connect consumers and schedule intake](#6-connect-consumers-and-schedule-intake)

## 1. Initialize inputs

For an existing collection, register the setup before initialization. In **`<prefix>-tier-1/`**:

1. Add `intake` to `.deployment-setups` if absent; retain every existing entry.
2. Under `all.children` in `ansible/inventory/hosts.yml`, add this group if absent:

   ```yaml
   software_intake:
     hosts:
       intake-1: {}
   ```

3. Under the existing `all.children.guests.children`, add this membership if absent:

   ```yaml
   software_intake: null
   ```

Keep other hosts/groups and check existing names, VMIDs and address reservations.
This registers inventory and the recipe; it imports or creates no VM. Fresh generated collections
already contain these entries. Both paths continue with initialization below.

Run on the bootstrap host from **`<prefix>-tier-1/`**:

```bash
bash scripts/init-local-files.sh --setup intake
```

Edit in **`<prefix>-shared/`**:

| File | Set |
| --- | --- |
| `config/platform.tfvars` | Existing destination node and VM-image storage classes |
| `templates/proxmox-catalog.tfvars` | Approved Linux template and its inherited BIOS/machine/SCSI/EFI settings |

Edit in **`<prefix>-tier-1/`**:

| File | Set |
| --- | --- |
| `.env.local` | Actual Proxmox endpoint/token and local SSH public-key paths |
| `terraform/common.tfvars` | `delivery_edge` → `build` VNet, no guest tag, approved subnet and gateway |
| `terraform/deployments/intake/terraform.tfvars` | Free VMID, placement, memory and data-disk capacity |
| `ansible/group_vars/all.yml` | Domain and the clone's SSH user |
| `ansible/group_vars/intake.yml` | Reserved `intake-1` IP, HTTPS identity/files, reader CIDRs, proxy and selected sources |

The starter uses VMID `1321`, IP `10.30.31.40`, a 40 GiB OS disk and 200 GiB `scsi1` data disk.
Size for **two working copies**, retained versions, quarantine and the free-space reserve;
200 GiB is a starter, not capacity for every distribution. See [input precedence](../../reference/platform-inputs.md).
Measure a small architecture/component selection first; large trees also need a suitable
`software_intake_timeout_seconds` rather than an assumption that a complete distro fits the default window.

In **Tier 1 `ansible/group_vars/intake.yml`**, keep these defaults for the new `scsi1` disk:

```yaml
software_intake_data_device: /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1
software_intake_data_fstype: xfs
software_intake_data_dir: /srv/intake
software_intake_data_uuid: ""
```

Use `ext4` instead of `xfs` if selected for that volume. Leave the UUID empty for a new blank disk;
pin the existing UUID when adopting or restoring data. Existing data must match the selected
device, filesystem and recorded mount identity; an unrecognized volume is not reformatted.

## 2. Select sources and trust

Edit `software_intake_sources` in **Tier 1 `ansible/group_vars/intake.yml`**. Start with one small
source. Public keys live outside Git; obtain their full fingerprints through a trusted vendor channel.
Never copy an unverified key or hash from the same untrusted download as its only trust check.

| Kind | Required source fields | Published layout / verification |
| --- | --- | --- |
| `rpm` | `name`, HTTPS `url`, `releasever`, `architectures`, `key_file`, `key_fingerprint` | Native repository root; metadata-bound hashes and package signatures; signed metadata when `repo_gpgcheck: true` |
| `apt` | `name`, HTTPS `url`, `distribution`, `components`, `architectures`, `key_file`, `key_fingerprint` | Native `dists/` and `pool/`; signed Release/InRelease, freshness and referenced hashes |
| `artifact` | `name`, HTTPS `url`, `filename`, trusted `sha256` | Selected file; optional `signature_url` plus pinned `key_file` / `key_fingerprint` |

The [editable example](../../../tier-1/ansible/group_vars/intake.yml.example) shows all three shapes.
Use a fixed RPM repository URL; enable `repo_gpgcheck` only where the vendor signs `repomd.xml`.
RPM package signatures remain required either way. For APT, use `expected_codename` if a suite
such as `bookworm-updates` declares a different signed Codename. Vendor metadata is preserved,
not rewritten or re-signed. Missing packages, invalid signatures or stale metadata stop publication.

**Coverage:** ClamAV checks supported files/archives and holds detections, encrypted/broken content,
scan-limit failures and engine errors. Opaque VM disk images (`raw`, `qcow2`, ISO and similar) are
held; this path does not inspect their guest filesystems. OCI signatures, Trivy vulnerability gates
and automatic patch installation are separate integrations. See the [design](../../reference/capabilities/07-software-intake/01-verification.md).

For the supplied proxy pair, edit **Tier 2 `ansible/group_vars/cache.yml`**: add the worker's actual
IP as a narrow entry in `cache_squid_allowed_cidrs` (starter `10.30.31.40/32`) and include selected
vendor/redirect and definition hosts in `cache_squid_allowed_domains`. Preserve existing clients/sources.
Apply that policy from **`<prefix>-tier-2/`** before the new worker needs packages:

```bash
bash scripts/deploy.sh cache --recipe maintenance
```

For an existing supply service, make the equivalent client/source-policy change there.

Select the definition supply in **Tier 1 `ansible/group_vars/intake.yml`** before deploying:

- **Connected updates (4a):** set `software_intake_freshclam_enabled: true` and configure the
  approved `software_intake_environment.http_proxy` / `https_proxy` route.
- **Disconnected supply (4b):** keep the updater disabled and prepare verified official database
  files for transfer in Step 4.

Allow only approved clients to `intake-1:443`, bootstrap management to SSH and the worker to its
approved proxy, DNS/time and protected logging. Deny direct Internet bypass independently.
Nginx also restricts readers to `software_intake_allowed_cidrs`; this is a shared reader scope,
not per-repository user authentication. The starter authorizes just `boot-1`
(`10.10.14.20/32`) from `admin`. Add each approved reader on this VNet separately.

<a id="3-provision-the-vm"></a>
<a id="4-prepare-the-data-filesystem"></a>
<a id="5-install-the-service"></a>

## 3. Deploy the VM and service

<a id="figure-2-intake-worker-and-disks"></a>


<a id="reference-3-deploy-the-vm-and-service"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":12,"rankSpacing":16,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  subgraph T1["Tier 1"]
    subgraph Network["Delivery Edge Network / delivery_edge"]
      subgraph PVE["Proxmox Host"]
        VM["intake-1<br/>Full Linux clone"]
        OS[("scsi0 / OS disk")]
        DATA[("scsi1 / data disk<br/>IaC-managed /srv/intake")]
        VM --- OS
        VM --- DATA
      end
    end
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef runtime fill:#d9eeec,stroke:#4d7b77,color:#173f3e
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class VM services
  class PVE runtime
  class OS,DATA data
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  class T1 tier1
  classDef zoneEdge fill:#fff0f3,stroke:#9b4d67,color:#502638
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Network network
```

**IaC:** **Figure 2: Intake worker and disks.** Tier 1 [VM inputs](../../../tier-1/terraform/deployments/intake/terraform.tfvars.example),
[resource root](../../../tier-1/terraform/deployments/intake/main.tf) and
[inventory](../../../tier-1/ansible/inventory/hosts.yml.example). The Tier 1
[deployment playbook](../../../tier-1/ansible/playbooks/deployment/intake.yml) uses Shared's
[data-volume role](../../../shared/ansible/roles/data_volume/tasks/main.yml) to manage the filesystem,
UUID mount and growth. Storage links mean attachment.
The host boundary records local OS/data-disk attachment; it is retained for this storage view only.
One VM is not HA; its outage pauses both new intake and its publication endpoint.

[![The intake-1 full clone, its Delivery edge NIC and its separately backed OS and data disks](../../../architecture/generated/software-intake/VerifiedPublicationGuestRealization.svg)](../../../architecture/generated/software-intake/VerifiedPublicationGuestRealization.svg)

**Design view:** *Figure: `intake-1` takes a full copy of the approved template's `scsi0`. Its one VirtIO NIC
attaches to Delivery edge via the `build` VNet. The diagram lists the shared `guests` port and its
local name `build` for that same attachment. Leave the guest VLAN tag unset.
Both the `scsi0` boot disk and `scsi1` data disk use the local datastore
class. The [Tier 1 starter inputs](../../../tier-1/terraform/deployments/intake/terraform.tfvars.example)
specify the disk capacities. Ansible checks and mounts the qualified XFS data filesystem at
`/srv/intake` by UUID. The actual host, datastore, clone source and UUID are site inputs.*
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Verified Publication | Intake guest and platform backing**.

The [Platform template view](../foundation/proxmox/templates.md#shared-managed-linux-profile)
shows the common OS, agent package and VM channel. The publication worker inherits that
profile and adds the `/srv/intake` filesystem. The copy line ends on the template border
in SkyView. Its [native source](../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
is the template disk shown inside it.

Provision the worker and attached storage in [Figure 2](#figure-2-intake-worker-and-disks).
Omit `full_clone` or set it to `true`. The intake root rejects linked clones.
For an existing VM, verify its disk backing before relying on independence.
Changing the input cannot convert a linked disk. If one exists, stop and plan
a separately approved migration that preserves the publication data.

Before planning, prepare the [capacity selection and SLA](../../engineering/protected-capacity.md#select-the-service-and-restoration-plan)
at `.terraform/protection/intake/prod/selection.json` in Tier 1. Select the single `intake-1` VMID
with `claim` set to `standalone`. Omit the HA rule. Retain the adjacent `applied.json` after provisioning
for the [publication and recovery checks](../../engineering/protected-capacity.md#check-a-current-observation).

[Reference the approved guest profile](../../engineering/guest-handoff.md#approve-the-request)
for `intake-1` in the same selection. From **`<prefix>-tier-1/`**, review the plan and
enter `yes` only when the VM and both disks match the accepted request.

```bash
bash scripts/deploy.sh intake --terraform-only
```

[Record the provider and guest observations](../../engineering/guest-handoff.md#record-the-observations)
in `.terraform/protection/intake/prod/guests.json`. Verify the boot disk and the separate
`scsi1` attachment before Ansible can initialize or mount a data filesystem.
Keep the state and reconcile any discrepancy. The following command checks the guest and its
Ansible destination before preparing the data volume and installing the service.

```bash
bash scripts/deploy.sh intake --ansible-only
```

No manual formatting or mount setup is needed.

**Expected:** a writable `/srv/intake` mounted by UUID with `nodev,nosuid,noexec`, isolated fetch/scan
accounts, root-owned policy, read-only HTTPS publication and `intake.service`. Only a verified new
blank disk is formatted. Recognized existing data is preserved; a missing declared volume or a
different filesystem/UUID stops deployment. There is no fallback to the OS disk.

The installer checks the supplied TLS chain/key, publisher fingerprints and scanner capabilities.
No intake runs yet; keep `software_intake_timer_enabled: false` until Step 6.

Before the first intake in Step 5, verify persistent local journal and Nginx access/error records.
Retain the worker's decision receipts with its recovery copy. When Stage 3 is reached, enroll
**`intake-1`** through [source preparation and installation](../stage-03-logging/procedures/sources.md),
using Tier 1's `ansible/group_vars/intake.yml` as its existing setup map. The intake recipe installs
neither forwarding nor receiver enrollment; protected network intake is not a Stage 2 prerequisite.

<a id="6-supply-current-scanner-definitions"></a>

## 4. Supply current scanner definitions

**4a — Approved connected updates:** the selected native FreshClam service supplies `/var/lib/clamav`
through the approved proxy. From **`<prefix>-tier-1/`**, inspect the managed host without a guest login:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible intake-1 --playbook-dir ansible -i ansible/inventory/hosts.yml --become -m ansible.builtin.command -a 'journalctl -u clamav-freshclam.service -n 30 --no-pager' -e @ansible/group_vars/all.yml -e @ansible/group_vars/intake.yml
ANSIBLE_CONFIG=ansible/ansible.cfg ansible intake-1 --playbook-dir ansible -i ansible/inventory/hosts.yml --become -m ansible.builtin.command -a 'ls -lh /var/lib/clamav' -e @ansible/group_vars/all.yml -e @ansible/group_vars/intake.yml
```

**4b: Disconnected supply.** Place approved ClamAV database files on the bootstrap host, including
current `daily.cvd` or `daily.cld`. In **Tier 1 `ansible/group_vars/intake.yml`**, keep
`software_intake_freshclam_enabled: false` and add their controller paths and independently approved hashes:

```yaml
software_intake_definition_files:
  - name: daily.cvd
    src: /srv/artifacts/clamav/daily.cvd
    sha256: <approved-sha256>
```

Add `main.cvd` and `bytecode.cvd` entries when supplying those databases; use their actual filenames,
paths and hashes. Refresh [both guest observations](../../engineering/guest-handoff.md#resume-after-a-hold)
before reconciling from **`<prefix>-tier-1/`**.

```bash
bash scripts/deploy.sh intake --ansible-only
```

The installer transfers and qualifies the complete proposed database before activating selected files.
It checks hashes, native container verification/loading, daily freshness and revision rollback; replaced
files retain backups. CVD signature verification and an approved CLD hash are different trust checks.
Do not run FreshClam and imported-file ownership together. Refresh approved files and repeat this action
before `software_intake_max_definition_age_days` expires (default two days).
No current definitions means no publication; an HTTP cache is not an offline definition bundle.

Both routes continue at **Step 5**.

<a id="7-run-and-inspect-the-first-intake"></a>

## 5. Run and inspect the first intake

Exercise the gated publication path in [Figure 1](#figure-1-verified-publication-and-consumers)
before changing consumer repositories.

Run from **`<prefix>-tier-1/`**:

```bash
bash scripts/deploy.sh intake --recipe maintenance
```

This starts the serialized native service with the configured policy. Each source goes through
acquisition, private-copy verification, scanning and publication. A rejected candidate goes
to private quarantine and leaves that source's prior selection in place. Other sources can
publish independently. A reporting or cleanup failure can also fail the command **after**
selection. [Reconcile discovery](../../operations/02-software-intake/verified-publication.md#why-was-a-candidate-rejected)
before retrying or changing a consumer.

From an allowed client with the publisher CA trusted, enter its real DNS name and source ID:

```bash
read -r -p 'Intake hostname: ' INTAKE_HOST
read -r -p 'Source name: ' SOURCE
curl --fail --show-error "https://$INTAKE_HOST/approved/$SOURCE/latest.json"
```

`latest.json` should return the source, version and two paths on that same HTTPS host.
Read `receipt_path` and a selected file under `content_path`. Check the approved verdict,
source, version, policy and file digest against the reviewed selection. Verify the file
independently with the consumer's trusted publisher material. A new source has no discovery
record until selection. Complete the [failure checks](../../operations/02-software-intake/verified-publication.md#how-is-the-publication-gate-tested)
with a disposable source before selecting production consumers.

<a id="8-connect-consumers-and-schedule-intake"></a>

## 6. Connect consumers and schedule intake

Use the returned **versioned content URL** as the native repository base URL. Keep vendor keys,
package/metadata signature checks, TLS verification and APT freshness checks enabled. Package-manager
syntax belongs to the selected distribution; preserve its existing repository IDs and policy.
Do not configure `latest.json` as a repository or disable verification to use an expired snapshot.
Follow the copyable [RPM/APT consumer cutover](step-15b-verified-consumers.md) for the actual file edits and refresh checks.

Tier 0 operators select and verify these versions, retain recovery supply independently and deny
live-source bypass. The worker holds no Tier 0 credentials. Artifact consumers retain the approved
SHA256/signature alongside their pinned URL; a scan receipt is not a vendor signature.

On an isolated consumer, [check the pinned version without Tier 2](../../operations/02-software-intake/verified-publication.md#what-if-tier-2-or-the-publisher-is-unavailable).
Include all enabled feeds and the separate recovery copy. Record which inputs the consumer
actually used and whether it refused untrusted or unavailable material.

After first-publication and failure acceptance, set `software_intake_timer_enabled: true` and
the desired `software_intake_schedule` in Tier 1 `intake.yml`; repeat Step 3. Retain the deployment
inputs, public keys, receipts and VM/data backup independently. Continue the main
[Stage 2 completion](README.md#capability-available); use the [operations runbook](../../operations/02-software-intake/verified-publication.md)
for incidents, rollback and storage cleanup.
