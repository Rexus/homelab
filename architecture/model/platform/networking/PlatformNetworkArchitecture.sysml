package PlatformNetworkArchitecture {
    private import HomelabNetworkPolicy::NetworkProtectionZone;
    private import ScalarValues::Integer;
    private import ScalarValues::String;

    doc /* Platform network purpose and reference placement from docs/02-conventions/network-plan.md.
        Protection zone, tier authority, bridge or VNet attachment, and scoped network admission are
        independent. This plan names reference networks and alternatives; no live inventory is inferred. */

    enum def NetworkPlanStatus {
        enum starter;
        enum optional;
        enum existingOrSiteSelected;
    }

    port def GuestNetworkLink;

    part def NetworkZone {
        attribute classification : NetworkProtectionZone;
        part networks[0..*] : NetworkSegment;
        doc /* One administrative grouping of purpose networks in the reference plan.
            Router policy and an optional SDN deployment each refer to this same scope.
            Tier ownership and permission to initiate a connection remain independent. */
    }
    item def Ipv4Subnet {
        attribute cidr : String;
        attribute gateway[0..1] : String;
        doc /* Resolve from owning IaC or prepared network readback. The prefix belongs
            to the CIDR. A host-only link need not have a default gateway. */
    }
    item def GuestIpv4Subnet specializes Ipv4Subnet {
        ref part resolver : PlatformLogicalArchitecture::NameResolutionService;
        attribute dnsServers[1..*] : String;
        doc /* Select usable resolver addresses for this guest subnet. The router may provide
            resolution if commissioned for that role. A gateway value alone cannot select DNS. */
    }
    item def StaticGuestIpv4 {
        ref port guestLink : GuestNetworkLink;
        attribute address : String;
        ref item settings : GuestIpv4Subnet;
        doc /* One host address combined with the selected subnet's prefix, gateway and
            resolver settings. The guest OS applies these to its own interface. */
    }
    part def FloatingIpv4Endpoint {
        ref item settings : GuestIpv4Subnet;
        attribute address : String;
        attribute prefixLength : Integer;
        attribute dnsName : String;
        doc /* Reserve the service address on this network. The active owner advertises
            it with its own prefix. Publish the service name separately in site DNS. */
    }
    part def NetworkSegment {
        item subnet[0..*] : Ipv4Subnet;
        attribute protectionZone : NetworkProtectionZone;
        attribute planStatus : NetworkPlanStatus;
        attribute referenceVlan[0..1] : Integer;
        attribute vnetName[0..1] : String;
        doc /* VLAN and VNet names are reference selections. A VNet ID is not a VLAN or a firewall grant.
            A site can choose a prepared VNet or a VLAN-aware bridge where supported. */
    }

    part def GuestNetworkSegment specializes NetworkSegment {
        item staticAddresses[0..*] : StaticGuestIpv4;
        part serviceEndpoints[0..*] : FloatingIpv4Endpoint;
        port guests : GuestNetworkLink {
            doc /* Shared multipoint attachment role. Each selected guest connects its own NIC.
                Physical switches and their port inventory belong to the network realization. */
        }
        attribute inputKey[0..1] : String;
    }

    part def PlatformNetworkPlan specializes PlatformLogicalArchitecture::LogicalTransport;

    part <'HL-PRODUCT-NETWORK-PLAN'> 'Platform network plan' : PlatformNetworkPlan {
        part <'HL-NET-ZONE-DMZ'> 'Edge / DMZ' : NetworkZone {
            attribute :>> classification = NetworkProtectionZone::dmz;
            part <'HL-NET-EXTERNAL-EDGE'> 'External edge' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 320;
                attribute :>> vnetName = "edge";
                attribute :>> inputKey = "external_edge";
                doc /* Tier 2 cache and public-edge references attach here. The supplied direct-bridge
                    cache example uses vmbr0 with VLAN 320; a prepared edge VNet is an alternative. */
            }
            part <'HL-NET-DELIVERY-EDGE'> 'Delivery edge' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::optional;
                attribute :>> referenceVlan = 321;
                attribute :>> vnetName = "build";
                attribute :>> inputKey = "delivery_edge";
                doc /* Optional external Tier 1 VM runner. This is separate from Tier 2 External edge. */
            }
            part <'HL-NET-ORDINARY-CLIENTS'> 'Ordinary clients' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                doc /* Separate workstation or Wi-Fi subnet in the reference policy. A site may select
                    a dedicated Clients zone. Client use does not attach a device to External edge. */
            }
        }

        part <'HL-NET-ZONE-SERVICES'> 'Services' : NetworkZone {
            attribute :>> classification = NetworkProtectionZone::services;
            part <'HL-NET-APPLICATION-ACCESS'> 'Application access' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::optional;
                attribute :>> referenceVlan = 11;
                attribute :>> vnetName = "access";
            }
            part <'HL-NET-APPLICATION-SERVICES'> 'Application services' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 120;
                attribute :>> vnetName = "app";
                attribute :>> inputKey = "application";
                doc /* Shared reference consumed by Tier 1. Tier 2 Linux lab inputs inherit it until a
                    dedicated lab override is selected, which is required for untrusted labs. */
            }
            part <'HL-NET-OBSERVABILITY'> 'Observability backends' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::optional;
                attribute :>> referenceVlan = 130;
                attribute :>> vnetName = "obs";
                attribute :>> inputKey = "observability";
            }
            part <'HL-NET-LAB'> 'Lab environments' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 420;
                attribute :>> vnetName = "lab";
                doc /* Tier 2 cluster reference uses vmbr0 with VLAN 420 for the starter control planes.
                    A prepared lab VNet or a separate Lab policy zone can be selected. The Linux guest
                    attachment override is separate from the Kubernetes node inputs. */
            }
        }

        part <'HL-NET-ZONE-CONTROL'> 'Control' : NetworkZone {
            attribute :>> classification = NetworkProtectionZone::control;
            part <'HL-NET-DIRECTORY'> 'Directory authority' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 12;
                attribute :>> vnetName = "ident";
                attribute :>> inputKey = "identity";
            }
            part <'HL-NET-CONTROL-CLUSTER'> 'Control cluster' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 13;
                attribute :>> vnetName = "control";
            }
            part <'HL-NET-VM-ADMINISTRATION'> 'VM administration' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::optional;
                attribute :>> referenceVlan = 14;
                attribute :>> vnetName = "admin";
                doc /* Dedicated split for guest administration. This option does not move starter guests. */
            }
            part <'HL-NET-CRYPTOGRAPHY'> 'Cryptographic services' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::starter;
                attribute :>> referenceVlan = 220;
                attribute :>> vnetName = "crypto";
                attribute :>> inputKey = "cryptography";
            }
            part <'HL-NET-BACKUP-ARCHIVE'> 'Backup and archive' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                attribute :>> referenceVlan = 140;
                doc /* Existing endpoint reference. A site may select a separate Storage policy zone. */
            }
        }

        part <'HL-NET-ZONE-FABRIC'> 'Fabric' : NetworkZone {
            attribute :>> classification = NetworkProtectionZone::fabricManagement;
            part <'HL-NET-HOST-MANAGEMENT'> 'Host management' : GuestNetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                attribute :>> inputKey = "management";
                doc Configuration /* Tier 0 terraform/common.tfvars.example owns network_zones.management.
                    Its bridge/VNet choice, guest VLAN tag, IPv4 CIDR and gateway are implementation inputs.
                    A CIDR carries the prefix length. Guest addressing selects an address within the subnet. */
                doc /* Host underlay shared by the supplied management guest reference. This membership
                    alone confers neither host administration nor inter-guest authorization. */
            }
            part <'HL-NET-BMC'> 'Out-of-band management' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
            }
            part <'HL-NET-COROSYNC'> 'Cluster quorum' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                attribute :>> referenceVlan = 20;
            }
            part <'HL-NET-CEPH-CLIENT'> 'Storage clients' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                attribute :>> referenceVlan = 21;
            }
            part <'HL-NET-CEPH-REPLICATION'> 'Storage replication' : NetworkSegment subsets networks {
                attribute :>> protectionZone = classification;
                attribute :>> planStatus = NetworkPlanStatus::existingOrSiteSelected;
                attribute :>> referenceVlan = 22;
            }
        }
        doc DeferredMembership /* Telemetry gateway is optional with no default attached purpose or
            protection zone selected. Offline custody is disconnected and has no connected zone. */
    }

    allocation <'HL-ALLOC-PLATFORM-NETWORK-PLAN'> allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Logical fabric'
        to 'Platform network plan';

    ref part <'HL-NET-REFERENCE-CACHE-PAIR'> 'Software Intake proxy pair' : Parts::Part =
        SoftwareIntakeProductArchitecture::referenceExample;
    ref part <'HL-NET-REFERENCE-LAB'> 'Lab KaaS node interfaces' : HomelabLogicalArchitecture::KubernetesService =
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    ref part <'HL-NET-REFERENCE-RUNNER'> 'runner-1 / Podman option' : HomelabCapabilityArchitecture::BuildService =
        HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'runner-1 / Podman option';
    ref part <'HL-NET-REFERENCE-SERVICES'> 'Services KaaS node interfaces' : HomelabLogicalArchitecture::KubernetesService =
        HomelabLogicalArchitecture::context.homelab.'Services KaaS';
    ref part <'HL-NET-REFERENCE-CONTROL'> 'Control KaaS node interfaces' : HomelabLogicalArchitecture::KubernetesService =
        HomelabLogicalArchitecture::context.homelab.'Control KaaS';

    dependency <'HL-NET-REFERENCE-CACHE-ATTACHMENT'> 'Tier 2 proxy pair attachment'
        from 'Software Intake proxy pair' to 'Platform network plan'::'Edge / DMZ'::'External edge';
    dependency <'HL-NET-REFERENCE-LAB-ATTACHMENT'> 'Tier 2 cluster node attachment'
        from 'Lab KaaS node interfaces' to 'Platform network plan'::'Services'::'Lab environments';
    dependency <'HL-NET-REFERENCE-RUNNER-ATTACHMENT'> 'Tier 1 optional runner attachment'
        from 'runner-1 / Podman option' to 'Platform network plan'::'Edge / DMZ'::'Delivery edge';
    dependency <'HL-NET-REFERENCE-SERVICES-ATTACHMENT'> 'Tier 1 cluster node attachment'
        from 'Services KaaS node interfaces' to 'Platform network plan'::'Services'::'Application services';
    dependency <'HL-NET-REFERENCE-CONTROL-ATTACHMENT'> 'Tier 0 cluster node attachment'
        from 'Control KaaS node interfaces' to 'Platform network plan'::'Control'::'Control cluster';

    dependency <'HL-NET-EDGE-VIRTUAL-ATTACHMENT'> 'Proxmox guest attachment'
        from 'Platform network plan'::'Edge / DMZ'::'External edge' to PlatformProductArchitecture::virtualization::'Guest attachment';

    doc AttachmentEvidence /* Reference deployment relationships reflect the starter and optional inputs
        in tier-2/terraform/deployments/cache, tier-1/terraform/deployments/podman-runner and
        tier-0, tier-1 and tier-2 terraform/deployments/kubernetes. They identify selected network suppliers.
        Detailed NIC connectivity is owned by the selected VM realization. A named attachment is not
        reachability, a security permission, a lease, host cabling, or proof of a commissioned site.
        The Proxmox guest attachment continues through HL-NETWORK-EQUIPMENT to Homelab Hardware.
        Mounted hosts, NICs, cable runs and switch interfaces remain site-specific. */
}
