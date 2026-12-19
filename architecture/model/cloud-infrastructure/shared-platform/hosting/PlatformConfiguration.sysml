package PlatformConfiguration {
    private import ScalarValues::*;
    private import ControlFunctions::*;

    doc /* Reusable design parameters and constraints, not discovered inventory or an installer.
        Counts of physical hosts, each KaaS's control-plane/worker members, Ceph storage hosts,
        monitors and per-host OSDs are independent. Named configurations select values elsewhere.
        The reference configurations prove one host loss. A deployment can request stronger
        coverage through the host SLA and must check each simultaneous loss set. Capacity, flush durability,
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

    constraint def <'HL-CFG-CEPH-MANAGER-PLACEMENT'> ManagerPlacement {
        in hosts : Integer;
        in managers : Integer;
        in byHost : Integer[0..*] ordered nonunique;
        hosts >= 2 and managers >= 2 and SequenceFunctions::size(byHost) == hosts and
            byHost->forAll { in count : Integer; count == 0 or count == 1 } and
            NumericalFunctions::sum(byHost) == managers
    }
    constraint def <'HL-CFG-CEPH-MANAGER-PAIR'> ManagerPair {
        in hosts : Integer;
        in managers : Integer;
        in byHost : Integer[0..*] ordered nonunique;
        managers == 2 and ManagerPlacement(hosts, managers, byHost)
    }
    constraint def <'HL-CEPH-MANAGER-RETAINED'> ManagerRetained {
        in configured : Integer;
        in available : Integer;
        configured >= 2 and available >= 1 and available <= configured
    }
    part def <'HL-CFG-CEPH-TYPE'> CephConfiguration {
        attribute hostCount : Integer;
        attribute storageHostCount : Integer;
        attribute storageHostIndices : Integer[storageHostCount] ordered;
        attribute osdCountsByHost : Integer[storageHostCount] ordered nonunique;
        attribute monitorCount : Integer;
        attribute monitorQuorum : Integer;
        attribute monitorsByHost : Integer[hostCount] ordered nonunique;
        attribute managerCount : Integer;
        attribute managersByHost : Integer[hostCount] ordered nonunique;
        assert constraint { ManagerPlacement(hostCount, managerCount, managersByHost) }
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
    item def <'HL-VM-SIZE'> GuestSize {
        attribute key : String;
        attribute cores : Integer;
        attribute memoryMiB : Integer;
        doc /* One entry from shared/config/guest-sizes.json, vm map. The binding resolves
            a profile and explicit overrides before comparing the actual Terraform devices. */
    }
    item def <'HL-VM-COMMITMENT'> GuestCommitment {
        ref item profile[0..1] : GuestSize;
        attribute coresPerSocket : Integer;
        attribute sockets : Integer;
        attribute vcpu : Integer = coresPerSocket * sockets;
        attribute memoryMiB : Integer;
        attribute bootGiB : Integer;
        attribute dataGiB : Integer[0..*] ordered nonunique;
        assert constraint { coresPerSocket > 0 and sockets > 0 and memoryMiB > 0 and bootGiB > 0 }
        doc /* One deployed VMID. A direct sizing selection can omit the profile.
            Reserve template images and infrastructure overhead outside guest demand. */
    }
    item def <'HL-HOST-CAPACITY'> InstalledCapacity {
        attribute physicalCores : Integer;
        attribute memoryMiB : Integer;
        attribute localGiB : Integer;
        attribute reservedCores : Integer;
        attribute reservedMiB : Integer;
        attribute reservedGiB : Integer;
        doc /* Host and storage services consume protected reserves before VM admission.
            Count physical cores separately from virtual processors and SMT siblings. */
    }
    item def <'HL-HOST-INVENTORY-READING'> HostReading {
        ref part server : PlatformLogicalArchitecture::ServerEquipment;
        attribute onlinePhysicalCores : Integer;
        attribute usableMemoryMiB : Integer;
        attribute observedAt : String;
        doc /* A dated observation of one approved server. Firmware and kernel reservations
            can make usable memory smaller than the installed DIMM total. Check system,
            disk and adapter identities independently of the numerical capacity floor. */
    }
    constraint def <'HL-HOST-CAPACITY-MATCH'> HostCapacityMatches {
        in selectedCores : Integer;
        in onlineCores : Integer;
        in selectedMiB : Integer;
        in usableMiB : Integer;
        selectedCores > 0 and selectedCores == onlineCores and
            selectedMiB > 0 and selectedMiB <= usableMiB
    }
    item def <'HL-HOST-LOSS-SLA'> HostRestorationSla specializes HomelabRecoveryRequirements::RestorationSla {
        attribute requiredHostLosses : Integer;
        attribute firstHostDeadlineSeconds : Integer;
        assert constraint { requiredHostLosses >= 1 and firstHostDeadlineSeconds > 0 and
            firstHostDeadlineSeconds <= protectionDeadlineSeconds }
        doc /* The owner sets the simultaneous loss budget independently of the elapsed
            targets. First safe return, usable service and restored protection are distinct. */
    }
    item def <'HL-SIZING-POLICY'> HardwarePolicy {
        ref item agreement : HostRestorationSla;
        attribute minimumOnlineHosts : Integer;
        attribute growthPercent : Integer;
        attribute cpuTargetPercent : Integer;
        attribute cpuPeakPercent : Integer;
        attribute cpuRatioCapPercent : Integer;
        doc /* Reserve growth across the commissioned VM population. Bound CPU sharing
            by both the approved ceiling and a justified simultaneous load. Without load
            evidence use full demand. Never apply the vCPU allowance to guest memory. */
    }
    constraint def <'HL-SIZE-SURVIVORS'> SurvivingPopulation {
        in hosts : Integer;
        in maintenance : Boolean;
        in failures : Integer;
        in minimumOnline : Integer;
        TopologyAllowed(maintenance, hosts, hosts) and failures >= 1 and minimumOnline >= 2 and
            hosts - failures - (if maintenance ? 1 else 0) >= minimumOnline
    }
    constraint def <'HL-OUTAGE-POPULATION'> OutagePopulation {
        in hosts : Integer;
        in maintenance : Boolean;
        in drained : Integer;
        in failed : Integer;
        in lossBudget : Integer;
        in remaining : Integer;
        in minimumOnline : Integer;
        SurvivingPopulation(hosts, maintenance, lossBudget, minimumOnline) and
            (drained == 0 or (maintenance and drained == 1)) and
            failed >= 0 and failed <= lossBudget and
            remaining == hosts - drained - failed and remaining >= minimumOnline
    }
    constraint def <'HL-SIZE-DEMAND'> TotalCommitment {
        in members : Integer;
        in quantities : Integer[0..*] ordered nonunique;
        in total : Integer;
        members > 0 and SequenceFunctions::size(quantities) == members and
            quantities->forAll { in amount : Integer; amount >= 0 } and
            NumericalFunctions::sum(quantities) == total
    }
    constraint def <'HL-SIZE-RAM'> UnsharedCapacity {
        in total : Integer;
        in growth : Integer;
        in available : Integer;
        total >= 0 and growth >= 0 and available >= 0 and
            total * (100 + growth) <= 100 * available
    }
    constraint def <'HL-SIZE-CPU'> CpuCapacity {
        in vcpu : Integer;
        in growth : Integer;
        in physical : Integer;
        in peak : Integer;
        in target : Integer;
        in cap : Integer;
        physical > 0 and vcpu > 0 and growth >= 0 and peak >= 1 and peak <= 100 and
            target >= 1 and target <= 100 and cap >= 100 and
            vcpu * (100 + growth) <= physical * cap and
            vcpu * (100 + growth) * peak <= 100 * physical * target
    }
    constraint def <'HL-SIZE-CEPH'> ReplicatedCapacity {
        in copies : Integer;
        in minimumForIO : Integer;
        in domains : Integer;
        in unavailable : Integer;
        in requiredGiB : Integer;
        in effectiveGiB : Integer;
        minimumForIO >= 2 and domains >= copies and unavailable >= 0 and
            copies - unavailable >= minimumForIO and requiredGiB >= 0 and requiredGiB <= effectiveGiB
    }
    constraint def <'HL-SIZE-REBUILD'> RebuildCapacity {
        in copies : Integer;
        in survivingDomains : Integer;
        in requiredGiB : Integer;
        in rebuildGiB : Integer;
        copies >= 2 and survivingDomains >= copies and
            requiredGiB >= 0 and rebuildGiB >= requiredGiB
    }
    constraint def <'HL-REBUILD-MILESTONE'> RebuildAtMilestone {
        in copies : Integer;
        in survivingDomains : Integer;
        in returnedDomains : Integer;
        in whileDown : Boolean;
        in requiredGiB : Integer;
        in rebuildGiB : Integer;
        survivingDomains >= 0 and returnedDomains >= 0 and returnedDomains <= 1 and
            (not whileDown or returnedDomains == 0) and
            RebuildCapacity(copies, survivingDomains + returnedDomains, requiredGiB, rebuildGiB)
    }
    item def <'HL-REPLICA-EVIDENCE'> ReplicaEvidence {
        attribute copies : Integer;
        attribute minimumForIO : Integer;
        attribute storageHosts : Integer;
        attribute absentStorageHosts : Integer;
        attribute requiredGiB : Integer;
        attribute effectiveGiB : Integer;
        attribute rebuildGiB : Integer;
        attribute requireRebuildWhileDown : Boolean;
        attribute returnedStorageHosts : Integer;
        attribute configuredManagers : Integer;
        attribute survivingManagers : Integer;
        attribute canRebuild : Boolean = returnedStorageHosts <= absentStorageHosts and
            RebuildAtMilestone(copies, storageHosts - absentStorageHosts, returnedStorageHosts,
                requireRebuildWhileDown, requiredGiB, rebuildGiB);
        attribute fits : Boolean = ReplicatedCapacity(copies, minimumForIO, storageHosts,
            absentStorageHosts, requiredGiB, effectiveGiB) and
            ManagerRetained(configuredManagers, survivingManagers) and canRebuild;
        doc /* One host-separated replicated pool in one outage. Count absent storage
            hosts once, regardless of OSD count. Evaluate immediate I/O before repair.
            Preserve a manager throughout. For each possible first safe return under the
            SLA credit only that failed storage host, never the maintenance target.
            A stricter while-down policy credits no return. Measure logical rebuild GiB
            at the chosen milestone. Check raw free space, continuous management and
            actual restoration separately. */
    }
    constraint def <'HL-STORAGE-HEADROOM'> StorageHeadroom {
        in availableGiB : Integer;
        in additionalGiB : Integer;
        in recoveryGiB : Integer;
        additionalGiB >= 0 and recoveryGiB >= 0 and availableGiB >= additionalGiB + recoveryGiB
    }
    item def <'HL-STORAGE-READING'> StorageReading {
        attribute availableGiB : Integer;
        attribute additionalGiB : Integer;
        attribute recoveryGiB : Integer;
        attribute fits : Boolean = StorageHeadroom(availableGiB, additionalGiB, recoveryGiB);
        doc /* One dated inventory supplies each budget. Round usable free space after
            reserves down and recovery demand up. Compare like units within each budget.
            Use logical GiB for client allocations and raw GiB for replica recovery.
            Check actual backing and placement separately before crediting these values. */
    }
    constraint def <'HL-RENEW-PROTECTION'> ProtectionRenewed {
        in allReturned : Boolean;
        in safeProviders : Boolean;
        in votes : Boolean;
        in observedPlacement : Boolean;
        in currentEvidence : Boolean;
        allReturned and safeProviders and votes and observedPlacement and currentEvidence
    }
    part def <'HL-CFG-DEPLOYMENT-TOPOLOGY'> DeploymentTopology {
        item policy : HardwarePolicy;
        assert constraint { SurvivingPopulation(approvedHosts, maintenance,
            policy.agreement.requiredHostLosses, policy.minimumOnlineHosts) }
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
