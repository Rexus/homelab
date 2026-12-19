package LabWorkloadProductArchitecture {
    private import KubernetesWorkloadArchitecture::KubernetesClusterScope;
    private import KubernetesWorkloadArchitecture::KubernetesNamespaceScope;
    private import KubernetesWorkloadArchitecture::KubernetesDeployment;
    private import KubernetesWorkloadArchitecture::DeploymentRevision;
    private import KubernetesWorkloadArchitecture::DeploymentPod;
    private import KubernetesWorkloadArchitecture::KubernetesServiceObject;
    private import KubernetesVerificationCases::assessWorkloadExecution;

    doc /* Stage 10 application choice. The Tier 2 lab_environment role owns the template,
        namespace, replica input and digest. Select this example independently of any
        Tier 1 promotion. Actual object UIDs and Pod assignments require fresh observations. */

    part <'HL-LAB-WORKLOAD-CLUSTER'> lab : KubernetesClusterScope {
        ref part :>> clusterRole = HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        ref part :>> runtime = TalosKaasMemberRealization::'Lab Talos reference runtime';
        part <'HL-LAB-WORKLOAD-NAMESPACE'> 'lab-demo' : KubernetesNamespaceScope {
            part <'HL-LAB-WORKLOAD-ACCOUNT'> 'lab-app ServiceAccount' {
                attribute autoMount : ScalarValues::Boolean = false;
                doc /* Workload identity only. The reader group has a separate RoleBinding. */
            }
            part <'HL-LAB-WORKLOAD-READER'> 'application-reader RoleBinding' {
                doc /* The approved group can inspect selected namespace resources.
                    The role grants neither Secret access nor application writes. */
            }
            part <'HL-LAB-WORKLOAD-ROLE'> 'application-reader Role';
            dependency <'HL-LAB-WORKLOAD-GRANT'> 'Role' from 'application-reader RoleBinding' to 'application-reader Role';
            part <'HL-LAB-WORKLOAD-TLS'> 'Ingress TLS Secret' {
                doc /* Existing namespaced prerequisite. The site selects its supplier.
                    The Ingress consumes it. The application Pod has no corresponding mount. */
            }
            part <'HL-LAB-WORKLOAD-INGRESS'> 'lab-app Ingress';
            part <'HL-LAB-WORKLOAD-SERVICE'> 'lab-app Service' : KubernetesServiceObject;
            part <'HL-LAB-WORKLOAD-DEPLOYMENT'> 'lab-app Deployment' : KubernetesDeployment {
                attribute referenceReplicas : ScalarValues::Integer = 2;
            }
            part <'HL-LAB-WORKLOAD-REVISIONS'> 'lab-app ReplicaSets'[0..*] : DeploymentRevision {
                ref part :>> owningDeployment = 'lab-app Deployment';
            }
            part <'HL-LAB-WORKLOAD-PODS'> 'lab-app Pods'[0..*] : DeploymentPod {
                ref part :>> owningReplicaSet subsets 'lab-app ReplicaSets';
                ref part :>> scheduledNode subsets lab.nodes;
            }
            dependency <'HL-LAB-WORKLOAD-HTTPS'> 'TLS' from 'lab-app Ingress' to 'Ingress TLS Secret';
            dependency <'HL-LAB-WORKLOAD-BACKEND'> 'Route' from 'lab-app Ingress' to 'lab-app Service';
            dependency <'HL-LAB-WORKLOAD-SELECT'> 'Select' from 'lab-app Service' to 'lab-app Pods';
            dependency <'HL-LAB-WORKLOAD-CREDENTIAL'> 'Run as' from 'lab-app Pods' to 'lab-app ServiceAccount';
            dependency <'HL-LAB-WORKLOAD-OWNER'> 'Pod owner' from 'lab-app Pods' to 'lab-app ReplicaSets';
            dependency <'HL-LAB-WORKLOAD-CONTROLLER'> 'Owner' from 'lab-app ReplicaSets' to 'lab-app Deployment';
        }
    }
    dependency <'HL-LAB-WORKLOAD-ROOT'> from lab to
        HomelabLabEnvironmentSpecification::'Stage 10 workload deployment choices'::'Talos Kubernetes root';

    action <'HL-FN-LAB-CHECK-SERVING'> checkServing : KubernetesFunctionalArchitecture::ConfirmServingRevision {
        ref part :>> target = lab.clusterRole;
        ref part :>> workload = lab.'lab-demo'.'lab-app Deployment';
        ref part :>> route = lab.'lab-demo'.'lab-app Service';
        doc /* Resolve desired from the accepted lab_environment_replicas for this application.
            The starter count does not constrain other selections. */
    }
    allocation <'HL-LAB-WORKLOAD-TARGET'> allocate checkServing to lab.clusterRole;
    verification <'HL-VC-LAB-CHECK-SERVING'> checkLabApplication : assessWorkloadExecution {
        subject cluster : HomelabLogicalArchitecture::KubernetesService = lab.clusterRole;
        ref action observation : KubernetesFunctionalArchitecture::ConfirmServingRevision = checkServing;
        doc /* Compare the rendered Deployment, Pod identity and Service against the selected
            cluster. Verify the reader's effective grants, no token automount, private TLS,
            namespace isolation and an actual application request as separate exercises. */
    }
    dependency <'HL-LAB-WORKLOAD-KAAS'> 'API' from checkLabApplication to KubernetesVerificationCases::checkLab;
    dependency <'HL-LAB-WORKLOAD-READER-SCOPE'> 'Reader' from checkLabApplication to IdentityVerificationCases::assessIdentityAccess;
    dependency <'HL-LAB-WORKLOAD-SECRET-SCOPE'> 'TLS' from checkLabApplication to HomelabSecretAccess::assessSecretLifecycle;
    dependency <'HL-LAB-WORKLOAD-SCOPE'> 'Boundary' from checkLabApplication to HomelabLabEnvironmentSpecification::assessLabEnvironmentIsolation;
    dependency <'HL-LAB-WORKLOAD-SECRET-USE'> from lab::'lab-demo'::'Ingress TLS Secret'
        to HomelabSecretAccess::scopedSecretBoundary;
    dependency <'HL-LAB-WORKLOAD-GROUP'> from lab::'lab-demo'::'application-reader RoleBinding'
        to IdentityRequirements::scopedIdentityAccess;
}
