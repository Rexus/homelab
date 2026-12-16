# Delivery and development operations

**Related:** [Architecture](../reference/capabilities/10-delivery/README.md) ·
[Delivery deployment](../deployment/stage-07-delivery/README.md) ·
[Development deployment](../deployment/stage-09-development/README.md)

[Development platform design](../reference/capabilities/10-delivery/03-development-platform.md) covers source
control, data services and runner responsibilities shared by this operating guide.

Tier 1 Flux owns selected Kubernetes platform services and application reconciliation. Spinnaker
approves/promotes application Git; external authorized maintenance advances platform revisions and
repairs Flux independently. Terraform/Ansible retain infrastructure and non-Kubernetes services.

Review [accepted artifact supply](../../architecture/generated/software-delivery/ApprovedArtifactDelivery.svg)
for candidate publication and exact-digest retrieval. The [native change workflow](../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml)
preserves the last accepted revision on denial and resumes through the approved writer after recovery.

<a id="figure-delivery-operating-scope"></a>


<a id="reference-delivery-and-development-operations"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":12,"rankSpacing":12,"padding":8,"subGraphTitleMargin":{"top":4,"bottom":12}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart TB
  subgraph T1["Tier 1"]
    direction LR
    subgraph Runtime["Tier 1 Kubernetes"]
      direction LR
      subgraph Delivery["Delivery services"]
        direction TB
        Flux["Flux / platform and app reconciliation"]
        Spin["spinnaker / 8 services<br/>MySQL / Redis / backup Jobs"]
        Harbor["harbor / native registry services"]
        Flux ~~~ Spin ~~~ Harbor
      end
      subgraph Later["Stage 9 / when selected"]
        direction TB
        Git["gitlab<br/>Webservice x2 / Sidekiq x1"]
        Runner["gitlab-runner<br/>Manager / isolated job pods"]
        Git ~~~ Runner
      end
      Delivery ~~~ Later
    end
    subgraph Data["GitLab Data VMs / Stage 9"]
      direction TB
      subgraph Guests["Data services"]
        direction TB
        Repo["repo-1 / Gitaly repositories"]
        Cache["kv-1 / Redis"]
        DB["db-1 / PostgreSQL"]
        Repo ~~~ Cache ~~~ DB
      end
      Disks[("Separate live VM disks<br/>Proxmox / Ceph-backed storage")]
      Guests -->|Persist / each guest| Disks
    end
    Runtime ~~~ Data
  end
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  classDef kubernetes fill:#e8eef6,stroke:#6b83a3,color:#263d59
  classDef group fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class T1 tier1
  class Runtime kubernetes
  class Delivery,Later,Data,Guests group
  class Spin,Harbor,Git,Runner,Repo,Cache,DB services
  class Flux control
  class Disks data
