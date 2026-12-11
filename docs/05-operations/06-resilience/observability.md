# Observability operations

Operate diagnostics, infrastructure health and scoped telemetry. Protected originals
remain under [protected logging](protected-logging.md); search projections have separate retention.

<a id="figure-observability-operating-scope"></a>

[![Separate metrics, search and diagnostic readers in Services KaaS](../../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg)](../../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg)

**IaC / Integration:** *Figure: Grafana, OpenSearch Dashboards and Netdata each have a separate authorization scope and
backend. Grafana keeps its own database.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../architecture/models/trust-and-evidence/ObservabilityProductArchitecture.sysml)
and select **Observability | Authorized readers**.

<details>
<summary>Operating reference with placement and replica counts</summary>

[Kubernetes observability placement and persistence](../../08-reference/diagrams/observability-operations.svg)

**IaC / Integration:** Placement of the Kubernetes signal, query, database and diagnostic workloads.
Backend boxes aggregate native members and their attached persistence; replica counts alone are not availability evidence.
Grafana queries through `metrics-query` and uses its own PostgreSQL database; Dashboards queries OpenSearch.
The [signal paths](#signal-paths) distinguish the read and write endpoints and the diagnostic bridge.
In **`<prefix>-tier-1/`**, [platform inputs](../../../tier-1/ansible/group_vars/observability_platform.yml.example),
[release composition](../../../tier-1/ansible/roles/observability_platform/templates/releases.yml.j2),
[database resources](../../../tier-1/ansible/roles/observability_platform/templates/grafana-database.yml.j2) and the
[installer](../../../tier-1/ansible/playbooks/deployment/observability-platform.yml) own this scope.
[Netdata values](../../../tier-1/ansible/roles/observability_platform/templates/netdata-values.yml.j2)
enable node/state collection only in the `netdata-1` release; the metric bridge is selected by its allowlist.
The [collector](../../../tier-1/ansible/roles/observability_platform/templates/collector-config.yml.j2),
[query proxy](../../../tier-1/ansible/roles/observability_platform/templates/query-values.yml.j2) and
[bridge](../../../tier-1/ansible/roles/observability_platform/templates/bridge-values.yml.j2) define the signal paths.
The [VM selection](#figure-observability-vm-operations) replaces these Kubernetes workloads.
[Tier 0 infrastructure collection](../../03-deployment/stage-08-observability/step-13-infrastructure-monitoring.md),
[optional protected-log projections](../../03-deployment/stage-08-observability/step-14b-protected-log-search.md) and
[database backups](backups/postgresql.md) retain separate inputs and acceptance.

</details>

**Design:** [Observability](../../08-reference/capabilities/11-operations/03-observability.md).
**Install and acceptance:** [Stage 8](../../03-deployment/stage-08-observability/README.md).

## Table of contents

- [Signal and query paths](#signal-paths)

- [Find the configuration](#find-the-configuration)
- [Reconcile dedicated VMs](#how-are-dedicated-vms-reconciled)
- [Maintain VM diagnostics](#how-are-vm-diagnostics-maintained)
- [Render and apply Kubernetes configuration](#how-is-accepted-configuration-reapplied)
- [Choose maintenance or recovery](#which-maintenance-or-recovery-task-applies)

## Find the configuration

In **`<prefix>-tier-1/`**, edit the inputs for the selected runtime:

| Runtime | File | Purpose |
| --- | --- | --- |
| Kubernetes | `ansible/group_vars/observability_platform.yml` | Cluster/context, source scopes, chart pins, storage, access and recovery |
| Kubernetes | `ansible/group_vars/observability_platform_secrets.yml` | Protected credentials, service identities and Netdata stream keys |
| Kubernetes | [Platform defaults](../../../tier-1/ansible/roles/observability_platform/defaults/main.yml) | Available settings |
| Dedicated VMs | `ansible/group_vars/observability.yml` | Guest endpoints, image pins, source scopes, diagnostic access and metric-bridge selection |
| Dedicated VMs | Protected file selected by `observability_vm_private_vars_file` | Credentials, SSO secrets and separate Netdata child/peer stream keys |
| Dedicated VMs | [VM defaults](../../../tier-1/ansible/roles/observability_vm/defaults/main.yml) | Available settings, resource ceilings and history budgets |

The [native Ansible entry point](../../../tier-1/ansible/playbooks/deployment/observability-platform.yml)
renders the selected stack and exports the Flux-owned payload into the approved platform checkout.
The retained Ansible owner also supports direct apply.
The [dedicated-VM installer](../../../tier-1/ansible/playbooks/deployment/telemetry-hosts.yml)
owns the alternative Podman/systemd products and their guarded persistent disks.
It also installs two Netdata parents on `otel-1/2` and children on the five metrics/search guests.

## How are dedicated VMs reconciled?

<a id="figure-observability-vm-operations"></a>

<a id="reference-how-are-dedicated-vms-reconciled"></a>

| Scope | Named elements |
| --- | --- |
| Tier 1 › Observability Network / observability | otel-1 / otel-2 · Collector / Prepper / vmauth · Dashboards / Netdata parents · Selected Grafana instance<br>metric-1 / metric-2 · VictoriaMetrics / Netdata children<br>search-1 / search-2 / search-3 · OpenSearch / Netdata children<br>Seven separate scsi1 data disks · Guest-local queues / backend data / history · Single Grafana / SQLite store |

**IaC:** All seven guests on the `observability` network, with co-located processing, query and
diagnostic services. The data-disk shape aggregates seven separate guest-local disks;
it is not shared backend storage.
Tier 1's [VM inputs](../../../tier-1/terraform/deployments/observability/terraform.tfvars.example),
[service inputs](../../../tier-1/ansible/group_vars/observability.yml.example),
[service composition](../../../tier-1/ansible/roles/observability_vm/tasks/main.yml) and
[Netdata installer](../../../tier-1/ansible/roles/observability_vm/tasks/netdata.yml) own this alternative.
Children stream to the two parents, parents peer-stream, and only the selected parent supplies bridge metrics.
The single Grafana/SQLite instance on `otel-1` and per-store metrics copies retain their documented recovery limits.

Review the existing VM inputs and private file; keep `observability_vm_search_bootstrap: false`
after commissioning. Supply the accepted Vault password through the controller secret owner.

Run from **`<prefix>-tier-1/` on the controller**:

```bash
bash scripts/deploy.sh observability --ansible-only
```

Use the complete seven-host inventory. The recipe configures all members, starts the Netdata
parents and children, then reconciles backends, search policy and gateways/frontends. It checks
verified TLS, seven reachable identities on each parent and samples for selected bridge metrics.
Repeat the [VM acceptance checks](../../03-deployment/stage-08-observability/step-1b-dedicated-vms.md#step-4-integrate-and-accept-the-services)
and retained-data recovery tests; installation checks do not establish catch-up completeness or HA.

## How are VM diagnostics maintained?

1. Keep diagnostics on the selected administrator network. Native Netdata reads use HTTPS on
   `observability_vm_netdata_diagnostics_port` (default `20000`), restricted by
   `observability_vm_netdata_admin_allow_from`. Parent port `19999` accepts authenticated TLS
   streams only. Keep these endpoints outside tenant Grafana/Dashboards routes.
2. Preserve the distinct child and peer stream keys and each guest's issued TLS identity.
   Children list both parents; each parent streams to its peer. Review image pins and shared
   gateway capacity with the [VM installation inputs](../../03-deployment/stage-08-observability/step-1b-dedicated-vms.md#step-1-configure-the-hosts)
   before reconciliation. The [native Netdata installer](../../../tier-1/ansible/roles/observability_vm/tasks/netdata.yml)
   owns configuration and the [Quadlet](../../../tier-1/ansible/roles/observability_vm/templates/netdata.container.j2)
   generating `obs-netdata.service` on all seven guests.
3. Keep one collection owner: `observability_vm_netdata_scrape_parent` selects the parent whose
   native Prometheus export enters the existing Collector pipeline. Change it only after checking
   catch-up; `observability_vm_netdata_scrape_metrics` remains an exact metric-name allowlist.
   Reconcile the VM recipe after changing these inputs. Do not scrape both parents in parallel.
4. Back up and restore both VM disks and original inputs. Preserve the per-guest Netdata identity
   in `/srv/observability/netdata/lib` and history in `/srv/observability/netdata/cache`; never clone
   another guest's identity directory. Follow the [VM backup procedure](backups/virtual-machines.md)
   and test streaming reconnection, retained history and administrator-versus-tenant denial.

Tier 1 diagnostic health notifications are disabled. Independent Tier 0 alerts and hardware/API
collection remain separately owned; the VM installer receives no Tier 0 collector credentials.

## How is accepted configuration reapplied?

For the **Kubernetes runtime**, retain its accepted `observability_owner` and private inputs.

1. Review the existing context, source allowlists, access policy and recovery copies using
   the [configuration procedure](../../03-deployment/stage-08-observability/procedures/observability-platform.md).
   Keep `observability_search_bootstrap: false` on an established search cluster.
2. In **`<prefix>-tier-1/`**, render the selected inputs. Supply the existing Vault password:

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     ansible/playbooks/deployment/observability-platform.yml \
     -e @ansible/group_vars/observability_platform.yml \
     -e @ansible/group_vars/observability_platform_secrets.yml --ask-vault-pass \
     -e observability_action=render
   ```

3. For **Flux ownership**, review the encrypted export and
   [approve/reconcile the exact platform revision](../../03-deployment/stage-07-delivery/procedures/flux-platform.md#approve-a-platform-revision).
   Require the selected component's native health gates before continuing.
4. For the retained **Ansible owner** only, review the output, then apply from **`<prefix>-tier-1/`**:

   ```bash
   ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
     ansible/playbooks/deployment/observability-platform.yml \
     -e @ansible/group_vars/observability_platform.yml \
     -e @ansible/group_vars/observability_platform_secrets.yml --ask-vault-pass \
     -e observability_action=apply
   ```

5. Repeat Stage 8's readiness, source-to-query and scoped-access checks before recording completion.

## Which maintenance or recovery task applies?

| Task | Procedure |
| --- | --- |
| Plan a product upgrade | [Upgrade gate](../01-hosting/maintenance.md#upgrade-gate) |
| Check VM maintenance scope | [Recipe map](../01-hosting/ansible-recipes.md#recipe-map) |
| Protect PostgreSQL data | [PostgreSQL backups](backups/postgresql.md) |
| Restore shared product data | [Tier 1 recovery](recovery/tier-1-products.md) |
| Check node, Proxmox, IPMI and Netdata source coverage | [Stage 8 checks](../../03-deployment/stage-08-observability/README.md#main-path) |

Configuration reconciliation does not replace version-specific database or search migrations.


<a id="signal-paths"></a>

## How do signals and queries reach the data?

[![Tier 1 signal paths for metrics, logs and traces](../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg)](../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg)

*Figure: Approved producers send scoped telemetry to the gateways. Metric samples reach both stores;
logs and traces pass through Data Prepper to OpenSearch.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../architecture/models/trust-and-evidence/ObservabilityProductArchitecture.sysml)
and select **Observability | Approved signal paths**.

See the [reader view](#figure-observability-operating-scope) above. The sequences below show request and response order.

### Signal ingestion

<a id="reference-signal-ingestion"></a>

See [Observability | Approved signal paths](../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg) for this design.

Collectors write both metric stores and forward scoped logs/traces through Data Prepper
to OpenSearch. Each gateway maintains its own persistent queues.
The [Grafana values](../../../tier-1/ansible/roles/observability_platform/templates/grafana-values.yml.j2)
and [Dashboards values](../../../tier-1/ansible/roles/observability_platform/templates/dashboards-values.yml.j2)
define their distinct query and database connections.

### Metrics queries

<a id="reference-metrics-queries"></a>

| Scope | Named elements |
| --- | --- |
| Ungrouped | grafana<br>metrics-query / vmauth<br>metrics-1 / metrics-2<br>grafana-db |

| From | Relationship | To |
| --- | --- | --- |
| grafana | Metric queries → | metrics-query / vmauth |
| metrics-query / vmauth | Selected read members → | metrics-1 / metrics-2 |
| grafana | SQL / TLS → | grafana-db |

Grafana queries metric copies through vmauth and retains its own SQL state.

### Log and trace queries

<a id="reference-log-and-trace-queries"></a>

See [Observability | Authorized readers](../../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg) for this design.

Dashboards queries OpenSearch. This read path is separate from signal ingestion.

### Diagnostic metric export

<a id="reference-diagnostic-metric-export"></a>

1. **Node/state agents → Netdata parents** — Authenticated TLS streams
1. **Note for Netdata parents** — Parents also peer-stream
1. **netdata-metrics → Netdata parents** — HTTPS scrape / selected metrics
1. **Netdata parents ⇢ netdata-metrics** — Metric samples
1. **netdata-metrics → otel-gateway** — Allowlisted metrics / mTLS
1. **otel-gateway → metrics-1 / metrics-2** — Separate write queues to both stores

The diagnostic bridge scrapes the selected parent and forwards its allowlist through
the same gateway. Parent streaming remains separate from the metric-export path.
The [bridge values](../../../tier-1/ansible/roles/observability_platform/templates/bridge-values.yml.j2)
and [Netdata values](../../../tier-1/ansible/roles/observability_platform/templates/netdata-values.yml.j2)
own these connections. The VM alternative co-locates its selected scraper with `otel-1` instead
of creating the Kubernetes `netdata-metrics` workload.
