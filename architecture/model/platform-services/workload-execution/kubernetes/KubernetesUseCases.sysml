package KubernetesUseCases {
    use case <'HL-UC-K8S-PROVISION'> provisionCluster : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Obtain usable capacity under one tier's independent cluster authority. */ }
        ref action lab : KubernetesFunctionalArchitecture::ProvisionCluster =
            KubernetesLogicalArchitecture::commissionLab;
        ref action services : KubernetesFunctionalArchitecture::ProvisionCluster =
            KubernetesLogicalArchitecture::commissionServices;
        ref action control : KubernetesFunctionalArchitecture::ProvisionCluster =
            KubernetesLogicalArchitecture::commissionControl;
        doc Scenario /* Select one cluster. Resolve its reviewed node plan, protected executor and
            original state. Check voters, workers, placement, scheduling and surviving quorum before
            changing capacity. After the authorized operation compare actual membership, independent
            credentials, API access and effective boot policy. Release only the scoped result. */
        doc Alternatives /* Refuse the wrong scope or an unsafe plan. Resolve missing or conflicting
            observations against the original state before release. During a host failure, qualify
            each affected cluster and restore protection under its own plan. A change to installed
            node software uses the existing maintenance path. Application readiness stays separate. */
    }
    dependency <'HL-K8S-CAPACITY-SCENARIO'> from provisionCluster to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-K8S-MAINTENANCE-SCENARIO'> from provisionCluster to HomelabChangeUseCases::maintainConsumerNodes;
    dependency <'HL-K8S-LOSS-SCENARIO'> from provisionCluster to HomelabSystemSpecification::continueAfterHostLoss;

    use case <'HL-UC-K8S-WORKLOAD-EXECUTION'> confirmWorkload : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Establish which accepted workload actually serves the intended clients. */ }
        doc Scenario /* The owner identifies the authorized writer and desired revision. Inspect the
            namespace, Deployment and its current ReplicaSet, trace each running Pod to a registered
            node and compare the Service backends. Retain the application probe separately. */
        doc Alternatives /* During rollout, after rollback or on a stale read, withhold handoff
            until the selected revision and its endpoints converge. Keep earlier observations. */
    }
    dependency <'HL-K8S-WORKLOAD-CAPACITY'> from confirmWorkload to provisionCluster;
}
