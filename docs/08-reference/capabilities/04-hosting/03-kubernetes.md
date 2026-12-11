# Kubernetes topology

Each tier has an independent Kubernetes API, etcd quorum, administrative
credentials and lifecycle state. Tiers separate authority; worker pools organize
capacity within that authority. Talos is the supplied node OS, not the design goal.

Prefer Kubernetes for services with a documented native deployment path when
storage, resource isolation, upgrades and recovery can meet their requirements.
A container image alone is not a supported deployment model. Keep bootstrap,
offline custody and outage visibility independent of the clusters they recover.

## Cluster boundaries

[![Proposed placement of Lab, Services and Control KaaS on three Proxmox hosts](../../../../architecture/generated/HomelabThreeHostPlacement.svg)](../../../../architecture/generated/HomelabThreeHostPlacement.svg)

*Figure: Independent Lab, Services and Control KaaS members consume shared Proxmox capacity. The cluster reference describes control-plane, worker and add-on roles.*
In SkyView, open [HomelabPlacementViews.sysml](../../../../architecture/models/views/HomelabPlacementViews.sysml)
and select **Homelab | Three-host placement — proposed solution**.

<details>
<summary>Cluster authority, control plane, worker policy and add-on roles</summary>

<a id="reference-cluster-boundaries"></a>

| Scope | Named elements |
| --- | --- |
| Tier 2 | Workload cluster · Independent API / etcd / credentials · Development, testing and labs |
| Tier 1 | Platform cluster · Independent API / etcd / credentials · Source, registry and delivery services |
| Tier 0 › Connected runtimes | Control cluster · Independent API / etcd / credentials · IdP, secrets and control services<br>Outside Kubernetes · Dedicated directory VM pair · Protected execution host |
| Tier 0 | Offline root and recovery custody · Outside connected hosts and clusters |

Each tier retains its own cluster authority. Tier 0 also owns dedicated directory and execution
hosts; its offline custody sits outside every connected runtime.

</details>

Read each cluster as a complete administrative boundary, not a worker pool in one
larger cluster. The node VMs sit inside Proxmox as shown in the
[hosting view](01-runtime.md#completed-hosting-model); this figure expands cluster
authority rather than physical host allocation.

Network attachments follow purpose and exposure, not tier numbers. The examples
use Control for Tier 0, application/Services for Tier 1, and lab for Tier 2;
the [network map](../05-networking/README.md) owns VLAN and firewall design.
Sharing Proxmox hosts does not create physical isolation between tiers.

FreeIPA remains on two dedicated Tier 0 VMs and supplies directory federation
to the IdP, as shown in the [identity view](../09-identity/README.md). Offline root keys remain outside
the clusters. The protected infrastructure runner is a Tier 0 execution host,
not a general build pod or a Tier 1 delivery controller.

## Table of contents

- [Cluster boundaries](#cluster-boundaries)
- [Scheduling and capacity](#scheduling-and-capacity)
- [Availability and recovery](#availability-and-recovery)
- [Implementation](#implementation)
- [References](#references)

## Scheduling and capacity

The [scaling view](01-runtime.md#scaling-and-host-capacity) separates larger node VMs, additional workers,
application replicas and physical-host headroom. Choose the layer before changing its inputs.

| Cluster | Compact reference | Optional worker pools |
| --- | --- | --- |
| Tier 0 | Three schedulable control planes; no initial workers | Additional trusted control-service capacity |
| Tier 1 | Three control planes; scheduling enabled for the compact start | Separately budgeted infrastructure, metrics, search and compute capacity |
| Tier 2 | Three control planes; scheduling enabled for the compact start | Development, testing and lab |

Tier 1/2 can instead use dedicated workers with control-plane scheduling disabled.
This is an explicit capacity choice, not an automatic transition. Tier 0 remains
compact unless its trusted services justify additional workers.

[Observability](../11-operations/03-observability.md) uses native Kubernetes workloads with
independent gateway, metrics, search and UI scaling. Qualify backend capacity before
deployment; three small schedulable control planes are not a search-storage budget.
Use dedicated worker pools when storage or resource contention requires separation.

Pools use labels and workload selectors/affinity. Taints with matching tolerations
reserve nodes; a toleration alone does not force a workload onto that pool. [1]
Pools share the API, cluster-wide resources and administrative boundary. Namespaces,
RBAC, quotas and network policy add workload controls, not independent clusters. [2]

General CI must not run untrusted code alongside sensitive infrastructure on the
same hosts. Use isolated execution capacity and ephemeral environments; Tier 2
is a suitable scope for untrusted project builds. Disruptive CNI, CRD, privileged
or cluster-upgrade experiments require a separately owned disposable cluster,
not merely another namespace in the long-lived workload cluster.

## Availability and recovery

Three control planes are an initial quorum topology, not an application HA guarantee.
Separate physical placement, resilient API access, adequate capacity after failure,
storage availability, application replicas and restore tests remain obligations.
Proxmox HA membership must preserve the selected physical failure domains after moves.

The [two scheduling layers](05-availability.md#two-scheduling-layers) explain why pod spread alone
cannot keep node VMs on separate physical hosts. Use the [HA operations recipe](../../../05-operations/01-hosting/proxmox-ha.md)
to maintain selected guest separation after creation and migration.

Tier 0 bootstrap and recovery cannot depend on Tier 1 delivery or normal identity
login. Every cluster retains its own state, node secrets, administrator credentials,
etcd recovery material and workload backups outside that cluster.

## Implementation

Each tier owns `terraform/deployments/kubernetes/`, its Ansible inventory host keys
and IP reservations, and `clusters/tierN/` manifests. Shared owns the stateless
command and approved image/sizing references, never cluster resources or inventory.

The supplied roots support explicit node definitions and a `node-pool` label.
They do not install an autoscaler, self-service controller, add-ons or applications.
Delivery selection is independent: [controller patterns](../10-delivery/02-controllers.md).
Installation: [common Kubernetes procedure](../../../03-deployment/stage-04-kubernetes/procedures/kubernetes.md).
The [Kubernetes deployment path](../../../03-deployment/stage-04-kubernetes/README.md) joins node creation,
platform services and acceptance; [operations](../../../05-operations/01-hosting/kubernetes-and-labs.md)
covers ongoing cluster and lab work.

## References

1. [Kubernetes taints and tolerations](https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/).
2. [Kubernetes multi-tenancy](https://kubernetes.io/docs/concepts/security/multi-tenancy/).
