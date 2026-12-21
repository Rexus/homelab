# Observability and telemetry

Observability uses **logs, metrics and distributed traces** to understand and
diagnose the running system. These are telemetry signals, not three mandatory
agents or VMs. A Collector can handle separate signal pipelines. [1]

**Security Logging and Audit** is the earlier Tier 0 capability: protected evidence
for accountability, investigation and recovery. Its primary purpose is traceability;
distributed tracing instead follows requests through services. Tier 1 observability
does not replace that evidence or acquire Tier 0 administrative authority.

## Flow and interfaces

The [model view of evidence, telemetry and recovery](../../../../architecture/generated/trust-and-evidence/HomelabLoggingAndTelemetry.svg)
shows the approved-copy and recovery dependencies. The implementation figure and sequences below
show the selected signal pipelines, scoped query access and optional diagnostic streaming.

![Telemetry analysis and protected evidence placement](../../diagrams/observability-capabilities.svg)

*Figure: Tier 1 hosts routine telemetry analysis and live diagnostics. Tier 0 keeps protected original
evidence and independent health; the request sequence below separates these submission paths.*

Applications and tier-local agents submit approved telemetry to gateways using the
OpenTelemetry Protocol (OTLP). Separate pipelines route metrics to metrics storage
and application logs/traces through ingestion to search. Correlation uses trusted
service/resource identity, timestamps and request/trace IDs; it does not require
unrestricted database-to-database access. OTLP does not imply that every backend
accepts the same protocol. [1][2]


<a id="reference-flow-and-interfaces"></a>

```mermaid
sequenceDiagram
  participant Producers as Tier-local applications and agents
  participant Gateway as Telemetry gateways
  participant Metrics as Metrics backend
  participant Search as Log and trace ingestion
  participant Evidence as Protected evidence intake
  par Approved telemetry
    Producers->>Gateway: Authenticated OTLP signals
    Gateway->>Metrics: Metrics pipeline / selected backend protocol
    Gateway->>Search: Log and trace processing pipeline
  and Security and audit
    Producers->>Evidence: Authenticated security records
  end
  Note over Gateway,Search: Diagnostic streaming is a separate interface
```

*Figure: Approved telemetry and protected security records take separate routes. This logical
view groups consumers from every tier; each receiving interface enforces its own contract.*

<details>
<summary>SkyView design view</summary>

[![Scoped telemetry ingestion and independent Tier 1 storage paths](../../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg)](../../../../architecture/generated/trust-and-evidence/ObservabilitySignalPaths.svg)

*Figure: Tier 1 receives approved telemetry. Metrics reach both stores; logs and traces reach
OpenSearch through Data Prepper.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../../architecture/model/cloud-service-management/operations/ObservabilityProductArchitecture.sysml)
and select **Observability | Approved signal paths**.

</details>


Critical syslog and audit submissions from every tier go directly to Tier 0; there is no
second Tier 1 critical-syslog service. The smaller view below follows an approved
search copy across that boundary. Search copies cannot be edited back into the
original archive. [Security logging](01-protected-logging.md) owns that contract.


<a id="reference-flow-and-interfaces-2"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":20,"padding":10},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart BT
  subgraph T1["Tier 1"]
    Search["Scoped log search"]
  end
  subgraph T0["Tier 0"]
    direction RL
    Original[("Original evidence")]
    Projection["Approved projection<br/>Permitted sources / fields"]
    Original -->|Select permitted fields| Projection
  end
  T0 -->|Optional approved copies| T1
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef services fill:#e7f0fc,stroke:#4d719b,color:#203a5b
  classDef control fill:#e2f3ed,stroke:#397366,color:#173f36
  classDef data fill:#eeeafa,stroke:#78639b,color:#42325d
  class Search services
  class Projection control
  class Original data
  classDef tier0 fill:#c8c8c8,stroke:#707070,color:#262626
  class T0 tier0
  classDef tier1 fill:#e0e0e0,stroke:#8c8c8c,color:#363636
  class T1 tier1
