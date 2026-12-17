package KubernetesVerificationCases {
    verification def <'HL-VC-K8S-AUTHORITY'> assessClusterAuthority {
        subject cluster : HomelabLogicalArchitecture::KubernetesService;
        objective { verify KubernetesRequirements::independentAuthority; }
        doc Setup /* Bind one cluster, its tier, original state, approved writer, saved plan and
            physical host mapping. Recheck after maintenance or recovery. Keep private evidence
            with the owner. Never copy credentials into test output. */
        doc Method /* Compare the complete planned VM and node populations, bootstrap identity,
            scheduling option and selected voter distribution. Submit the wrong tier and an
            unsafe placement to the offline check. Compare fresh guest and voting membership
            observations against the same plan. In authorized isolation also check each cluster's
            API authority, state and administrator scope before and after the change. */
        doc Acceptance /* Refuse mismatched targets or missing evidence. Confirm that only the
            intended cluster changed, has its own control history and accepts its own admin scope.
            The same cluster-local privileges must grant no administration of either peer or the
            provider. A matching topology leaves these authorization checks open. Assess API
            continuity, actual quorum and recovery timing separately under physical host loss. */
    }
    verification <'HL-VC-K8S-LAB'> checkLab : assessClusterAuthority {
        subject cluster : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    }
    verification <'HL-VC-K8S-SERVICES'> checkServices : assessClusterAuthority {
        subject cluster : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS';
    }
    verification <'HL-VC-K8S-CONTROL'> checkControl : assessClusterAuthority {
        subject cluster : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    }
    dependency <'HL-K8S-VC-LAB-PLAN'> from checkLab to KubernetesProductArchitecture::'Cluster provisioning'::'Tier 2 Talos root';
    dependency <'HL-K8S-VC-SERVICES-PLAN'> from checkServices to KubernetesProductArchitecture::'Cluster provisioning'::'Tier 1 Talos root';
    dependency <'HL-K8S-VC-CONTROL-PLAN'> from checkControl to KubernetesProductArchitecture::'Cluster provisioning'::'Tier 0 Talos root';
    dependency <'HL-K8S-VC-AUTHORITY'> from assessClusterAuthority to HomelabChangeVerification::assessChangeAuthority;
    dependency <'HL-K8S-VC-STATE'> from assessClusterAuthority to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-K8S-VC-UPDATE'> from assessClusterAuthority to HomelabChangeVerification::assessProtectedGuestMaintenance;
    dependency <'HL-K8S-VC-LOSS'> from HomelabRecoveryVerificationCases::assessKaasHostLoss to assessClusterAuthority;

    case <'HL-VAL-K8S'> validateClusterHandoff {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can each tier operate its own cluster and recover access without taking
                ownership of the shared infrastructure or another cluster? */
        }
        doc Decision /* Have each owner identify their target and scoped access, follow a refused
            change through correction and use the accepted API. Include a Control recovery
            walkthrough with Lab unavailable. Record usability and recovery decisions separately
            from test verdicts. Site and owner acceptance remain open. */
    }
    dependency <'HL-K8S-VAL-SCENARIO'> from validateClusterHandoff to KubernetesUseCases::provisionCluster;
    dependency <'HL-K8S-VAL-LAB'> from validateClusterHandoff to checkLab;
    dependency <'HL-K8S-VAL-SERVICES'> from validateClusterHandoff to checkServices;
    dependency <'HL-K8S-VAL-CONTROL'> from validateClusterHandoff to checkControl;
    dependency <'HL-K8S-VAL-RECOVERY'> from validateClusterHandoff to HomelabRecoveryVerificationCases::assessControlLabLoss;
}
