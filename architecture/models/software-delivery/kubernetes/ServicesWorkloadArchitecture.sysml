package ServicesWorkloadArchitecture {
    private import KubernetesWorkloadArchitecture::KubernetesClusterScope;
    private import KubernetesWorkloadArchitecture::KubernetesNamespaceScope;
    private import KubernetesWorkloadArchitecture::KubernetesWorkloadObject;
    private import KubernetesWorkloadArchitecture::KubernetesDeployment;
    private import KubernetesWorkloadArchitecture::KubernetesReplicaSet;
    private import KubernetesWorkloadArchitecture::KubernetesJob;
    private import KubernetesWorkloadArchitecture::KubernetesPod;
    private import KubernetesWorkloadArchitecture::KubernetesPodTemplate;
    private import KubernetesWorkloadArchitecture::KubernetesServiceObject;

    doc /* First drill-down of the selected Tier 1 promotion runtime. Reuse the existing
        Services KaaS, Talos VM realization and release roles. This package shows namespace,
        workload and runtime ownership boundaries. IaC owns effective configuration. No
        installed Pod, generated name, live replica count or node placement is asserted. */

    part def PromotionReplicaSetRecord specializes KubernetesReplicaSet {
        ref part owningDeployment[1] : KubernetesDeployment;
        item revisionTemplate : KubernetesPodTemplate :>> KubernetesWorkloadObject::podTemplate {
            doc /* Template revision recorded by this ReplicaSet. Older sets may retain an
                earlier revision than the owning Deployment's current desired template. */
        }
    }

    part def PromotionReplicaSetPod specializes KubernetesPod {
        ref part owningReplicaSet[1] : PromotionReplicaSetRecord;
        ref item :>> sourceTemplate = owningReplicaSet.revisionTemplate;
    }

    part def PromotionPipelineJob specializes KubernetesJob {
        item workerTemplate : KubernetesPodTemplate :>> KubernetesWorkloadObject::podTemplate {
            doc /* The selected operation and approved image come from the promotion stage.
                The projected token identifies the delivery-promoter service account to the
                authority over HTTPS. Application Git and signing inputs remain with the authority. */
        }
    }

    part def PromotionJobPod specializes KubernetesPod {
        ref part owningJob[1] : PromotionPipelineJob;
        ref item :>> sourceTemplate = owningJob.workerTemplate;
    }

    part <'HL-K8S-SERVICES-WORKLOADS'> 'Services KaaS workloads' : KubernetesClusterScope {
        ref part :>> clusterRole = HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part :>> runtime = TalosKaasMemberRealization::'Services Talos reference runtime';
        doc Placement /* Pods schedule on eligible Kubernetes nodes of this one contextual
            Services cluster. Its Talos realization owns the control-plane and worker VM
            collections. The starter can schedule on its control planes. Actual Pod-to-node,
            node-to-guest and physical placement require separate site readback. */

        part <'HL-K8S-SERVICES-NS-KUBE-SYSTEM'> 'kube-system' : KubernetesNamespaceScope {
            part <'HL-K8S-SERVICES-CLUSTER-DNS'> 'CoreDNS Deployment' : KubernetesDeployment {
                doc /* The shared platform role gates readiness of coredns in kube-system.
                    Verify effective Service lookup and DNS policy from the consuming Pods. */
            }
        }

        part <'HL-K8S-SERVICES-NS-DEFAULT'> 'default' : KubernetesNamespaceScope {
            part <'HL-K8S-SERVICES-KUBERNETES-API'> 'kubernetes API Service' : KubernetesServiceObject {
                doc /* The Clouddriver account targets https://kubernetes.default.svc at the
                    HTTPS default port. The authority's API client uses the injected Service
                    host and HTTPS port with a 443 fallback. Access remains within this cluster. */
            }
        }

        part <'HL-K8S-SERVICES-NS-SPINNAKER'> spinnaker : KubernetesNamespaceScope {
            doc /* The selected namespace contains native Spinnaker API resources. Each
                controller relation below is a reference between sibling namespaced objects. */
            part <'HL-K8S-SERVICES-ORCA'> orca : KubernetesDeployment {
                item orcaTemplate : KubernetesPodTemplate :>> KubernetesWorkloadObject::podTemplate {
                    doc /* The native Deployment's Pod template contains the Orca container.
                        The accepted overlay selects its image and runtime settings. */
                }
            }
            part <'HL-K8S-SERVICES-ORCA-REPLICASETS'> 'Orca ReplicaSets'[0..*] : PromotionReplicaSetRecord {
                ref part :>> owningDeployment = orca;
            }
            part <'HL-K8S-SERVICES-ORCA-PODS'> 'Orca Pods'[0..*] : PromotionReplicaSetPod {
                ref part :>> owningReplicaSet subsets 'Orca ReplicaSets';
                ref part :>> scheduledNode subsets 'Services KaaS workloads'.nodes;
            }
            part <'HL-K8S-SERVICES-CLOUDDRIVER-DEPLOYMENT'> 'Clouddriver Deployment' : KubernetesDeployment {
                doc /* The selected Deployment uses the Clouddriver service account. The Flux
                    account overlay mounts its scoped kubeconfig and removes the base admin binding. */
            }
            part <'HL-K8S-SERVICES-CLOUDDRIVER-REPLICASETS'> 'Clouddriver ReplicaSets'[0..*] : PromotionReplicaSetRecord {
                ref part :>> owningDeployment = 'Clouddriver Deployment';
            }
            part <'HL-K8S-SERVICES-CLOUDDRIVER-PODS'> 'Clouddriver Pods'[0..*] : PromotionReplicaSetPod {
                ref part :>> owningReplicaSet subsets 'Clouddriver ReplicaSets';
                ref part :>> scheduledNode subsets 'Services KaaS workloads'.nodes;
            }
            part <'HL-K8S-SERVICES-CLOUDDRIVER-SERVICE'> 'Clouddriver Service' : KubernetesServiceObject {
                doc /* Service/clouddriver provides TCP 7002 to the matching Pod endpoints.
                    Orca's selected base URL is http://clouddriver:7002 within spinnaker. */
            }
            dependency <'HL-K8S-SERVICES-CLOUDDRIVER-SELECTOR'> 'Selects matching Clouddriver Pod endpoints'
                from 'Clouddriver Service' to 'Clouddriver Pods';
        }

        part <'HL-K8S-SERVICES-NS-PROMOTION'> 'delivery-promotion' : KubernetesNamespaceScope {
            part <'HL-K8S-SERVICES-PROMOTION-PREVIEW-JOBS'> 'Promotion preview jobs'[0..*] : PromotionPipelineJob {
                doc /* The selected preview manifest uses generateName prefix delivery-preview-.
                    Each invocation declares a Job and waits for completion. */
            }
            part <'HL-K8S-SERVICES-PROMOTION-EXECUTE-JOBS'> 'Promotion execution jobs'[0..*] : PromotionPipelineJob {
                doc /* The selected execution manifest uses generateName prefix delivery-execute-.
                    The pipeline gates submission on its existing judgment verification. */
            }
            part <'HL-K8S-SERVICES-PROMOTION-WORKER-PODS'> 'Promotion preview worker Pods'[0..*] : PromotionJobPod {
                ref part :>> owningJob subsets 'Promotion preview jobs';
                ref part :>> scheduledNode subsets 'Services KaaS workloads'.nodes;
            }
            part <'HL-K8S-SERVICES-PROMOTION-EXECUTE-WORKER-PODS'> 'Promotion execution worker Pods'[0..*] : PromotionJobPod {
                ref part :>> owningJob subsets 'Promotion execution jobs';
                ref part :>> scheduledNode subsets 'Services KaaS workloads'.nodes;
            }
            doc Source /* The two runJobManifest stages in tier-1/pipelines/flux-promotion.yml.j2
                select batch/v1 Job and use the registered delivery-promotion account. The
                actual invocation Job and Pod names and owner UIDs are site evidence. */
        }

        part <'HL-K8S-SERVICES-NS-PROMOTION-AUTHORITY'> 'delivery-promotion-authority' : KubernetesNamespaceScope {
            part <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-DEPLOYMENT'> 'delivery-promotion-authority Deployment' : KubernetesDeployment {
                item authorityTemplate : KubernetesPodTemplate :>> KubernetesWorkloadObject::podTemplate {
                    doc /* The selected authority container carries the credential-bearing
                        service identity and runs under a Recreate Deployment strategy. */
                }
            }
            part <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-REPLICASETS'> 'Authority ReplicaSets'[0..*] : PromotionReplicaSetRecord {
                ref part :>> owningDeployment = 'delivery-promotion-authority Deployment';
            }
            part <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-PODS'> 'Authority Pods'[0..*] : PromotionReplicaSetPod {
                ref part :>> owningReplicaSet subsets 'Authority ReplicaSets';
                ref part :>> scheduledNode subsets 'Services KaaS workloads'.nodes;
            }
            part <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-SERVICE'> 'delivery-promotion-authority Service' : KubernetesServiceObject {
                doc /* v1 Service delivery-promotion-authority exposes HTTPS on TCP 8443
                    to the named https container port. The source-owned label selects
                    matching Authority Pods. The worker pins the configured authority CA. */
            }
            dependency <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-SELECTOR'> 'Selects matching authority Pod endpoints'
                from 'delivery-promotion-authority Service' to 'Authority Pods';
        }

        dependency <'HL-K8S-SERVICES-ORCA-CLOUDDRIVER'> 'Orca invokes Clouddriver over internal HTTP'
            from spinnaker::'Orca Pods' to spinnaker::'Clouddriver Service';
        dependency <'HL-K8S-SERVICES-ORCA-CLUSTER-DNS'> 'Resolves the Clouddriver Service name'
            from spinnaker::'Orca Pods' to 'kube-system'::'CoreDNS Deployment';
        dependency <'HL-K8S-SERVICES-CLOUDDRIVER-CLUSTER-DNS'> 'Resolves the Kubernetes API Service name'
            from spinnaker::'Clouddriver Pods' to 'kube-system'::'CoreDNS Deployment';
        dependency <'HL-K8S-SERVICES-CLOUDDRIVER-KUBERNETES-API'> 'Uses the scoped promotion Jobs account'
            from spinnaker::'Clouddriver Pods' to 'default'::'kubernetes API Service' {
                doc /* Under the selected Flux-adoption account, the manifest grants get,
                    list, watch, create and delete on batch/jobs in delivery-promotion.
                    Other accounts and the direct-mode profile have separate scope. */
            }
        dependency <'HL-K8S-SERVICES-PROMOTION-PREVIEW-DNS'> 'Resolves the authority DNS name for preview'
            from 'delivery-promotion'::'Promotion preview worker Pods' to 'kube-system'::'CoreDNS Deployment';
        dependency <'HL-K8S-SERVICES-PROMOTION-EXECUTE-DNS'> 'Resolves the authority DNS name for execution'
            from 'delivery-promotion'::'Promotion execution worker Pods' to 'kube-system'::'CoreDNS Deployment';
        dependency <'HL-K8S-SERVICES-PROMOTION-WORKER-SERVICE'> 'Requests preview through authority HTTPS'
            from 'delivery-promotion'::'Promotion preview worker Pods'
            to 'delivery-promotion-authority'::'delivery-promotion-authority Service' {
                doc /* POST /preview at
                    https://delivery-promotion-authority.delivery-promotion-authority.svc:8443.
                    The worker egress rule targets the namespace and authority labels on TCP 8443. */
            }
        dependency <'HL-K8S-SERVICES-PROMOTION-EXECUTE-SERVICE'> 'Requests execution through authority HTTPS'
            from 'delivery-promotion'::'Promotion execution worker Pods'
            to 'delivery-promotion-authority'::'delivery-promotion-authority Service' {
                doc /* POST /execute at the same endpoint. The authority admits ingress
                    from delivery-promotion on TCP 8443 and checks the audience, identity
                    and bounded payload. DNS and additional egress are site-owned policy. */
            }
        dependency <'HL-K8S-SERVICES-PROMOTION-TOKENREVIEW'> 'Authority uses its Kubernetes TokenReview permission'
            from 'delivery-promotion-authority'::'Authority Pods'
            to 'default'::'kubernetes API Service' {
                doc /* The authority creates TokenReviews at
                    /apis/authentication.k8s.io/v1/tokenreviews with its own API identity.
                    The projected worker token is the credential reviewed in that request. */
            }

        ref part <'HL-K8S-SERVICES-SPINNAKER-ROLE'> 'Spinnaker release coordination'
            : HomelabCapabilityArchitecture::ReleaseOrchestration =
                HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.Spinnaker;
        ref part <'HL-K8S-SERVICES-PROMOTION-JOB-ROLE'> 'Selected secretless promotion client'
            : HomelabDeliveryReferenceConfigurations::SecretlessPromotionClientJob =
                HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.'Secretless promotion Job';
        ref part <'HL-K8S-SERVICES-PROMOTION-AUTHORITY-ROLE'> 'Selected isolated writer'
            : HomelabDeliveryReferenceConfigurations::IsolatedApplicationPublisher =
                HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.'Promotion authority';
        dependency <'HL-K8S-SERVICES-ORCA-ROLE-TRACE'> 'Runs the promotion stages for Spinnaker'
            from spinnaker::orca to 'Spinnaker release coordination';
        dependency <'HL-K8S-SERVICES-PROMOTION-PREVIEW-SUBMISSION'> 'Orchestrates preview Job submission through Clouddriver'
            from spinnaker::orca to 'delivery-promotion'::'Promotion preview jobs';
        dependency <'HL-K8S-SERVICES-PROMOTION-EXECUTE-SUBMISSION'> 'Orchestrates execution Job submission through Clouddriver'
            from spinnaker::orca to 'delivery-promotion'::'Promotion execution jobs';
        dependency <'HL-K8S-SERVICES-PROMOTION-PREVIEW-ROLE'> 'Uses the existing scoped client contract for preview'
            from 'delivery-promotion'::'Promotion preview jobs' to 'Selected secretless promotion client';
        dependency <'HL-K8S-SERVICES-PROMOTION-EXECUTE-ROLE'> 'Uses the existing scoped client contract for execution'
            from 'delivery-promotion'::'Promotion execution jobs' to 'Selected secretless promotion client';
        dependency <'HL-K8S-SERVICES-PROMOTION-DEPLOYED-WRITER'> 'Runs the existing application writer role'
            from 'delivery-promotion-authority'::'delivery-promotion-authority Deployment' to 'Selected isolated writer';
    }

    verification def <'HL-VC-K8S-SERVICES-PROMOTION-RUNTIME'> assessServicesPromotionWorkloads {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { doc /* Check the selected Services cluster and namespace scopes, controller
            ownership and authorized endpoint bindings for the promotion workloads. */ }
        doc Method /* Planned manifest inspection and approved site readback. Compare exact
            source and overlay revisions, cluster context, object kind, name or generated prefix,
            metadata.namespace, Pod template, scoped service identity, account permissions and
            Service selection against rendered IaC. */
        doc Acceptance /* Record Deployment to ReplicaSet to Pod and Job to Pod controller
            owner UIDs and actual workload template revision. Check the owning objects and
            dependents share the intended namespace. Reconcile ready Service endpoint Pod
            identities separately. Confirm Orca reaches Clouddriver and its configured account
            can perform the intended Job operations and create or delete Jobs only within
            its authorized promotion scope. Confirm worker-side DNS,
            TLS and TCP 8443 route apply to the selected authority and that it can verify the
            audience through its own TokenReview permission. Inspect applied policies and
            refusals. Trace scheduled Nodes to the same Services Talos VM realization and
            eligible hosts. Report render checks separately from actual site readback. */
    }
    dependency <'HL-K8S-SERVICES-PROMOTION-RUNTIME-CHECK'> 'Read back the selected promotion workload ownership'
        from assessServicesPromotionWorkloads to 'Services KaaS workloads';
}
