# Foundation and prerequisites

Prepare an execution host to manage Proxmox and publish tested templates. Verify that
the administrator can recover control if that host becomes unavailable.
Foundation precedes **Stage 1: Software intake**.

<a id="figure-foundation-ready"></a>
<a id="reference-foundation-and-prerequisites"></a>

[![Privileged workstation, Tier 0 execution host, Proxmox API and independent recovery inputs](../../../architecture/generated/foundation/HomelabFoundationReference.svg)](../../../architecture/generated/foundation/HomelabFoundationReference.svg)

**Workflow:** *Figure 1 - Foundation ready for IaC.* The workstation uses authorized SSH
to reach the execution host. Git, Terraform and Ansible use its local workspace. The host
reaches the scoped Proxmox API over verified HTTPS. Keep the backup, original state and
keys accessible independently of this management path. Verify that access separately.
In SkyView, open [FoundationProductArchitecture.sysml](../../../architecture/model/cloud-service-management/foundation/FoundationProductArchitecture.sysml)
and select **Foundation ready for IaC | Execution and recovery**.

The [bootstrap host](bootstrap/README.md) can be `boot-1` on the
[management network](../../../tier-0/terraform/common.tfvars.example) or an approved Linux
host with a verified route to the same API. Only the `boot-1` path needs the first manual
template. Tier 0 manages [catalog publication](../../../tier-0/terraform/deployments/templates/main.tf)
later. Preparation assumes an independent recovery destination and installs no backup service.

For planned teardown and a new installation, use [resource retirement](../../operations/01-hosting/provisioning.md).
For an existing environment lost to failure, use [backup recovery](../../operations/06-resilience/README.md) with its original state.

**Start on:** an independent privileged workstation with physical/console recovery access.

