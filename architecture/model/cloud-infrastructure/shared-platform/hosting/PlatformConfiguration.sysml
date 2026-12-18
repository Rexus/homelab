package PlatformConfiguration {
    private import ScalarValues::*;
    private import ControlFunctions::*;

    doc /* Reusable design parameters and constraints, not discovered inventory or an installer.
        Counts of physical hosts, each KaaS's control-plane/worker members, Ceph storage hosts,
        monitors and per-host OSDs are independent. Named configurations select values elsewhere.
        This contract supports exactly one failed physical host; it does not approximate several
        simultaneous host failures by multiplying a worst-host count. Capacity, flush durability,
        fencing, endpoints and recovery performance still require their own qualification. */

    doc EvaluationCompatibility /* Use the canonical NumericalFunctions::sum on Integer sequences.
        The pinned official evaluator does not evaluate the IntegerFunctions::sum wrapper.
        This keeps the same sequence sum and predicates without copying library arithmetic. */

    part def <'HL-CFG-KAAS-TYPE'> KaasConfiguration {
        attribute hostCount : Integer;
        attribute controlPlaneMemberCount : Integer;
        attribute workerCount : Integer;
        attribute quorum : Integer;
        attribute controlPlaneMembersByHost : Integer[hostCount] ordered nonunique;
        assert constraint <'HL-CFG-KAAS-COUNTS'> {
            KaasCounts(hostCount, controlPlaneMemberCount, workerCount)
        }
        assert constraint <'HL-CFG-KAAS-SURVIVAL'> {
            OneHostQuorumPlacement(hostCount, controlPlaneMemberCount, quorum,
                controlPlaneMembersByHost)
        }
        assert constraint <'HL-CFG-KAAS-SEPARATION'> {
            SeparateVmPlacement(hostCount, controlPlaneMemberCount, controlPlaneMembersByHost)
        }
        doc /* Sequence positions identify physical-host slots in the selected configuration.
            Zero voters on an unused host is allowed. Member count is not host count: e.g.,
            three voters can occupy three of twenty hosts. Workers do not vote in etcd;
            their nonnegative count is independent and has no invented baseline default. */
    }

    part def <'HL-CFG-CEPH-TYPE'> CephConfiguration {
        attribute hostCount : Integer;
        attribute storageHostCount : Integer;
        attribute storageHostIndices : Integer[storageHostCount] ordered;
        attribute osdCountsByHost : Integer[storageHostCount] ordered nonunique;
        attribute monitorCount : Integer;
        attribute monitorQuorum : Integer;
        attribute monitorsByHost : Integer[hostCount] ordered nonunique;
        attribute poolReplicaCount : Integer;
        attribute minimumReplicasForIO : Integer;
        attribute replicaCopiesByHost : Integer[storageHostCount] ordered nonunique;
        assert constraint <'HL-CFG-CEPH-MONITOR-SURVIVAL'> {
            OneHostQuorumPlacement(hostCount, monitorCount, monitorQuorum, monitorsByHost)
        }
        assert constraint <'HL-CFG-CEPH-REPLICA-SURVIVAL'> {
            OneHostReplicaPlacement(hostCount, storageHostCount, storageHostIndices,
                poolReplicaCount, minimumReplicasForIO, replicaCopiesByHost)
        }
        assert constraint <'HL-CFG-CEPH-OSD-COUNTS'> {
            PositiveOsdCounts(storageHostCount, osdCountsByHost)
        }
        doc /* storageHostIndices lists selected physical slots in strictly ascending order;
            other hosts need not run OSDs. This canonical representation selects no new physical
            architecture: normalize a host subset by sorting its indices and reorder the OSD
            and replica-copy vectors together. Unsorted input is rejected as noncanonical,
            not as proof that the underlying host subset is unsafe.
            osdCountsByHost follows that selected order, permits heterogeneous positive counts
            and has no default. Leaving these values unselected is an incomplete configuration,
            not an assertion of one OSD per host or a qualified disk/capacity inventory.
            replicaCopiesByHost is one candidate object/PG placement pattern over those hosts.
            Every admitted placement pattern must satisfy the host-separated replica contract;
            it is not a discovered PG map or a claim that one fixed subset holds every object.
            A monitor vote and a stored data copy have separate placement/quorum contracts.
            These pool guards maintain at least two active copies for I/O after one host loss;
            they do not prove application commit semantics, backups or automatic re-replication. */
    }

    part def <'HL-CFG-PLATFORM-TYPE'> PlatformConfiguration {
        attribute hostCount : Integer;
        attribute oneHostFailureBudget : Integer;
        part lab : KaasConfiguration;
        part services : KaasConfiguration;
        part control : KaasConfiguration;
        part ceph : CephConfiguration;
        bind lab.hostCount = hostCount;
        bind services.hostCount = hostCount;
        bind control.hostCount = hostCount;
        bind ceph.hostCount = hostCount;
        assert constraint <'HL-CFG-PLATFORM-COUNTS'> { PlatformCounts(hostCount, oneHostFailureBudget) }
        doc /* Reusable family contract. The three-host configuration is selected elsewhere.
            Two-host and twenty-host examples are analysis inputs, not accepted site variants.
            A twenty-host choice does not imply twenty control planes or twenty storage hosts.
            Partial selections retain unknown worker/OSD values and cannot receive a complete
            configuration-acceptance verdict merely because the native model is well typed. */
    }

    constraint def PlatformCounts {
        in hostCount : Integer;
        in oneHostFailureBudget : Integer;
        hostCount >= 1 and oneHostFailureBudget == 1
    }
    constraint def <'HL-CFG-TOPOLOGY-ALLOWED'> TopologyAllowed {
        in maintenance : Boolean;
        in approvedHosts : Integer;
        in selectedHosts : Integer;
        approvedHosts == selectedHosts and
            (if maintenance ? HomelabRecoveryRequirements::HostMaintenancePopulation(selectedHosts)
             else HomelabRecoveryRequirements::HighAvailabilityPopulation(selectedHosts))
    }
    part def <'HL-CFG-DEPLOYMENT-TOPOLOGY'> DeploymentTopology {
        attribute maintenance : Boolean;
        attribute approvedHosts : Integer;
        ref part configuration : PlatformConfiguration;
        ref part servers : PlatformLogicalArchitecture::ServerEquipmentGroup;
        ref part runtimes : PlatformProductArchitecture::ProxmoxVirtualization;
        bind servers.configuration = configuration;
        bind runtimes.configuration = configuration;
        assert constraint { TopologyAllowed(maintenance, approvedHosts, configuration.hostCount) }
        doc /* Select either HA alone or HA during one planned drain. The approved
            population is exact for this deployment. Both host collections use the
            same configured count. Reconcile distinct identities and their allocations
            separately. Each cluster, storage service and workload retains its own counts. */
    }
    dependency <'HL-COMBINED-COUNT'> 'Exact approved population' from DeploymentTopology to TopologyAllowed;

    constraint def <'HL-CFG-RESOURCE-BUDGET'> ResourceBudgetFits {
        in capacity : Integer;
        in reserved : Integer;
        in demand : Integer[0..*] ordered nonunique;
        capacity >= 0 and reserved >= 0 and reserved <= capacity and
            demand->forAll { in amount : Integer; amount >= 0 } and
            NumericalFunctions::sum(demand) <= capacity - reserved
    }
    constraint def <'HL-CFG-QUORUM-RETAINED'> QuorumRetained {
        in configuredVotes : Integer;
        in requiredVotes : Integer;
        in availableVotes : Integer;
        configuredVotes > 0 and 2 * requiredVotes > configuredVotes and
            requiredVotes <= availableVotes and availableVotes <= configuredVotes
    }
    constraint def <'HL-CFG-COMBINED-PLACEMENT'> CombinedPlacementAllowed {
        in completeScope : Boolean;
        in eligible : Boolean;
        in separated : Boolean;
        in budgets : Boolean;
        in quorum : Boolean;
        in storage : Boolean;
        in network : Boolean;
        completeScope and eligible and separated and budgets and quorum and storage and network
    }
    constraint def KaasCounts {
        in hostCount : Integer;
        in controlPlaneMemberCount : Integer;
        in workerCount : Integer;
        hostCount >= 1 and controlPlaneMemberCount >= 1 and workerCount >= 0
    }

    constraint def <'HL-CFG-SEPARATE-VMS'> SeparateVmPlacement {
        in hostCount : Integer;
        in memberCount : Integer;
        in membersByHost : Integer[0..*] ordered nonunique;
        ProxmoxHaBehavior::SeparateGroupFits(memberCount, hostCount) and
        SequenceFunctions::size(membersByHost) == hostCount and
        NumericalFunctions::sum(membersByHost) == memberCount and
        membersByHost->forAll { in onHost : Integer; onHost == 0 or onHost == 1 }
    }
    dependency <'HL-CFG-PROTECTION-CONTRACT'> from SeparateVmPlacement
        to PlatformRequirements::protectVmGroup;

    constraint def <'HL-CFG-BALANCED-PAIR-LOAD'> BalancedPairLoad {
        in hostCount : Integer;
        in pairCount : Integer;
        in slotsPerHost : Integer;
        in loadByHost : Integer[0..*] ordered nonunique;
        doc /* Equal-size VMs on interchangeable hosts only. Each load must be the floor
            or ceiling of 2 * pairCount / hostCount. Evaluate full membership on the
            starting pool and again on survivors if full repair there is proposed.
            Check each group's SeparateVmPlacement and simultaneous restart eligibility
            independently. Balance is an example objective, never an HA prerequisite. */
        ProxmoxHaBehavior::SeparateGroupFits(2, hostCount) and pairCount > 0 and
        SequenceFunctions::size(loadByHost) == hostCount and
        NumericalFunctions::sum(loadByHost) == 2 * pairCount and
        loadByHost->forAll { in load : Integer;
            load >= 0 and load <= slotsPerHost and
            (load - 1) * hostCount < 2 * pairCount and
            (load + 1) * hostCount > 2 * pairCount }
    }

    constraint def <'HL-CFG-QUORUM-PLACEMENT'> OneHostQuorumPlacement {
        in hostCount : Integer;
        in memberCount : Integer;
        in quorum : Integer;
        in membersByHost : Integer[0..*] ordered nonunique;

        hostCount >= 1 and memberCount >= 1 and quorum >= 1 and
        SequenceFunctions::size(membersByHost) == hostCount and
        NumericalFunctions::sum(membersByHost) == memberCount and
        2 * quorum > memberCount and 2 * (quorum - 1) <= memberCount and
        membersByHost->forAll { in onHost : Integer;
            onHost >= 0 and memberCount - onHost >= quorum }
    }

    constraint def <'HL-CFG-REPLICA-PLACEMENT'> OneHostReplicaPlacement {
        in hostCount : Integer;
        in storageHostCount : Integer;
        in storageHostIndices : Integer[0..*] ordered nonunique;
        in poolReplicaCount : Integer;
        in minimumReplicasForIO : Integer;
        in replicaCopiesByHost : Integer[0..*] ordered nonunique;

        hostCount >= 1 and storageHostCount >= 1 and storageHostCount <= hostCount and
        poolReplicaCount >= 1 and poolReplicaCount <= storageHostCount and
        minimumReplicasForIO >= 2 and poolReplicaCount - 1 >= minimumReplicasForIO and
        SequenceFunctions::size(storageHostIndices) == storageHostCount and
        SequenceFunctions::size(replicaCopiesByHost) == storageHostCount and
        NumericalFunctions::sum(replicaCopiesByHost) == poolReplicaCount and
        (1..storageHostCount)->forAll { in i : Integer;
            storageHostIndices#(i) >= 1 and storageHostIndices#(i) <= hostCount and
            (if i == 1 ? true else storageHostIndices#(i-1) < storageHostIndices#(i)) and
            replicaCopiesByHost#(i) >= 0 and replicaCopiesByHost#(i) <= 1 }
    }

    constraint def <'HL-CFG-OSD-COUNTS'> PositiveOsdCounts {
        in storageHostCount : Integer;
        in osdCountsByHost : Integer[0..*] ordered nonunique;

        storageHostCount >= 1 and
        SequenceFunctions::size(osdCountsByHost) == storageHostCount and
        osdCountsByHost->forAll { in count : Integer; count >= 1 }
    }

    calc def EvaluateQuorumPlacement {
        in hostCount : Integer;
        in memberCount : Integer;
        in quorum : Integer;
        in membersByHost : Integer[0..*] ordered nonunique;
        return valid : Boolean = OneHostQuorumPlacement(hostCount, memberCount, quorum, membersByHost);
    }
    calc def EvaluateReplicaPlacement {
        in hostCount : Integer;
        in storageHostCount : Integer;
        in storageHostIndices : Integer[0..*] ordered nonunique;
        in poolReplicaCount : Integer;
        in minimumReplicasForIO : Integer;
        in replicaCopiesByHost : Integer[0..*] ordered nonunique;
        return valid : Boolean = OneHostReplicaPlacement(hostCount, storageHostCount,
            storageHostIndices, poolReplicaCount, minimumReplicasForIO, replicaCopiesByHost);
    }
    calc def EvaluateOsdCounts {
        in storageHostCount : Integer;
        in osdCountsByHost : Integer[0..*] ordered nonunique;
        return valid : Boolean = PositiveOsdCounts(storageHostCount, osdCountsByHost);
    }
}
