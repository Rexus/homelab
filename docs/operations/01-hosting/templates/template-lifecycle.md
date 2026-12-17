# Proxmox template operations

Publish approved image revisions, adopt manual templates and select tested images for
new guests. Tier 0 owns publication; Shared holds consumer references.

**Working repository:** `<prefix>-tier-0` (source: `tier-0/`). Commands below run from its root.
**Before starting:** retained original state, verified API trust/token, approved local images,
unused [template VMIDs](../../../conventions/vmid-convention.md), independent backups
and no concurrent publisher or clone-maintenance operation.
**Why:** [artifact approval and promotion](../../../reference/capabilities/10-delivery/01-artifact-supply.md).

<a id="table-of-contents"></a>

## Find the task

| Question | Task |
| --- | --- |
| Find settings and prerequisites? | [Inputs and execution host](#where-are-settings-and-prerequisites-recorded) |
| Publish a new image revision? | [Publish](#how-is-a-new-template-published) |
| Recreate one template with a new image but the same VMID? | [Fast-track rebuild](template-rebuild.md) |
| Bring manually created templates under IaC? | [Adopt](#how-are-existing-templates-adopted) |
| Check fixed RAM and empty CloudInit accounts? | [Verify policy](#how-is-template-policy-verified) |
| Approve a managed Linux source for delegated clones? | [Qualify a revision](#how-is-a-managed-linux-revision-qualified) |
| Stop new clones from an approved source? | [Withdraw a revision](#how-is-a-revision-withdrawn) |
| Recover a failed upload/apply? | [Recover publication](#what-if-publication-fails) |
| Select or roll back the default image? | [Promote](#how-is-a-tested-image-promoted-or-rolled-back) |
| Replace a disk, refresh packages or remove old images? | [Image maintenance](#how-are-template-disks-and-packages-maintained) |
| Delete a retired template before a fresh installation? | [Remove a template](#how-is-a-template-removed) |
| Run the same publication in CI? | [Protected CI](#how-is-publication-run-in-ci) |
| Move old ownership or run code checks? | [Migration and maintenance references](#where-are-migration-and-maintainer-checks-documented) |

<a id="prerequisites"></a>
<a id="ownership"></a>

## Where are settings and prerequisites recorded?

| Item | Location / action |
| --- | --- |
| Execution host and dependencies | [Bootstrap host](../../../deployment/foundation/bootstrap/README.md); `apply`, `verify` and `replace-disk` prepare their ignored Python runtime automatically |
| Provider access | Tier 0 `.env.local`; pass `--env-file .env.local`. No `source`, `set -a` or token concatenation |
| Public image authenticity | Verify the vendor release outside restricted custody, retain approval and hash the unpacked artifact; a supplied hash alone is not vendor authentication |
| Site/common settings and selected builds | `templates/proxmox.yml`; shared values under `all:`, per-image overrides under `templates:` |
| Field meanings and provider compatibility | [Publication inputs](../../../reference/template-publication.md) |
| Exact code/state ownership | [Template catalog contract](../../../reference/template-catalog.md#where-to-edit) |

For the manual GUI path and Talos image preparation, use the
[common template guide](../../../deployment/foundation/proxmox/templates.md).
For other Linux families or prepared Windows images, follow the
[family selections and Windows image requirements](../../../reference/template-publication.md#os-families-and-windows).
Talos uses fresh approved raw images; Linux package-refresh recipes do not apply to it. [9]

<a id="local-workflow"></a>
<a id="catalog-fields-and-defaults"></a>

## How is a new template published?

1. Create missing local inputs. Existing catalogs are preserved:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/proxmox-templates.sh init
   ```

2. Edit `templates/proxmox.yml` and `.env.local`. On first use, keep only the selected builds.
   For an existing publisher, retain every still-managed catalog entry until its reviewed retirement;
   deleting an entry is not promotion and its lifecycle guard can block the plan. For a
   new revision, use a new catalog key/VMID, exact release, absolute local `image_path`
   and approved unpacked `sha256`. Review storage, bridge/VLAN, firmware and capacity
   against the [field reference](../../../reference/template-publication.md#inputs-and-defaults).
3. Prepare the publication plan:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/proxmox-templates.sh plan --env-file .env.local
   ```

4. Stop on an unexpected replacement, deletion or hardware change. Apply the accepted
   **saved plan**, then verify policy:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/proxmox-templates.sh apply --env-file .env.local
   bash scripts/proxmox-templates.sh verify --env-file .env.local
   ```

5. Boot disposable clones on the approved test network. Check OS boot, networking,
   guest control, provisioning and rollback. Do not boot the template itself.
   For delegated Linux guests, [qualify that publication](#how-is-a-managed-linux-revision-qualified)
   before selecting it for production.

**Expected:** stopped template candidates exist, policy verification passes and Shared
references are synchronized. This does not upgrade existing guests or select a new default.
Select the accepted image in [promotion](#how-is-a-tested-image-promoted-or-rolled-back).
For an SDN change, [activate the VNet and grant its scoped permissions](../../../deployment/foundation/proxmox/step-1c-sdn.md)
before applying; policy verification alone does not check NICs.

<a id="adopt-existing-templates"></a>

## How are existing templates adopted?

1. Pause other writers and back up the original publication state. Confirm no other
   Terraform root owns these VMIDs/files.
2. Fill `templates/proxmox.yml` with each existing template's actual VMID, name, node,
   storage, firmware, memory and original approved artifact/hash. Preserve map keys.
3. Find the exact uploaded basename in **Node > storage > Import**. Set `image_file_name`
   to it, even when it differs from the normal hash-based name. Independently verify
   the remote file's SHA256: discovery checks identity, not remote bytes.
4. Prepare and inspect adoption:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/proxmox-templates.sh import --env-file .env.local
   ```

5. Require the intended imports and only accepted setting changes. The matching VM
   must be a stopped template. Resolve conflicts before proceeding, then run:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/proxmox-templates.sh apply --env-file .env.local
   ```

   Optional: check for drift after the accepted apply; expect no changes:

   Run from **`<prefix>-tier-0/`** on the protected execution host. Optional drift check; this creates a new saved
   plan, not another required apply.

   ```bash
   bash scripts/proxmox-templates.sh plan --env-file .env.local
   ```

**Expected:** adopted templates and passed [live policy verification](#how-is-template-policy-verified).
Import writes are part of `apply`; `import` alone does not adopt anything. Existing
uploaded bytes and boot disks are not reimaged by adoption. [6]

<a id="verify-fixed-ram-after-adoption"></a>

## How is template policy verified?

From Tier 0, check every applied template, or select one catalog key:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
read -r -p "Catalog key (example: rocky-build-1): " TEMPLATE_KEY
bash scripts/proxmox-templates.sh verify --template "$TEMPLATE_KEY" --env-file .env.local
```

Require `ballooning_disabled: true`, `cloud_init_accounts_cleared: true` and
`other_settings_preserved: true`. `verify` is read-only. If policy fails, review a new
`plan`, run the normal `apply`, then verify again. The native policy phase handles the
[pinned provider's memory/account behavior](../../../reference/template-publication.md#state-and-execution). [17]

This checks fixed RAM and cleared CloudInit accounts only. Clone boot, disks and
networking have their own acceptance checks. An **Apply complete** line is insufficient.

## How is a managed Linux revision qualified?

Tier 0 approves the source for new delegated guests. Use the same protected execution host,
cluster and persistent `.terraform/protection/` directory for publication and provisioning.
Restrict writes to the Tier 0 operator. Back up the directory with the corresponding state.
The wrapper and [delegated provisioning](../../../engineering/delegated-capacity.md) share
an exclusive lock. Stop other writers, including GUI maintenance, before collecting evidence.

[![A disposable full clone qualifies a source while an existing guest retains its original revision](../../../../architecture/generated/platform/hosting/PlatformBaselineLifecycle.svg)](../../../../architecture/generated/platform/hosting/PlatformBaselineLifecycle.svg)

*A passed trial lets Tier 0 release a revision for new VMs. A failed trial withholds the
release. The existing cache guest keeps its own boot disk and the revision used at creation.*
In SkyView, open [PlatformGuestTemplates.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/hosting/PlatformGuestTemplates.sysml)
and select **Shared Platform | Managed Linux baseline lifecycle**.

1. **Identify the candidate.** After successful apply, open the private
   `.terraform/protection/template-baselines.json`. Copy the complete object under
   `candidates` for the selected catalog key, for example `rocky-build-1`, into a new private
   JSON file. Keep the VMID, node, title, image, provider, consumer, candidate and plan
   digests and `publishedAt` unchanged. Stop if the candidate is absent. A source must
   have eligible Linux boot settings and explicit evidence that it carries no TPM state.
2. **Check the actual source.** Verify release provenance and the approved unpacked artifact
   independently. Match the applied image and the template's actual boot volume against
   the import or replacement records. Adoption and catalog edits alone cannot establish
   which bytes reached an existing disk. Boot a disposable **full** clone with a different
   VMID. Verify that it owns its disk, initializes with the intended network, satisfies
   the selected boot security profile and responds through the guest management channel.
   Keep the observations, recovery instructions and approval with the change record.
3. **Record the Tier 0 decision.** Add the following fields to the copied JSON object.
   Record a passing check only when its observation is available for this publication.

   | Field | Evidence |
   | --- | --- |
   | `observedImageSHA256`, `cloneVmid` | Independently measured unpacked image hash in lowercase hex and integer trial VMID |
   | `profileRevision` | Verified profile revision matching the delegated request's `securityProfileRevision` |
   | `changeId`, `approvedBy`, `rollback` | Authorized change, Tier 0 approver and retained recovery target or procedure |
   | `observedAt`, `approvedAt`, `expiresAt` | ISO 8601 timestamps with time zone. Collect evidence after publication and approve after observation. Use the decision before it expires. |
   | `checks` | JSON object with boolean `true` for each of `approvedArtifact`, `sourceDiskVerified`, `templatePolicy`, `fullClone`, `independentBootDisk`, `bootSecurity`, `guestManagement`, `initialization`, `network` and `rollbackReady` |

4. **Activate the tested revision.** From `<prefix>-tier-0/` on the protected execution host,
   use the key from Step 1 and the file approved in Step 3.

   ```bash
   read -r -p "Catalog key (example: rocky-build-1): " TEMPLATE_KEY
   read -r -p "Private approval file (example: /protected/change-42.json): " EVIDENCE
   bash scripts/proxmox-templates.sh qualify --template "$TEMPLATE_KEY" --evidence "$EVIDENCE"
   ```

   Confirm that the printed SHA-256 revision is the `active` entry for this VMID. Record
   it in the authorized guest profile and baseline request. Retain the original approval
   file alongside its observations. The command checks the supplied decision and binds its
   digest to the revision. It cannot authenticate an approver or observe guest health.
   Protected access and independent review remain necessary.

For a failed check, stop selection and correct the cause. A newer failed trial submitted
against the same candidate withdraws its approval. If the source remains active, for
example after a check outside this workflow, [withdraw it](#how-is-a-revision-withdrawn). Requalify
against a fresh publication. The command never edits a guest or the Shared default.

## How is a revision withdrawn?

Before manual retirement, rebuild or a rollback that disallows further use, stop clone
jobs and review the exact key and its current `active` revision in the private registry.
From `<prefix>-tier-0/` on the protected execution host, withdraw that approval.

```bash
read -r -p "Catalog key (example: rocky-build-1): " TEMPLATE_KEY
read -r -p "Active revision (64 hexadecimal digits from the registry): " REVISION
bash scripts/proxmox-templates.sh withdraw --template "$TEMPLATE_KEY" --revision "$REVISION"
```

Confirm the VMID has no active entry. Its old record remains under `revisions` so that
existing independent full clones can be checked against their original source. Neither
the template nor its disks are removed. A new clone needs an active source.

<a id="interrupted-publication"></a>

## What if publication fails?

Keep the same state, catalog keys, VMIDs and artifact files. Back up state before recovery;
a failed apply can still have completed imports/resources. Never start with empty state.

Follow [publication troubleshooting](template-troubleshooting.md) to diagnose the first error,
then its [partial-publication recovery steps](template-troubleshooting.md#how-is-partial-publication-recovered)
to prepare a new adoption plan and return to publication. Review successful prior work and all
remaining changes. The wrapper discards plans after apply attempts; do not retry an older saved plan.

Before changing templates, apply suspends approvals. Only a successful publication can
resume a previously active source whose VM and image are both unchanged in the reviewed
plan, free of reported drift and still match the approved source. After interruption or a
changed source, republish and repeat qualification for affected delegated guests before
creating new clones. Preserve the existing registry and independent guest history.

**Stop:** incomplete remote image bytes, uncertain resource ownership or unexplained
replacement. Do not remove lifecycle guards or delete backing disks to force progress.

<a id="updates-and-promotion"></a>

## How is a tested image promoted or rolled back?

1. Complete publication and disposable-clone acceptance. Successful apply refreshes
   Shared references while preserving its default and older entries.
   For delegated guests, check the [active revision](#how-is-a-managed-linux-revision-qualified).
2. In Shared's `templates/proxmox-catalog.tfvars`, set `default_linux_vm_template_id`
   to the tested Linux image. Keep the previous approved entry for rollback. A tier/setup
   can select another approved ID explicitly; see [consumer selection](../../../reference/template-catalog.md#how-consumers-use-it).
3. Review and commit that reference change separately. Only new/reconciled consuming
   deployments select it; no running VM or Talos node is upgraded by promotion.
4. To roll back the **selection**, restore the previous approved default/override and
   review the affected tier's plan. Already-created guests need their own product recovery
   or replacement path; changing the catalog does not rewrite them.
   For delegated provisioning, select the retained active revision or republish and
   requalify the restored source. Changing a default alone cannot reactivate it.

For another Proxmox cluster, record its destination IDs under one owner. Transfer
and offline custody remain explicit operations, not routes created by this workflow.

<a id="replace-a-boot-disk"></a>
<a id="mutable-linux-refresh"></a>

## How are template disks and packages maintained?

| Task | Runbook / acceptance |
| --- | --- |
| Replace only `scsi0`, retaining the VMID and rollback disk | [Boot-disk replacement](template-disk.md) |
| Remove and recreate one template with a new image, retaining its VMID | [Fast-track rebuild](template-rebuild.md) |
| Refresh a staged AlmaLinux/Rocky package image | [Linux template refresh](template-refresh.md) |
| Remove dependent linked clones before cleanup | [Linked-clone migration](linked-clones.md) |
| Retire an old disk | [Reviewed disk cleanup](template-disk.md#retire-the-old-disk); check snapshots and linked-clone origins first |
| Retire an entire published revision | [Template removal](#how-is-a-template-removed); retain backups and check consumer dependencies first |

New versioned VMIDs are the main path. Same-ID replacement is explicitly destructive
and separate; never give two Terraform roots ownership of the same template.
Retain approved artifacts independently of a live Tier 1 registry or Git service.

Use `replace-disk --preview` for read-only inspection. The interactive replacement and
the pinned `--execute` path suspend the selected source **before** handing control to
the maintenance play. A declined or interrupted operation also leaves this gate closed.
Retain the old boot volume, confirm the actual disk and [republish](#local-workflow)
before [qualifying](#how-is-a-managed-linux-revision-qualified) the replacement or rollback.

## How is a template removed?

**Run in:** Proxmox GUI. The template wrapper has **no `destroy` action**; both template
VMs and uploaded images have Terraform `prevent_destroy` guards. Keep those guards enabled.
This is explicit manual retirement, followed by state/reference reconciliation.
For immediate recreation with the same key/VMID, use the [fast-track rebuild](template-rebuild.md)
instead; it retains the catalog entry and clears only the confirmed old image binding.

1. Stop publisher/clone jobs. Retain independent approved images/checksums and any
   required guest backups. Verify the exact template name and VMID against Tier 0's catalog.
   [Withdraw an active approval](#how-is-a-revision-withdrawn) before removal.
2. Prove no linked clones or retained snapshots require its base disks. Check the
   surviving bootstrap too: a **full clone** is independent; a linked clone still needs
   its base. Use the [dependency checks](linked-clones.md#verify-zfs-dependencies).
   Keep the template until the replacement bootstrap is full-cloned if it is still needed.
3. Select that **template** in the Proxmox tree, then **More > Remove** to open the dialog.
   Check the displayed identity; do not confirm removal until Step 4 is complete. [18]
4. Leave **Destroy unreferenced disks owned by guest** unchecked unless every additional
   volume has been reviewed. It scans beyond the template's current disk references.
   **Purge from job configurations** also removes its HA/replication/backup-job entries;
   select it only for the retired identity. Recheck the identity, enter its VMID and confirm removal
   only after reviewing those options. This deletes the template and its referenced disks.
   Wait for a successful removal task. [18]
5. For a full reset, separately open **Node > image datastore > Import**, select only
   the retired catalog's uploaded image and remove it when no other operation needs it.
   This is the Proxmox upload, not the retained `.raw`/`.qcow2` source on the bootstrap disk.
6. Repeat only for reviewed retired templates. For a complete rebuild, now follow
   [deployment retirement](../provisioning.md) and [state archiving](../terraform-state.md#archive-a-retired-deployment).
   For partial retirement, remove only the deleted revision's exact VM/image
   [state bindings](../terraform-state.md#forget-a-deleted-resource), then update its catalog and
   Shared consumer references. Retain state for all surviving resources before the next publisher run.

**Expected:** retired templates are absent, retained clones still work, and approved local
artifacts remain available. If Proxmox reports a base-disk dependency, stop and resolve it;
do not force storage deletion. Until state/catalog reconciliation, publication can recreate
the removed revision.

<a id="gitlab-ci-example"></a>

## How is publication run in CI?

1. Qualify a protected Tier 0 shell runner tagged `tier0-templates`, durable state/artifact
   storage, verified API trust, scoped credentials and the same reviewed commit in both jobs.
2. Review `ci/gitlab-templates.yml.example`. Merge it into an existing `.gitlab-ci.yml`,
   or copy the starter only when no pipeline exists:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   cp -n ci/gitlab-templates.yml.example .gitlab-ci.yml
   ```

3. Set protected absolute `TEMPLATE_STATE_PATH` and `TEMPLATE_CATALOG_FILE` paths,
   local image/provider access and masked/protected credentials. Keep a writable sibling
   Shared checkout, or set an existing `TEMPLATE_SHARED_CATALOG_FILE`.
   Mount the same persistent, protected `.terraform/protection/` for plan, apply,
   qualification and delegated provisioning. The example does not provision this storage.
4. Validate in GitLab CI Lint. Restrict logs/artifacts to the intended project/maintainers,
   protect the publish environment and serialize the jobs. The `maintainer` artifact
   access mode requires GitLab 18.4+. [4][5]
5. Review the plan job, then approve its blocking publish job. Keep state outside
   disposable workspaces; saved plans are sensitive. Review/commit Shared changes separately.

Only the reviewed plan and provider locks belong in this example's restricted artifacts;
never upload state, private inputs or keys. Code/approval/control-plane authority follows
the [protected provisioning design](../../../reference/capabilities/04-hosting/02-provisioning.md); a runner
tag or branch name alone does not establish that boundary.

**Expected:** CI runs the same saved-plan workflow. A stale plan needs replanning.
This example does not perform unattended same-ID replacement or live Talos upgrades.
Local Tier 0 execution remains the recovery path when hosted CI is unavailable.

<a id="existing-collections"></a>
<a id="offline-validation"></a>

## Where are migration and maintainer checks documented?

Refresh does not move live inputs or state. Before moving old Tier 1 template ownership
into Tier 0, stop old jobs, retain state/inputs, review privileges/network placement,
transfer the authoritative state deliberately and update both inventories, job paths
and owned setup files. Require a no-change plan before enabling the new owner.
Use the [ownership upgrade guide](../../../development/generated-repositories.md#automation-ownership-upgrade).
An empty Tier 0 state is not a migration.

Maintainers run [repository tests](../../../development/testing.md). Mock tests do not boot images;
operator acceptance still needs disposable-clone evidence.

## References

4. [GitLab CI YAML reference](https://docs.gitlab.com/ci/yaml/), accessed 2026-09-17.
5. [GitLab resource groups](https://docs.gitlab.com/ci/resource_groups/), accessed 2026-09-17.
6. [Terraform configuration-driven imports](https://developer.hashicorp.com/terraform/language/import), checked 2026-11-06.
9. [Talos Proxmox controller and guest-agent requirements](https://docs.siderolabs.com/talos/v1.14/platform-specific-installations/virtualized-platforms/proxmox), checked 2026-11-06.
17. [Native Proxmox VM updates and selective setting deletion](https://docs.ansible.com/projects/ansible/latest/collections/community/proxmox/proxmox_kvm_module.html), checked 2026-11-07.
18. Proxmox's [guest removal action](https://github.com/proxmox/pve-manager/blob/master/www/manager6/qemu/Config.js)
    and [disk/job removal options](https://github.com/proxmox/pve-manager/blob/master/www/manager6/window/SafeDestroyGuest.js),
    checked 2026-11-08.