Before creating temporary local access, record the named operator, workstation key,
privilege scope, expiry and [pre-IAM password and handover checks](../../reference/capabilities/09-identity/02-passwordless-access.md#commission-access-before-iam).
Keep independent recovery available while qualifying the replacement route.
**Working repository:** `<prefix>-tier-0` after generation (source: `tier-0/`).
**Continue on:** the selected execution host, then the generated `<prefix>-tier-0` repository.
**Design:** [hosting](../../reference/capabilities/04-hosting/README.md) and
[network boundaries](../../reference/capabilities/05-networking/README.md).

> [!TIP]
> **Recovery and maintenance:**
> [Recreate one template with the same VMID](../../operations/01-hosting/templates/template-rebuild.md),
> [recover bootstrap](../../operations/06-resilience/recovery/bootstrap.md), or
> [maintain host boot security](../../operations/01-hosting/proxmox-host-boot-security.md#maintenance-and-recovery).

## Contents

- [Step 1: Prepare hosts and networks](#step-1-prepare-hosts-and-networks)
- [Step 2: Create the first Linux template manually](#step-2-create-the-first-linux-template-manually)
- [Step 3: Prepare the bootstrap execution host](#step-3-prepare-the-bootstrap-execution-host)
- [Step 4: Configure the template catalog](#step-4-configure-the-template-catalog)
- [Step 5: Prepare the publication plan](#step-5-prepare-the-publication-plan)
- [Step 6: Apply the accepted plan](#step-6-apply-the-accepted-plan)
- [Step 7: Qualify disposable clones](#step-7-qualify-disposable-clones)
- [Step 8: Test guest backup and restore](#step-8-test-guest-backup-and-restore)
- [Step 9: Select the accepted Linux template](#step-9-select-the-accepted-linux-template)
- [Step 10: Qualify selected HA and balancing](#step-10-qualify-selected-ha-and-balancing)
- [Step 11: Secure the foundation](#step-11-secure-the-foundation)
- [Foundation ready](#foundation-ready)

<a id="step-1-prepare-compute-and-templates"></a>
<a id="step-1-prepare-hosts-and-networks"></a>
<a id="before-starting-hosts-and-networks"></a>

## Step 1: Prepare hosts and networks

Prepare the host/network side of [Figure 1](#figure-foundation-ready) in this order.
Existing infrastructure is valid after the same checks.

| Order | Action | Complete when |
| --- | --- | --- |
| 1 | [Prepare the gateway, switches and VLANs](network/unifi.md#bring-up-the-network) | Management access, DNS/time, guest VLANs and a recovery path work |
| 2 | [Prepare Proxmox hosts and guest networks](proxmox/README.md#first-deployment-order) | Console/UI work, fabric and storage paths verified, selected VNets active |
| 3 | [Select live storage and an independent backup destination](storage/README.md) | Actual datastore IDs and recovery access are recorded |
| 4 | [Apply and test firewall policy](network/firewall.md) | Required paths work and unauthorized paths fail |

The first three Foundation steps route separate host, manual-template and bootstrap workflows.
Complete each linked workflow once; the managed-publication actions then continue directly on this page.
The Proxmox host guide routes the host choices below during action **2**; do not repeat them here.
Finish storage/firewall actions **3–4** afterward.
HA enrollment and failure testing need a disposable guest later in this Foundation path; cluster membership
alone does not establish HA. Retain persistent local host logs from first boot until Stage 3 can collect them.
Object storage is needed before its first consuming application, not for these initial steps.
If the gateway guide already applied the policy, use the firewall guide's acceptance checks;
do not rebuild the same rules.

| Path / option | Action now | Continue |
| --- | --- | --- |
| 1a: single host | Use one prepared host without automatic failover | Step 1c |
| 1b: cluster | [Join empty hosts and prepare HA](proxmox/step-1b-cluster-ha.md) | Step 1c now, disposable HA guest in Step 10 |
| 1c: SDN for both host paths | [Activate guest VNets, Steps 1–3](proxmox/step-1c-sdn.md) | Storage/firewall checks, then Step 2. Finish IaC inputs in Step 3f |

<a id="step-1-create-the-first-linux-template-manually"></a>

## Step 2: Create the first Linux template manually

If an approved Linux host will run the first deployments, skip manual template creation
and [prepare that host in Step 3](#step-3-prepare-the-bootstrap-execution-host).
Both routes qualify the managed Linux source for new service guests in Steps 4–9.

Use the [VMID quick reference](../../conventions/vmid-convention.md) before reserving
template or guest IDs; its allocation plan applies to Terraform-managed VMs and containers too.

Follow the [manual VM template workflow](proxmox/templates.md) from image selection through
the disposable-clone checks. It owns the GUI import sequence; do not publish through Terraform yet.

One AlmaLinux or Rocky Linux template is sufficient for the bootstrap VM. An accepted
existing Linux template is also valid. Add Talos and other candidates in Step 4 below.
No API token, Terraform or GitLab is needed for this first manual template.

<a id="step-2-protect-provisioning-access-and-state"></a>
<a id="step-2-prepare-the-bootstrap-execution-host"></a>

## Step 3: Prepare the bootstrap execution host

[![Manual boot-1 guest, approved existing host alternative and independent recovery inputs](../../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg)](../../../architecture/generated/foundation/HomelabBootstrapExecutionRealization.svg)

**Design view:** Choose how to provide the execution host in [Figure 1](#figure-foundation-ready).
On the VM path, manually full-clone the Step 2 template to create `boot-1`. Its OS boots
from its own `scsi0`. The reference layout uses `scsi1` for the workspace. An approved
existing Linux host supplies the same tools and protected access without creating a VM.
In SkyView, open [BootstrapProductArchitecture.sysml](../../../architecture/model/cloud-service-management/bootstrap/BootstrapProductArchitecture.sysml)
and select **Foundation bootstrap | boot-1 guest realization**.

Follow [Bootstrap execution host](bootstrap/README.md) for the selected branch.
Verify the existing host's workspace or choose the VM layout **3a or 3b** and optional **3c**.
Choose acquisition route **3d or 3e** on either host.
Finish repository generation, SSH key preparation and API trust before **3f**.

| Path / option | Detailed guide | Rejoin |
| --- | --- | --- |
| 3a: separate workspace, main | [Prepare the attached data disk](bootstrap/step-3a-bootstrap-storage.md) | Bootstrap storage/home decision, then tool acquisition |
| 3b: LVM root instead | [Expand the existing disk or add an LVM PV](bootstrap/step-3b-bootstrap-lvm.md) | Bootstrap tool acquisition; skip separate-mount/home actions |
| 3c: home on data disk, optional after 3a | [Bind-mount home](bootstrap/step-3c-bootstrap-home.md) | Bootstrap tool acquisition, before repositories/environments are created |
| 3d: connected tools, main | [Install approved tools and generate repositories](bootstrap/README.md#2a-install-git-terraform-and-ansible) | Bootstrap execution-key setup |
| 3e: offline tools instead | [Prepare, transfer and install the bundle](bootstrap/step-3e-bootstrap-offline.md) | Bootstrap execution-key setup |
| 3f: manage hosts | [Initialize and verify existing-host management](../../operations/01-hosting/README.md) | Finish SDN attachment inputs before Step 4 |

| Location | Configure before continuing |
| --- | --- |
| Execution host | Tooling, independently verified Proxmox CA trust and a usable execution-account SSH key/agent |
| Architecture `platform-standards.md` | Actual node names, VMIDs, network/VLAN allocations and selected options |
| Shared `config/platform.tfvars` | Initial destination node, live-disk storage classes and common application network |
| Tier 0 `.env.local` | Verified API endpoint, scoped token and local public-key paths |
| Outside the platform | Recoverable copies of original state, ignored inputs, tools and credentials |

**Gate:** verified API TLS and independent console/recovery access must work. A VM on
Proxmox cannot be the only means of recovering Proxmox. Keep approved package/artifact
access independent of the cache deployed in Stage 1.
Verify recovery of inputs, tools and credentials on the independent execution path before provisioning.
For existing roots, retain and recover their original state too. Before classifying a root
as fresh, verify absence in both the authoritative backend and the resource inventory.
An empty workspace alone cannot establish this. Use an isolated disposable state to
rehearse backup and recovery before the first write. Keep one authorized writer per root.
Protect new state after each operation. Guest backup/restore is tested on a disposable clone in Step 8.

<a id="2a-connect-bootstrap-to-proxmox-host-management"></a>

### 3f: Connect bootstrap to Proxmox host management

[![The Tier 0 execution host reaches installed Proxmox hosts over SSH with an independently verified identity](../../../architecture/generated/platform/hosting/ProxmoxHostManagementReference.svg)](../../../architecture/generated/platform/hosting/ProxmoxHostManagementReference.svg)

**Design view:** The API token from bootstrap covers API calls. For host management, check
the fingerprint at the independent console and authorize the execution key. Ansible
uses that identity and the Tier 0 inventory to reach the registered hosts over SSH.
In SkyView, open [ProxmoxHostManagementReference.sysml](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/ProxmoxHostManagementReference.sysml)
and select **Shared platform | Direct Proxmox host management**.

Once the execution host and the generated Tier 0 repository are ready, follow
[Manage existing Proxmox hosts from bootstrap](../../operations/01-hosting/README.md).
Complete that guide's **Steps 1–5**, then return here rather than selecting its later maintenance tasks.
Register existing hosts in [`hypervisors`](../../../tier-0/ansible/inventory/hosts.yml.example)
and verify [host playbook](../../../tier-0/ansible/playbooks/proxmox-hosts.yml) access.
Retain the template inputs, API CA trust and token established during bootstrap.

Finish [SDN attachment inputs](proxmox/step-1c-sdn.md#step-4-authorize-and-connect-iac) now.
Return here for **Step 4**. After Stage 1 establishes the selected software-supply route, use
[Proxmox update access](../../operations/02-software-intake/host-updates.md) to configure and test host
updates through it. Host-management tasks use SSH. The `foundation` Terraform root owns the selected
CA/directory VMs. [Stage 2](../stage-02-trust/README.md#step-4-provision-the-issuer-and-attached-storage)
uses Terraform-only provisioning followed by issuer-specific recipes; Stage 5 selects the identity recipe.

> [!TIP]
> **Recovery and maintenance:** [Redo one template](../../operations/01-hosting/templates/template-rebuild.md),
> [recover a failed publication](../../operations/01-hosting/templates/template-troubleshooting.md), or
> [change a guest boot/TPM profile](../../operations/01-hosting/guest-hardening.md#iac-contract).

<a id="step-3-publish-and-test-vm-templates"></a>
<a id="step-4-publish-and-test-vm-templates"></a>

## Step 4: Configure the template catalog

**Run on:** the bootstrap execution host, from generated **Tier 0**.

[![Managed Linux template, approved image, full clone, guest agent and Proxmox channel](../../../architecture/generated/platform/hosting/ManagedLinuxTemplate.svg)](../../../architecture/generated/platform/hosting/ManagedLinuxTemplate.svg)

**Design view:** Use the [managed Linux profile](proxmox/templates.md#shared-managed-linux-profile)
to review each Linux catalog entry. The approved image supplies the guest agent package.
Enable the Proxmox channel separately. The two boxes on the left show the guest and its
OS. Each clone has its own boot disk. The candidate can differ from the earlier
bootstrap template. [Qualify the published clone](#step-7-qualify-disposable-clones)
before changing the Shared default.
In SkyView, open [PlatformGuestTemplates.sysml](../../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
and select **Platform | Reusable Linux template and guest**.

> **Stage 2 prerequisite:** publish and clone-test a **Debian 12 amd64** template for the supplied
> OpenXPKI CA (`ca-1`). Keep the `debian-build-1` catalog entry when selecting that deployment.
> Rocky/Alma remain valid for bootstrap and HSM provider hosts; Ubuntu is not qualified for this
> CA installer. Follow the [Debian download and preparation](proxmox/templates.md#debian-ca-template)
> before uploading its disk. The example CA selects template ID `9103`; use the actual published ID.

Before adding a Talos build, select its [version contract](proxmox/templates.md#talos-version-contract).
The complete reference through Stage 5 uses an approved exact **1.13.x** release; choosing the
newest Factory entry does not establish compatibility with the later platform/SSO recipes.

If Secure Boot or a TPM is required, select the
[qualified boot profile](../../operations/01-hosting/guest-hardening.md#iac-contract)
before publishing the image. The closing checkpoint verifies that choice; it does not retrofit it.

The bootstrap workflow already ran `proxmox-templates.sh init` and configured `.env.local`.
Use those files; no second initialization or credential setup is needed.
For entry from an already prepared execution host with no template catalog, run
`bash scripts/proxmox-templates.sh init` once from **`<prefix>-tier-0/`**.

Edit in **`<prefix>-tier-0/`**.

- `templates/proxmox.yml`: Select builds, existing VMIDs and approved local image paths/hashes.

| Field | Set to |
| --- | --- |
| `all.node_name` | Actual node holding the templates |
| `all.storage_class` | `shared` selects `vm-data` for the template disk. An explicit `datastore_id` overrides it. |
| `all.image_datastore_id` | `cephfs` for the approved source. If unavailable, explicitly select `local` with [Import enabled on the publishing node](storage/README.md#choose-the-native-interface). |
| `all.bridge`, `all.vlan_id` | Activated VNet ID (`admin`) with `vlan_id: null` |
| Each selected build | Actual `vm_id`, `name`, OS family/distribution, exact release, local `image_path` and unpacked `sha256` |
| Existing uploaded files | `image_file_name`: exact Import basename, even if its prefix uses an older VMID |

Keep only managed builds. Use `sha256sum` on each approved unpacked artifact to obtain
its catalog hash. For the first Linux template, remove unused build blocks and replace
every remaining placeholder before import. Set `name` to the existing Proxmox display
name; the YAML candidate names need not match the earlier manual naming examples.
For adoption, match existing hardware and firmware before reviewing changes. Existing
uploads are matched by filename; verify their provenance or remote checksum independently.
Import does not establish that the stored bytes match a checksum embedded in the filename.
The [field reference](../../operations/01-hosting/templates/template-lifecycle.md#catalog-fields-and-defaults)
contains optional settings; fixed RAM, 1500-MTU NICs, NIC firewall and OS-specific
controller defaults do not need repeating for every build.

<a id="step-5a5b-prepare-the-publication-plan"></a>

## Step 5: Prepare the publication plan

Choose **5a** for adoption or **5b** for entirely new resources. Both continue at **Step 6**.

<a id="4a-adopt-existing-templates-or-uploaded-images"></a>

### 5a: Adopt existing templates or uploaded images

This is the normal first-run path after creating the manual template:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
bash scripts/proxmox-templates.sh import --env-file .env.local
```

`import` creates a **saved adoption plan**; imports are written to state only at apply.
Missing resources may still be creations. Continue at **Step 6**. Do not replace this saved
adoption plan with a normal plan before applying it.

<a id="4b-publish-an-entirely-new-catalog"></a>

### 5b: Publish an entirely new catalog

Use this alternative only when none of the catalogued templates or uploaded files exists:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
bash scripts/proxmox-templates.sh plan --env-file .env.local
```

Continue at **Step 6**.

<a id="3c-review-apply-and-qualify"></a>
<a id="apply-and-qualify"></a>

## Step 6: Apply the accepted plan

Inspect imports and every hardware/disk change in the saved plan. Stop on unexpected
replacement/deletion; correct the catalog and repeat **5a** or **5b** first.
Keep the catalog, platform profile and execution target unchanged until apply.
The saved plan and its `.context` file belong together; regenerate an older plan
without this context file rather than applying it with changed inputs.

Apply the accepted saved plan. This command applies a previously reviewed plan;
do not rely on another approval prompt.

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
bash scripts/proxmox-templates.sh apply --env-file .env.local
```

**Expected:** publication, fixed-RAM/account policy checks and Shared catalog synchronization succeed.
The command performs those checks; a separate `verify` or fresh `plan` is not required on this path.
Stop on errors and retain the existing state; use the
[interrupted-publication procedure](../../operations/01-hosting/templates/template-lifecycle.md#interrupted-publication)
before retrying. A later policy-only check is available with `proxmox-templates.sh verify --env-file .env.local`.

## Step 7: Qualify disposable clones

Use [clone and guest-control checks](proxmox/templates.md#clone-and-guest-control-checks)
on each new or changed candidate. Check disks, network, guest control and operator access.
Qualify its firmware, CloudInit and guest-agent settings. A previously accepted unchanged image
needs no second manual import; this check qualifies what Step 6 actually published.

Record which exact source, image digest and protected profile passed the trial. For delegated
Linux guests, have Tier 0 [qualify that publication](../../operations/01-hosting/templates/template-lifecycle.md#how-is-a-managed-linux-revision-qualified)
and retain the returned revision with the trial evidence. Successful catalog synchronization
alone leaves the candidate unapproved.

## Step 8: Test guest backup and restore

[Back up and restore a disposable clone](../../operations/06-resilience/backups/virtual-machines.md#quick-steps),
including required data disks. Use the backup destination commissioned during host/storage preparation;
do not create another storage service. Record the result before relying on that recovery path.

## Step 9: Select the accepted Linux template

Successful apply updated **Shared's `templates/proxmox-catalog.tfvars`**. After clone acceptance,
edit that file in **`<prefix>-shared/`** and set `default_linux_vm_template_id` to the tested Linux VMID:

```hcl
default_linux_vm_template_id = 9101
```

`9101` is the Rocky example. Select the actual tested catalog entry. Future publication
preserves this selection. Talos is not the default image for Linux services.

Look up the selected VMID in Tier 0's current approvals for this cluster. Match the approval
revision to the one recorded with the disposable clone in Step 7. On the delegated path
use the VMID's `active` entry in `.terraform/protection/template-baselines.json`.
If the revision is absent, withdrawn or different, stop even when the VMID is unchanged.
Return to Step 7 for the current candidate. Keep the original creation record for `boot-1`.

**IaC:** Tier 0 owns the [publication inputs](../../../tier-0/templates/proxmox.yml.example),
[script](../../../tier-0/scripts/proxmox-templates.sh),
[resources/state](../../../tier-0/terraform/deployments/templates/main.tf).
Shared holds [consumer references](../../../shared/templates/proxmox-catalog.tfvars).
Adoption leaves the bootstrap VM outside Terraform and retains existing boot disks;
intentional image replacement uses [boot-disk maintenance](../../operations/01-hosting/templates/template-disk.md).

<a id="4c-finish-selected-ha-and-balancing-options"></a>

## Step 10: Qualify selected HA and balancing

For **1a**, continue at Step 11; no automatic host failover is claimed.

For **1b**, resume [HA setup at guest enrollment](proxmox/step-1b-cluster-ha.md#enable-ha).
Apply the [Platform separation policy](proxmox/step-1b-cluster-ha.md#separate-redundant-vms)
as each redundant or HA guest group comes into service.
Hosts, cluster membership, storage and network eligibility were already prepared: do not reinstall or rejoin them.
Complete enrollment, the selected scheduler and the disposable-guest failover checks, then return here.
The [worked failure example](proxmox/failover.md) explains the expected behavior; it does not require
deploying the later directory service now.

Use the [HA operations fast track](../../operations/01-hosting/proxmox-ha.md) to initialize
and apply selected guest enrollment and placement rules. The [availability cases](../../reference/capabilities/04-hosting/05-availability.md)
explain the difference between migration, restart and service failover before choosing a policy.

### 10a: Native scheduler — main path

Retain the native rebalancing policy qualified in HA setup. Continue at Step 11.

### 10b: ProxLB — alternative scheduling scope

[Qualify the selected scope](proxmox/step-10b-proxlb.md) with no competing placement authority.
Continue at Step 11; critical HA guests retain their native recovery authority.

## Step 11: Secure the foundation

First complete [Proxmox host security](proxmox/step-11-host-security.md): protected administration,
human-account MFA, signed host boot and physical TPM 2.0 activation/verification. For fresh hosts,
choose supported firmware controls before installation; this final step verifies the retained result.
Use the guided existing-host preparation for any remaining boot changes, one server at a time.

Then complete the [common hardening checkpoint](../../operations/01-hosting/guest-hardening.md) for
bootstrap and accepted templates. Retain independent API/SSH recovery. Back up the full
bootstrap VM including its workspace disk, or verify the existing host's independent
recovery set. Remove disposable clone credentials/resources after acceptance.
Record the selected boot profile with each template; signed-media/EFI/vTPM changes require their
qualified maintenance path before consumers inherit them. Persistent local records cover this early
stage; later identity, Vault and protected logging are not prerequisites for closing Foundation.

<a id="capability-available"></a>

## Foundation ready

Check the selected execution host and acquisition route. A connected download cannot
qualify an offline bundle. Verify the approved revision, source and digest behind the
tested clone, then compare its source VMID with `default_linux_vm_template_id` in Shared.
The earlier `boot-1` source may differ. If any result is missing, stale or unsuccessful,
withhold the [Stage 1 handoff](../../engineering/verification.md#foundation-handoff).

- [ ] Hosts/networks are reachable through protected, tested paths.
- [ ] Proxmox host security, observed Secure Boot/TPM state and any hardware exceptions are recorded.
- [ ] Bootstrap tools, verified API access, SSH and independent recovery copies work.
- [ ] Template clones boot and the selected Linux VMID is recorded in Shared. The tested
      revision still matches Tier 0's active approval for new clones.
- [ ] Restore the disposable guest and verify boot. Separately verify state custody and
      one writer for the receiving root. Recover original state and bindings for existing
      resources. For a confirmed fresh root retain both absence checks and the rehearsal.

Record the [Foundation handoff](../../engineering/foundation-handoff.md) for this installation,
attempt and receiving root. The optional offline check compares the findings with the Shared
catalog and the managed Tier 0 approval. Keep the handoff closed on a mismatch. Preserve
the evidence privately with the accepted revision and recheck after any change.

Before provisioning the cache pair, follow the
[cache template selection](../../../tier-2/terraform/modules/environment_guests/template-catalog.tf).
A per-VM template ID can override Shared. Verify the effective source for each guest
against its qualification record in the [Stage 1 clone step](../stage-01-software-intake/README.md#cache-full-clone-deployment).

Continue to **[Stage 1: Software intake](../stage-01-software-intake/README.md)**.
The cache is the next deployment in the main track and runs from **Tier 2**; stay on
the bootstrap host and change repository as the stage directs. After that stage,
return to Tier 0 for **[Stage 2: Cryptographic trust](../stage-02-trust/README.md)**, then
**[Stage 3: Protected logging](../stage-03-logging/README.md)**.
Retain persistent local host records and independent recovery custody until protected forwarding is accepted.
These capabilities do not wait for FreeIPA or Kubernetes.

This completes the compute portion of the
[reference platform](../../reference/capabilities/03-reference-platform.md#service-placement).

<a id="4d-refresh-a-linux-image-before-publishing--optional"></a>

## Later Linux image refresh

For package/guest-agent changes after a source template is accepted, use
[staged Linux refresh](../../operations/01-hosting/templates/template-refresh.md).
It needs an accepted clone source and approved package access for its builder, and owns that
builder/template in its **separate `template-refresh` state**. Qualify the new clones and update Shared's
consumer selection there; do not also import that template into the publication state.
This is later maintenance, not a second required Foundation publication. Talos uses verified new-image publication.
