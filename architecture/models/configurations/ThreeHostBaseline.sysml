package ThreeHostBaseline {
    doc /* Selected to-be configuration retained from owner decisions on 2026-12-05.
        A/B/C and concrete counts belong here, not in reusable definitions. These are design
        slots, not a discovered inventory. Workers, OSD counts, disk sizes, capacity and the
        numeric recovery deadline remain unselected; no commissioning or failover is claimed. */
    part <'HL-THREE-HOST-CONFIGURATION'> configuration : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 3;
        attribute :>> oneHostFailureBudget = 1;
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
        ref part :>> configuration = ThreeHostBaseline::configuration;
        part <'HL-PROXMOX-HOST-A'> hostA : PlatformProductArchitecture::ProxmoxHostRuntime subsets hosts;
        part <'HL-PROXMOX-HOST-B'> hostB : PlatformProductArchitecture::ProxmoxHostRuntime subsets hosts;
        part <'HL-PROXMOX-HOST-C'> hostC : PlatformProductArchitecture::ProxmoxHostRuntime subsets hosts;
        part :>> hosts = (hostA, hostB, hostC);
    }
    part def CephTopology specializes PlatformProductArchitecture::CephReplicatedBlockService {
        ref part :>> configuration = ThreeHostBaseline::configuration.ceph;
        part <'HL-CEPH-HOST-A'> hostA : PlatformProductArchitecture::CephHostServices subsets storageHosts {
            attribute :>> osdCount = CephTopology::configuration.osdCountsByHost#(1);
            ref part :>> monitors = CephTopology::monitorA;
        }
        part monitorA : PlatformProductArchitecture::CephMonitor subsets monitors;
        part <'HL-CEPH-HOST-B'> hostB : PlatformProductArchitecture::CephHostServices subsets storageHosts {
            attribute :>> osdCount = CephTopology::configuration.osdCountsByHost#(2);
            ref part :>> monitors = CephTopology::monitorB;
        }
        part monitorB : PlatformProductArchitecture::CephMonitor subsets monitors;
        part <'HL-CEPH-HOST-C'> hostC : PlatformProductArchitecture::CephHostServices subsets storageHosts {
            attribute :>> osdCount = CephTopology::configuration.osdCountsByHost#(3);
            ref part :>> monitors = CephTopology::monitorC;
        }
        part monitorC : PlatformProductArchitecture::CephMonitor subsets monitors;
        part :>> storageHosts = (hostA, hostB, hostC);
        part :>> monitors = (monitorA, monitorB, monitorC);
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
}
