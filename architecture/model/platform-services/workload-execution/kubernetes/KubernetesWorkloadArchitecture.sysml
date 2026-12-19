package KubernetesWorkloadArchitecture {
    private import ScalarValues::Integer;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import TalosKaasMemberRealization::TierLocalTalosRoot;
    private import TalosKaasMemberRealization::TalosVirtualMachine;

    doc /* Kubernetes API scope and runtime realization are separate concerns. Selected cluster
        contexts compose namespace scopes and expose cluster-scoped resources at their own level.
        A Service selector does not establish ownership. Workload Pods and Kubernetes node placement
        are reconciled at runtime. See docs/engineering/conventions.md. */

    part def KubernetesClusterScope {
        ref part clusterRole : KubernetesService;
        ref part runtime : TierLocalTalosRoot;
        part nodes[0..*] : KubernetesNode;
        doc /* The logical cluster role and Talos runtime re-use their existing native identities.
            The Kubernetes Node API resources reflect registration; expected VM roles and counts
            come from the selected Talos context. Actual registration needs site readback. */
    }

    part def KubernetesNamespaceScope {
        doc /* Context for namespaced API objects. A Namespace is itself a cluster-scoped resource.
            Distinct namespaces under the same cluster do not compose one another. */
    }

    part def KubernetesNode {
        ref part guest : TalosVirtualMachine;
        doc /* In these profiles an observed Node maps to one VM. Match node identity to Talos
            and Proxmox inventory to resolve the actual VM and physical host. */
    }

    item def KubernetesPodTemplate {
        doc /* Declarative PodTemplateSpec. IaC owns concrete image, labels, ports and mounts. */
    }

    part def KubernetesWorkloadObject {
        item podTemplate : KubernetesPodTemplate;
        doc /* Desired API object. Reconciliation, readiness and actual Pod membership are separate. */
    }

    part def KubernetesDeployment specializes KubernetesWorkloadObject;
    part def KubernetesDaemonSet specializes KubernetesWorkloadObject;
    part def KubernetesReplicaSet specializes KubernetesWorkloadObject;
    part def KubernetesJob specializes KubernetesWorkloadObject;
    part def KubernetesStatefulSet specializes KubernetesWorkloadObject {
        attribute desiredReplicas : Integer;
    }

    part def KubernetesPod {
        ref item sourceTemplate : KubernetesPodTemplate;
        ref part scheduledNode[0..1] : KubernetesNode;
        doc /* Reconciled Pod role. A scheduled node is optional while the Pod is pending.
            Use observed owner UIDs and Pod nodeName for runtime claims. */
    }

    part def DeploymentRevision specializes KubernetesReplicaSet {
        ref part owningDeployment[1] : KubernetesDeployment;
        item revisionTemplate : KubernetesPodTemplate :>> KubernetesWorkloadObject::podTemplate {
            doc /* Retained ReplicaSets may carry a different template than the current Deployment. */
        }
    }

    part def DeploymentPod specializes KubernetesPod {
        ref part owningReplicaSet[1] : DeploymentRevision;
        ref item :>> sourceTemplate = owningReplicaSet.revisionTemplate;
    }

    part def KubernetesServiceObject {
        doc /* Kubernetes access resource. Its selector or explicitly managed endpoint informs
            routing; selected Pods retain their own actual workload owners. */
    }
}
