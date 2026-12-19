package FoundationNetworkCommissioning {
    private import HomelabLogicalArchitecture::Administrator;
    private import PlatformLogicalArchitecture::NetworkEquipment;
    private import PlatformLogicalArchitecture::NetworkPolicyEnforcement;
    private import PlatformNetworkArchitecture::NetworkSegment;
    private import PlatformNetworkArchitecture::NetworkZone;
    private import PlatformProductArchitecture::SdnGuestAccess;

    abstract part def GatewayCommissioningProfile;
    part def UniFiGatewayProfile specializes GatewayCommissioningProfile {
        doc /* One manual reference implementation: supported UniFi gateway and its Network
            application. Adopt compatible switches and selected APs over working management
            before changing VLANs. Gateway and switch roles are distinct. */
    }
    part def EquivalentGatewayProfile specializes GatewayCommissioningProfile {
        doc /* An accepted existing router/firewall can use its own operating method and a
            separately managed switch. It must provide equivalent scoped policy, recovery and
            inspection. The vendor-specific adoption workflow belongs to the selected profile. */
    }
    part def GatewayPolicyZone {
        ref part scope : NetworkZone;
        doc /* The router classifies the selected routed networks in this scope and
            enforces the approved policy on their gateway paths. Inspect the configured
            interfaces, subnets, policy and actual enforcement points separately.
            Local switching and isolated host transports need their own controls. */
    }
    part def DhcpService {
        doc /* Supply leases and the approved options on each enabled client network.
            Confirm the responding server independently from DNS and routing. */
    }
    part def IndependentGatewayControl {
        ref part enforcement : NetworkPolicyEnforcement;
        part <'HL-GATEWAY-DHCP'> 'DHCP service'[0..1] : DhcpService;
        part <'HL-GATEWAY-DNS'> 'DNS resolver'[0..1] : PlatformLogicalArchitecture::NameResolutionService;
        variation part profile[0..1] : GatewayCommissioningProfile {
            variant part unifi : UniFiGatewayProfile;
            variant part equivalent : EquivalentGatewayProfile;
        }
        doc /* Select a site implementation when commissioning. Keep gateway control and local
            recovery available while guest Kubernetes and hosted identity are unavailable. */
    }

    part def WiredClientAccessPort {
        doc /* Only the selected ordinary-client network is native/untagged on this access
            port. Do not copy the Proxmox guest or control trunk to this port. */
    }
    part def WirelessAccessPointUplink {
        doc /* Optional AP attachment. Retain the AP's required management connectivity and
            admit only selected wireless VLANs, checking its actual native/tagged setup. */
    }
    part def ProxmoxTaggedUplink {
        doc /* Inspect the explicit tagged set and matching native/drop policy at both ends.
            Preserve a qualified host management path during cutover. Prepare the fabric and
            storage bridges manually. Apply the guest VNets on the fabric bridge before the first clone. */
    }

    part def NetworkCommissioningReference;
    part <'HL-NET-COMMISSIONING-REFERENCE'> 'Foundation network commissioning' : NetworkCommissioningReference {
        doc /* Source: docs/deployment/foundation/network/unifi.md. Tier 0 operates physical
            switching and the gateway, while ordinary clients use separate Tier 2 / Edge
            attachments. Physical device count, placement, ports, addresses and future zone
            decisions require site acceptance. Shared and tier IaC consume prepared networks. */
        ref part <'HL-NET-COMMISSIONING-WORKSTATION'> 'Privileged local workstation' : Administrator =
            HomelabFoundationReference::'Foundation bootstrap reference'.'Privileged workstation · console / recovery';
        part <'HL-NET-COMMISSIONING-GATEWAY'> 'Gateway and independent controller' : IndependentGatewayControl {
            part <'HL-GATEWAY-EDGE'> 'Edge policy' : GatewayPolicyZone {
                ref part :>> scope = PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ';
            }
            part <'HL-GATEWAY-SERVICES'> 'Services policy' : GatewayPolicyZone {
                ref part :>> scope = PlatformNetworkArchitecture::'Platform network plan'.'Services';
            }
            part <'HL-GATEWAY-CONTROL'> 'Control policy' : GatewayPolicyZone {
                ref part :>> scope = PlatformNetworkArchitecture::'Platform network plan'.'Control';
            }
            part <'HL-GATEWAY-FABRIC'> 'Routed management policy'[0..1] : GatewayPolicyZone {
                ref part :>> scope = PlatformNetworkArchitecture::'Platform network plan'.'Fabric';
            }
            ref part :>> IndependentGatewayControl::enforcement =
                HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement';
            ref part <'HL-NET-COMMISSIONING-UNIFI'> 'UniFi example'[0..1] : UniFiGatewayProfile
                subsets IndependentGatewayControl::profile;
            ref part <'HL-NET-COMMISSIONING-EQUIVALENT'> 'Accepted equivalent'[0..1] : EquivalentGatewayProfile
                subsets IndependentGatewayControl::profile;
        }
        ref part <'HL-NET-COMMISSIONING-SWITCH'> 'Managed switching path' : NetworkEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Network equipment' {
            doc /* Reference to selected equipment, with ports and devices reported during commissioning. */
        }
        part <'HL-NET-COMMISSIONING-CLIENT-PORT'> 'Wired client access port' : WiredClientAccessPort;
        part <'HL-NET-COMMISSIONING-AP-PORT'> 'Optional AP uplink'[0..1] : WirelessAccessPointUplink;
        part <'HL-NET-COMMISSIONING-HOST-TRUNK'> 'Proxmox uplink profile' : ProxmoxTaggedUplink;
        ref part <'HL-NET-COMMISSIONING-CLIENT-LAN'> 'Ordinary client network' : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'Ordinary clients';
        ref part <'HL-NET-COMMISSIONING-HOST-MGMT'> 'Host management' : NetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
        ref part <'HL-NET-COMMISSIONING-GUEST-ATTACHMENT'> 'Prepared guest attachment' : SdnGuestAccess =
            PlatformProductArchitecture::virtualization.'Guest attachment';
        action <'HL-NET-COMMISSIONING-PERFORM'> commissionNetwork : CommissionFoundationNetwork;

        dependency <'HL-NET-COMMISSIONING-LOCAL-ACCESS'> 'Local admin and recovery'
            from 'Privileged local workstation' to 'Gateway and independent controller';
        dependency <'HL-NET-COMMISSIONING-DEVICE-SETUP'> 'Uses retained management for setup'
            from 'Managed switching path' to 'Gateway and independent controller';
        dependency <'HL-NET-COMMISSIONING-CLIENT-SWITCH'> 'Uses switch access port'
            from 'Wired client access port' to 'Managed switching path';
        dependency <'HL-NET-COMMISSIONING-AP-SWITCH'> 'Uses selected AP switch port'
            from 'Optional AP uplink' to 'Managed switching path';
        dependency <'HL-NET-COMMISSIONING-TRUNK-SWITCH'> 'Uses explicit tagged set'
            from 'Proxmox uplink profile' to 'Managed switching path';
        dependency <'HL-NET-COMMISSIONING-CLIENT-NATIVE'> 'Native client network'
            from 'Wired client access port' to 'Ordinary client network';
        dependency <'HL-NET-COMMISSIONING-WLAN-CHOICE'> 'Client WLAN if selected'
            from 'Optional AP uplink' to 'Ordinary client network';
        dependency <'HL-NET-COMMISSIONING-MGMT-PATH'> 'Retain the management path'
            from 'Proxmox uplink profile' to 'Host management';
        dependency <'HL-NET-COMMISSIONING-GUEST-PATH'> 'Prepare guest VLANs at both ends'
            from 'Prepared guest attachment' to 'Proxmox uplink profile';
    }

    action def <'HL-NET-COMMISSIONING-ORDER'> CommissionFoundationNetwork {
        doc /* The authorized Tier 0 path brings up management first, then prepares one
            test-port/client before a wider cutover. The action order is a runbook, with actual
            roles and evidence carried by the accepted site implementation. */
        action <'HL-NET-COMMISSIONING-ESTABLISH'> 'Establish gateway control' {
            doc /* Establish or retain independent local access, controller and recovery. */
        }
        action <'HL-NET-COMMISSIONING-ADOPT'> 'Prepare managed devices' {
            doc /* Adopt managed switches and selected APs over working management on the UniFi
                path. Use the accepted administrative method for equivalent devices. */
        }
        action <'HL-NET-COMMISSIONING-PORTS'> 'Prepare networks and ports' {
            doc /* Commission approved VLAN/subnet and DHCP/DNS settings. Check the first test
                port/client and management before changing production uplinks. */
        }
        action <'HL-NET-COMMISSIONING-POLICY'> 'Assign zones and scope rules' {
            doc /* Place each selected network in its approved protection zone and scope new
                connections to exact initiator, endpoint and listener. Tier membership is not a zone. */
        }
        action <'HL-NET-COMMISSIONING-VERIFY'> 'Verify and retain evidence' {
            doc /* Review both ends of each port role and verify recovery and policy. Export the
                reviewed state to project-owned documentation before accepting the handoff. */
        }
        succession <'HL-NET-COMMISSIONING-NEXT-ADOPT'> establishThenDevices
            first 'Establish gateway control' then 'Prepare managed devices';
        succession <'HL-NET-COMMISSIONING-NEXT-PORTS'> devicesThenPorts
            first 'Prepare managed devices' then 'Prepare networks and ports';
        succession <'HL-NET-COMMISSIONING-NEXT-ZONES'> portsThenPolicy
            first 'Prepare networks and ports' then 'Assign zones and scope rules';
        succession <'HL-NET-COMMISSIONING-NEXT-VERIFY'> policyThenVerify
            first 'Assign zones and scope rules' then 'Verify and retain evidence';
    }

    verification def <'HL-VC-FOUNDATION-NETWORK-COMMISSIONING'> assessNetworkCommissioning {
        subject placement : NetworkCommissioningReference = 'Foundation network commissioning';
        objective { doc /* Assess local control, physical attachment and the network policy handoff. */ }
        doc Method /* Planned inspection and controlled test-port cutover before relying on the
            network for Foundation guests. Run the existing network-admission case for policy. */
        doc Placement /* For each selected guest network and every eligible destination, trace
            the NIC through the applied VNet and fabric bridge to the host uplink and switch.
            Require active membership and no second guest tag. Across all SDN zones
            reject two different VNets with the same bridge and VLAN. Apply the same check in
            the consolidated guest zone. An absent destination path blocks that placement.
            Verify management, quorum and storage transport separately on the Fabric paths. */
        doc Acceptance /* Record reachable local recovery independent of hosted identity and
            Kubernetes. Inspect the selected wired access, optional AP and Proxmox uplink roles
            end to end. Observe allowed listeners and established replies, same-zone and admin
            denials, and relevant IPv4/IPv6 paths. Retain the reviewed configuration and check
            evidence with the owner. This model records no executed result. */
    }

    allocation <'HL-NET-COMMISSIONING-ADMIN-ALLOCATION'> allocate
        'Foundation network commissioning'.commissionNetwork
        to 'Foundation network commissioning'.'Privileged local workstation';
    dependency <'HL-NET-COMMISSIONING-SCENARIO'> 'Foundation commissioning path'
        from 'Foundation network commissioning'::commissionNetwork to FoundationUseCases::commissionFoundation;
    dependency <'HL-NET-COMMISSIONING-CONTRACT'> 'Uses exact network admission'
        from CommissionFoundationNetwork::'Assign zones and scope rules' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-NET-COMMISSIONING-ASSESSMENT'> 'Commissioning evidence check'
        from CommissionFoundationNetwork::'Verify and retain evidence' to assessNetworkCommissioning;
    dependency <'HL-NET-COMMISSIONING-POLICY-VERIFY'> 'Reuses network-admission verification'
        from assessNetworkCommissioning to HomelabNetworkPolicy::assessNetworkAdmission;
    dependency <'HL-NET-COMMISSIONING-ATTACHMENT'> 'Check the selected attachment on every destination'
        from assessNetworkCommissioning to PlatformProductArchitecture::'Aligned guest SDN';
    dependency <'HL-NET-COMMISSIONING-SWITCHED'> 'Check each switched host when selected'
        from assessNetworkCommissioning to ProxmoxHostNetworkRealization::assessSwitchedHost;
    dependency <'HL-NET-COMMISSIONING-UNDERLAY'> 'Continues to the accepted Proxmox underlay'
        from 'Foundation network commissioning'::'Proxmox uplink profile'
        to ProxmoxHostNetworkRealization::underlayProfile;
}
