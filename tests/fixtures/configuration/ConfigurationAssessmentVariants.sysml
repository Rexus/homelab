package ConfigurationAssessmentVariants {
    doc /* Analytical test selections, not accepted deployments or invented site inventories.
        Counts belong to actual native configuration usages; predicates remain in the model.
        The generic populations below expose declared multiplicity bindings, not constructed
        commissioned occurrences or a complete twenty-host placement qualification. */
    part eligibleTwentyHosts : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 20;
        attribute :>> oneHostFailureBudget = 1;
        part :>> lab {
            attribute :>> controlPlaneMemberCount = 5;
            attribute :>> quorum = 3;
            attribute :>> workerCount = 4;
            attribute :>> controlPlaneMembersByHost = (1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        }
        part :>> services {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> workerCount = 2;
            attribute :>> controlPlaneMembersByHost = (1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
        }
        part :>> control {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> workerCount = 0;
            attribute :>> controlPlaneMembersByHost = (1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
        }
        part :>> ceph {
            attribute :>> storageHostCount = 3;
            attribute :>> storageHostIndices = (1, 7, 20);
            attribute :>> osdCountsByHost = (2, 4, 1);
            attribute :>> monitorCount = 3;
            attribute :>> monitorQuorum = 2;
            attribute :>> managerCount = 3;
            attribute :>> managersByHost = (1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
            attribute :>> monitorsByHost = (1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1);
            attribute :>> poolReplicaCount = 3;
            attribute :>> minimumReplicasForIO = 2;
            attribute :>> replicaCopiesByHost = (1, 1, 1);
        }
    }
    part invalidTwoHosts : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 2;
        attribute :>> oneHostFailureBudget = 1;
        part :>> lab {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (2, 1);
        }
        part :>> services {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (2, 1);
        }
        part :>> control {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (2, 1);
        }
        part :>> ceph {
            attribute :>> storageHostCount = 2;
            attribute :>> storageHostIndices = (1, 2);
            attribute :>> monitorCount = 3;
            attribute :>> monitorQuorum = 2;
            attribute :>> monitorsByHost = (2, 1);
            attribute :>> managerCount = 2;
            attribute :>> managersByHost = (2, 0);
            attribute :>> poolReplicaCount = 2;
            attribute :>> minimumReplicasForIO = 2;
            attribute :>> replicaCopiesByHost = (1, 1);
        }
    }
    part executionPopulation : PlatformProductArchitecture::ProxmoxVirtualization {
        ref part :>> configuration = eligibleTwentyHosts;
    }
    part labPopulation : HomelabLogicalArchitecture::KubernetesService {
        ref part :>> configuration = eligibleTwentyHosts.lab;
    }
    part storagePopulation : PlatformProductArchitecture::CephReplicatedBlockService {
        ref part :>> configuration = eligibleTwentyHosts.ceph;
    }
    calc def DeclaredPopulationBindings {
        return : ScalarValues::Boolean =
            executionPopulation.hostCount == eligibleTwentyHosts.hostCount and
            labPopulation.controlPlaneMemberCount == eligibleTwentyHosts.lab.controlPlaneMemberCount and
            storagePopulation.storageHostCount == eligibleTwentyHosts.ceph.storageHostCount and
            storagePopulation.monitorCount == eligibleTwentyHosts.ceph.monitorCount;
    }
}