```

*Figure: Selected Tier 1 delivery realization with optional later GitLab/build services and their
three external data VMs. Each data guest retains its own disk; the disk aggregate does not imply
replication or a joint recovery point. Observability retains its separate Stage 8 operating view.*
[Selected implementation and source mapping](../reference/tier-1-delivery.md),
[render record](../reference/diagrams/tier1-flux-ownership-render.md),
[delivery inputs](../../tier-1/ansible/group_vars/delivery_platform.yml.example),
[development inputs](../../tier-1/ansible/group_vars/development_platform.yml.example),
[data-VM inputs](../../tier-1/terraform/deployments/development-data/terraform.tfvars.example),
[bootstrap role](../../shared/ansible/roles/cluster_platform),
[external maintenance role](../../shared/ansible/roles/flux_maintenance).
The [ownership flow](../reference/tier-1-delivery.md#figure-tier1-flux-ownership)
shows bootstrap, separate source permissions and independent recovery. Tier 0 retains its own Flux
and infrastructure authority; Argo CD/direct Spinnaker and standalone GitLab remain explicit alternatives.

<details>
<summary>SkyView design view</summary>

[![Tier 1 approved delivery sources and ownership](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg)](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg)

*Figure: Tier 1 Flux reads the selected sources, and the scoped promotion authority changes application Git.
Tier 0 retains independent reconciliation.*
In SkyView, open [HomelabDeliveryReferenceConfigurations.sysml](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml)
and select **Tier 1 Delivery | Flux and Spinnaker authority**.

</details>


## Contents

- [Find the owner](#find-the-owner)
- [Inspect accepted revisions](#inspect-accepted-revisions)
- [Prepare independent custody](#prepare-independent-custody)
- [Serve accepted recovery sources](#serve-accepted-recovery-sources)
- [Advance an approved platform revision](#advance-an-approved-platform-revision)
- [Upgrade Spinnaker](#upgrade-spinnaker)
- [Operate promotions and pipeline definitions](#operate-promotions-and-pipeline-definitions)
- [Suspend and recover applications](#suspend-and-recover-applications)
- [Choose another task](#choose-another-task)

## Find the owner

Use the [Tier 1 delivery authority view](../../architecture/generated/software-delivery/TierOneDeliveryAuthority.svg) for source and runtime ownership, the [GitLab placement view](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg) for development data, and the [Spinnaker recovery view](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg) for application state and file backups.

| Scope | Inputs / owner |
| --- | --- |
| Bootstrap/platform sources and initial Flux | Tier 1 `cluster_platform.yml` / encrypted `cluster_platform_secrets.yml`; shared bootstrap role |
| Authorized source maintenance | Tier 1 `flux_maintenance.yml`; shared `flux_maintenance` role on an independent execution host |
| Spinnaker/Harbor payload | `delivery_platform.yml` and private secrets; native render/export, then platform Flux |
| Observability payload | `observability_platform.yml` and private secrets; Stage 8 native render/export, then platform Flux |
| GitLab/runner payload | `development_platform.yml` and private secrets; Stage 9 native render/export, then platform Flux |
| Application promotion and pipeline import | `delivery_promotion.yml`; versioned pipeline/worker and repeatable Gate import |
| GitLab data VMs / standalone GitLab / Podman runner | Existing infrastructure/product recipes; no ownership transfer to Kubernetes Flux |

All paths are in **`<prefix>-tier-1/`**. Role defaults retain legacy Ansible ownership; fresh selected
inputs explicitly choose Flux. [Adoption](../deployment/stage-07-delivery/procedures/flux-adoption.md)
disables old writers/tokens before reconciliation. Argo CD/direct Spinnaker remain explicit alternatives.
Do not repeat direct Ansible apply against Flux-owned components.

<a id="figure-delivery-data-interfaces"></a>

GitLab's PostgreSQL, Redis and Gitaly endpoints remain owned by
[the data-VM procedure](../deployment/stage-09-development/procedures/data-services.md).
GitLab consumes them over verified TLS; runner pods use GitLab/job interfaces. Flux deployment
does not move those data services into Kubernetes or recover their contents.


[![GitLab's Tier 1 data VMs and independent service boundaries](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg)](../../architecture/generated/software-delivery/GitLabReferencePlacement.svg)

*Figure: Gitaly, PostgreSQL and Redis retain separate roles. The GitLab VM option has its own lifecycle.*
In SkyView, open [HomelabDeliveryReferenceConfigurations.sysml](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml)
and select **Development | GitLab and external data services**.

## Inspect accepted revisions

On **the independent authorized execution host**, from **`<prefix>-tier-1/`**, initialize local inputs:

```bash
bash scripts/init-local-files.sh --setup flux-maintenance
```

Set the exact Tier 1 kubeconfig/context in `ansible/group_vars/flux_maintenance.yml`.
For inspection select `flux_maintenance_operation: inspect` and run:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/flux-maintenance.yml \
  -e @ansible/group_vars/flux_maintenance.yml -e flux_maintenance_action=apply
```

Inspect is read-only to the cluster and exports private
`secrets/flux-maintenance/accepted-revisions.json`. Record source URLs, exact accepted commits,
application suspension and intended workload health. Render mode alone writes the proposed operation
without reading cluster state. Do not mistake that proposal for accepted revisions.

## Prepare independent custody

Before source advancement, retain actual Git commits and pinned artifacts outside the recovering
services. Use the accepted revision record above and three independently checked-out repositories.
The artifact lock binds all three approved source commits and names actual retained files; export
copies/checksums them. Its independently retained digest protects configuration as well as artifacts.
Protect packages containing encrypted inputs and retain decryption keys separately.

The reviewed `lock.json` uses paths relative to its own directory, for example:

```json
{
  "sources": {
    "platform": "REPLACE_WITH_APPROVED_BOOTSTRAP_COMMIT",
    "tier1-platform": "REPLACE_WITH_APPROVED_PLATFORM_COMMIT",
    "tier1-applications": "REPLACE_WITH_APPROVED_APPLICATION_COMMIT"
  },
  "files": [{"path": "charts/accepted-chart.tgz", "sha256": "REPLACE_WITH_APPROVED_64_HEX_SHA256"}]
}
```

