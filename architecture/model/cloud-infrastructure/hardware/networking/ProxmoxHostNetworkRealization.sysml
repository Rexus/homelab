package ProxmoxHostNetworkRealization {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import PlatformLogicalArchitecture::NetworkEquipment;
    private import PlatformLogicalArchitecture::PhysicalAttachment;
    private import PlatformNetworkArchitecture::NetworkSegment;
    private import PlatformProductArchitecture::SdnGuestAccess;
    private import FoundationNetworkCommissioning::IndependentGatewayControl;

    port def HostLayerTwoLink;
    part def SwitchPortChoice {
        port cable : PhysicalAttachment;
        attribute switchIdentity[0..1] : String;
        attribute portOrBundleIdentity[0..1] : String;
        doc /* The site records the selected switch and port or aggregation group, tagged VLANs,
            native or drop policy and MTU at both ends. Ordinary LACP terminates on one logical
            switch. A split pair needs supported and verified multi-chassis aggregation. */
    }
    part def LinkSettings {
        attribute autoStart : Boolean;
        attribute mtu : Integer;
        attribute description[0..1] : String;
    }
    port def LinuxLink specializes HostLayerTwoLink {
        ref part configuration : LinkSettings;
        doc /* Each end exposes its owner's existing settings. The connection
            carries traffic and does not transfer configuration to the peer. */
    }
    part def BondSettings specializes LinkSettings {
        attribute bondingMode : String;
        attribute transmitHashPolicy[0..1] : String;
        attribute primaryInterface[0..1] : String;
        doc /* Select mode with the upstream switch. Qualify the hash policy or primary
            only when applicable to that mode. Member identity belongs to the NIC role. */
    }
    part def BridgeSettings specializes LinkSettings {
        attribute vlanAware : Boolean = true;
        attribute allowedTags[0..*] : Integer;
        doc /* Read back the permitted tags including every selected host VLAN and
            guest VNet. An unspecified list gives no permission to carry traffic. */
    }
    part def BondMember {
        ref part nic : PlatformLogicalArchitecture::HostNetworkInterface;
        ref port cable : PhysicalAttachment = nic.attachment;
        attribute alternativeNames[0..*] : String;
        part settings : LinkSettings;
        doc /* Membership of one existing hardware port in this host configuration.
            Resolve each member to its own port and cable on the eligible physical server.
            A bond alone does not establish independent switches, links or failover. */
    }
    part def LinuxBond {
        attribute memberCount : Integer;
        part settings : BondSettings;
        part members[memberCount] : BondMember {
            part :>> settings { attribute :>> mtu = LinuxBond::settings.mtu; }
        }
        port bridgeSide : LinuxLink {
            ref part :>> configuration = LinuxBond::settings;
        }
        assert constraint { memberCount >= 1 }
    }
    part def HostVlan {
        ref part network : NetworkSegment;
        attribute tag[0..1] : Integer = network.referenceVlan;
        attribute ipv4Cidr[0..1] : String;
        attribute ipv6Cidr[0..1] : String;
        part settings : LinkSettings;
        doc /* The owning bridge is the raw device. Name each selected Linux VLAN
            <bridge>.<tag> using the referenced segment's tag. The site assigns
            the host address. Only ManagementVlan adds a default gateway. */
    }
    part def ManagementVlan specializes HostVlan {
        ref part defaultGateway : IndependentGatewayControl;
        doc /* Sole host default route in the tagged switched profile. Verify the
            next hop on this management subnet and the DNS endpoint separately. */
    }
    part def VlanAwareBridge {
        port uplink : LinuxLink {
            ref part :>> configuration = VlanAwareBridge::settings;
        }
        part settings : BridgeSettings;
        part hostVlans[0..*] : HostVlan {
            part :>> settings { attribute :>> mtu default VlanAwareBridge::settings.mtu; }
        }
        doc /* The bridge carries the selected tags. Guest VNets use the bridge
            without creating a host IP interface per guest network. */
    }
    part def BondedBridge specializes VlanAwareBridge {
        ref part bridgePort : LinuxBond;
        part :>> settings { attribute :>> mtu = bridgePort.bridgeSide.configuration.mtu; }
        doc /* The selected Linux bond already exists when the operator adds it as
            a bridge port. The bridge references that bond and owns its host VLANs. */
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
        doc /* Switched Proxmox cluster configuration on every participating host. The site
            may reuse one logical switch or independent reviewed switch roles. The two paths
            identify separate transport purposes and do not establish physical independence. */
        attribute standardMtu : Integer = 1500;
        attribute storageMtu : Integer = 9000;
        ref part <'HL-UNDERLAY-MANAGED-SWITCH'> 'Managed switching equipment' : NetworkEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Network equipment';
        ref part 'Eligible server equipment' : PlatformLogicalArchitecture::ServerEquipmentGroup =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers';
        part fabricPort : SwitchPortChoice;
        part storagePort : SwitchPortChoice;
        part <'HL-UNDERLAY-BOND0'> bond0 : LinuxBond {
            ref part <'HL-UNDERLAY-FABRIC-PORT-CHOICE'> 'Fabric switch port choice' : SwitchPortChoice = fabricPort {
                port cable : PhysicalAttachment :>> SwitchPortChoice::cable;
            }
            part <'HL-UNDERLAY-FABRIC-NICS'> 'Fabric interfaces'[memberCount] : BondMember :>> LinuxBond::members {
                ref port cable : PhysicalAttachment :>> BondMember::cable;
            }
            part <'HL-UNDERLAY-BOND0-SETTINGS'> 'Fabric bond settings' : BondSettings :>> LinuxBond::settings {
                attribute :>> mtu = standardMtu;
            }
            port bridgeSide : LinuxLink :>> LinuxBond::bridgeSide;
            connection <'HL-UNDERLAY-FABRIC-CABLE'> 'Fabric cables'
                connect 'Fabric switch port choice'.cable to 'Fabric interfaces'.cable;
        }
        part <'HL-UNDERLAY-BOND1'> bond1 : LinuxBond {
            ref part <'HL-UNDERLAY-STORAGE-PORT-CHOICE'> 'Storage switch port choice' : SwitchPortChoice = storagePort {
                port cable : PhysicalAttachment :>> SwitchPortChoice::cable;
            }
            part <'HL-UNDERLAY-STORAGE-NICS'> 'Storage interfaces'[memberCount] : BondMember :>> LinuxBond::members {
                ref port cable : PhysicalAttachment :>> BondMember::cable;
            }
            part <'HL-UNDERLAY-BOND1-SETTINGS'> 'Storage bond settings' : BondSettings :>> LinuxBond::settings {
                attribute :>> mtu = storageMtu;
            }
            port bridgeSide : LinuxLink :>> LinuxBond::bridgeSide;
            connection <'HL-UNDERLAY-STORAGE-CABLE'> 'Storage cables'
                connect 'Storage switch port choice'.cable to 'Storage interfaces'.cable;
        }
        part <'HL-UNDERLAY-BRIDGE0'> vmbr0 : BondedBridge :>> HostPathTopology::fabricBridge {
            port uplink : LinuxLink :>> VlanAwareBridge::uplink;
            ref part :>> bridgePort = bond0;
            ref part <'HL-UNDERLAY-GATEWAY'> 'Gateway · DHCP and DNS' : IndependentGatewayControl =
                FoundationNetworkCommissioning::'Foundation network commissioning'.'Gateway and independent controller';
            ref part <'HL-UNDERLAY-HOST-MANAGEMENT'> 'Host management · UI, API, SSH' : NetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
            ref part <'HL-UNDERLAY-COROSYNC-PRIMARY'> 'Corosync 1'[1] : NetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Cluster quorum';
            part <'HL-UNDERLAY-BRIDGE0-SETTINGS'> 'Fabric bridge settings' : BridgeSettings :>> BondedBridge::settings;
            part <'HL-UNDERLAY-MGMT-VLAN'> 'vmbr0.10' : ManagementVlan subsets hostVlans;
            part <'HL-UNDERLAY-QUORUM-VLAN'> 'vmbr0.20'[1] : HostVlan subsets hostVlans;
            binding <'HL-UNDERLAY-MGMT-BRIDGE'> 'Management' bind 'vmbr0.10'.network = 'Host management · UI, API, SSH';
            binding <'HL-UNDERLAY-HOST-GATEWAY'> 'Host default route'
                bind 'vmbr0.10'.defaultGateway = 'Gateway · DHCP and DNS';
            binding <'HL-UNDERLAY-COROSYNC1-BRIDGE'> 'Primary quorum' bind 'vmbr0.20'.network = 'Corosync 1';
        }
        part <'HL-UNDERLAY-BRIDGE1'> vmbr1 : BondedBridge {
            port uplink : LinuxLink :>> VlanAwareBridge::uplink;
            ref part :>> bridgePort = bond1;
            ref part <'HL-UNDERLAY-STANDBY-NETWORK'> 'Corosync 2'[1] : NetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Cluster quorum 2';
            ref part <'HL-UNDERLAY-CEPH-PUBLIC'> ceph_public : NetworkSegment = storageClients;
            ref part <'HL-UNDERLAY-CEPH-CLUSTER'> ceph_cluster : NetworkSegment = storageReplication;
            part <'HL-UNDERLAY-BRIDGE1-SETTINGS'> 'Storage bridge settings' : BridgeSettings :>> BondedBridge::settings;
            part <'HL-UNDERLAY-COROSYNC-SECONDARY'> 'vmbr1.23'[1] : HostVlan subsets hostVlans {
                part :>> settings { attribute :>> mtu = standardMtu; }
            }
            part <'HL-UNDERLAY-CEPH-PUBLIC-VLAN'> 'vmbr1.21' : HostVlan subsets hostVlans;
            part <'HL-UNDERLAY-CEPH-CLUSTER-VLAN'> 'vmbr1.22' : HostVlan subsets hostVlans;
            binding <'HL-UNDERLAY-COROSYNC2-BRIDGE'> 'Secondary quorum' bind 'vmbr1.23'.network = 'Corosync 2';
            binding <'HL-UNDERLAY-CEPH-PUBLIC-BRIDGE'> 'Ceph clients' bind 'vmbr1.21'.network = ceph_public;
            binding <'HL-UNDERLAY-CEPH-CLUSTER-BRIDGE'> 'OSD replication' bind 'vmbr1.22'.network = ceph_cluster;
        }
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
        part <'HL-UNDERLAY-MIGRATION'> 'Migration · site path selection' : MigrationPathSelection;

        dependency <'HL-UNDERLAY-SWITCH-FABRIC'> 'Site-selected fabric port'
            from bond0::'Fabric switch port choice' to 'Managed switching equipment';
        dependency <'HL-UNDERLAY-SWITCH-STORAGE'> 'Site-selected storage port'
            from bond1::'Storage switch port choice' to 'Managed switching equipment';
        connection <'HL-UNDERLAY-BOND0-BRIDGE'> 'Fabric port' connect bond0.bridgeSide to vmbr0.uplink;
        connection <'HL-UNDERLAY-BOND1-BRIDGE'> 'Storage port' connect bond1.bridgeSide to vmbr1.uplink;
        dependency <'HL-UNDERLAY-PHYSICAL-FABRIC-NICS'> 'Selected host fabric adapters'
            from bond0::'Fabric interfaces' to 'Eligible server equipment';
        dependency <'HL-UNDERLAY-PHYSICAL-STORAGE-NICS'> 'Selected host storage adapters'
            from bond1::'Storage interfaces' to 'Eligible server equipment';
        dependency <'HL-UNDERLAY-GUEST-BRIDGE'> 'Guest uplink' from 'Guest VLAN trunk' to vmbr0;
        dependency <'HL-UNDERLAY-GUEST-SERVICES'> 'Per guest network'
            from 'Guest VLAN trunk' to vmbr0::'Gateway · DHCP and DNS';
        doc Commissioning /* Select the switch ports and identify distinct member NICs,
            configure each bond, add that bond as the bridge port, then add the host VLANs.
            Only management selects a host default gateway. The commissioned gateway answers
            DNS and serves DHCP on enabled client networks. Guest requests cross the fabric
            on their own VLAN. No Proxmox relay or guest route via host management is implied. */
        doc Qualification /* Both Corosync links are configured. Losing either whole bond
            leaves the other path to the same peers. Verify disjoint NIC sets and qualify
            the second link under Ceph load. Shared switching can still affect both paths.
            Neither Corosync nor Ceph belongs to guest SDN. */
    }

    constraint def <'HL-SWITCHED-LINK-SETTINGS'> SwitchedLinkMatches {
        in selectedMembers : Integer;
        in actualMembers : Integer;
        in linkMtu : Integer;
        in memberMtu : Integer;
        in bondMtu : Integer;
        in bridgeMtu : Integer;
        in selectedVlanMtu : Integer;
        in actualVlanMtu : Integer;
        in management : Boolean;
        in setsHostDefault : Boolean;
        selectedMembers >= 1 and actualMembers == selectedMembers and
            memberMtu == linkMtu and bondMtu == linkMtu and bridgeMtu == linkMtu and
            selectedVlanMtu > 0 and selectedVlanMtu <= linkMtu and actualVlanMtu == selectedVlanMtu and
            management == setsHostDefault
    }
    constraint def <'HL-COROSYNC-BOND-SURVIVAL'> CorosyncBondRedundancy {
        in attribute independentBonds : Integer;
        in attribute bothLinksConfigured : Boolean;
        in attribute quorumWithoutFabricBond : Boolean;
        in attribute quorumWithoutStorageBond : Boolean;
        bothLinksConfigured and HomelabRecoveryRequirements::CanLoseOneUnit(
            independentBonds, 1, quorumWithoutFabricBond and quorumWithoutStorageBond)
    }
    verification def <'HL-VC-SWITCHED-HOST'> assessSwitchedHost {
        subject hostPaths : SwitchedDualHostPaths;
        objective { verify PlatformRequirements::redundantCorosync; }
        doc Method /* Follow each switch port to the recorded member, bond, bridge and VLAN.
            Compare member counts, mode, startup, tag admission, MTU and effective interfaces
            with the site record. Apply SwitchedLinkMatches per member and host VLAN using
            the selected bond count, path MTU and per-VLAN target. Check the full set of routes.
            Confirm both configured Corosync links on every member with distinct tags,
            non-overlapping subnets, disjoint bond members and standard MTU on both.
            Reject a reused NIC, wrong bridge port, missing tag, second default route or a
            default route on a transport interface. Check each enabled address family.
            Verify the actual resolver, and DHCP offers where enabled, from each applicable
            network. Check static guest settings separately. Retain console access and the
            last working configuration for recovery. See docs/deployment/foundation/proxmox/network.md. */
        doc BondLoss /* Under an approved SLA restoration plan in an authorized isolated
            cluster, qualify each bond loss separately on each host. Without bond0 verify
            peer traffic on bond1. Without bond1 verify it on bond0. Require unchanged
            membership and quorum in each case. Restore and requalify both paths before
            the next case. Record service and protection times separately. This covers
            Corosync transport only. Reassess storage and management independently. */
    }
    dependency <'HL-VC-SWITCHED-LINK'> from assessSwitchedHost to SwitchedLinkMatches;
    dependency <'HL-VC-QUORUM-BONDS'> from assessSwitchedHost to CorosyncBondRedundancy;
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

    variation part <'HL-UNDERLAY-PROFILES'> underlayProfile[0..1] : HostPathTopology {
        variant part initialGuestTrunk : InitialGuestTrunk;
        variant part switchedDualFabric : SwitchedDualHostPaths;
        variant part directMeshStorage : DirectMeshStorageTopology;
        doc /* Profiles describe available Foundation designs. No commissioned profile is selected. */
    }

    dependency <'HL-UNDERLAY-FOUNDATION'> 'Reference wiring of prepared guest attachment'
        from PlatformProductArchitecture::virtualization::'Guest attachment' to underlayProfile;
    dependency <'HL-UNDERLAY-SDN-FABRIC'> 'VLAN-backed guest VNets use the fabric bridge'
        from PlatformProductArchitecture::'Aligned guest SDN' to underlayProfile::switchedDualFabric::vmbr0;
    dependency <'HL-UNDERLAY-CEPH-PROFILE'> 'Ceph needs a qualified host storage fabric'
        from PlatformProductArchitecture::replicatedBlock to HostStorageFabric;
}