```

*Figure: Tier 0 selects permitted sources and fields before export. Tier 1 searches the
derived copy; it has no path to modify or delete original evidence through that interface.
The inter-tier arrow carries only the approved projection, not unrestricted archive access.*

The Tier 0 [projection writer](../../../../tier-0/ansible/roles/logging_archive/files/logging_projection.py)
and [export role](../../../../tier-0/ansible/roles/logging_export/tasks/main.yml) implement
source-side selection. The Tier 1 [pipeline template](../../../../tier-1/ansible/roles/observability_platform/templates/collector-config.yml.j2)
keeps application signals and approved security projections in separate scopes.

## Table of contents

- [Flow and interfaces](#flow-and-interfaces)
- [Components and placement](#components-and-placement)
- [Infrastructure coverage](#infrastructure-coverage)
- [Independent scaling](#independent-scaling)
- [Availability and recovery](#availability-and-recovery)
- [Read boundaries](#read-boundaries)
- [Realization](#realization)
- [References](#references)

## Components and placement

The reference runs collection, metrics storage, search and UIs as separate workloads
in the existing Tier 1 Kubernetes cluster. Gateways send metrics to VictoriaMetrics
and logs/traces through Data Prepper to OpenSearch. Grafana queries metrics and keeps
dashboard state in PostgreSQL; OpenSearch Dashboards queries search data. The UIs
are separate from the signal stores; UI access alone does not grant retention administration.

Netdata supplies live diagnostics through native child/parent streaming, separate
from OTLP. An explicit Prometheus scrape/export bridge can feed selected metrics
into the Collector and VictoriaMetrics; native streaming does not perform that
forwarding automatically. [5][14] The next section separates infrastructure and
platform/workload diagnostic domains.

| Function | Reference | Placement |
| --- | --- | --- |
| Agent and gateway collection | OpenTelemetry Collector; separate pipelines for logs, metrics and traces | Tier-local agents; replicated Tier 1 gateways [2] |
| Metrics storage and querying | VictoriaMetrics with native VMUI; supported query frontend | Independent Tier 1 stateful workloads [3] |
| Metrics dashboards | Grafana with OIDC and a shared PostgreSQL database | Separate Tier 1 UI replicas; dashboard state is distinct from metrics storage [16] |
| Log/trace processing and search | Data Prepper and OpenSearch | Independent Tier 1 ingestion/search workloads, included initially [4] |
| Analysis UI | OpenSearch Dashboards | Separate stateless Tier 1 workload; not another log store [4] |
| Rules and notification | vmalert and Alertmanager where selected | Shared application alerts in Tier 1; critical alerts remain independent in Tier 0 |
| Live diagnostics | Netdata agents and tier-scoped parents | Tier 1 Kubernetes for platform/workload diagnostics; independent Tier 0 parent for control infrastructure [5][13] |
| Original security evidence | syslog-ng OSE receivers and protected archive | Tier 0; independent of Tier 1 Kubernetes |

The normal runtime is the existing Tier 1 Kubernetes cluster. Collector,
VictoriaMetrics and OpenSearch have documented Kubernetes/operator deployment
paths. That supports the placement choice, not an automatic production-readiness
claim. Qualify releases, components, storage and upgrade/failure behavior. [6][7][8]

Netdata remains part of Observability, not only foundation monitoring. A separate
SigNoZ/ClickHouse, Loki or Tempo stack is not part of this reference. Other products
remain explicit alternatives.

## Infrastructure coverage

Observability covers the IT platform as well as applications. Collection stays in
the source-owning tier; a shared dashboard does not move infrastructure authority.

| Source | Required visibility | Ownership and boundary |
| --- | --- | --- |
| Virtualization | Proxmox node/guest health, cluster quorum, capacity and backup freshness | Tier 0 owns host diagnostics and read-only API collection |
| Hardware | BMC reachability, temperature, fans, power supplies and storage-controller health where exposed | Tier 0 polls supported Redfish/IPMI sensors; no power/reset privileges |
| Storage and network | Disk/pool health, latency, capacity, interface errors, link state and UPS power | Source owner selects supported collectors/API or SNMPv3 integrations |
| Runtime and services | Kubernetes node/pod/API health, service availability, certificate expiry and queues | Tier-local agents; independent Tier 0 checks for critical control services |

Tier 0 retains Proxmox/BMC credentials and critical diagnostics. Only approved,
filtered metrics reach Tier 1 through a Tier 0-owned exporter. No Tier 1 access
to management APIs, raw Tier 0 Netdata views or Functions follows from that export.
Security/audit events still use protected Tier 0 logging, not a second Netdata archive.

Netdata has **two diagnostic domains**, not two copies of every source:

| Domain | Sources and runtime | Failure boundary |
| --- | --- | --- |
| Infrastructure | Tier 0 host/BMC collectors and independent Tier 0 parent | Local diagnostics and critical alerts do not require Tier 1 or its Kubernetes cluster |
| Platform and workloads | Tier 1/2 agents, with Tier 1 Kubernetes parents | Shared operational diagnostics; parent redundancy is qualified within this domain |

There is no default native Netdata stream or parent replication between these domains.
Only the approved metric projection crosses into Tier 1 history/query services.
That derived copy is intentional; it is not another hardware poller, a raw Tier 0
diagnostic view or a failover parent for Tier 0. Configure each domain's own recovery.

The [infrastructure monitoring deployment](../../../deployment/stage-08-observability/step-13-infrastructure-monitoring.md)
selects host versus API collection, sensor support and acceptance tests. Device
coverage is explicit: an absent or stale sensor is unknown, not evidence of health.

## Independent scaling

The components do **not** have equal resource needs. Kubernetes consolidation
shares a substrate, not one all-in-one application or one fixed VM resource ratio.

| Workload | Main capacity drivers | Scale independently |
| --- | --- | --- |
| Collector gateways | Signal rate, transformations, memory and queue pressure | Gateway replicas/resources; preserve metric single-writer and stateful routing rules [2] |
| Metrics backend | Active series, sample rate, query load, retention and disk I/O | Metrics storage/compute and query capacity |
| Search backend | JVM heap, shards, indexing, query load and disk I/O | Search node pools, shards and storage; retain quorum and replicas |
| Ingestion and UIs | Processing throughput versus interactive query/session load | Separate Data Prepper and UI resources/replicas |
| Live diagnostics | Monitored nodes, active charts, history and streaming connections | Netdata child collection and parent CPU/memory/data volumes, independent of search |

Give each workload its own resource budget, persistence, scheduling and scaling
policy. Reserve backend capacity and protect cluster control services; the compact
schedulable control-plane starter is not evidence of spare search capacity.
Use dedicated worker pools or stronger isolation when interference requires it.

The [VM alternative](../../../deployment/stage-08-observability/step-1b-dedicated-vms.md)
also separates gateway, metrics and search roles. Co-hosting them in identical VMs
couples CPU, memory, I/O, maintenance and horizontal scaling, so it is not the reference.

## Availability and recovery

| Boundary | Required design |
| --- | --- |
| Gateways | Multiple instances, authenticated endpoints, bounded durable queues and tested endpoint failover; two pods alone do not prove safe replay [2] |
| Metrics | Replicate writes to both independent stores and fail reads over only to usable, sufficiently caught-up copies; do not split writes across single-node stores [3] |
| Search | Three cluster-manager-eligible nodes for one-node quorum tolerance, replica shards and independent failure domains [9] |
| Diagnostics | Child failover between independently persisted Netdata parents, parent synchronization and tested catch-up; not just extra chart replicas [15] |
| Placement | Spread replicas across physical failure domains, not only Kubernetes VM names; validate persistent-volume failure behavior |
| Backups | Independently retained restore points; service replicas are not backup |
| Loss limits | Declare queue capacity, accepted tail loss and recovery time; no zero-loss guarantee from OTLP acknowledgement or replica count |

A failure must leave sufficient surviving capacity, not just a running process.
Catch-up, rolling upgrades, resource exhaustion and restoration are acceptance cases.
A persistent queue depends on its volume surviving and on retry/exporter behavior. [10]

Tier 0 visibility stays usable without Tier 1, OpenSearch or normal SSO.
Tier 2 normally retains collection during Tier 1 outages, not independent querying or alerts.

## Read boundaries

The [Services KaaS solution](../../../deployment/stage-08-observability/README.md#figure-observability-runtime)
uses separate paths for metrics, indexed logs and traces, and live diagnostics.
For example, after a metrics store returns, the other copy can serve a complete
query only if it covers the requested source and time window without a gap.
Keep the returning copy out of complete-result routing until it passes the
[same check](../../../../architecture/model/cloud-service-management/operations/ObservabilityFunctionalArchitecture.sysml).
If neither copy qualifies, show the limitation to the investigator.

OpenSearch can index approved application logs and scoped security projections.
The export identity has no Tier 0 write/delete, retention or backup authority.
Restrict what crosses the tier boundary before ingestion; Tier 1 search administration
must not enlarge its source scope.

Index permissions, document-level security and field-level security define reader
access. Document/field filters do not remove separately granted write privileges;
readers must have no ingest, update, delete, delete-by-query or index-management
permissions, and no retention or backup authority. [11][12]
Dashboard tenants organize saved objects; their permissions are separate from
log-data access, not a data-authorization boundary. [17] The
[protected logging access model](01-protected-logging.md#segmented-access) defines
source scopes and custody roles. Tier 1 index deletion never deletes Tier 0 originals.
Test cross-tenant isolation using hostile labels and direct API queries, not only UI views.


[![Authorized Grafana, OpenSearch Dashboards and diagnostic readers](../../../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg)](../../../../architecture/generated/trust-and-evidence/ObservabilityReaderPaths.svg)

*Figure: Metrics, search and native diagnostics use separately approved interfaces. Grafana retains
its own database.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../../architecture/model/cloud-service-management/operations/ObservabilityProductArchitecture.sysml)
and select **Observability | Authorized readers**.

## Realization

[Security Logging and Audit](../../../deployment/stage-03-logging/README.md) comes first.
[Independent monitoring](../../../deployment/stage-08-observability/step-13-infrastructure-monitoring.md)
keeps foundation visibility outside cluster outages.
[Observability deployment](../../../deployment/stage-08-observability/README.md)
adds Netdata diagnostics, infrastructure coverage, gateways, both backends and UIs;
[workload collection](../../../deployment/stage-10-lab-environments/step-5b-telemetry.md)
connects applications.

Tier-owned native release inputs realize this design. Project GitOps folders are
adoption points, not a second owner of directly installed releases. Alternative
VM runtimes and operational qualification remain distinct from the Kubernetes realization;
the [implementation map](../../implementation-support.md) records that boundary.
The owning Tier 1 [release inputs](../../../../tier-1/ansible/group_vars/observability_platform.yml.example)
and [installer templates](../../../../tier-1/ansible/roles/observability_platform/templates)
define the selected pipelines, replica settings, UI database and network policy.
[Observability operations](../../../operations/06-resilience/observability.md) owns
recurring signal, access, capacity and recovery checks.

## References

Sources checked 2026-11-09; qualify documentation against selected releases.

1. [OpenTelemetry signals](https://opentelemetry.io/docs/concepts/signals/)
2. [Collector gateway deployment and single-writer rules](https://opentelemetry.io/docs/collector/deploy/gateway/)
3. [VictoriaMetrics single-node HA and VMUI](https://docs.victoriametrics.com/victoriametrics/single-server-victoriametrics/)
4. [OpenSearch trace analytics and Data Prepper](https://docs.opensearch.org/latest/observing-your-data/trace/getting-started/)
5. [Netdata child/parent streaming](https://learn.netdata.cloud/docs/netdata-parents/parent-child-configuration-reference)
6. [OpenTelemetry Kubernetes Operator](https://opentelemetry.io/docs/platforms/kubernetes/operator/)
7. [VictoriaMetrics Kubernetes Operator](https://docs.victoriametrics.com/operator/)
8. [OpenSearch Kubernetes Operator](https://docs.opensearch.org/latest/install-and-configure/install-opensearch/operator/index/)
9. [OpenSearch voting and quorum](https://docs.opensearch.org/latest/tuning-your-cluster/discovery-cluster-formation/voting-quorums/)
10. [Collector resiliency](https://opentelemetry.io/docs/collector/resiliency/)
11. [OpenSearch document-level security](https://docs.opensearch.org/latest/security/access-control/document-level-security/)
12. [OpenSearch field-level security](https://docs.opensearch.org/latest/security/access-control/field-level-security/)
13. [Netdata Kubernetes Helm chart](https://learn.netdata.cloud/docs/netdata-agent/installation/kubernetes-helm-chart-reference)
14. [Netdata Prometheus export](https://learn.netdata.cloud/docs/exporting-metrics/prometheus)
15. [Netdata parent clustering and failover](https://learn.netdata.cloud/docs/netdata-parents/metrics-centralization-points/clustering-and-high-availability-of-netdata-parents)
16. [Grafana high availability and shared database](https://grafana.com/docs/grafana/latest/setup-grafana/set-up-for-high-availability/)
17. [OpenSearch Dashboards tenant scope](https://docs.opensearch.org/latest/security/multi-tenancy/tenant-index/)