Include all needed chart/image/tool archives, not just metadata. Keep its independently approved
SHA-256 as `flux_maintenance_artifact_lock_sha256` and retain it separately from the package.

From **`<prefix>-tier-1/`** on the external host, fill the paths and approved commit as environment
variables before executing this example. `RECOVERY_PACKAGE_NEW` names a new independent destination;
`ARTIFACT_LOCK` names the reviewed JSON artifact lock:

```bash
python3 scripts/flux-recovery.py export \
  --record secrets/flux-maintenance/accepted-revisions.json \
  --repository "platform=$BOOTSTRAP_REPOSITORY" \
  --repository "tier1-platform=$PLATFORM_REPOSITORY" \
  --repository "tier1-applications=$APPLICATION_REPOSITORY" \
  --replace "tier1-platform=$APPROVED_PLATFORM_COMMIT" \
  --artifacts "$ARTIFACT_LOCK" --output "$RECOVERY_PACKAGE_NEW"
```

Export bundles the actual source commits and copies/checksums every selected artifact file. Retain
the receipt, custodians, artifact lock, independent source URLs and a clean-host retrieval/verification
result. A successful local export does not prove the independent storage or outage retrieval works.
For a bootstrap update replace `platform` explicitly; never repoint an application promotion credential.

## Serve accepted recovery sources

On **the recovered independent bootstrap host**, from **`<prefix>-tier-1/`**:

```bash
bash scripts/init-local-files.sh --setup flux-recovery-git
```

Edit `ansible/group_vars/flux_recovery_git.yml`: retained package path, independently approved
artifact-lock SHA-256, original application branch and three distinct source SSH public keys.
Verify the host's private SSH identity through independent custody and retain its `known_hosts` pin.
Run the native local recovery server recipe; it uses become on this host:

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/flux-recovery-git.yml \
  -e @ansible/group_vars/flux_recovery_git.yml
```

The role verifies/restores root-owned bare bundles and serves each key only its selected
`git-upload-pack`, with forced commands, `git-shell` and no forwarding. It replaces that recovery
account's authorized keys and preserves existing SSH/firewall policy. Commission permitted Tier 1
node/API connectivity explicitly; no broad firewall rule is added.
Existing SSH `AllowUsers` / `AllowGroups` restrictions may require adding the `flux-recovery` service
identity through the owning bootstrap/host-security configuration. Qualify that specific identity and
firewall path there; the recovery role intentionally does not weaken SSH or network policy.

Use `ssh://flux-recovery@<bootstrap>/srv/flux-recovery/platform.git`, `tier1-platform.git` and
`tier1-applications.git` as the three independent source URLs, with separate read-only private keys
and pinned host trust. Bootstrap/platform remain exact accepted commits. This works before GitLab,
Harbor, Spinnaker or Kubernetes exists. The package's artifact files still need accepted offline
intake/registry loading before node pulls; serving Git does not serve container images.
Private keys, Terraform state and service-data backups retain their independent custody paths.

## Advance an approved platform revision

