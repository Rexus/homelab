# Tier 0

Tier 0 owns Proxmox, network and storage control, all VM templates, and the
trust services beneath the platform. It must remain recoverable without
Tier 1 or Tier 2. Start here for a new installation.

## Table of contents

- [Deployment order](#deployment-order)
- [Getting started](#getting-started)
- [Navigation](#navigation)
- [Repository structure](#repository-structure)

## Deployment order

Begin with the [Foundation steps](../../deployment/foundation/README.md):
first manual Linux template, then the
[bootstrap execution host](../../deployment/foundation/bootstrap/README.md), then template adoption/publication.
The bootstrap guide covers local tools, artifacts, Proxmox CA/API access and repository generation;
record [project conventions](../../development/project-documentation.md#start-with-project-values) there.
Verify the foundation,
then follow the [numbered capability stages](../../deployment/README.md), beginning
with [Software intake](../../deployment/stage-01-software-intake/README.md).
Each stage's README explains its numbered steps with diagrams and acceptance checks;
options branch from the relevant decision and return to the main path.

| Stage | Tier 0 responsibility | Walkthrough |
| --- | --- | --- |
| **1: Software intake** | Configure approved consumers; Tier 2 owns the ordinary proxy/cache | [Software intake](../../deployment/stage-01-software-intake/README.md) |
| **2: Cryptographic trust** | Offline root and online issuer; optional hardware protection and approved Tier 0 consumers of verified intake | [Trust](../../deployment/stage-02-trust/README.md) |
| **3: Protected logging** | Independent collector, protected evidence and offline inspection | [Logging](../../deployment/stage-03-logging/README.md) |
| **4: Kubernetes** | Control-cluster lifecycle, basic platform, node/API logging and recovery | [Kubernetes](../../deployment/stage-04-kubernetes/README.md) |
| **5: Identity** | Dedicated FreeIPA pair and Keycloak/OIDC on the accepted cluster | [Identity](../../deployment/stage-05-identity/README.md) |
| **6: Secrets** | Vault, audit and recovery; supporting NetBox, Headlamp and independent alerts | [Secrets](../../deployment/stage-06-secrets/README.md), [monitoring](../../deployment/stage-06-secrets/procedures/independent-monitoring.md) |
| **7: Delivery** | Retain independent Flux/recovery; Tier 1 selects its application controller | [Delivery](../../deployment/stage-07-delivery/README.md) |
| **8: Observability** | Own Proxmox/BMC collectors and credentials; export approved metrics/evidence copies to Tier 1 | [Infrastructure monitoring](../../deployment/stage-08-observability/step-13-infrastructure-monitoring.md) |
| **9: Development platform** | Install the dedicated runner and Vault CI policy; hand over original state with explicit CI trust | [Development platform](../../deployment/stage-09-development/README.md) |
| **10: Lab environments** | Approve bounded infrastructure requests; an automated allocator is not supplied | [Lab environments](../../deployment/stage-10-lab-environments/README.md) |

Decide on [HA](../../deployment/foundation/proxmox/step-1b-cluster-ha.md), then activate
[guest VNets](../../deployment/foundation/proxmox/step-1c-sdn.md) before the first template.
Protect access and backups from the first step; the
[support map](../../reference/implementation-support.md) identifies automation and remaining integration.

## Getting started

**Templates before managed VMs.** One manual Linux template creates the bootstrap
VM first; the [bootstrap guide](../../deployment/foundation/bootstrap/README.md)
prepares the execution host before API publication.

Run from **`<prefix>-tier-0/`**.

```bash
bash scripts/proxmox-templates.sh init
```

Follow [Foundation Steps 4-10](../../deployment/foundation/README.md#step-4-configure-the-template-catalog)
to configure, adopt/publish, apply and qualify images and recovery. Tier 0 approves references in the
[shared catalog](../../reference/template-catalog.md); other tiers consume them.
Verified existing templates are valid. No hosted CI or cluster is required.
Later changes use [template maintenance](../../operations/01-hosting/templates/template-lifecycle.md#local-workflow).

After templates, accept [software intake](../../deployment/stage-01-software-intake/README.md),
then establish [cryptographic trust](../../deployment/stage-02-trust/README.md), retaining local journal/audit
records and independent recovery custody. Next deploy [foundational syslog](../../deployment/stage-03-logging/README.md)
with the Tier 0 `syslog` setup. Prepare storage/TLS before installing its isolated
receiver, then follow its producer, NAS checkpoint and independent-backup recipes.
NAS snapshots/access custody and live acceptance remain commissioning gates; HA is a separate selection.
After protected logging is accepted, initialize the Kubernetes control cluster:

Run from **`<prefix>-tier-0/`**.

```bash
bash scripts/kubernetes-cluster.sh init
```

Follow the numbered [Kubernetes actions](../../deployment/stage-04-kubernetes/README.md)
to configure, plan, deploy and accept the cluster. The [common cluster reference](../../deployment/stage-04-kubernetes/procedures/kubernetes.md)
and [Talos implementation](../../deployment/stage-04-kubernetes/procedures/talos-terraform.md) explain details.
The [Identity actions](../../deployment/stage-05-identity/README.md)
deploy the separate FreeIPA pair. Linux setup commands use tier-local inventory
and state; they do not bootstrap Kubernetes or install cluster services.
Replace `homelab` in paths if another prefix was selected.

<a id="find-your-way"></a>

## Navigation

| Need | Guide |
| --- | --- |
| Dependencies, readiness checks, recovery | [Deployment stages](../../deployment/README.md) |
| Target placement and certificate trust | [Control platform design](../../reference/capabilities/03-reference-platform.md) |
| Network/VLAN choices and policy | [Network map](../../reference/capabilities/05-networking/README.md) |
| File locations and commands | [Code map](../../development/code-layout.md), [scripts](../../reference/repository-scripts.md) |
| Ownership and future workload requests | [Infrastructure control](../../reference/capabilities/04-hosting/02-provisioning.md) |

## Repository structure

- `terraform/deployments/`: runnable deployments and local inputs
- `terraform/modules/`: infrastructure building blocks owned by this tier
- `ansible/`: inventory, group vars, playbooks, and service roles
- `templates/`, `packer/`, `ci/`: image recipes, optional builds, publication jobs
- `clusters/tier0/`: optional project GitOps definitions; native installers live in `ansible/roles/`
- `scripts/`: template/cluster commands and entry points to shared Linux helpers
