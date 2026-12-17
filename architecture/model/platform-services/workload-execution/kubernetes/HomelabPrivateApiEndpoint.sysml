package HomelabPrivateApiEndpoint {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import ScalarValues::Boolean;

    item def KubernetesApiExchange;

    port def PrivateApiEndpoint {
        inout item exchange : KubernetesApiExchange;
    }

    part def KubernetesApiTcpProxy {
        port frontend : PrivateApiEndpoint;
        port backend : PrivateApiEndpoint;
        doc /* Distribution HAProxy forwards private TCP to the selected control planes without
            terminating their TLS or holding their Kubernetes credentials. A successful TCP
            check establishes a transport result. API readiness and etcd quorum are separate. */
    }
    part def ApiGatewayOs specializes PlatformProductArchitecture::LinuxGuestOperatingSystem {
        part HAProxy : KubernetesApiTcpProxy;
        part Keepalived : HomelabAccessProductArchitecture::ActiveAddressOwner;
        dependency <'HL-PRIVATE-API-KEEPALIVED-TRACK'> 'Tracks local HAProxy service state'
            from Keepalived to HAProxy;
        doc /* The Tier 0 role installs the distribution packages on the approved Enterprise Linux
            clone. Keepalived uses one unicast VRRP instance per configured private endpoint. */
    }
    part def ApiGateway specializes PlatformProductArchitecture::TemplateDerivedLinuxGuest {
        port frontend : PrivateApiEndpoint;
        port backend : PrivateApiEndpoint;
        part 'Enterprise Linux guest OS' : ApiGatewayOs :>> PlatformProductArchitecture::LinuxVirtualGuest::linux;
        part 'OS disk' : PlatformProductArchitecture::VirtualGuestDisk
            :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk;
        ref item 'Approved Linux VM clone source' : PlatformProductArchitecture::LinuxScsiTemplate
            :>> PlatformProductArchitecture::TemplateDerivedLinuxGuest::sourceTemplate;
        bind frontend = 'Enterprise Linux guest OS'.HAProxy.frontend;
        bind backend = 'Enterprise Linux guest OS'.HAProxy.backend;
        dependency <'HL-PRIVATE-API-OS-BOOT'> 'Boots from its own cloned OS disk'
            from 'Enterprise Linux guest OS' to 'OS disk';
    }

    part <'HL-PRIVATE-CONTROL-API-REFERENCE'> 'Private Control API reference' {
        ref part <'HL-PRIVATE-API-MGMT-NET'> 'Management guest attachment'
            : PlatformNetworkArchitecture::GuestNetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management' {
            port guests : PlatformNetworkArchitecture::GuestNetworkLink
                :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
            doc /* This is the management network selected by the gateway Terraform example.
                Attachment does not grant authorization. Site input owns the actual bridge,
                VLAN, address and static VIP/peer identities. */
        }
        ref part <'HL-PRIVATE-API-CONTROL-NET'> 'Control cluster network'
            : PlatformNetworkArchitecture::GuestNetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Control cluster';
        ref part <'HL-PRIVATE-API-PROXMOX'> 'Proxmox virtual execution' : PlatformProductArchitecture::ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-PRIVATE-API-LOCAL-DISKS'> 'Proxmox local gateway storage' : PlatformProductArchitecture::LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-PRIVATE-API-HOST-A'> 'Physical host A · pve01 example' : PlatformLogicalArchitecture::ServerEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostA;
        ref part <'HL-PRIVATE-API-HOST-B'> 'Physical host B · pve02 example' : PlatformLogicalArchitecture::ServerEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostB;
        doc Placement /* Tier 0's cluster-endpoint starter gives the existing gateway names
            separate explicit initial Proxmox hosts. The example uses pve01 and pve02 and the
            local storage class. Site plans and live readback must confirm separation and
            sufficient independence after moves. The cluster endpoint remains outside Kubernetes. */
        ref part <'HL-PRIVATE-API-CLIENT'> 'Authorized private client'
            : Administrator = HomelabLogicalArchitecture::context.Administrators {
            port api : PrivateApiEndpoint;
        }
        part <'HL-PRIVATE-API-VIP'> 'Control API VIP' {
            port frontend : PrivateApiEndpoint;
            port dispatch : PrivateApiEndpoint;
        }
        part <'HL-PRIVATE-API-GW1'> 'api-gw-1 · HAProxy / Keepalived' : ApiGateway {
            part <'HL-PRIVATE-API-GW1-VIRTIO'> 'VirtIO NIC' : PlatformProductArchitecture::ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                port attachment : PlatformNetworkArchitecture::GuestNetworkLink
                    :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
            }
            part <'HL-PRIVATE-API-GW1-OS-DISK'> 'OS disk' : PlatformProductArchitecture::VirtualGuestDisk
                :>> ApiGateway::'OS disk';
            port frontend : PrivateApiEndpoint :>> ApiGateway::frontend;
            port backend : PrivateApiEndpoint :>> ApiGateway::backend;
        }
        part <'HL-PRIVATE-API-GW2'> 'api-gw-2 · HAProxy / Keepalived' : ApiGateway {
            part <'HL-PRIVATE-API-GW2-VIRTIO'> 'VirtIO NIC' : PlatformProductArchitecture::ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                port attachment : PlatformNetworkArchitecture::GuestNetworkLink
                    :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
            }
            part <'HL-PRIVATE-API-GW2-OS-DISK'> 'OS disk' : PlatformProductArchitecture::VirtualGuestDisk
                :>> ApiGateway::'OS disk';
            port frontend : PrivateApiEndpoint :>> ApiGateway::frontend;
            port backend : PrivateApiEndpoint :>> ApiGateway::backend;
        }
        ref part <'HL-API-HA-RULE'> 'Private API gateway separation' : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 2;
            ref part :>> resources = ('api-gw-1 · HAProxy / Keepalived', 'api-gw-2 · HAProxy / Keepalived');
            doc /* Platform must keep the gateways apart independently of the voter group.
                Confirm the effective rule and placement after initial provisioning and moves. */
        }
        ref part <'HL-PRIVATE-API-CONTROL'> 'Control KaaS control planes'
            : KubernetesService =
                HomelabLogicalArchitecture::context.homelab.'Control KaaS' {
            port proxyBackend : PrivateApiEndpoint;
        }
        connection <'HL-PRIVATE-API-GW1-NIC'> 'Gateway 1 management attachment'
            connect 'api-gw-1 · HAProxy / Keepalived'.'VirtIO NIC'.attachment to 'Management guest attachment'.guests;
        connection <'HL-PRIVATE-API-GW2-NIC'> 'Gateway 2 management attachment'
            connect 'api-gw-2 · HAProxy / Keepalived'.'VirtIO NIC'.attachment to 'Management guest attachment'.guests;
        dependency <'HL-PRIVATE-API-GW1-DISK'> 'Gateway 1 local OS disk backing'
            from 'api-gw-1 · HAProxy / Keepalived'::'OS disk' to 'Proxmox local gateway storage';
        dependency <'HL-PRIVATE-API-GW2-DISK'> 'Gateway 2 local OS disk backing'
            from 'api-gw-2 · HAProxy / Keepalived'::'OS disk' to 'Proxmox local gateway storage';
        dependency <'HL-PRIVATE-API-VIP-MGMT'> 'Private VIP belongs to the gateway network'
            from 'Control API VIP' to 'Management guest attachment';
        dependency <'HL-PRIVATE-API-BACKEND-NET'> 'Control plane API uses the separate cluster network'
            from 'Control KaaS control planes' to 'Control cluster network';
        dependency <'HL-PRIVATE-API-GW1-EXEC'> 'Gateway 1 executes on Proxmox'
            from 'api-gw-1 · HAProxy / Keepalived' to 'Proxmox virtual execution';
        dependency <'HL-PRIVATE-API-GW2-EXEC'> 'Gateway 2 executes on Proxmox'
            from 'api-gw-2 · HAProxy / Keepalived' to 'Proxmox virtual execution';
        allocation <'HL-PRIVATE-API-GW1-PHYSICAL'> allocate 'api-gw-1 · HAProxy / Keepalived' to 'Physical host A · pve01 example';
        allocation <'HL-PRIVATE-API-GW2-PHYSICAL'> allocate 'api-gw-2 · HAProxy / Keepalived' to 'Physical host B · pve02 example';
        connection <'HL-PRIVATE-API-FRONT'> 'Private TCP 6443'
            connect 'Authorized private client'.api to 'Control API VIP'.frontend;
        connection <'HL-PRIVATE-API-VIP-GW1'> 'When api-gw-1 owns the VIP'
            connect 'Control API VIP'.dispatch to 'api-gw-1 · HAProxy / Keepalived'.frontend;
        connection <'HL-PRIVATE-API-VIP-GW2'> 'When api-gw-2 owns the VIP'
            connect 'Control API VIP'.dispatch to 'api-gw-2 · HAProxy / Keepalived'.frontend;
        connection <'HL-PRIVATE-API-GW1-BACKEND'> 'Gateway 1 passes TLS to API'
            connect 'api-gw-1 · HAProxy / Keepalived'.backend to 'Control KaaS control planes'.proxyBackend;
        connection <'HL-PRIVATE-API-GW2-BACKEND'> 'Gateway 2 passes TLS to API'
            connect 'api-gw-2 · HAProxy / Keepalived'.backend to 'Control KaaS control planes'.proxyBackend;
        doc /* Reference product in tier-0/terraform/deployments/cluster-endpoint and
            tier-0/ansible/roles/cluster_endpoint/templates/haproxy.cfg.j2. An authorized client
            may use only its cluster's private API entry, which needs scoped firewall rules.
            Both gateway VMs run outside Kubernetes. Branches show possible single VIP ownership.
            TLS terminates at the selected control plane; the gateways do not hold cluster keys.
            TCP health checks do not establish etcd quorum, readiness, or physical independence.
            Other clusters have separately configured endpoints; their API and authority stay separate.
            Approved existing private endpoint providers remain an alternative. */
    }
    dependency <'HL-PRIVATE-API-POLICY'>
        from 'Private Control API reference' to HomelabNetworkPolicy::networkAdmission;

    enum def PrivateApiGatewaySlot { enum gatewayOne; enum gatewayTwo; }
    item def PrivateApiObservation {
        attribute dnsMatchesAcceptedVip : Boolean;
        attribute gatewayOneOwnsAcceptedVip : Boolean;
        attribute gatewayTwoOwnsAcceptedVip : Boolean;
        attribute gatewayOneProxyHealthy : Boolean;
        attribute gatewayTwoProxyHealthy : Boolean;
        attribute newAuthenticatedApiRequestSucceeded : Boolean;
        attribute apiReadinessVerified : Boolean;
        attribute backendQuorumVerified : Boolean;
        doc /* Evidence captured against the configured private endpoint. The accepted VIP,
            names, inspected process state and backend observations come from authorized
            site inputs and readback. A proxy health check alone cannot supply API or quorum proof. */
    }
    calc def <'HL-PRIVATE-API-SINGLE-OWNER'> QualifiedPrivateVip {
        in item observed : PrivateApiObservation;
        return accepted : Boolean = observed.dnsMatchesAcceptedVip and
            observed.newAuthenticatedApiRequestSucceeded and observed.apiReadinessVerified and observed.backendQuorumVerified and
            ((observed.gatewayOneOwnsAcceptedVip and not observed.gatewayTwoOwnsAcceptedVip and observed.gatewayOneProxyHealthy) or
                (observed.gatewayTwoOwnsAcceptedVip and not observed.gatewayOneOwnsAcceptedVip and observed.gatewayTwoProxyHealthy));
    }
    calc def <'HL-PRIVATE-API-FAILOVER-ACCEPTANCE'> QualifyPrivateApiPeerLoss {
        in attribute failedActiveGateway : PrivateApiGatewaySlot;
        in item healthySetup : PrivateApiObservation;
        in item survivingPeer : PrivateApiObservation;
        in item restoredPair : PrivateApiObservation;
        in attribute distinctPhysicalPlacementVerified : Boolean;
        return accepted : Boolean = distinctPhysicalPlacementVerified and
            healthySetup.gatewayOneProxyHealthy and healthySetup.gatewayTwoProxyHealthy and QualifiedPrivateVip(healthySetup) and
            QualifiedPrivateVip(survivingPeer) and QualifiedPrivateVip(restoredPair) and
            restoredPair.gatewayOneProxyHealthy and restoredPair.gatewayTwoProxyHealthy and
            (if (failedActiveGateway == PrivateApiGatewaySlot::gatewayOne) ?
                (healthySetup.gatewayOneOwnsAcceptedVip and not survivingPeer.gatewayOneProxyHealthy and
                    survivingPeer.gatewayTwoOwnsAcceptedVip)
                else (healthySetup.gatewayTwoOwnsAcceptedVip and not survivingPeer.gatewayTwoProxyHealthy and
                    survivingPeer.gatewayOneOwnsAcceptedVip));
        doc /* Check one configured gateway failure case at a time after the backend cluster is ready.
            The previously active failed peer gives way to the survivor. Restoration returns both
            proxies to ready with one accepted VIP owner. Either peer may own it after restoration. */
    }
    verification def <'HL-VC-PRIVATE-API-GATEWAY-LOSS'> assessPrivateApiGatewayLoss {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective {
            verify HomelabRecoveryRequirements::kaasHostLoss;
            verify HomelabRecoveryRequirements::controlLabIndependence;
            verify HomelabNetworkPolicy::networkAdmission;
        }
        doc Method /* Planned scoped readback and authorized rehearsal. Inspect effective Terraform
            inputs and Proxmox guest placement and confirm distinct physical hosts, qualified live
            anti-affinity and separate storage and power failure risks. Before backend bootstrap,
            check independently resolvable VIP, unique owner, native proxy and VRRP syntax, and
            authorized routes. Complete application and quorum checks after the cluster is ready. */
        doc Acceptance /* For each peer acting as the initial VIP owner, verify service-loss and
            physical-host-loss cases independently. Capture the selected VIP, lost member, surviving
            owner and timed fresh authenticated TLS request to the same API. Check both proxies and
            exactly one owner after return. Record separate backend-loss TCP eviction, readiness and
            quorum observations. Deny unauthorized network and cross-tier attempts and retain Tier 0
            endpoint and recovery access with Tier 1 and Tier 2 unavailable. No site outcome is implied. */
    }
    dependency <'HL-PRIVATE-API-GATEWAY-LOSS-CASE'> 'Checks exactly one VIP owner and recovered API access'
        from assessPrivateApiGatewayLoss to 'Private Control API reference'::'Control API VIP';
    dependency <'HL-PRIVATE-API-GATEWAY-LOSS-PREDICATE'> 'Uses the healthy, surviving and returned-peer readback'
        from assessPrivateApiGatewayLoss to QualifyPrivateApiPeerLoss;
    dependency <'HL-API-HA-ASSESSMENT'> from assessPrivateApiGatewayLoss
        to PlatformVerificationCases::assessProtectedVmGroup;
    dependency <'HL-PRIVATE-API-GATEWAY-KAAS-CASE'> 'Contributes endpoint results to Control KaaS host-loss checks'
        from assessPrivateApiGatewayLoss to HomelabRecoveryVerificationCases::assessKaasHostLoss;
}
