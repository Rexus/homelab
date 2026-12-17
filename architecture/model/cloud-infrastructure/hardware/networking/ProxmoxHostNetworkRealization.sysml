package ProxmoxHostNetworkRealization {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import PlatformLogicalArchitecture::NetworkEquipment;
    private import PlatformLogicalArchitecture::PhysicalAttachment;
    private import PlatformNetworkArchitecture::NetworkSegment;
    private import PlatformProductArchitecture::SdnGuestAccess;

    port def HostLayerTwoLink;
    part def SwitchPortChoice {
        port cable : PhysicalAttachment;
        attribute switchIdentity[0..1] : String;
        attribute portOrBundleIdentity[0..1] : String;
        doc /* The site records the selected switch and port or aggregation group, tagged VLANs,
            native or drop policy and MTU at both ends. Ordinary LACP terminates on one logical
            switch. A split pair needs supported and verified multi-chassis aggregation. */
    }
    part def PhysicalNicAttachments {
        port cable : PhysicalAttachment;
        port hostLink : HostLayerTwoLink;
        attribute hostInterfaceNames[0..*] : String;
        doc /* Role for selected physical NICs on one eligible Proxmox host. Each actual
            port and cable must be identified before accepting the host. A bond alone does not
            establish independent switches, host links or failover. */
    }
    part def LinuxBond {
        port uplink : HostLayerTwoLink;
        port bridgeSide : HostLayerTwoLink;
        attribute mtu : Integer;
        attribute bondingMode[0..1] : String;
    }
    part def VlanAwareBridge {
        port uplink : HostLayerTwoLink;
        attribute mtu : Integer;
        attribute vlanAware : Boolean = true;
        doc /* A Linux bridge carries only selected VLANs. Membership is independent
            of deployment tier and does not grant routing or firewall permission. */
    }
    part def SecondaryQuorumPath {
        ref part quorumPurpose : NetworkSegment;
        attribute selectedVlan[0..1] : Integer;
        attribute referenceMtu : Integer;
        doc /* Optional separate Corosync link, distinct from the first host interface selection.
            Site chooses its VLAN or a dedicated physical path. 1500 is the conventional
            starting MTU for this reference even when the underlying storage bridge uses 9000. */
    }
    part def MigrationPathSelection {
        attribute selectedNetwork[0..1] : String;
        doc /* Site choice for planned migration, covering every eligible source and target.
            Proxmox otherwise uses its cluster network by default. Qualify the selected path
            without overloading quorum links. No bridge, VLAN or storage port is selected here. */
    }

    abstract part def HostPathTopology {
        part fabricBridge : VlanAwareBridge;
    }
    abstract part def HostStorageFabric specializes HostPathTopology {
        ref part storageClients : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage clients';
        ref part storageReplication : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage replication';
        doc /* Both Ceph paths must be qualified end to end on every eligible host. The site
            can select a switched or direct-mesh storage topology. An initial guest trunk
            alone does not provide this storage fabric. */
    }
    part def InitialGuestTrunk specializes HostPathTopology {
        doc /* Minimum setup verifies the installed vmbr0, host management and a physical
            switch uplink with local recovery access. Bridge ports can be a selected single NIC
            or a previously configured bond. Additional Ceph, HA or migration paths are separate. */
    }
    part def DirectStoragePeerNic {
        port peerCable : PhysicalAttachment;
        port bridgeLink : HostLayerTwoLink;
        doc /* One dedicated physical peer NIC. The site assigns and verifies its hardware
            identity, link and OVS port settings. Each peer role has its own cable. */
    }
    part def OvsRstpStorageBridge {
        port firstPeer : HostLayerTwoLink;
        port secondPeer : HostLayerTwoLink;
        attribute rstpRequired : Boolean = true;
        doc /* One storage-only Open vSwitch vmbr1 per participating host. Both local
            peer NICs are OVS ports. Selected path costs, priorities, MTU and network
            tagging require independent site readback. A Linux bond or Linux bridge
            is not included in this storage path. */
    }
    part def DirectStorageMeshHost {
        ref part equipment : PlatformLogicalArchitecture::ServerEquipment;
        ref part hypervisor : PlatformProductArchitecture::ProxmoxHostRuntime;
        part peerOne : DirectStoragePeerNic;
        part peerTwo : DirectStoragePeerNic;
        part ovs : OvsRstpStorageBridge;
        connection 'First peer NIC joins the local OVS bridge' connect peerOne.bridgeLink to ovs.firstPeer;
        connection 'Second peer NIC joins the local OVS bridge' connect peerTwo.bridgeLink to ovs.secondPeer;
        doc /* A storage attachment realization on one existing Proxmox and physical host
            slot. The two NIC roles and one OVS bridge belong to this realization. Actual
            host management and guest fabric remain separate. */
    }
    part def <'HL-DIRECT-CEPH-FABRIC-TYPE'> DirectMeshStorageTopology specializes HostStorageFabric {
        part <'HL-DIRECT-CEPH-HOST-A'> 'Host A storage attachment' : DirectStorageMeshHost {
            ref part :>> equipment = HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostA;
            ref part :>> hypervisor = PlatformProductArchitecture::virtualization.pve01;
            part <'HL-DIRECT-CEPH-A-TO-B'> 'NIC to Host B' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerOne;
            part <'HL-DIRECT-CEPH-A-TO-C'> 'NIC to Host C' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerTwo;
            part <'HL-DIRECT-CEPH-OVS-A'> 'OVS vmbr1 with RSTP' : OvsRstpStorageBridge :>> DirectStorageMeshHost::ovs;
        }
        part <'HL-DIRECT-CEPH-HOST-B'> 'Host B storage attachment' : DirectStorageMeshHost {
            ref part :>> equipment = HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostB;
            ref part :>> hypervisor = PlatformProductArchitecture::virtualization.pve02;
            part <'HL-DIRECT-CEPH-B-TO-C'> 'NIC to Host C' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerOne;
            part <'HL-DIRECT-CEPH-B-TO-A'> 'NIC to Host A' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerTwo;
            part <'HL-DIRECT-CEPH-OVS-B'> 'OVS vmbr1 with RSTP' : OvsRstpStorageBridge :>> DirectStorageMeshHost::ovs;
        }
        part <'HL-DIRECT-CEPH-HOST-C'> 'Host C storage attachment' : DirectStorageMeshHost {
            ref part :>> equipment = HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostC;
            ref part :>> hypervisor = PlatformProductArchitecture::virtualization.pve03;
            part <'HL-DIRECT-CEPH-C-TO-A'> 'NIC to Host A' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerOne;
            part <'HL-DIRECT-CEPH-C-TO-B'> 'NIC to Host B' : DirectStoragePeerNic :>> DirectStorageMeshHost::peerTwo;
            part <'HL-DIRECT-CEPH-OVS-C'> 'OVS vmbr1 with RSTP' : OvsRstpStorageBridge :>> DirectStorageMeshHost::ovs;
        }
        connection <'HL-DIRECT-CEPH-CABLE-AB'> 'Dedicated cable A–B'
            connect 'Host A storage attachment'.'NIC to Host B'.peerCable to 'Host B storage attachment'.'NIC to Host A'.peerCable;
        connection <'HL-DIRECT-CEPH-CABLE-BC'> 'Dedicated cable B–C'
            connect 'Host B storage attachment'.'NIC to Host C'.peerCable to 'Host C storage attachment'.'NIC to Host B'.peerCable;
        connection <'HL-DIRECT-CEPH-CABLE-CA'> 'Dedicated cable C–A'
            connect 'Host C storage attachment'.'NIC to Host A'.peerCable to 'Host A storage attachment'.'NIC to Host C'.peerCable;

        ref part <'HL-DIRECT-CEPH-PUBLIC'> 'ceph_public · Storage clients' : NetworkSegment :>> HostStorageFabric::storageClients;
        ref part <'HL-DIRECT-CEPH-CLUSTER'> 'ceph_cluster · OSD replication and recovery'
            : NetworkSegment :>> HostStorageFabric::storageReplication;
        dependency <'HL-DIRECT-CEPH-PUBLIC-A'> 'Qualify client path at A'
            from 'ceph_public · Storage clients' to 'Host A storage attachment'::'OVS vmbr1 with RSTP';
        dependency <'HL-DIRECT-CEPH-PUBLIC-B'> 'Qualify client path at B'
            from 'ceph_public · Storage clients' to 'Host B storage attachment'::'OVS vmbr1 with RSTP';
        dependency <'HL-DIRECT-CEPH-PUBLIC-C'> 'Qualify client path at C'
            from 'ceph_public · Storage clients' to 'Host C storage attachment'::'OVS vmbr1 with RSTP';
        dependency <'HL-DIRECT-CEPH-CLUSTER-A'> 'Qualify replication path at A'
            from 'ceph_cluster · OSD replication and recovery' to 'Host A storage attachment'::'OVS vmbr1 with RSTP';
        dependency <'HL-DIRECT-CEPH-CLUSTER-B'> 'Qualify replication path at B'
            from 'ceph_cluster · OSD replication and recovery' to 'Host B storage attachment'::'OVS vmbr1 with RSTP';
        dependency <'HL-DIRECT-CEPH-CLUSTER-C'> 'Qualify replication path at C'
            from 'ceph_cluster · OSD replication and recovery' to 'Host C storage attachment'::'OVS vmbr1 with RSTP';

        doc Provenance /* Optional three-host storage-only branch from the Foundation
            Proxmox host network guide, Storage fabric OVS/RSTP and Host-side VLANs.
            Use one physical cable between each pair of hosts. Keep Ceph's
            client and replica purposes distinct even when they use common physical
            hops. Qualify how each purpose reaches its intended endpoints without
            placing it in guest SDN. The one-address, native-untagged example proves
            neither purpose mapping nor isolation. Site interfaces, addressing, MTU,
            allowed tags and spanning-tree parameters are open. Prefer the separately
            reviewed switched fabric for expansion beyond three hosts. This optional
            profile creates no deployed resources and supplies no Ceph durability result. */
    }

    part def <'HL-UNDERLAY-SWITCHED-DUAL-TYPE'> SwitchedDualHostPaths specializes HostStorageFabric {
        doc /* Manual optional switched Proxmox host reference, per eligible host. The site
            may reuse one logical switch or independent reviewed switch roles. The two paths
            identify separate transport purposes and do not establish physical independence. */
        ref part <'HL-UNDERLAY-MANAGED-SWITCH'> 'Managed switching equipment' : NetworkEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Network equipment';
        ref part 'Eligible server equipment' : PlatformLogicalArchitecture::ServerEquipmentGroup =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers';
        part <'HL-UNDERLAY-FABRIC-PORT-CHOICE'> 'Fabric switch port choice' : SwitchPortChoice {
            port cable : PhysicalAttachment :>> SwitchPortChoice::cable;
        }
        part <'HL-UNDERLAY-STORAGE-PORT-CHOICE'> 'Storage switch port choice' : SwitchPortChoice {
            port cable : PhysicalAttachment :>> SwitchPortChoice::cable;
        }
        part <'HL-UNDERLAY-FABRIC-NICS'> 'Fabric NIC attachments' : PhysicalNicAttachments {
            port cable : PhysicalAttachment :>> PhysicalNicAttachments::cable;
            port hostLink : HostLayerTwoLink :>> PhysicalNicAttachments::hostLink;
        }
        part <'HL-UNDERLAY-STORAGE-NICS'> 'Storage NIC attachments' : PhysicalNicAttachments {
            port cable : PhysicalAttachment :>> PhysicalNicAttachments::cable;
            port hostLink : HostLayerTwoLink :>> PhysicalNicAttachments::hostLink;
        }
        part <'HL-UNDERLAY-BOND0'> bond0 : LinuxBond {
            port uplink : HostLayerTwoLink :>> LinuxBond::uplink;
            port bridgeSide : HostLayerTwoLink :>> LinuxBond::bridgeSide;
            attribute :>> mtu = 1500;
        }
        part <'HL-UNDERLAY-BRIDGE0'> vmbr0 : VlanAwareBridge :>> HostPathTopology::fabricBridge {
            port uplink : HostLayerTwoLink :>> VlanAwareBridge::uplink;
            attribute :>> mtu = 1500;
        }
        part <'HL-UNDERLAY-BOND1'> bond1 : LinuxBond {
            port uplink : HostLayerTwoLink :>> LinuxBond::uplink;
            port bridgeSide : HostLayerTwoLink :>> LinuxBond::bridgeSide;
            attribute :>> mtu = 9000;
        }
        part <'HL-UNDERLAY-BRIDGE1'> vmbr1 : VlanAwareBridge {
            port uplink : HostLayerTwoLink :>> VlanAwareBridge::uplink;
            attribute :>> mtu = 9000;
            doc /* Reference switched storage trunk, with selected Ceph VLANs and the standby
                Corosync path if configured. Jumbo frames require end-to-end qualification. */
        }
        ref part <'HL-UNDERLAY-HOST-MANAGEMENT'> 'Host management · UI, API, SSH' : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
        ref part <'HL-UNDERLAY-GUEST-TRUNK'> 'Guest VLAN trunk' : SdnGuestAccess =
            PlatformProductArchitecture::virtualization.'Guest attachment' {
            doc /* The operator prepares vmbr0 for the VLAN-backed SDN zones and vmbr1 for
                storage before guest provisioning. No guest VNet uses the storage bridge. */
        }
        ref part 'Example guest networks'[0..*] : NetworkSegment = (
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application access',
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Directory authority',
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services',
            PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'External edge',
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services'
        );
        ref part <'HL-UNDERLAY-COROSYNC-PRIMARY'> 'Corosync 1' : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Cluster quorum';
        part <'HL-UNDERLAY-COROSYNC-SECONDARY'> 'Corosync 2'[0..1] : SecondaryQuorumPath {
            ref part :>> quorumPurpose = PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Cluster quorum';
            attribute :>> referenceMtu = 1500;
        }
        ref part <'HL-UNDERLAY-CEPH-PUBLIC'> ceph_public : NetworkSegment :>> HostStorageFabric::storageClients;
        ref part <'HL-UNDERLAY-CEPH-CLUSTER'> ceph_cluster : NetworkSegment :>> HostStorageFabric::storageReplication;
        part <'HL-UNDERLAY-MIGRATION'> 'Migration · site path selection' : MigrationPathSelection;

        dependency <'HL-UNDERLAY-SWITCH-FABRIC'> 'Site-selected fabric port'
            from 'Fabric switch port choice' to 'Managed switching equipment';
        dependency <'HL-UNDERLAY-SWITCH-STORAGE'> 'Site-selected storage port'
            from 'Storage switch port choice' to 'Managed switching equipment';
        connection <'HL-UNDERLAY-FABRIC-CABLE'> 'Fabric cables'
            connect 'Fabric switch port choice'.cable to 'Fabric NIC attachments'.cable;
        connection <'HL-UNDERLAY-STORAGE-CABLE'> 'Storage cables'
            connect 'Storage switch port choice'.cable to 'Storage NIC attachments'.cable;
        connection <'HL-UNDERLAY-NIC-BOND0'> 'Fabric bond members'
            connect 'Fabric NIC attachments'.hostLink to bond0.uplink;
        connection <'HL-UNDERLAY-NIC-BOND1'> 'Storage bond members'
            connect 'Storage NIC attachments'.hostLink to bond1.uplink;
        connection <'HL-UNDERLAY-BOND0-BRIDGE'> 'Fabric bridge port' connect bond0.bridgeSide to vmbr0.uplink;
        connection <'HL-UNDERLAY-BOND1-BRIDGE'> 'Storage bridge port' connect bond1.bridgeSide to vmbr1.uplink;
        dependency <'HL-UNDERLAY-PHYSICAL-FABRIC-NICS'> 'Selected host fabric adapters'
            from 'Fabric NIC attachments' to 'Eligible server equipment';
        dependency <'HL-UNDERLAY-PHYSICAL-STORAGE-NICS'> 'Selected host storage adapters'
            from 'Storage NIC attachments' to 'Eligible server equipment';
        dependency <'HL-UNDERLAY-MGMT-BRIDGE'> 'Fabric management attachment'
            from 'Host management · UI, API, SSH' to vmbr0;
        dependency <'HL-UNDERLAY-GUEST-BRIDGE'> 'Prepared guest uplink' from 'Guest VLAN trunk' to vmbr0;
        dependency <'HL-UNDERLAY-COROSYNC1-BRIDGE'> 'Fabric link when no dedicated NIC'
            from 'Corosync 1' to vmbr0;
        dependency <'HL-UNDERLAY-COROSYNC2-BRIDGE'> 'Optional standby when attached here'
            from 'Corosync 2' to vmbr1;
        dependency <'HL-UNDERLAY-CEPH-PUBLIC-BRIDGE'> 'Storage client transport' from ceph_public to vmbr1;
        dependency <'HL-UNDERLAY-CEPH-CLUSTER-BRIDGE'> 'OSD replication transport' from ceph_cluster to vmbr1;
        doc Qualification /* Prefer dedicated physical Corosync interfaces where available.
            Keep the quorum, storage, and migration paths qualified for interference and failure.
            Only the selected storage nets belong to the host storage bridge, outside guest SDN.
            Neither port choice binds an installed switch or cabled NIC identity. */
    }

    variation part <'HL-UNDERLAY-PROFILES'> underlayProfile[0..1] : HostPathTopology {
        variant part initialGuestTrunk : InitialGuestTrunk;
        variant part switchedDualFabric : SwitchedDualHostPaths;
        variant part directMeshStorage : DirectMeshStorageTopology;
        doc /* Profiles describe available Foundation designs. No commissioned profile is selected. */
    }
    verification def <'HL-VC-DIRECT-CEPH-FABRIC'> assessDirectCephFabric {
        subject storageFabric : DirectMeshStorageTopology;
        objective { doc /* Qualify independently the selected direct storage transport and
            distinct Ceph client and replication reachability. */ }
        doc Method /* Planned if the direct profile is selected. On all three existing
            hosts, verify exact physical slot/NIC peers, separate cables and link status,
            OVS bridge and RSTP port state, and matching MTU across each effective path.
            Check actual ceph_public client reachability and ceph_cluster OSD replication
            and recovery reachability on their selected separate networks, outside guest
            SDN. Confirm the separate host management and guest fabric remain reachable.
            In an authorized isolated boundary, compare RSTP and both Ceph paths before
            and after one selected cable loss and restoration. Record negative and
            observed convergence results. Network success alone does not qualify
            Ceph quorum, acknowledged-write durability, HA or recovery time. */
    }
    dependency <'HL-DIRECT-CEPH-FABRIC-QUALIFICATION'> 'Qualifies the optional storage topology'
        from assessDirectCephFabric to DirectMeshStorageTopology;

    dependency <'HL-UNDERLAY-FOUNDATION'> 'Reference wiring of prepared guest attachment'
        from PlatformProductArchitecture::virtualization::'Guest attachment' to underlayProfile;
    dependency <'HL-UNDERLAY-SDN-FABRIC'> 'VLAN-backed guest VNets use the fabric bridge'
        from PlatformProductArchitecture::'Aligned guest SDN' to underlayProfile::switchedDualFabric::vmbr0;
    dependency <'HL-UNDERLAY-CEPH-PROFILE'> 'Ceph needs a qualified host storage fabric'
        from PlatformProductArchitecture::replicatedBlock to HostStorageFabric;
}
