# Ansible recipes

Playbooks are recipes; roles implement reusable configuration. Deployment and
maintenance compose the same roles without owning separate inventories or state.

<a id="table-of-contents"></a>

## Find a task

- [How is maintenance run on an existing service?](#choose-a-recipe)
- [How is only the issuing CA inspected?](#inspect-the-issuer)
- [Which recipe owns each operation?](#recipe-map)
- [Does maintenance upgrade products or roll back failures?](#maintenance-boundaries)

<a id="choose-a-recipe"></a>

## How is maintenance run on an existing service?

**Work from:** the owning tier's repository root; never Shared.
**Prerequisites:** existing hosts, tier-local inventory/inputs, approved SSH/sudo and control-node tooling.

1. Choose the setup and maintenance scope from the table below. Switch to its owning tier.
2. Review `ansible/inventory/hosts.yml`, `ansible/group_vars/all.yml` and the setup's
   `ansible/group_vars/<setup>.yml`; keep the accepted inputs and any environment overlay.
3. Run the selected recipe. For Tier 0 directory health checks:

Run from **`<prefix>-tier-0/`** on the protected execution host.

```bash
bash scripts/deploy.sh foundation --recipe maintenance
```

4. Check the service result and protected logs before expanding the maintenance scope.

**Expected:** this example runs directory checks, not Terraform. Other recipes can change
configuration or restart services; their scope is listed below. Use `--env test` only for
an already configured test environment. Maintenance rejects `--plan-only`, `--terraform-only`
and `--destroy`; its precheck does not require Terraform.

The wrapper supplies the same inventory, ordered group vars, roles path, and
precheck as deployment. Direct `ansible-playbook` execution is valid with those
same inputs; see [command reference](../../08-reference/repository-scripts.md).

**Stop/rollback:** investigate the first failure before retrying. No generic undo exists;
restore approved configuration using the product's runbook. Normal deployment without
`--recipe maintenance` provisions through Terraform; `--ansible-only` skips that provisioning.

<a id="inspect-the-issuer"></a>

## How is only the issuing CA inspected?

**Work from:** Tier 0 root, with existing `foundation` and `issuer.yml` inputs.

1. Review `ansible/group_vars/issuer.yml` and the `issuing_ca` inventory group.
2. Run the read-only service/configuration/API checks:

   Run from **`<prefix>-tier-0/`** on the protected execution host.

   ```bash
   bash scripts/deploy.sh foundation --recipe maintenance --playbook maintenance/openxpki.yml --ansible-vars ansible/group_vars/issuer.yml
   ```

3. Expect running issuer services, valid native configuration and a successful local API ping.
   On failure, preserve logs and follow [issuer recovery](../03-cryptography/issuer-recovery.md);
   inspection never initializes or activates a token.

The override selects only a tier-local recipe; it creates no new Terraform root/state owner.
Initial deployment uses the separate [issuer procedure](../../03-deployment/stage-02-trust/procedures/issuer.md).

<a id="recipe-map"></a>

## Which recipe owns each operation?

Paths are relative to the tier's `ansible/playbooks/`. Legacy `<setup>.yml`
entry points import the deployment recipe using native `import_playbook` [1].
Tier 0 standalone `proxmox-hosts.yml` and opt-in co-hosted signing `ingress.yml` retain their dedicated entry
points; they are not registered Linux VM setups in the shared deployment helper.
For the first Proxmox run, follow [host-management setup](README.md) before selecting a host task.
The signing play is a gated backend renderer, not a service, VIP or HA installer.

| Tier / setup | Deployment recipe | Maintenance recipe and scope |
| --- | --- | --- |
| 0 / physical Proxmox hosts | Host firmware commissioning in [Foundation Step 11](../../03-deployment/foundation/proxmox/step-11-host-security.md) | `maintenance/proxmox-boot-security.yml`: native inspection-package preparation or read-only Secure Boot/local TPM 2.0 proof; no firmware changes or reboot |
| 0 / existing VM hardware | `deployment/proxmox-guest-security.yml`: native API inspection and guarded addition of a missing TPM 2.0 | [Boot/TPM maintenance](proxmox-guest-security.md): preserves EFI, existing TPM and all other hardware; no guest SSH or Terraform provisioning |
| 0/1/2 / selected Linux guests | `deployment/guest-boot-security.yml`: native guest inspection tools and actual Secure Boot/TPM proof | [Guest acceptance](proxmox-guest-security.md#prove-the-controls-inside-a-managed-linux-guest): normal owning inventory/SSH/become; no boot/TPM mutation |
| 0 / `foundation` | `deployment/identity-freeipa.yml` | `maintenance/foundation.yml`: read-only directory service/API checks |
| 0 / `foundation`, issuer override | `deployment/openxpki.yml` | `maintenance/openxpki.yml`: read-only service/configuration/API checks |
| 0 / issuer preparation | `deployment/openxpki-repository.yml`: verify the approved repository and list package candidates; `deployment/openxpki-portal-request.yml`: controller CSR from the existing portal key | [Stage 2](../../03-deployment/stage-02-trust/README.md): approve exact package pins before installation, replace temporary portal TLS after issuance works |
| 0 / issuer, explicit same-key provider migration | `deployment/openxpki-pkcs11-migrate.yml`: guarded prepare/apply/rollback | [Provider migration](../03-cryptography/hardware-migration.md#same-key-provider-rebind): planned outage, fresh independent recovery and unchanged CA identity/history; separate from routine convergence |
| 0 / issuer, explicit custody | `deployment/openxpki-bundle.yml` (controller), `deployment/openxpki-key.yml` | `maintenance/openxpki-backup.yml` and `maintenance/openxpki-restore.yml`: separately approved recovery operations |
| 0 / `syslog` | `deployment/foundation-logging.yml` | `maintenance/syslog.yml`: baseline and isolated receiver convergence; no package upgrades, evidence/queue deletion or retention changes |
| 0 / `vault` | `deployment/vault-vm.yml` | `maintenance/vault.yml`: reconcile existing role configuration |
| 0 / `vault`, independent signing environment | `deployment/vault-vm.yml` with explicit OpenBao inputs; `deployment/openbao-signing.yml` after original initialization | [Signing API](../../03-deployment/stage-06-secrets/step-11b-openbao.md): scoped keys/clients, audit and independent recovery; never migrates Vault |
| 0 / `hsm` | `deployment/hsm-gateways.yml`; explicit `hsm-issuer.yml`/`hsm-token.yml` for original-key binding | `maintenance/hsm.yml`: baseline/provider reconciliation; `deployment/hsm-inspect.yml`: read-only provider check, no key rotation |
| 0 / `hsm`, optional remoting | `deployment/hsm-remote.yml`, `hsm-remote-client.yml` | `hsm-remote-check.yml`: explicit original-key identity/signature checks; [native transport](../../03-deployment/stage-02-trust/procedures/pkcs11-remoting.md) |
| 0 / `immutable-template` | `deployment/immutable-template.yml` | Existing builder recipe, with its current gates |
| 0 / `template-refresh` | `deployment/template-refresh.yml` | Existing refresh recipe; replacement remains explicitly enabled |
| 2 / `edge` | `deployment/edge-proxy.yml` | `maintenance/edge.yml`: proxy configuration |
| 2 / public HTTPS, opt-in | `deployment/public-certificate-schedule.yml` (controller) | `maintenance/public-certificates.yml`: native public ACME renewal and validated proxy reload |
| 2 / `cache` | `deployment/outbound-cache.yml` | `maintenance/cache.yml`: cache configuration, no playbook-driven failover exercise |
| 1 / `development` | `deployment/source-control-vm.yml` | `maintenance/development.yml`: existing source-control role |
| 1 / `podman-runner` | `deployment/podman-runner.yml` | `maintenance/podman-runner.yml`: runner configuration |
| 1 / `intake` | `deployment/intake.yml`: install policy/runtime, no acquisition | `maintenance/intake.yml`: run configured verification/scanning/publication through the serialized service |
| 1 / `observability` | `deployment/telemetry-hosts.yml`: complete VM products | Reapply that deployment with `--ansible-only` for ordered product configuration; legacy `maintenance/observability.yml` retains host-baseline scope |
| 2 / `lab` | `deployment/lab-vms.yml` | `maintenance/lab.yml`: host baseline |

Cluster applications use separate native recipes, not Linux Terraform setup names.
Run them from the owning tier root with its Ansible configuration, local inputs and
explicit kubeconfig. Their default action is offline `render`; `apply` is explicit.

| Working tier | Native application recipe | Authoritative guide |
| --- | --- | --- |
| 0, 1, 2 | `deployment/cluster-platform.yml` | [Kubernetes basic platform](../../03-deployment/stage-04-kubernetes/README.md#step-2-establish-the-basic-platform); tier-local inputs, Shared execution |
| 0, 1, 2 | `deployment/cluster-security-logging.yml` | [Protected cluster-source collection](../../03-deployment/stage-04-kubernetes/procedures/security-logging.md) |
| 0 | `deployment/control-applications.yml` | [Identity](../../03-deployment/stage-05-identity/README.md), [Secrets](../../03-deployment/stage-06-secrets/README.md) |
| 1 | `deployment/delivery-platform.yml` | [Delivery](../../03-deployment/stage-07-delivery/README.md) |
| 1 | `deployment/observability-platform.yml` | [Observability](../../03-deployment/stage-08-observability/README.md) |
| 1 | `deployment/development-platform.yml` | [GitLab and runners](../../03-deployment/stage-09-development/procedures/gitlab.md) |
| 2 | `deployment/lab-environment.yml` | [Bounded application](../../03-deployment/stage-10-lab-environments/step-3a-application.md) |
| 2 | `deployment/workload-telemetry.yml` | [Scoped application telemetry](../../03-deployment/stage-10-lab-environments/step-5b-telemetry.md) |

Tier 0's `deployment/infrastructure-monitoring.yml` instead targets an explicitly
prepared host outside observed clusters; use the [independent monitoring guide](../../03-deployment/stage-06-secrets/procedures/independent-monitoring.md).
Tier 0's control-application recipe also owns the guarded
[Kubernetes API SSO operation](../../03-deployment/stage-05-identity/procedures/kubernetes-sso.md),
which uses the selected target tier's plan and credentials, not Helm.

Reconcile the same release with the same values owner; do not run direct apply and
a GitOps controller against the same objects simultaneously. Stateful upgrades,
schema migrations and restores require the product's separate acceptance runbook.

The [domain catalog](../../08-reference/capabilities/README.md#foundational-capabilities) maps these variants to
the platform architecture and deployment stages. A stage can combine Terraform, Ansible, GitOps,
and manual procedures; it is not an Ansible playbook that deploys everything.

<a id="maintenance-boundaries"></a>

## Does maintenance upgrade products or roll back failures?

Configuration reconciliation can install missing packages and restart services
through existing handlers. It is not necessarily read-only, zero-downtime, or
a product upgrade procedure. Review configured versions and backups first.
Service recipes run serially where appropriate, but that alone does not provide
application-aware rolling upgrades or failover.

No new automatic major upgrades, database migrations, Vault unseal, HSM key
replication, or root ceremonies are introduced. Keep those in approved service
runbooks. Refresh updates kit automation and can replace edited legacy playbooks with backups;
review the [refresh ownership rules](../../04-development/generated-repositories.md#refresh-and-local-ownership)
and compare local changes before running the updated recipes.

## References

1. [Ansible import_playbook](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/import_playbook_module.html)
