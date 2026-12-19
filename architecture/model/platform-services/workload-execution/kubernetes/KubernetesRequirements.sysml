package KubernetesRequirements {
    requirement <'HL-REQ-K8S-AUTHORITY'> independentAuthority : SYSMOD::ExtendedRequirement {
        subject cluster : HomelabLogicalArchitecture::KubernetesService;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Each selected Kubernetes service shall retain its own API authority,
                control state and administrative credentials through provisioning,
                node maintenance and recovery on the shared infrastructure. */
        }
        doc Source /* Existing contract of HomelabLogicalArchitecture::KubernetesService and
            docs/reference/capabilities/04-hosting/03-kubernetes.md at 384c925. A worker pool
            or namespace inside another cluster cannot supply that independent authority.
            Review the boundary on a change to the cluster owner, writer or recovery path. */
    }
    dependency <'HL-K8S-AUTHORITY-ORIGIN'> from independentAuthority to KubernetesUseCases::provisionCluster;
    dependency <'HL-K8S-AUTHORITY-CUSTODY'> from independentAuthority to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-K8S-AUTHORITY-BASELINE'> from independentAuthority to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-K8S-AUTHORITY-ISOLATION'> from HomelabRecoveryRequirements::controlLabIndependence to independentAuthority;
    dependency <'HL-K8S-AUTHORITY-LOSS'> from HomelabRecoveryRequirements::kaasHostLoss to independentAuthority;

    requirement <'HL-REQ-K8S-WORKLOAD-EXECUTION'> scopedExecution : SYSMOD::ExtendedRequirement {
        subject cluster : HomelabLogicalArchitecture::KubernetesService;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For an accepted Deployment behind a selector-based Service, the owner shall
                be able to confirm the intended scope, controller ancestry, ready population,
                approved image, node membership and routed backends before release. */
        }
        doc Scope /* Applies to the selected serving workload after convergence. Jobs, external
            endpoints and other controllers need their own evidence. This grants no API write. */
    }
    dependency <'HL-K8S-EXECUTION-ORIGIN'> from scopedExecution to KubernetesUseCases::confirmWorkload;
    dependency <'HL-K8S-EXECUTION-AUTHORITY'> from scopedExecution to independentAuthority;
    dependency <'HL-K8S-EXECUTION-CRITERIA'> from scopedExecution
        to KubernetesFunctionalArchitecture::WorkloadServing;
}
