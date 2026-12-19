package ThreeHostBaseline {
    private import HomelabRecoveryVerificationCases::assessHostDegradation;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    doc /* Selected to-be configuration retained from owner decisions on 2026-12-05.
        A/B/C and concrete counts belong here, not in reusable definitions. These are design
        slots, not a discovered inventory. Workers, OSD counts, disk sizes, capacity and both
        SLA deadlines remain unselected. No commissioning or failover is claimed. */
    part <'HL-THREE-HOST-CONFIGURATION'> configuration : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 3;
        attribute :>> oneHostFailureBudget = 1;
        assert constraint <'HL-THREE-HOST-HA-MINIMUM'> {
            HomelabRecoveryRequirements::HighAvailabilityPopulation(hostCount)
        }
        part :>> lab {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (1, 1, 1);
        }
        part :>> services {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (1, 1, 1);
        }
        part :>> control {
            attribute :>> controlPlaneMemberCount = 3;
            attribute :>> quorum = 2;
            attribute :>> controlPlaneMembersByHost = (1, 1, 1);
        }
        part :>> ceph {
            attribute :>> storageHostCount = 3;
            attribute :>> storageHostIndices = (1, 2, 3);
            attribute :>> monitorCount = 3;
            attribute :>> monitorQuorum = 2;
            attribute :>> monitorsByHost = (1, 1, 1);
            attribute :>> managerCount = 2;
            attribute :>> managersByHost = (1, 1, 0);
            attribute :>> poolReplicaCount = 3;
            attribute :>> minimumReplicasForIO = 2;
            attribute :>> replicaCopiesByHost = (1, 1, 1);
        }
    }
    attribute postgresMemberCount : ScalarValues::Integer = 3;
    attribute vaultMemberCount : ScalarValues::Integer = 3;
    attribute postgresSynchronousStandbys : ScalarValues::Integer = 1;
    attribute vaultQuorum : ScalarValues::Integer = 2;

    part def ThreeMemberKaas specializes HomelabLogicalArchitecture::KubernetesService {
        part <'HL-KAAS-MEMBER-A'> memberA : HomelabLogicalArchitecture::ClusterControlPlaneMember
            subsets controlPlaneMembers;
        part <'HL-KAAS-MEMBER-B'> memberB : HomelabLogicalArchitecture::ClusterControlPlaneMember
            subsets controlPlaneMembers;
        part <'HL-KAAS-MEMBER-C'> memberC : HomelabLogicalArchitecture::ClusterControlPlaneMember
            subsets controlPlaneMembers;
        part :>> controlPlaneMembers = (memberA, memberB, memberC);
        assert constraint { configuration.controlPlaneMemberCount == 3 }
    }
    part def PhysicalTopology specializes PlatformLogicalArchitecture::ServerEquipmentGroup {
        part <'HL-HOST-A'> hostA : PlatformLogicalArchitecture::ServerEquipment subsets hosts;
        part <'HL-HOST-B'> hostB : PlatformLogicalArchitecture::ServerEquipment subsets hosts;
        part <'HL-HOST-C'> hostC : PlatformLogicalArchitecture::ServerEquipment subsets hosts;
        part :>> hosts = (hostA, hostB, hostC);
        assert constraint { configuration.hostCount == 3 }
    }
    part def LogicalDatabaseTopology specializes HomelabCapabilityArchitecture::ControlRelationalService {
        attribute :>> memberCount = postgresMemberCount;
        part <'HL-DB-MEMBER-A'> memberA : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part <'HL-DB-MEMBER-B'> memberB : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part <'HL-DB-MEMBER-C'> memberC : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part :>> members = (memberA, memberB, memberC);
    }
    part def LogicalSecretTopology specializes HomelabCapabilityArchitecture::SecretService {
        attribute :>> memberCount = vaultMemberCount;
        part <'HL-SECRET-MEMBER-A'> memberA : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part <'HL-SECRET-MEMBER-B'> memberB : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part <'HL-SECRET-MEMBER-C'> memberC : HomelabCapabilityArchitecture::PersistentServiceMember subsets members;
        part :>> members = (memberA, memberB, memberC);
    }
    part def <'HL-THREE-HOST-SYSTEM'> System specializes HomelabLogicalArchitecture::Homelab {
        ref part :>> configuration = ThreeHostBaseline::configuration;
        part 'Lab KaaS' : ThreeMemberKaas :>> HomelabLogicalArchitecture::Homelab::'Lab KaaS' {
            part <'HL-LAB-MEMBER-A'> memberA : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberA;
            part <'HL-LAB-MEMBER-B'> memberB : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberB;
            part <'HL-LAB-MEMBER-C'> memberC : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberC;
        }
        part 'Services KaaS' : ThreeMemberKaas :>> HomelabLogicalArchitecture::Homelab::'Services KaaS' {
            part <'HL-SERVICES-MEMBER-A'> memberA : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberA;
            part <'HL-SERVICES-MEMBER-B'> memberB : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberB;
            part <'HL-SERVICES-MEMBER-C'> memberC : HomelabLogicalArchitecture::ClusterControlPlaneMember
                :>> ThreeMemberKaas::memberC;
        }
        part 'Control KaaS' : ThreeMemberKaas :>> HomelabLogicalArchitecture::Homelab::'Control KaaS' {
            part <'HL-CONTROL-MEMBER-A'> memberA : ControlKaasTalosReference::StarterSignedControlMemberA
                :>> ThreeMemberKaas::memberA;
            part <'HL-CONTROL-MEMBER-B'> memberB : ControlKaasTalosReference::StarterSignedControlMemberB
                :>> ThreeMemberKaas::memberB;
            part <'HL-CONTROL-MEMBER-C'> memberC : ControlKaasTalosReference::StarterSignedControlMemberC
                :>> ThreeMemberKaas::memberC;
        }
        part Hardware : HomelabLogicalArchitecture::HardwarePlatform :>> HomelabLogicalArchitecture::Homelab::Hardware {
            part 'Physical servers' : PhysicalTopology :>> PlatformLogicalArchitecture::EquipmentPlatform::'Physical servers';
        }
        part Identity : HomelabLogicalArchitecture::IdentityService :>> HomelabLogicalArchitecture::Homelab::Identity {
            part 'Identity provider' : HomelabCapabilityArchitecture::IdentityProvider
                :>> HomelabCapabilityArchitecture::IdentityServices::'Identity provider' {
                part database : LogicalDatabaseTopology :>> HomelabCapabilityArchitecture::IdentityProvider::database;
            }
        }
        part Trust : HomelabLogicalArchitecture::TrustService :>> HomelabLogicalArchitecture::Homelab::Trust {
            part Secrets : LogicalSecretTopology :>> HomelabCapabilityArchitecture::TrustServices::Secrets;
        }
        part 'Operations and recovery' : HomelabLogicalArchitecture::OperationsService
            :>> HomelabLogicalArchitecture::Homelab::'Operations and recovery' {
            part Inventory : HomelabCapabilityArchitecture::InventoryManagement
                :>> HomelabCapabilityArchitecture::OperationsAndRecovery::Inventory {
                part database : LogicalDatabaseTopology :>> HomelabCapabilityArchitecture::InventoryManagement::database;
            }
        }
    }

    part def ProxmoxTopology specializes PlatformProductArchitecture::ProxmoxVirtualization {
        doc /* The three node names follow tier-0/terraform/deployments/kubernetes/terraform.tfvars.example.
            Each selects the same runtime type. Its allocation identifies the independent server.
            A site maps its own node names to physical assets. The HA population requirement
            leaves at least two independent hosts after one loss. Recheck quorum and service
            separately before counting either as available. */
        ref part :>> configuration = ThreeHostBaseline::configuration;
        part <'HL-PROXMOX-HOST-A'> pve01 : ProxmoxHostRuntime subsets hosts;
        part <'HL-PROXMOX-HOST-B'> pve02 : ProxmoxHostRuntime subsets hosts;
        part <'HL-PROXMOX-HOST-C'> pve03 : ProxmoxHostRuntime subsets hosts;
        part :>> hosts = (pve01, pve02, pve03);
    }
    part def CephTopology specializes PlatformProductArchitecture::CephReplicatedBlockService {
        ref part :>> configuration = ThreeHostBaseline::configuration.ceph;
        ref part <'HL-CEPH-HOST-A'> hostA : PlatformProductArchitecture::CephHostServices subsets storageHosts;
        ref part monitorA : PlatformProductArchitecture::CephMonitor subsets monitors;
        bind hostA = PlatformProductArchitecture::virtualization.pve01.ceph;
        bind monitorA = hostA.monitors;
        ref part <'HL-CEPH-HOST-B'> hostB : PlatformProductArchitecture::CephHostServices subsets storageHosts;
        ref part monitorB : PlatformProductArchitecture::CephMonitor subsets monitors;
        bind hostB = PlatformProductArchitecture::virtualization.pve02.ceph;
        bind monitorB = hostB.monitors;
        ref part <'HL-CEPH-HOST-C'> hostC : PlatformProductArchitecture::CephHostServices subsets storageHosts;
        ref part monitorC : PlatformProductArchitecture::CephMonitor subsets monitors;
        bind hostC = PlatformProductArchitecture::virtualization.pve03.ceph;
        bind monitorC = hostC.monitors;
        ref part :>> storageHosts = (hostA, hostB, hostC);
        ref part :>> monitors = (monitorA, monitorB, monitorC);
        doc /* The three-storage-host baseline has a monitor on each host. OSD counts stay
            symbolic until the owner selects disks; the per-host collections use those actual
            parameters. The reusable Ceph type permits other host and monitor populations. */
    }
    part def StatefulTopology specializes ControlServicesProductArchitecture::ReplicatedControlService {
        ref part :>> storageProvider = PlatformProductArchitecture::replicatedBlock;
        part memberA : ControlServicesProductArchitecture::StatefulMember subsets members;
        allocation <'HL-STATEFUL-PLACE-A'> allocate memberA
            to HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberA;
        part memberB : ControlServicesProductArchitecture::StatefulMember subsets members;
        allocation <'HL-STATEFUL-PLACE-B'> allocate memberB
            to HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberB;
        part memberC : ControlServicesProductArchitecture::StatefulMember subsets members;
        allocation <'HL-STATEFUL-PLACE-C'> allocate memberC
            to HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberC;
        part :>> members = (memberA, memberB, memberC);
    }
    part def PostgreSQLTopology specializes ControlServicesProductArchitecture::SynchronousPostgreSQL, StatefulTopology {
        attribute :>> memberCount = postgresMemberCount;
        attribute :>> requiredSynchronousStandbys = postgresSynchronousStandbys;
    }
    part def VaultTopology specializes ControlServicesProductArchitecture::VaultRaft, StatefulTopology {
        attribute :>> memberCount = vaultMemberCount;
        attribute :>> votingQuorum = vaultQuorum;
    }

    verification <'HL-VC-THREE-HOST-LOSS'> checkHostLoss : assessHostDegradation {
        subject system : System = HomelabLogicalArchitecture::context.homelab;
        ref part servers : PhysicalTopology = system.Hardware.'Physical servers';
        ref part runtimes : ProxmoxTopology = PlatformProductArchitecture::virtualization;
        ref part storage : CephTopology = PlatformProductArchitecture::replicatedBlock;
        doc Setup /* For each member of servers.hosts map the physical identity to its
            Proxmox runtime, guests, Ceph monitors and OSDs. Trace affected services
            through these allocations and shared paths, including clients of survivors.
            Resolve each OSD's data and optional DB and WAL extents to media on its own host.
            Compare OSD identities, observed pool placement and effective capacity against
            the selected workload and recovery needs. Multiple disks on one server still
            share a failure domain. Withhold acceptance for unresolved bindings or capacity.
            Reconcile the plans before each separately authorized trial from healthy state. */
        doc Degraded /* Lose one host. Withdraw HA at two. Verify Corosync quorum, fencing,
            surviving capacity, each KaaS API and acknowledged Control writes. Check Ceph
            monitor quorum, safe peering and the replica floor on distinct surviving hosts.
            Refuse unsafe writes. Leave a guest pending when no eligible target remains. */
    }
    verification <'HL-VC-THREE-HOST-RETURN'> checkRestoration :
        HomelabRecoveryVerificationCases::assessFailureRestoration {
        subject system : System = HomelabLogicalArchitecture::context.homelab;
        doc Service /* Require a plan for each failed host and affected service. From its
            approved SLA start event record the first successful client transaction and
            the refusal probe. Require continuous observations to claim zero interruption. */
        doc Protection /* Before rejoin qualify the repaired or replacement host, management
            access, Corosync and both Ceph paths. Recheck guest attachments and policy on
            eligible targets. After rejoin verify capacity, cluster membership, voter
            catch-up, host-separated replicas and effective placement before restoring HA.
            Measure both milestones from the same start event and check each deadline.
            Missing evidence leaves the row open. Late protection fails even when
            service continued throughout. */
    }
    dependency <'HL-THREE-HOST-RECOVERY'> from checkHostLoss to checkRestoration;
    dependency <'HL-THREE-HOST-MEDIA'> from checkHostLoss to PlatformProductArchitecture::hostMediaInScope;
    dependency <'HL-THREE-HOST-REPLICAS'> from checkHostLoss to PlatformConfiguration::OneHostReplicaPlacement;
    dependency <'HL-THREE-HOST-KAAS'>
        from checkHostLoss to HomelabRecoveryVerificationCases::assessKaasHostLoss;
    dependency <'HL-THREE-HOST-WRITES'>
        from checkHostLoss to HomelabRecoveryVerificationCases::assessControlHostLossWrites;
    dependency <'HL-THREE-HOST-RESTART'> 'When a fenced restart is selected'
        from checkHostLoss to ProxmoxHaBehavior::assessFencedRestartReadback;
    dependency <'HL-THREE-HOST-MANAGEMENT'>
        from checkRestoration to ProxmoxHostManagementReference::assessDirectHostManagement;
    dependency <'HL-THREE-HOST-NETWORK'>
        from checkRestoration to FoundationNetworkCommissioning::assessNetworkCommissioning;
    dependency <'HL-THREE-HOST-PLACEMENT'>
        from checkRestoration to PlatformAvailabilityScenarios::assessPostRejoinPlacementPolicy;
}
