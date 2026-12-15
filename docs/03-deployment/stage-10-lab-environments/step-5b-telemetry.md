# Step 5b: Scoped workload collection

**Branch from:** [Step 5](README.md#step-5-connect-the-selected-signals), option **5b**, after the application's
private route and any selected public HTTPS branch work.
**Change:** install scoped collection for the selected application's signals.
**Return:** [Step 6](README.md#step-6-rehearse-update-rollback-and-recovery) after source-to-query
and authorization checks, then complete update/restore handoff.

Connect application logs, metrics and distributed traces to the accepted Tier 1
Observability interfaces. Security/audit evidence continues directly to Tier 0;
this recipe creates neither another syslog server nor an authoritative archive.

<a id="figure-workload-collection"></a>

## Expected outcome: scoped application collection

[![Lab workload telemetry placement and separate collector queues](../../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg)](../../../architecture/generated/trust-and-evidence/ObservabilityWorkloadPlacement.svg)

**Design view:** *In the selected lab-demo namespace, the otel-agent Service selects one eligible Collector per OTLP/gRPC
connection. Each admitted submission uses that connection's selected Collector. Each StatefulSet replica mounts its own queue PVC. Metrics
and application signals use distinct mTLS endpoints at the existing Tier 1 gateway.*
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../architecture/models/trust-and-evidence/ObservabilityProductArchitecture.sysml)
and select **Lab | Workload telemetry placement**.

![Namespace-local collection and tier-owned telemetry](../../08-reference/diagrams/workload-telemetry-placement.svg)

**IaC:** *Figure: Two namespace-local Collectors buffer instrumented application signals and send them to private Tier
1 intake. Both replicas use a scoped metrics identity and a separate application identity. The shared export trunk represents both replicas' selected routes;
the sequence below follows one replica. Protected security evidence keeps its separate Tier 0 path.*
The [Tier 2 Collector recipe](../../../tier-2/ansible/playbooks/deployment/workload-telemetry.yml)
defines the replica inputs, policies and destination.

<details>
<summary>SkyView design view</summary>

[![Namespace-local collection and tier-owned telemetry](../../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg)](../../../architecture/generated/trust-and-evidence/ObservabilityWorkloadExport.svg)

**IaC:** *Figure: Two namespace-local Collectors buffer instrumented application signals and send them to private Tier
1 intake. Both replicas use a scoped metrics identity and a separate application identity. The shared export trunk represents both replicas' selected routes;
the sequence below follows one replica. Protected security evidence keeps its separate Tier 0 path.*
Tier 2 [Collector recipe](../../../tier-2/ansible/playbooks/deployment/workload-telemetry.yml),
[inputs](../../../tier-2/ansible/group_vars/workload_telemetry.yml.example) and
[native chart values](../../../tier-2/ansible/roles/workload_telemetry/templates/values.yml.j2).
Scope: two application-namespace Collector replicas, their queue PVCs and network policies.
The application SDK, cluster, CSI class and Tier 1 gateway already exist.
In SkyView, open [ObservabilityProductArchitecture.sysml](../../../architecture/models/trust-and-evidence/ObservabilityProductArchitecture.sysml)
and select **Lab | Scoped workload telemetry**.

</details>

The namespace Service selects a Collector for each new connection. The selected replica
uses its own queue. A new connection can select another eligible replica. Both replicas use a
metrics identity and a separate application identity to reach Tier 1.
[Kubernetes Service routing](https://kubernetes.io/docs/reference/networking/virtual-ips/#iptables-proxy-mode) ·
[Scoped Collector fixture](../../../tests/test_tier_lab_environment.py)

The sequence shows one accepted submission.


<a id="reference-expected-outcome-scoped-application-collection"></a>

```mermaid
%%{init: {"themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif","sequence":{"actorFontSize":14,"messageFontSize":14,"noteFontSize":14}}}%%
sequenceDiagram
  participant App as Instrumented application
  participant Collector as Selected otel-agent replica
  participant Gateway as Tier 1 otel-gateway
  App->>Collector: OTLP gRPC through namespace Service
  Collector->>Collector: Buffer in this replica's queue PVC
  Collector->>Gateway: mTLS export to the selected signal endpoint
  Gateway-->>Collector: Acknowledge accepted export
  Note over Collector,Gateway: Metrics and application exports use separate client identities
```

**IaC:** *Figure: The selected replica buffers before export; acknowledgement does not
replicate its local queue or establish durable retention at the destination.*
The [Collector values](../../../tier-2/ansible/roles/workload_telemetry/templates/values.yml.j2)
define the namespace Service, per-replica storage and the two authenticated export pipelines.

**Working repository:** `<prefix>-tier-2` (source: `tier-2/`).
**Prerequisites:** accepted [Observability](../stage-08-observability/README.md),
an existing application namespace, CSI storage and enforced network policies.
Application SDK instrumentation and its receiver configuration are application-owned.
**Design:** [telemetry boundaries](../../08-reference/capabilities/11-operations/03-observability.md).

## Main path

1. [Prepare the selected sources](#step-1-prepare-the-selected-sources)
2. [Create the Collector inputs](#step-2-create-the-collector-inputs)
3. [Configure destinations and scope](#step-3-configure-destinations-and-scope)
4. [Prepare producer Secrets](#step-4-prepare-the-producer-secrets)
5. [Render and review](#step-5-render-and-review)
6. [Apply the reviewed Collector](#step-6-apply-the-reviewed-collector)
7. [Enable application emission](#step-7-enable-application-emission)
8. [Verify buffering and authorization](#step-8-verify-buffering-and-authorization)

<a id="step-2-install-the-scoped-collector"></a>

## Step 1: Prepare the selected sources

For Linux VMs such as `lab-1`, use the [Linux source recipe](../stage-03-logging/procedures/sources.md).
It installs Shared's native sender using Tier 2-owned inventory and source selections.
Cluster OS/API evidence uses the [cluster security-event gate](../stage-04-kubernetes/procedures/kubernetes.md#cluster-foundation),
not the application analytics path below. Register missing sources explicitly.
Application security/audit events must also enter a protected source, such as
captured container stdout or an approved file stream, never only the SDK analytics path.

For Kubernetes, prepare application instrumentation using the language's supported
OTel SDK and its `otel-agent:4317` OTLP/gRPC destination. Enable emission after Step 6 has installed
and qualified that Collector. This listener
is plaintext within the same restricted namespace and allowed only by its network
policy; no cross-tier or public plaintext listener is created. Services needing
stronger intra-namespace separation require separate namespaces or authenticated receivers.


## Step 2: Create the Collector inputs

Review the [collection figure](#figure-workload-collection) against the selected namespace, queues and
private Tier 1 endpoints before enabling application emission.

From Tier 2's root, prepare private inputs in the accepted deployment environment:

Run from **`<prefix>-tier-2/`**.

```bash
umask 077
cp -n ansible/group_vars/workload_telemetry.yml.example ansible/group_vars/workload_telemetry.yml
```

Edit in **`<prefix>-tier-2/`**.

- `ansible/group_vars/workload_telemetry.yml`: Application identity, authorized destinations, TLS and
  selected cluster context.

The native playbook prepares/checks its declared controller dependencies before render/apply.
Use the prepared controller environment; pre-stage requirements before disconnected check-mode runs.

## Step 3: Configure destinations and scope

Edit **`ansible/group_vars/workload_telemetry.yml`**:

| Field | Set |
| --- | --- |
| `workload_telemetry_kubeconfig`, `workload_telemetry_context`, `workload_telemetry_namespace` | Tier 2 kubeconfig, exact context and the application namespace |
| `workload_telemetry_chart_version`, `workload_telemetry_image_tag` | Exact qualified Collector chart/image versions |
| `workload_telemetry_storage_class` | Accepted persistent-queue CSI class |
| `workload_telemetry_metrics_endpoint`, `workload_telemetry_application_endpoint` | Reachable private Tier 1 gateway names/ports |
| `workload_telemetry_gateway_cidrs`, `workload_telemetry_gateway_ports` | Only those gateway destinations |

Match the accepted Stage 8 NodePorts, DNS/server certificate names and
gateway node CIDRs; a different cluster's `ClusterIP` is not a reachable endpoint.
Allow only those destinations through network firewalls. Never expose them publicly.

## Step 4: Prepare the producer Secrets

Prepare these existing Secrets in the application namespace, using exactly one
approved secret owner. Each contains `tls.crt`, `tls.key` and `ca.crt`:

| Secret | Scope |
| --- | --- |
| `otel-agent-metrics-client` | Accepted by the Tier 1 metrics receiver |
| `otel-agent-application-client` | Accepted only by this application's log/trace scope |

These are producer credentials, not OpenSearch query, archive or administrator
credentials. Tier 1 maps authenticated intake ports to fixed search scopes;
caller-supplied labels never grant another application's read access.

If this is a new application scope, first render/review/reapply the corresponding Stage 8
receiver policy and verify that private listener. Keep search bootstrap disabled on an existing cluster.
The Collector cannot create its remote listener, source CA or reader mapping.

## Step 5: Render and review

Run from **`<prefix>-tier-2/`**.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/workload-telemetry.yml \
  -e @ansible/group_vars/workload_telemetry.yml -e workload_telemetry_action=render
```

Review `secrets/workload-telemetry/otel-agent-values.yml` and native manifests.
Set the explicit kubeconfig path.

## Step 6: Apply the reviewed Collector

Run from **`<prefix>-tier-2/`**.

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook -i localhost, \
  ansible/playbooks/deployment/workload-telemetry.yml \
  -e @ansible/group_vars/workload_telemetry.yml -e workload_telemetry_action=apply
```

Shared executes the official pinned chart; Tier 2 owns the namespace, release,
inputs and Secrets. The recipe installs no full metrics/search stack locally.
The [network policies](../../../tier-2/ansible/roles/workload_telemetry/templates/network-policy.yml.j2)
allow application-to-Collector traffic, DNS and specified outbound gateway ports.
They do not grant access to the Tier 0 archive.

## Step 7: Enable application emission

After Collector readiness, enable the prepared SDK configuration in the application and continue
with Step 8. The supplied egress allowance selects `app.kubernetes.io/name: lab-app`;
adapt that policy through its tier-owned template before enrolling differently labelled applications.
The reference HTTP image does not gain SDK instrumentation from installing this chart.

<a id="step-3-verify-buffering-and-authorization"></a>

## Step 8: Verify buffering and authorization

1. Emit numbered application logs, metrics and traces. Confirm correlation and the
   correct Tier 1 application scope; prove a different application's reader is denied.
2. Stop a Collector and block the gateway briefly. Verify reconnection, retained
   queues, queue pressure and measured replay/loss limits after restoration.
3. Prove application users and Tier 1 search administrators cannot mutate protected
   Tier 0 evidence. Reconcile raw security events through the separate logging path.

Persistent queues protect selected exporter state, not every SDK buffer or failed
disk. Two replicas do not replicate their queues, remove storage failure or guarantee
zero loss. SDK retry, PVC recovery, capacity and outage limits require live tests. [2]

Return to [Stage 10, Step 6](README.md#step-6-rehearse-update-rollback-and-recovery).

## References

1. [Official Collector Helm deployment](https://opentelemetry.io/docs/platforms/kubernetes/helm/collector/).
2. [Collector queues and resilience limits](https://opentelemetry.io/docs/collector/resiliency/).
