# Verify the serving application revision

A ready cluster can still serve the wrong release. Use this check after an authorized
deployment, update or rollback of a digest-pinned Deployment behind a selector-based
Service. It compares a reviewed render with private observations. The owner still verifies
the service from a client and decides whether to accept it.

## Follow one release

Start with [the selected Lab application](../deployment/stage-10-lab-environments/step-3a-application.md#verify-the-application-release).
The [Tier 2 role](../../tier-2/ansible/roles/lab_environment/templates/environment.yml.j2)
renders the approved namespace, application image, service account, count and route from
[the owner's inputs](../../tier-2/ansible/group_vars/lab_environment.yml.example).
The [selected Lab product](../../architecture/model/application-services/lab-environments/LabWorkloadProductArchitecture.sysml)
uses the same [controller and Pod types](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesWorkloadArchitecture.sysml)
as the [Services workloads](../../architecture/model/platform-services/software-supply/software-delivery/kubernetes/ServicesWorkloadArchitecture.sysml).

The [Lab recipe](../../tier-2/ansible/roles/lab_environment/tasks/main.yml) accepts
`lab_environment_replicas` from 2 through 10 and starts with two. The reusable
serving check also covers a single replica for other consumers. That case cannot
qualify a Lab deployment. Check placement and host loss separately for any protection claim.

| Decision | Evidence to collect |
| --- | --- |
| Who can act? | Match the approved writer to the actual change. Check the [reader's access and withdrawal](../operations/04-identity.md#revoke-access) at the target. An authenticated reader has no deployment authority through the example Role. |
| Which credential is in use? | Follow the [credential lifecycle](../deployment/stage-06-secrets/README.md#qualify-one-consumer) for the actual supplier. The Ingress consumes the TLS Secret. The application uses its own ServiceAccount with token automount disabled. No Vault integration is implied. |
| Which release? | Match the source, artifact and change record to the selected [release authority](../../architecture/model/platform-services/software-supply/software-delivery/HomelabDeliveryIntegration.sysml). Tier 1 promotion checks its own project and Flux revision. Tier 2 uses a separately approved operator recipe. |
| Which Pods can receive traffic? | Follow the current Deployment through the controlling ReplicaSet. Compare each ready Pod with its template and registered node, then compare the Service's ready backend identities and addresses. |
| Does the service work? | Verify the private request, certificate, response and isolation. Retain the owner's decision under [the application handoff case](../../architecture/model/platform-services/software-supply/software-delivery/DeliveryVerificationCases.sysml). |

## Compare private records

Use one protected directory per attempt outside Git. Keep the approved review independent
of the observation. Do not copy tokens, kubeconfigs, Secret objects, environment values
containing credentials or signing material into these records. The example manifest
references an existing Secret by name. Use the upstream Linux checkout and its existing
model binding environment with PyYAML.

```bash
python3 scripts/skyview/check_workload_execution.py \
  --review "$private/review.json" \
  --manifest "$private/lab-demo.yml" \
  --observation "$private/observation.json"
```

The [checker](../../scripts/skyview/check_workload_execution.py) reads local files only.
The following example illustrates the review structure. Replace every example value
with the selected installation's approved inputs. Use exact file bytes for SHA-256
digests and timestamps with explicit time zones.

```json
{
  "attempt": "lab-release-12",
  "approved": true,
  "approvedAt": "2026-01-02T09:00:00Z",
  "maxAgeSeconds": 300,
  "cluster": "lab-installation-id",
  "writer": "tier2-operator",
  "revision": "reviewed-recipe-revision",
  "namespace": "lab-demo",
  "deployment": "lab-app",
  "service": "lab-app",
  "container": "app",
  "nodeUIDs": {"worker-1": "registered-node-uid"},
  "manifestSHA256": "<digest of the reviewed multi-document YAML>"
}
```

Obtain the node names and UIDs from the [qualified cluster](../deployment/stage-04-kubernetes/README.md#step-19-accept-operation-and-recovery).
Keep the cluster identity stable across changes of client context. In the observation
record the actual `cluster`, `writer`, `revision`, `reviewSHA256` and final `observedAt`.
Set `authorityVerified` only after independently checking the writer and API authority.
Set `stillCurrent` only after rechecking the accepted revision at the end of the run.

Include the following Kubernetes JSON objects under those same top-level keys.
Capture complete results for the selected scope, including all pages. Preserve object
UIDs, controller references, selectors, conditions and runtime fields. Use an authorized
observer where the application reader lacks visibility. Never extend that reader's
privileges simply to collect these records.

| Observation key | Required content |
| --- | --- |
| `deployment`, `finalDeployment` | Read the target before and after the other observations. Require the same UID and generation, the approved spec and complete readiness at both reads. |
| `replicaSet` | The current revision with its Pod template and Deployment controller reference. Preserve historical revisions separately. |
| `pods` | Array of all serving candidate Pods, including their controller UIDs, labels, scheduling, identities, IPs, phase, readiness and actual container image IDs. |
| `nodes` | Array of referenced Node objects with UIDs and readiness. VM and physical placement need their own infrastructure observations. |
| `service`, `endpointSlices` | Service and array of its EndpointSlices. Keep port names, protocols, resolved port numbers, address families, addresses, Pod target references, serving conditions and Service ownership. Duplicated targets cannot replace a missing Pod. |

## Private Lab route

For the [private application](../deployment/stage-10-lab-environments/README.md#verify-the-private-route)
include a `privateRoute` object in the review. Populate these values independently
from the approved Tier 2 inputs. This example uses a synthetic class and namespace.

```json
{
  "ingress": "lab-app",
  "host": "demo.lab.test",
  "tlsSecret": "lab-tls",
  "ingressClass": "internal",
  "ingressNamespace": "ingress"
}
```

In the observations supply `ingress` and the complete `networkPolicies` array for the
selected Lab namespace. Retain the namespace, object name, UID and spec. The comparison
requires the two reviewed policies, default denial and the selected ingress namespace
on the application's actual TCP port. It follows the private hostname and Secret
reference through the Ingress to the allocated ClusterIP Service and its selected port.
The starter admits the entire ingress namespace. Review who can run there.

After Stage 10 Step 5b, set `telemetryPolicies` to `true` inside `privateRoute`.
Append both approved NetworkPolicy documents from the Tier 2 telemetry render to
the application YAML with document separators before calculating `manifestSHA256`.
Include all four policies in the observation. The checker compares the full
`otel-agent` and `application-to-otel` specifications against that reviewed render.
Repeat the comparison after updates and rollbacks. Missing or extra policies
leave the route unconfirmed.

`routeConfiguration` is `unassessed` if the selection is absent. A match covers only
the selected object specifications. Check controller annotations, actual policy
enforcement, DNS answers, TLS identity, the client response and refused paths separately
under [the route case](../../architecture/model/security-and-privacy/service-access/ServiceRouteVerificationCases.sysml).

## Interpret the result

Exit zero reports `matched`, the distinct serving Pod and node counts and the input
digests. The [existing target comparison](../../tier-1/scripts/promotion_flux.py)
checks Deployment convergence. The additional checks cover the actual controller
chain, service account, image and backends. For the Lab application, the Service
targets the named `http` port. Each EndpointSlice must report the number that name
resolves to on the reviewed application container and the observed Pods. Each address
must belong to the referenced Pod. The checks depend on the observer for the
authenticity and completeness of the supplied records. Replica count and node count
alone establish no failure tolerance.

This check requires the selected container's running image ID to resolve directly to
the approved repository and digest. A platform-specific child digest, an opaque runtime
ID, a changed render or an incomplete snapshot withholds the result. Retain a separate
verified mapping for a multi-platform release. Do not rewrite an observed ID. A Helm
release, a Job, an undeclared container port or a different credential profile requires
its own applicable checks.

Keep failures and the latest observation. A nonzero exit withholds the handoff. If
the desired revision changed, start a new review. For recovery follow the original
authority and [approved rollback path](../deployment/stage-10-lab-environments/step-3a-application.md#verify-the-application-release).
Record return of service, restored protection and missed deadlines separately.
`serviceAcceptance` remains `unassessed` until the application and owner checks are complete.

The [native cases](../../tests/fixtures/WorkloadExecutionProbe.sysml) exercise the
[decision](../../architecture/model/platform-services/workload-execution/kubernetes/KubernetesFunctionalArchitecture.sysml).
The [offline tests](../../tests/test_workload_execution.py) render the real Lab template
and use synthetic API records. Neither exercises a live installation.