Spinnaker upgrades use the dedicated backup/staging entry point below before source advancement.
[Upgrade Spinnaker](#upgrade-spinnaker).

1. Render the selected native payload and review its actual diff, lifecycle Job revisions and pins.
   Follow the manual signed-commit/push policy and retain a product-compatible rollback plan.
2. Export the candidate custody package above. Set `flux_maintenance_operation: advance`,
   `flux_maintenance_source: tier1-platform`, the exact `flux_maintenance_revision`,
   `flux_maintenance_recovery_directory`, independently approved artifact-lock SHA-256, and only then
   set approval/custody acknowledgements.
3. Populate `flux_maintenance_health_checks` with affected Kustomizations/HelmReleases and required
   conditions. Unrelated Ready resources do not establish this update's health.
4. Run the maintenance playbook with `flux_maintenance_action=render`, inspect
   `secrets/flux-maintenance/proposed-change.json`, then run the same inputs with
   `flux_maintenance_action=apply`.

The role verifies the package before updating the source and waits for exact source/root revision
and explicit affected health. Bootstrap `platform` stays immutable unless separately approved;
Flux's `flux2` HelmRelease upgrades through `platform-base` in the platform source.
This route requires no Spinnaker. It still requires independently reachable approved Git/artifacts.
For a separately approved bootstrap `platform` change, also set
`flux_maintenance_canary_sha256` to the accepted `cluster_platform_flux_canary_sha256` value.
The maintenance role checks the reconciled canary before accepting that revision.

On failure, keep the affected source/consumers fenced and inspect the actual revision/conditions.
Do not advance another revision to hide a failed migration. A Git revert cannot reverse database
schema changes; follow [the upgrade gate](01-hosting/maintenance.md#upgrade-gate).

## Upgrade Spinnaker

Run on **the independent Tier 1 execution host**, from **`<prefix>-tier-1/`**. This path supports
nondecreasing MySQL 8.4 LTS and Redis 8.2 patch versions. Other database series need a separately
implemented native migration.

1. Retain the accepted current `spinnaker-manifests.yml`, its independently accepted SHA-256 and
   private credentials outside the renderer's output directory. In
   `ansible/group_vars/delivery_platform.yml`, set the current installation and target inputs.

   ```yaml
   delivery_platform_spinnaker_lifecycle: upgrade
   delivery_platform_spinnaker_upgrade_from: /retained/delivery/current/spinnaker-manifests.yml
   delivery_platform_spinnaker_upgrade_from_sha256: <accepted-current-manifest-sha256>
   delivery_platform_kubeconfig: /secure/tier1.kubeconfig
   delivery_platform_context: tier1
   ```

   Preserve accepted namespace, claim, certificate and credential identities. Select the target
   product pins through the normal native inputs.

2. Render the target and generated upgrade play from **`<prefix>-tier-1/`**.

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     ansible/playbooks/deployment/delivery-platform.yml \
     -e @ansible/group_vars/delivery_platform.yml \
     -e @secrets/delivery-platform.yml --ask-vault-pass -e delivery_platform_action=render
   ```

   Review the generated `spinnaker-flux-upgrade.yml` and platform payload. Its backup tools,
   configuration and Secret references come from the accepted current installation.

3. Approve/commit the private platform payload and retain its independent configuration/artifact
   package. Restrict cluster-payload changes to the selected delivery component. Set the following
   fields in `ansible/group_vars/delivery_platform.yml` using that accepted revision and package.

   ```yaml
   spinnaker_upgrade_operation: apply
   spinnaker_upgrade_revision: <accepted-platform-configuration-commit>
   spinnaker_upgrade_source_checkout: /retained/platform-configuration
   spinnaker_upgrade_recovery_directory: /retained/accepted-recovery-package
   spinnaker_upgrade_artifact_lock_sha256: <accepted-artifact-lock-sha256>
   ```

   Keep the checkout at that exact clean commit. The upgrade pauses all `tier1-platform` source
   consumers and stops only the selected Spinnaker Deployments and backup CronJob. It retains other
   service configuration and original suspension states.

4. Run the generated entry point from **`<prefix>-tier-1/`**. This command uses the default output
   directory; use the generated file under the selected `delivery_platform_output` if customized.

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     secrets/delivery-platform/spinnaker-flux-upgrade.yml \
     -e @ansible/group_vars/delivery_platform.yml \
     -e @secrets/delivery-platform.yml --ask-vault-pass
   ```

   The native flow verifies the current runtime, drains writers, exports with accepted-current
   tools, imports SQL into an isolated server and checks Redis RDB integrity. It stores an independent
   restic snapshot, restores that exact snapshot and compares both exports before creating the
   immutable source/target-bound receipt. Source advancement follows this verified recovery point.

   The controller then stages the accepted source paused, installs its suspended reconciliation
   graph, retains exact new resource UIDs and resumes against the completed backup Job UID and
   dependency health. The backup gate precedes changed database runtimes, schema and workloads.

5. Retain `upgrade-<operation-id>/verified-backup.json`, `scope-receipt.json`, snapshot/Job identities
   and exact revision/health results beneath the selected output directory. On failure, correct the
   reported condition and rerun the same generated play with the same accepted inputs. Existing
   checkpoints are revalidated while the source/writers stay fenced.

For backup-only operation, append `-e spinnaker_upgrade_operation=backup` to Step 4. This is also the
entry point's default when the variable is omitted; it leaves source/writers fenced after verified
backup. For unattended execution, supply the accepted Vault identity in place of `--ask-vault-pass`.
Git rollback does not reverse database migrations. Record native runtime/CSI and recovery-point
qualification separately from rendered manifests and API-double tests.


[![Spinnaker services, retained stores and the separate NAS backup repository](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg)](../../architecture/generated/software-delivery/SpinnakerRuntimeAndRecovery.svg)

*Figure: Application state resides in MySQL and Redis. Backup exports must reach the independently recoverable
NAS repository.*
In SkyView, open [HomelabDeliveryReferenceConfigurations.sysml](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryReferenceConfigurations.sysml)
and select **Tier 1 Delivery | Spinnaker runtime and file recovery**.

## Operate promotions and pipeline definitions

First installation and credential-boundary adoption follow the ordered deployment procedure.
It supplies the authority namespace, encrypted Secrets, native admission policy, initial application
and Gate import/adoption commands.
[Promotion setup and adoption](../deployment/stage-07-delivery/procedures/flux-platform.md#promotion-and-acceptance).

1. In **`<prefix>-tier-1/`**, edit `ansible/group_vars/delivery_promotion.yml` for the accepted
   application policy, digest-pinned worker image, roles, HTTPS endpoints and explicit egress.
   Retain stable pipeline IDs. Edit `secrets/delivery-promotion.yml` with `ansible-vault edit` for
   private input changes. Its `delivery_promotion_credentials` maps exact Secret names to
   `stringData` fields. Git/signing/ticket keys remain independently recoverable.

2. Render the changed policy/resources and stable pipeline definitions from **`<prefix>-tier-1/`**.

   After a generated refresh, first compare the preserved project-owned
   `pipelines/flux-promotion.yml.j2` with the current upstream template. Merge its secretless client
   changes while retaining project integration stages and stable IDs. Updated worker/role code alone
   cannot make a retained credential-bearing pipeline work with the new admission/revocation boundary.
   [Pipeline diff and adoption](../deployment/stage-07-delivery/procedures/flux-platform.md#1a-adopt-the-current-pipeline-template-after-refresh).

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     ansible/playbooks/deployment/delivery-promotions.yml \
     -e @ansible/group_vars/delivery_promotion.yml \
     -e @secrets/delivery-promotion.yml --ask-vault-pass -e delivery_promotion_action=render
   ```

   Review the platform export and its SOPS-encrypted Secrets, approve/reconcile it through the
   platform-maintenance workflow, then verify authority readiness. Client DNS and authority egress
   must reach the actual API, Git, Gate and native HTTPS Fiat endpoints. Retain the public authority
   CA at `delivery_promotion_authority_ca_file` on the controller.
   Adoption also requires publication of the updated native Spinnaker payload and its hardened Orca
   profile; follow the linked deployment handoff before retiring the previous credential path.
   Verify the Gate Ingress keeps `spinnaker-authenticated-identity` attached and direct service access
   remains confined to the accepted ingress/private services. Requalify forged `X-Spinnaker-*`
   identity/account header denials after ingress or authentication changes.

3. Import the reviewed definitions from **`<prefix>-tier-1/`** using the private operator Gate session.

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     ansible/playbooks/deployment/delivery-promotions.yml \
     -e @ansible/group_vars/delivery_promotion.yml \
     -e @secrets/delivery-promotion.yml --ask-vault-pass -e delivery_promotion_action=import
   ```

   Existing credential-bearing installations use the deployment procedure's `adopt` path first.
   It applies a Gate execution fence, verifies replacement authority and hardened Orca rollouts, revokes the old bot
   token through GitLab CE, stops old Jobs/orphan Pods and removes client Git/signing Secrets. Correct a failed
   step and rerun with the same inputs while the fence remains applied.

4. Request the immutable image digest, application configuration SHA, release ID and compatibility
   evidence through the saved promote/rollback pipeline. Review its exact diff, destination, base
   and candidate commit before an authorized manual judgment. Secretless Jobs call the HTTPS
   authority, which verifies the expiring execution-bound HMAC ticket, actual Orca judgment actor
   and live Fiat role before publishing and observing the exact release.

5. Record execution/actor, accepted policy and diff, candidate Git commit and exact Flux/target health.
   A changed delivery head, changed policy or expired ticket needs a fresh preview and judgment.
   Retry the same candidate to resume observation. Supersession fails. Rollback creates another
   approved signed application change with compatible data expectations.

One authorized judgment and possible requester/approver role overlap remain part of the contract.
Platform, pipeline, GitLab, cluster and identity administrators retain auditable privileged recovery
authority. Native stage-context patches and restarts are checked again by the isolated credential
holder. Installed Gate/Fiat authorization, admission denials and credential retirement need live
qualification in addition to mocked API and local Git tests.
[Selected approval controls and denial cases](../reference/spinnaker-approval.md).

## Suspend and recover applications

1. Select `flux_maintenance_operation: suspend`, the exact source and its independent kubeconfig.
   The role discovers live inventories, ownership labels, source consumers and dependencies. It saves
   original UIDs and suspension values in `secrets/flux-maintenance/scope-receipt.json` before changes.
   Controlling ancestors pause first, followed by descendant Kustomizations and HelmReleases.
   Temporary native Flux reconcile annotations protect children against parent writes.
   The scope includes every consumer of that source. Component-root selectors are unsupported because
   a source ref change can reach all of them. Select product writers independently in the next step.
2. Add product writers requiring shutdown to `flux_maintenance_writers` using their API version,
   kind, namespace and name. The role verifies live inventory ownership, retains replicas/suspension
   values, and stops the selected Deployments, StatefulSets, Jobs or CronJobs. A suspended CronJob can
   have running Jobs, so select those Jobs too. Continue only when the role's drain checks succeed.
3. Use `stage-paused` with the accepted full commit and independent custody package when selecting
   recovery configuration. It requires a complete, still-paused receipt before changing the source.
   `recover` is a compatibility alias for this operation. `advance` refuses a suspended root or
   controlling ancestor before source mutation.
   An upgrade entry point must verify its retained backup first, stage the accepted graph with every
   child still suspended, then run `suspend` again to capture its new inventory and dependencies.
   Changing only the parent's graph cannot fence existing active children.
4. Perform [product restoration](06-resilience/recovery/tier-1-products.md), including writer and
   stale execution fencing. Supply its completed verification Jobs in `flux_maintenance_resume_checks`
   with `api_version: batch/v1`, `kind: Job`, namespace, name and the observed Job UID. Recovery
   acknowledgements alone cannot satisfy this gate.
5. Select `resume`. For applications, also select the independently accepted branch-head commit and
   original `flux_maintenance_application_branch`. The role checks the source revision while paused,
   verifies the completed Jobs, restores stopped writers and resumes native dependencies before their
   dependents. A failed resume reestablishes fences and retains the original values for retry.

Suspension waits for reported reconciliation and pending Helm operations to drain. It does not cancel
an operation already underway. Interrupted suspension keeps its preparing receipt. Rerun it to capture
children created by a draining parent, preserving previously recorded states. Changed resource UIDs
require investigating the selected replacement before proceeding.

Unrelated descendants remain active while shared controlling ancestors provide the required fence.
Previously suspended resources stay suspended, retaining a
native reconcile protection annotation so a parent cannot overwrite their intentional pause. Remove
that protection only when deliberately returning that resource to its declared Git state. Restore
verification Jobs must belong to the selected recovery run. Keep the receipt independently for audit.

For a newly commissioned root created paused, the approved recovery plan can select its exact captured
UID in `flux_maintenance_resume_suspended_uids`. The default empty list preserves intentional pauses.
The selected GitRepository retains reconcile protection after a ref change so a controlling parent
cannot rewind its accepted revision. Adopt that reference in its declared owner before removing the
temporary protection. The receipt retains the original source policy for review.

Controller-model tests exercise descendant activity and parent overwrites. Live controller, Helm,
writer-drain and recovery qualification remains part of the installation's acceptance record.

## Choose another task

| Task | Procedure |
| --- | --- |
| Fresh platform/bootstrap | [Flux installation](../deployment/stage-07-delivery/procedures/flux-platform.md) |
| Existing-resource transfer | [Flux adoption](../deployment/stage-07-delivery/procedures/flux-adoption.md) |
| Live acceptance and outage tests | [Acceptance matrix](../deployment/stage-07-delivery/procedures/flux-platform.md#promotion-and-acceptance) |
| Product data and total Tier 1 recovery | [Tier 1 recovery](06-resilience/recovery/tier-1-products.md) |
| GitLab data backups | [GitLab data](06-resilience/backups/gitlab-data.md) |
| Standalone GitLab | [VM backup/restore](../deployment/stage-09-development/step-1b-source-control-vm.md) |
| Credentials / identities | [Secret handling](03-cryptography/secret-handling.md) / [Identity](04-identity.md) |

Record accepted revisions, custody receipt, checks and measured recovery results in the project
deployment record. Source/render checks are distinct from live authorization, data recovery and HA.
