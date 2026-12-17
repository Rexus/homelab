package SoftwareIntakeProductArchitecture {
    private import PlatformFunctionalArchitecture::CapacityProtection;
    private import PlatformFunctionalArchitecture::VmGroupProtection;
    private import PlatformFunctionalArchitecture::DelegateTemplateCapacity;
    private import PlatformFunctionalArchitecture::TemplateGuestProvisioning;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource;
    private import SoftwareIntakeLogicalArchitecture::CacheAccessPort;
    private import SoftwareIntakeLogicalArchitecture::CachedResponse;
    private import SoftwareIntakeLogicalArchitecture::UpdateClient;
    private import HomelabLogicalArchitecture::SoftwareSupplyPort;
    private import PlatformBootIntegrity::GuestBootBoundary;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformGuestTemplates::ManagedLinuxTemplate;
    private import PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxSdnVNet;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestIpv4Subnet;
    private import PlatformNetworkArchitecture::StaticGuestIpv4;

    doc /* Repository-observed realization and selected design intent for the reference example;
        no deployed inventory, measured failover or physical failure-domain independence.
        tier-2/terraform/deployments/cache/terraform.tfvars.example selects cache-1/cache-2,
        local scsi1 cache disks and external_edge; ansible/group_vars/cache.yml.example
        selects dedicated /var/spool/squid volumes and a keepalived active-owner VIP.
        The example permits extra members. Two members are not a system-wide fixed requirement.
        Owner decision 2026-12-16 selects Proxmox HA separation for the redundant group.
        Site HA enrollment, the effective rule and physical placement must be verified. */
    part def SquidProxy specializes SoftwareIntakeLogicalArchitecture::PolicyProxy {
        port listener : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::listener;
        port outbound : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::outbound;
        port cacheAccess : CacheAccessPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::cacheAccess;
    }
    part <'HL-PRODUCT-SQUID'> squid : SquidProxy {
        doc /* Preserved generic selected-product role. The independent referenceExample
            below illustrates the IaC example configuration; these contexts are not asserted
            to be a combined deployed inventory or an extra running proxy. */
    }
    part def ActiveOwnerListener specializes SoftwareIntakeLogicalArchitecture::SharedListener,
        PlatformNetworkArchitecture::FloatingIpv4Endpoint {
        port inbound : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::inbound;
        port dispatch : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::dispatch;
        doc /* Keepalived advertises one example VIP. Its configured health script checks
            Squid service-active status; this is not end-to-end source/TLS health or proven HA. */
    }
    part def KeepalivedProcess {
        ref part advertisedEndpoint : ActiveOwnerListener;
        doc /* The selected service participates in unicast VRRP and tracks its local
            Squid service-active check before advertising the shared VIP. The check does
            not establish upstream reachability or end-to-end availability. */
    }
    part def LocalCacheVolume specializes SoftwareIntakeLogicalArchitecture::DisposableCache {
        port access : CacheAccessPort
            :>> SoftwareIntakeLogicalArchitecture::DisposableCache::access;
        attribute storageClass : String;
        attribute diskInterface : String;
        attribute mountPath : String;
    }
    part def DedicatedCacheVolume specializes LocalCacheVolume {
        attribute :>> storageClass = "local";
        attribute :>> diskInterface = "scsi1";
        attribute :>> mountPath = "/var/spool/squid";
        doc /* These are the dedicated-volume choices of this reference solution.
            Capacity, datastore identity and mount evidence are per guest. */
    }
    part def <'HL-CACHE-GUEST'> VirtualCacheGuest specializes CacheGuestOnPreparedEdge {
        part <'HL-CACHE-OS'> 'Linux guest OS' : ManagedLinuxGuestOperatingSystem
            :>> PlatformGuestTemplates::ManagedLinuxGuest::linux {
            port cacheMount : CacheAccessPort;
            part <'HL-CACHE-SQUID'> Squid : SquidProxy;
            part <'HL-CACHE-KEEPALIVED'> keepalived : KeepalivedProcess;
            ref item <'HL-CACHE-HOST-IP'> 'Static IPv4' : StaticGuestIpv4;
            bind cacheMount = Squid.cacheAccess;
            dependency <'HL-CACHE-HEALTH'> 'Checks service status' from keepalived to Squid;
            doc /* The approved OS supplies the agent package. Ansible configures Squid,
                keepalived and the guest-specific UUID mount after provisioning. */
        }
        part <'HL-CACHE-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic
            :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
            port attachment : GuestNetworkLink
                :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
        }
        connection <'HL-CACHE-SDN-LINK'> 'Via edge'
            connect 'VirtIO NIC'.attachment to 'Prepared VNet'.'External edge';
        bind 'Linux guest OS'.'Static IPv4'.guestLink = 'VirtIO NIC'.attachment;
        dependency <'HL-CACHE-OS-INTERFACE'> 'On this interface'
            from 'Linux guest OS'::'Static IPv4' to 'VirtIO NIC';
        dependency <'HL-CACHE-STATIC-INIT'> 'Address and route'
            from 'Linux guest OS'::'Static IPv4' to 'CloudInit drive';
        part <'HL-CACHE-BOOT-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk
            :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk;
        part <'HL-CACHE-DATA-DISK'> scsi1 : DedicatedCacheVolume {
            item <'HL-CACHE-CONTENT'> 'Cached content'[0..*] : CachedResponse
                :>> SoftwareIntakeLogicalArchitecture::DisposableCache::contents;
            doc /* Terraform attaches a separate local volume. Preserve an existing qualified
                filesystem. Neither the cache disk nor its contents come from the template. */
        }
        part <'HL-CACHE-INIT'> 'CloudInit drive' : VirtualGuestDisk;
        item bootBoundary : GuestBootBoundary {
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
        }
        part <'HL-CACHE-TPM'> 'Fresh vTPM 2.0' : VirtualTpm {
            ref item :>> machine = VirtualCacheGuest::bootBoundary;
        }
        part <'HL-CACHE-TPM-STATE'> 'vTPM state' : VirtualGuestDisk;
        connection <'HL-CACHE-IO'> 'Cache I/O' connect 'Linux guest OS'.cacheMount to scsi1.access;
        dependency <'HL-CACHE-BOOT'> 'Boots from' from 'Linux guest OS' to 'scsi0 · OS disk';
        dependency <'HL-CACHE-OS-INIT'> 'Initializes from' from 'Linux guest OS' to 'CloudInit drive';
        dependency <'HL-CACHE-TPM-DEVICE'> 'Own state' from 'Fresh vTPM 2.0' to 'vTPM state';
        doc /* One definition for the cache starter profile. Each occurrence gets its own
            devices and installed services. Fresh TPM state assumes the TPM-free template
            selected for new guests. No upgrade of old guests or Secure Boot claim follows. */
    }
    part def <'HL-CACHE-EDGE-VNET'> CacheGuestOnPreparedEdge specializes PlatformGuestTemplates::ManagedLinuxGuest {
        doc /* The selected guest profile references the prepared edge VNet. The NIC
            supplies its ID without a second VLAN tag. External edge names its guest port. */
        ref part <'HL-CACHE-VNET'> 'Prepared VNet' : ProxmoxSdnVNet =
            PlatformProductArchitecture::'Aligned guest SDN'.'Edge / DMZ'.'External edge VNet' {
            ref port 'External edge' : GuestNetworkLink :>> ProxmoxSdnVNet::guestAttachment;
        }
    }
    part def <'HL-CACHE-SERVICE'> CacheService specializes HomelabRecoveryRequirements::VmBackedService {
        attribute memberCount : ScalarValues::Natural :>> HomelabRecoveryRequirements::VmBackedService::memberCount;
        part <'HL-CACHE-MEMBERS'> members[memberCount] : VirtualCacheGuest;
        ref part <'HL-CACHE-SHARED-VIP'> listener : ActiveOwnerListener;
        assert constraint <'HL-CACHE-SAME-ENDPOINT'> {
            members->ControlFunctions::forAll {
                in guest : VirtualCacheGuest;
                guest.'Linux guest OS'.keepalived.advertisedEndpoint === listener
            }
        }
        doc /* One shared VIP in every selection, including one VM. Each member has
            its own Linux, Squid, keepalived, NIC, boot disk and disposable volume.
            Check membership and eligibility for every guest. Only the current owner
            serves the VIP. Extra candidates do not split traffic or replicate data.
            The loss unit here is a VM. Shared hosts and providers need separate review. */
    }
    dependency <'HL-CACHE-VM-ELIGIBILITY'> 'One or more VMs'
        from CacheService::members to SoftwareIntakeRequirements::stableCacheListener;
    dependency <'HL-CACHE-VIP-ELIGIBILITY'> 'One active owner'
        from CacheService::listener to CacheService::members;
    dependency <'HL-CACHE-LOSS-CRITERION'> 'Population limit'
        from CacheService to HomelabRecoveryRequirements::VmDeploymentAllowed;
    dependency <'HL-CACHE-VM-RESTORATION'> 'Restore against the SLA'
        from SoftwareIntakeRequirements::stableCacheListener to HomelabRecoveryRequirements::failureRestoration;
    part def <'HL-CACHE-SEPARATED-SERVICE'> HostSeparatedCacheService specializes CacheService {
        ref part <'HL-CACHE-HA-RULE'> 'Keep Separate' : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups;
        bind 'Keep Separate'.resources = members;
        bind 'Keep Separate'.resourceCount = memberCount;
        assert constraint { requireVmRedundancy }
        doc /* Platform supplies the mandatory rule. Bind every member of the service
            through the same collection. The standalone CacheService retains its VIP
            without a group rule. Keepalived handles service takeover independently
            of Proxmox recovery of the unavailable VM. */
    }
    part <'HL-PRODUCT-CACHE-EXAMPLE'> referenceExample : HostSeparatedCacheService {
        attribute :>> memberCount = 2;
        attribute :>> requireVmRedundancy = true;
        part :>> members = ('cache-1', 'cache-2');
        doc Selection /* These are Terraform keys. Both inherit the complete VirtualCacheGuest
            design. Member-specific selections and external connections belong here. */
        part <'HL-PRODUCT-CACHE-1'> 'cache-1' : VirtualCacheGuest subsets members;
        part <'HL-PRODUCT-CACHE-2'> 'cache-2' : VirtualCacheGuest subsets members;
        ref part <'HL-PRODUCT-CACHE-CLIENTS'> 'Approved update clients' : UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            port access : SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::UpdateClient::access;
        }
        ref part <'HL-PRODUCT-CACHE-SOURCES'> 'Approved Internet / upstream proxy' : ApprovedSoftwareSource =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources {
            port access : SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource::access;
        }
        ref part <'HL-CACHE-EXTERNAL-EDGE'> 'External edge' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'External edge' {
            port guests : GuestNetworkLink
                :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
            item <'HL-CACHE-SUBNET'> 'IPv4 subnet and DNS' : GuestIpv4Subnet subsets subnet {
                doc /* Resolve CIDR and gateway from external_edge or its applied SDN subnet.
                    The selected guest resolver is site input. The Terraform VM module
                    supplies IPv4 and gateway to CloudInit but does not configure DNS. */
            }
            item <'HL-CACHE-IP-1'> 'cache-1 address' : StaticGuestIpv4 subsets staticAddresses {
                ref item :>> settings = 'IPv4 subnet and DNS';
            }
            item <'HL-CACHE-IP-2'> 'cache-2 address' : StaticGuestIpv4 subsets staticAddresses {
                ref item :>> settings = 'IPv4 subnet and DNS';
            }
            part <'HL-PRODUCT-CACHE-LISTENER'> 'Cache VIP' : ActiveOwnerListener subsets serviceEndpoints {
                ref item :>> settings = 'IPv4 subnet and DNS';
                doc /* cache_proxy_vip_cidr determines the floating address and its own
                    prefix. Publish cache_proxy_fqdn against this address independently.
                    Only the active keepalived instance adds the VIP to its OS interface. */
            }
            assert constraint <'HL-CACHE-UNIQUE-ADDRESSES'> {
                'cache-1 address'.address != 'cache-2 address'.address and
                'Cache VIP'.address != 'cache-1 address'.address and
                'Cache VIP'.address != 'cache-2 address'.address
            }
        }
        ref part :>> listener = 'External edge'.'Cache VIP';
        bind 'cache-1'.'Linux guest OS'.keepalived.advertisedEndpoint = listener;
        bind 'cache-2'.'Linux guest OS'.keepalived.advertisedEndpoint = listener;
        bind 'cache-1'.'Linux guest OS'.'Static IPv4' = 'External edge'.'cache-1 address';
        bind 'cache-2'.'Linux guest OS'.'Static IPv4' = 'External edge'.'cache-2 address';
        dependency <'HL-CACHE-VNET-REALIZATION'> 'Presents External edge'
            from CacheGuestOnPreparedEdge::'Prepared VNet' to 'External edge';
        dependency <'HL-CACHE-IP-SETTINGS'> 'Prefix, gateway, DNS'
            from VirtualCacheGuest::'Linux guest OS'::'Static IPv4' to 'External edge'::'IPv4 subnet and DNS';
        ref part <'HL-CACHE-PROXMOX'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-CACHE-DATASTORE'> 'Local guest-disk provider' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref item <'HL-CACHE-TEMPLATE'> 'Approved Linux clone source' : ManagedLinuxTemplate =
            PlatformGuestTemplates::'Approved managed Linux template';
        connection <'HL-CACHE-1-EDGE-ATTACHMENT'> 'cache-1 NIC'
            connect 'cache-1'.'VirtIO NIC'.attachment to 'External edge'.guests;
        connection <'HL-CACHE-2-EDGE-ATTACHMENT'> 'cache-2 NIC'
            connect 'cache-2'.'VirtIO NIC'.attachment to 'External edge'.guests;
        bind 'cache-1 NIC' = 'cache-1'.'Via edge';
        bind 'cache-2 NIC' = 'cache-2'.'Via edge';
        dependency <'HL-CACHE-VIP-EDGE'> 'Service address and name'
            from 'External edge'::'Cache VIP' to 'External edge'::'IPv4 subnet and DNS';
        dependency <'HL-CACHE-1-CLONE-SOURCE'> 'Full clone · cache-1'
            from 'cache-1' to 'Approved Linux clone source';
        dependency <'HL-CACHE-2-CLONE-SOURCE'> 'Full clone · cache-2'
            from 'cache-2' to 'Approved Linux clone source';

        doc MemberBindings /* For every member of this selection the shared features below
            have these providers. Each member owns a different copy of the source disk. */
        dependency <'HL-CACHE-DISK-COPY'> 'Full boot disk copy'
            from VirtualCacheGuest::'scsi0 · OS disk' to ManagedLinuxTemplate::'Template scsi0';
        dependency <'HL-CACHE-NIC-DEFAULTS'> 'Initial NIC'
            from VirtualCacheGuest::'VirtIO NIC' to ManagedLinuxTemplate::'Initial NIC and CloudInit defaults';
        dependency <'HL-CACHE-INIT-DEFAULTS'> 'Initial device'
            from VirtualCacheGuest::'CloudInit drive' to ManagedLinuxTemplate::'Initial NIC and CloudInit defaults';
        dependency <'HL-CACHE-VIP-OWNERSHIP'> 'Eligible to advertise'
            from VirtualCacheGuest::'Linux guest OS'::keepalived to 'External edge'::'Cache VIP';
        dependency <'HL-CACHE-AGENT-CHANNEL'> 'Guest agent channel'
            from VirtualCacheGuest::'Proxmox QEMU channel' to 'Proxmox virtual execution';
        dependency <'HL-CACHE-BOOT-STORAGE'> 'OS disk backing'
            from VirtualCacheGuest::'scsi0 · OS disk' to 'Local guest-disk provider';
        dependency <'HL-CACHE-DATA-STORAGE'> 'Separate cache disk'
            from VirtualCacheGuest::scsi1 to 'Local guest-disk provider';
        dependency <'HL-CACHE-TPM-STORAGE'> 'TPM state backing'
            from VirtualCacheGuest::'vTPM state' to 'Local guest-disk provider';
        connection <'HL-PRODUCT-CACHE-REQUEST'> 'HTTP / HTTPS CONNECT'
            connect 'Approved update clients'.access to 'External edge'.'Cache VIP'.inbound;
        connection <'HL-PRODUCT-CACHE-LISTENER-1'> 'Owner 1'
            connect 'External edge'.'Cache VIP'.dispatch to 'cache-1'.'Linux guest OS'.Squid.listener;
        connection <'HL-PRODUCT-CACHE-LISTENER-2'> 'Owner 2'
            connect 'External edge'.'Cache VIP'.dispatch to 'cache-2'.'Linux guest OS'.Squid.listener;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-1'> 'Upstream 1'
            connect 'cache-1'.'Linux guest OS'.Squid.outbound to 'Approved Internet / upstream proxy'.access;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-2'> 'Upstream 2'
            connect 'cache-2'.'Linux guest OS'.Squid.outbound to 'Approved Internet / upstream proxy'.access;
        doc /* Clients and upstreams bind to the existing intake boundary. Existing cache network
            attachment is the reference external_edge input. Squid and keepalived are managed
            services inside each example Linux guest. Proxmox enables the QEMU agent channel by
            default; the approved template must actually contain the agent. Keepalived checks
            local Squid and may advertise the separate VIP when that member is active. The
            VNet ID, clone source, local datastore ID and physical node are site inputs.
            Connections expose possible listener/member paths, not concurrent ownership
            or load balancing. Per-member data is disposable; there is no shared cache-volume
            assumption. Existing mounted cache storage must retain its UUID and data; storage.yml
            inspects/validates before stopping Squid or preparing a device. Defaults alone allow
            data_disk_enabled=false; dedicated disks are this explicit example selection. */
    }
    ref part <'HL-NET-REFERENCE-CACHE-PAIR'> 'Software Intake proxy pair' : HostSeparatedCacheService =
        referenceExample;
    dependency <'HL-NET-REFERENCE-CACHE-ATTACHMENT'> 'Tier 2 proxy pair attachment'
        from 'Software Intake proxy pair' to PlatformNetworkArchitecture::'Platform network plan'::'Edge / DMZ'::'External edge';

    action <'HL-CACHE-CAPACITY-CHANGE'> cacheCapacity : DelegateTemplateCapacity {
        attribute :>> consumer = HomelabLogicalArchitecture::TierKind::tier2;
        doc /* One Tier 2 request for the selected pair. Apply the shared provisioning
            behavior independently to every requested key. A group check covers the
            entire membership and is distinct from releasing an individual VM. */
    }
    allocation <'HL-ALLOC-CACHE-DELEGATION'> allocate cacheCapacity
        to PlatformProductArchitecture::'Protected provisioning CLI';
    action <'HL-CAP-CACHE'> protectCachePair : VmGroupProtection {
        ref action :>> request = cacheCapacity;
        ref part :>> service = referenceExample;
        ref part :>> group = referenceExample.'Keep Separate';
        attribute :>> unitLost = true;
        doc /* Exercise either member loss. Probe the same VIP while the peer is
            unavailable. Require both original members or approved replacements and
            effective separation before reinstating redundancy. */
    }
    action <'HL-CACHE-CREATE-1'> provisionFirstCache : TemplateGuestProvisioning {
        ref action :>> request = cacheCapacity;
        in part :>> guest = referenceExample.'cache-1';
        in attribute :>> guestKey = "cache-1";
    }
    action <'HL-CACHE-CREATE-2'> provisionSecondCache : TemplateGuestProvisioning {
        ref action :>> request = cacheCapacity;
        in part :>> guest = referenceExample.'cache-2';
        in attribute :>> guestKey = "cache-2";
    }
    dependency <'HL-CACHE-PROVENANCE-1'> 'Origin of cache-1'
        from referenceExample::'cache-1' to provisionFirstCache;
    dependency <'HL-CACHE-PROVENANCE-2'> 'Origin of cache-2'
        from referenceExample::'cache-2' to provisionSecondCache;
    dependency <'HL-CACHE-AUTHORITY-1'> 'Approval for cache-1'
        from provisionFirstCache to cacheCapacity;
    dependency <'HL-CACHE-AUTHORITY-2'> 'Approval for cache-2'
        from provisionSecondCache to cacheCapacity;
    dependency <'HL-CACHE-CREATION-PATH'> 'Create each VM'
        from referenceExample to PlatformFunctionalArchitecture::provisionTemplateGuest {
        doc /* Each selected cache VM needs its own confirmed provisioning result before
            configuration. The running proxy does not call provisioning to serve a request. */
    }
    dependency <'HL-CACHE-PROTECTION-PATH'> 'Qualify the pair'
        from referenceExample to PlatformFunctionalArchitecture::protectVmGroup {
        doc /* Submit both identities for the selected pair. A protected handoff requires
            Tier 0 to reconcile the whole group. VIP continuity is a separate service check. */
    }
    allocation <'HL-CACHE-INITIAL-1'> 'Initial placement' allocate
        referenceExample.'cache-1' to PlatformProductArchitecture::virtualization.pve01;
    allocation <'HL-CACHE-INITIAL-2'> 'Initial placement of peer' allocate
        referenceExample.'cache-2' to PlatformProductArchitecture::virtualization.pve02;
    dependency <'HL-CACHE-HA-1'> 'HA member 1'
        from referenceExample::'cache-1' to HostSeparatedCacheService::'Keep Separate';
    dependency <'HL-CACHE-HA-2'> 'HA member 2'
        from referenceExample::'cache-2' to HostSeparatedCacheService::'Keep Separate';
    dependency <'HL-CACHE-HA-SUPERVISION'> 'Platform enforces the rule'
        from HostSeparatedCacheService::'Keep Separate'
        to ProxmoxHaBehavior::'Proxmox HA reference operating boundary';
    dependency <'HL-CACHE-HA-INTENT'> 'One member per host'
        from HostSeparatedCacheService::'Keep Separate' to PlatformRequirements::protectVmGroup;
    satisfy PlatformRequirements::protectVmGroup by referenceExample.'Keep Separate';
    satisfy HomelabRecoveryRequirements::separateVmHosts by referenceExample {
        doc /* Design allocation only. A and B are distinct initial host slots, never
            permanent node pins. Tier 2 selects creation nodes. Tier 0 resolves and
            enrolls all selected VMIDs with one enabled negative resource-affinity rule.
            When one host fails, the other member must serve the VIP independently.
            Slot C is no guarantee of mobility. Local guest disks may prevent recovery
            elsewhere. Block unsafe restart and follow the SLA repair plan. */
    }
    satisfy PlatformRequirements::independentTemplateClone by referenceExample.'cache-1';
    satisfy PlatformRequirements::independentTemplateClone by referenceExample.'cache-2';
    verification <'HL-VC-CACHE-CLONE-1'> checkFirstClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : VirtualCacheGuest = referenceExample.'cache-1';
    }
    verification <'HL-VC-CACHE-CLONE-2'> checkSecondClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : VirtualCacheGuest = referenceExample.'cache-2';
    }
    satisfy HomelabRecoveryRequirements::vmLoss by referenceExample {
        doc /* Design assertion for the selected pair only. Each VM provides the same
            listener path and its own disposable store, and the VIP can transfer between
            them. The commissioned VM-loss, capacity and SLA trials remain open. */
    }
    satisfy SoftwareIntakeRequirements::stableCacheListener by referenceExample;
    dependency <'HL-INTAKE-CACHE-REALIZATION'> 'Selects this reference solution'
        from HomelabLogicalArchitecture::context::homelab::'Software Intake' to referenceExample;
    dependency <'HL-CACHE-PROXY-ADMISSION-DESIGN'> 'Addresses the proxy admission obligation'
        from SquidProxy to SoftwareIntakeRequirements::admittedRequests;
    dependency <'HL-CACHE-PROXY-REUSE-DESIGN'> 'Reuses eligible HTTP responses on each member'
        from SquidProxy to SoftwareIntakeRequirements::avoidRepeatDownload {
        doc /* tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2 uses the role's
            object limits and cache_squid_refresh_patterns. tasks/preflight.yml rejects
            forced reuse and stale overrides. After a VIP change the new member may have
            a cold cache. Neither failover nor Tier 1 verification and scanning is a hit. */
    }

    allocation <'HL-ALLOC-INTAKE-PRODUCT'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to squid;
    allocation <'HL-ALLOC-INTAKE-FIRST-PROXY'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to referenceExample.'cache-1'.'Linux guest OS'.Squid;
    allocation <'HL-ALLOC-INTAKE-SECOND-PROXY'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to referenceExample.'cache-2'.'Linux guest OS'.Squid;
    allocation <'HL-ALLOC-INTAKE-LISTENER'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.listener
        to referenceExample.'External edge'.'Cache VIP';
    allocation <'HL-ALLOC-INTAKE-CACHE-1'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.'cache-1'.scsi1;
    allocation <'HL-ALLOC-INTAKE-CACHE-2'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.'cache-2'.scsi1;
    dependency <'HL-CACHE-1-HOSTING'> 'Uses virtual execution: cache-1'
        from referenceExample::'cache-1' to referenceExample::'Proxmox virtual execution';
    dependency <'HL-CACHE-2-HOSTING'> 'Uses virtual execution: cache-2'
        from referenceExample::'cache-2' to referenceExample::'Proxmox virtual execution';
    dependency <'HL-CACHE-1-NETWORK'> 'Uses guest attachment: cache-1'
        from referenceExample::'cache-1'
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    dependency <'HL-CACHE-2-NETWORK'> 'Uses guest attachment: cache-2'
        from referenceExample::'cache-2'
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    doc BackingProvenance /* Recovered per-member provider paths from the previous intake
        solution, checked against tier-2/terraform/deployments/cache/terraform.tfvars.example
        and terraform/modules/vm/main.tf. These dependencies name selected resource kinds,
        not physical host/drive placement, fault independence or measured availability. */

    part def VerifiedPublicationWorker {
        doc /* Distinct Tier 1 product role, observed in tier-1/ansible/roles/software_intake/
            files/runtime/tasks/source.yml: acquire selected HTTPS artifact/APT/RPM input,
            seal it privately, verify publisher/content, scan with selected ClamAV definitions,
            recheck the assessed file manifest, then publish an immutable read-only version.
            Failure before selection quarantines/records the candidate and preserves the previous
            selection. A reporting error after selection is a committed-state incident, not a
            rejected candidate; quarantine.yml reconciles the actual discovery state.
            publish.yml rehashes retained content before selecting it. scan.yml rejects missing,
            stale or failing definitions/engine. This path is not a feature of the Squid proxy.
            Native fixtures: tests/test_tier_intake_pipeline.py and tests/test_tier_intake_repositories.py;
            EICAR/old-CVD fixture success would not prove current definitions, general malware
            coverage, deployed filesystem/account isolation or runtime service acceptance. */
    }
    part <'HL-PRODUCT-PUBLICATION'> publicationWorker : VerifiedPublicationWorker;
    allocation <'HL-ALLOC-PUBLICATION-WORKER'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Publication
        to publicationWorker;

    enum def IntakePublisherProfile {
        enum pinnedArtifactDigest;
        enum pinnedArtifactSignature;
        enum signedApt;
        enum signedRpm;
    }
    enum def IntakePublicationDisposition {
        enum heldBeforeSelection;
        enum selected;
        enum selectedWithReportingIncident;
        enum reconciliationRequired;
    }

    item def SealedIntakeCandidate specializes HomelabChangeFunctionalArchitecture::CandidateArtifact {
        attribute sourceIdentity : ScalarValues::String;
        attribute manifestIdentity : ScalarValues::String;
        attribute policyIdentity : ScalarValues::String;
        attribute publisherProfile : IntakePublisherProfile;
        attribute privateSealVerified : ScalarValues::Boolean;
        doc /* One exact publisher-owned tree and its approved source configuration.
            The manifest identifies the complete assessed file set and bytes. The reference
            begins after private sealing. Acquiring bytes never changes discovery. */
    }
    item def IntakePublisherFinding {
        ref item assessed : SealedIntakeCandidate;
        attribute examinedManifestIdentity : ScalarValues::String;
        attribute examinedPolicyIdentity : ScalarValues::String;
        attribute trustedSourcePolicyVerified : ScalarValues::Boolean;
        attribute scopedIntegrityVerified : ScalarValues::Boolean;
        attribute approvedDigestPinVerified : ScalarValues::Boolean;
        attribute signatureVerified : ScalarValues::Boolean;
        attribute expectedSignerIdentity[0..1] : ScalarValues::String;
        attribute observedSignerIdentity[0..1] : ScalarValues::String;
        doc /* Native verification findings under the revision that owns approved source
            policy. APT and RPM use their distinct repository/package trust checks against
            their configured signing key. An artifact requires a trusted digest and verifies
            a pinned detached signature when configured. Digest-only input does not establish
            a signature or publisher key identity. Identities are evidence references. */
    }
    item def IntakeScanFinding {
        ref item assessed : SealedIntakeCandidate;
        attribute examinedManifestIdentity : ScalarValues::String;
        attribute examinedPolicyIdentity : ScalarValues::String;
        attribute supportedContent : ScalarValues::Boolean;
        attribute definitionsQualified : ScalarValues::Boolean;
        attribute assessmentCompleted : ScalarValues::Boolean;
        attribute detectionOrCoverageLimit : ScalarValues::Boolean;
        doc /* The selected ClamAV profile uses approved sufficiently current definitions
            and qualified size/format limits. Detections, unsupported content, encrypted or
            truncated assessment, engine error and stale/missing definitions do not pass.
            Vulnerability assessment may have its own approved profile and checks. It is
            neither installed by this reference nor substituted for malware assessment. */
    }
    item def ApprovedIntakeVersion specializes HomelabChangeFunctionalArchitecture::PublishedArtifact {
        attribute sourceIdentity : ScalarValues::String;
        attribute manifestIdentity : ScalarValues::String;
        attribute policyIdentity : ScalarValues::String;
        doc /* Published identity denotes the immutable version for this source, manifest
            and effective policy. The native worker owns its version derivation. An approved
            intake version does not authorize any consumer's target release or reconciliation. */
    }
    item def IntakeSelectionPreparation {
        ref item assessed : SealedIntakeCandidate;
        ref item preparedVersion : ApprovedIntakeVersion;
        attribute finalPrivateManifestIdentity : ScalarValues::String;
        attribute retainedPublishedManifestIdentity : ScalarValues::String;
        attribute retainedReceiptMatchesVersion : ScalarValues::Boolean;
        attribute immutableReadOnlyVersionVerified : ScalarValues::Boolean;
        attribute atomicSelectionRouteQualified : ScalarValues::Boolean;
        doc /* Re-inventory the sealed tree immediately before retention. Require an approved
            receipt for this source, version, files and policy even when reusing an existing
            version. Rehash the actual complete retained payload before discovery may
            select it. Only a source-scoped prepared filesystem, protected writer and qualified
            atomic update are acceptable. A retained version is not a discovery result. */
    }

    action def AssessVerifiedIntakePublication {
        in item candidate : SealedIntakeCandidate;
        in item publisherFinding[0..1] : IntakePublisherFinding;
        in item scanFinding[0..1] : IntakeScanFinding;
        in item preparation[0..1] : IntakeSelectionPreparation;
        in item previousSelection[0..1] : ApprovedIntakeVersion;
        in attribute priorDiscoveryKnown : ScalarValues::Boolean;
        in item observedSelection[0..1] : ApprovedIntakeVersion;
        in attribute selectionAttempted : ScalarValues::Boolean;
        in attribute actualDiscoveryKnown : ScalarValues::Boolean;
        in attribute reportingIncident : ScalarValues::Boolean;

        attribute signatureUnderApprovedKey : ScalarValues::Boolean =
            if publisherFinding === null ? false else (
                if publisherFinding.expectedSignerIdentity === null or publisherFinding.observedSignerIdentity === null
                ? false else (
                    publisherFinding.signatureVerified and publisherFinding.expectedSignerIdentity != "" and
                    publisherFinding.expectedSignerIdentity == publisherFinding.observedSignerIdentity));
        attribute publisherAccepted : ScalarValues::Boolean =
            if publisherFinding === null ? false else (
                publisherFinding.assessed === candidate and
                publisherFinding.examinedManifestIdentity == candidate.manifestIdentity and
                publisherFinding.examinedPolicyIdentity == candidate.policyIdentity and
                publisherFinding.trustedSourcePolicyVerified and publisherFinding.scopedIntegrityVerified and
                (if candidate.publisherProfile == IntakePublisherProfile::pinnedArtifactDigest
                 ? publisherFinding.approvedDigestPinVerified
                 else signatureUnderApprovedKey and
                      (if candidate.publisherProfile == IntakePublisherProfile::pinnedArtifactSignature
                       ? publisherFinding.approvedDigestPinVerified else true)));
        attribute scanAccepted : ScalarValues::Boolean =
            if scanFinding === null ? false else (
                scanFinding.assessed === candidate and scanFinding.examinedManifestIdentity == candidate.manifestIdentity and
                scanFinding.examinedPolicyIdentity == candidate.policyIdentity and
                scanFinding.supportedContent and scanFinding.definitionsQualified and scanFinding.assessmentCompleted and
                not scanFinding.detectionOrCoverageLimit);
        out attribute mayAttemptSelection : ScalarValues::Boolean =
            if preparation === null ? false else (
                candidate.privateSealVerified and candidate.sourceIdentity != "" and
                candidate.manifestIdentity != "" and candidate.policyIdentity != "" and
                publisherAccepted and scanAccepted and preparation.assessed === candidate and
                preparation.preparedVersion.identity != "" and
                preparation.preparedVersion.sourceIdentity == candidate.sourceIdentity and
                preparation.preparedVersion.manifestIdentity == candidate.manifestIdentity and
                preparation.preparedVersion.policyIdentity == candidate.policyIdentity and
                preparation.finalPrivateManifestIdentity == candidate.manifestIdentity and
                preparation.retainedPublishedManifestIdentity == candidate.manifestIdentity and
                preparation.retainedReceiptMatchesVersion and preparation.immutableReadOnlyVersionVerified and
                preparation.atomicSelectionRouteQualified);
        attribute exactSelectionObserved : ScalarValues::Boolean =
            if not selectionAttempted or not actualDiscoveryKnown or observedSelection === null or preparation === null
            ? false else (
                observedSelection.sourceIdentity == candidate.sourceIdentity and
                observedSelection.identity == preparation.preparedVersion.identity and
                observedSelection.manifestIdentity == candidate.manifestIdentity and
                observedSelection.policyIdentity == candidate.policyIdentity);
        attribute priorSelectionInScope : ScalarValues::Boolean =
            if not priorDiscoveryKnown ? false else
            (if previousSelection === null ? true else previousSelection.sourceIdentity == candidate.sourceIdentity);
        attribute previousSelectionRetained : ScalarValues::Boolean =
            if not priorSelectionInScope ? false else
            (if not actualDiscoveryKnown ? not selectionAttempted else
             (if previousSelection === null ? observedSelection === null else
              (if observedSelection === null ? false else (
                  previousSelection.sourceIdentity == candidate.sourceIdentity and
                  observedSelection.sourceIdentity == previousSelection.sourceIdentity and
                  observedSelection.identity == previousSelection.identity and
                  observedSelection.manifestIdentity == previousSelection.manifestIdentity and
                  observedSelection.policyIdentity == previousSelection.policyIdentity))));
        attribute committed : ScalarValues::Boolean = mayAttemptSelection and exactSelectionObserved;
        out attribute disposition : IntakePublicationDisposition =
            if committed ? (if reportingIncident ? IntakePublicationDisposition::selectedWithReportingIncident
                            else IntakePublicationDisposition::selected)
            else (if previousSelectionRetained and not exactSelectionObserved
                  ? IntakePublicationDisposition::heldBeforeSelection
                  else IntakePublicationDisposition::reconciliationRequired);
        out item effectiveSelection[0..1] : ApprovedIntakeVersion =
            if committed ? observedSelection else
            (if disposition == IntakePublicationDisposition::heldBeforeSelection ? previousSelection else null);

        doc /* Assess one attempt under the existing source-scoped publication writer. Verify
            the private seal, publisher evidence then scan results over that same manifest,
            and both final rehashes before attempting the atomic discovery update. Only a
            qualified readback of that exact source and prepared version confirms selection.
            An ordinary refusal leaves known prior discovery selected, or known absent on the
            first attempt. Absence and unavailable evidence are distinct.
            A reporting failure after a confirmed commit leaves that version selected. Re-read
            actual discovery after an uncertain rename. An unavailable or contradictory readback
            remains pending scoped reconciliation and carries no effective-selection claim.
            Do not re-publish, roll back, or quarantine potentially selected content on the
            strength of a reporting error. No consumer AcceptedState or writer grant is emitted. */
    }

    action <'HL-FN-VERIFIED-INTAKE-PUBLICATION-GATE'> assessVerifiedIntakePublication : AssessVerifiedIntakePublication;
    allocation <'HL-ALLOC-VERIFIED-INTAKE-PUBLICATION-GATE'> allocate assessVerifiedIntakePublication to publicationWorker;
    dependency <'HL-VERIFIED-INTAKE-GENERAL-PUBLICATION-CONTRACT'> 'Realizes artifact admission for the selected intake worker'
        from assessVerifiedIntakePublication to HomelabChangeFunctionalArchitecture::VerifyAndPublishCandidate;
    dependency <'HL-VERIFIED-INTAKE-RELEASE-BOUNDARY'> 'Target release retains its independently accepted state'
        from assessVerifiedIntakePublication to HomelabChangeFunctionalArchitecture::ArtifactRelease;

    part def PublicationWebServer {
        doc /* The selected Nginx template serves GET and HEAD under /srv/intake/public.
            It reads the publication tree without access to private work or quarantine.
            The installer receives externally issued HTTPS trust material. */ }
    part def PublicationDisk specializes VirtualGuestDisk {
        attribute requestedSizeGiB : Integer;
        assert constraint { requestedSizeGiB >= 1 }
        doc /* One local virtual disk assigned to this guest. That attachment does not
            identify a physical drive or establish availability, restore or fault separation.
            The provider accepts whole GiB at or above one. The starter capacity is selected
            only in Tier 1 IaC; provider input eligibility does not size the workload. */ }
    part def PublicationFilesystem {
        attribute filesystemType : String;
        attribute mountPath : String;
        attribute filesystemUuid[0..1] : String;
        attribute minimumFreeBytes : Integer;
    }
    part def PublicationTimer {
        doc /* Optional systemd scheduling. The installer leaves the timer disabled by
            default; enabling it schedules this same serialized service. */ }

    part <'HL-VERIFIED-PUBLICATION-REFERENCE'> 'Verified publication reference' {
        doc /* Tier 1 reference solution from the Stage 2 step-15b guide, the tier-1
            Terraform intake example, and the software_intake runtime and Nginx templates.
            This independently configured one-guest option selects delivery_edge. The
            Stage 1 cache route, if used, remains on external_edge. The selected guest
            does not require Harbor or Kubernetes. Its contents are design/reference
            observations, not inventory or qualified availability. */
        ref part <'HL-VERIFIED-PUBLICATION-UPSTREAM'> 'Approved publishers / definitions'
            : ApprovedSoftwareSource =
                HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources;
        ref part <'HL-VERIFIED-PUBLICATION-PROXY'> 'Stage 1 Cache VIP' : ActiveOwnerListener =
            referenceExample.'External edge'.'Cache VIP' {
            doc /* Reference to the existing Stage 1 realization only where this
                acquisition route is chosen. An independently approved supply path
                remains possible. */ }
        ref part <'HL-VERIFIED-PUBLICATION-CONSUMER'> 'Tier 0 verifier' : UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            doc /* This view selects the Tier 0 reader scope of the existing update
                client role. A versioned receipt and permitted TLS endpoint do not
                replace consumer verification or independently retained supply for
                recovery. No routine dependence on live Tier 1 delivery is introduced. */ }
        part <'HL-VERIFIED-PUBLICATION-GUEST'> 'intake-1' : PlatformGuestTemplates::ManagedLinuxGuest {
            part <'HL-VERIFIED-PUBLICATION-LINUX'> 'Linux guest OS' : ManagedLinuxGuestOperatingSystem
                :>> PlatformGuestTemplates::ManagedLinuxGuest::linux {
                part <'HL-VERIFIED-PUBLICATION-JOB'> 'intake.service' : VerifiedPublicationWorker;
                part <'HL-VERIFIED-PUBLICATION-TIMER'> 'intake.timer'[0..1] : PublicationTimer;
                part <'HL-VERIFIED-PUBLICATION-NGINX'> 'Nginx · HTTPS GET/HEAD' : PublicationWebServer;
                part <'HL-VERIFIED-PUBLICATION-MOUNT'> 'XFS · /srv/intake' : PublicationFilesystem {
                    attribute :>> filesystemType = "xfs";
                    attribute :>> mountPath = "/srv/intake";
                    doc /* Ansible's selected filesystem uses the stable QEMU SCSI-1 device
                        and a UUID-based mount with nodev, nosuid and noexec. The configured
                        software_intake_min_free_bytes reserve is separate from allocated disk capacity. Existing
                        data and qualified UUID stay intact. Missing or unqualified storage
                        stops setup; the worker never falls back to the OS disk. */
                }
                dependency <'HL-VERIFIED-PUBLICATION-SCHEDULE'> 'Schedules when enabled'
                    from 'intake.timer' to 'intake.service';
            }
            part <'HL-VERIFIED-PUBLICATION-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic
                :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            ref part <'HL-VERIFIED-PUBLICATION-NETWORK'> 'Delivery edge' : GuestNetworkSegment =
                PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'Delivery edge' {
                port build : GuestNetworkLink :>> GuestNetworkSegment::guests;
                doc /* The Tier 1 common example owns the build VNet ID and subnet inputs in
                    network_zones.delivery_edge. Sharing this native network identity with
                    runner-1 neither colocates these guests nor grants either service access. */
            }
            part <'HL-VERIFIED-PUBLICATION-OS'> 'scsi0 · OS disk' : PublicationDisk
                :>> LinuxVirtualGuest::bootDisk {
                doc /* Contains guest OS, policy, issued TLS material and selected
                    scanner definitions. This is not a fallback for intake data.
                    Source binding: tier-1/terraform/deployments/intake/terraform.tfvars.example,
                    vm_instances["intake-1"].disk_size_gb -> requestedSizeGiB -> Proxmox scsi0.size. */ }
            part <'HL-VERIFIED-PUBLICATION-DATA'> 'scsi1 · /srv/intake' : PublicationDisk {
                doc /* Stores private work, quarantine, approved versions and receipts
                    in separate paths. Only the public tree is exposed for read-only
                    retrieval. Terraform owns the volume and Ansible its UUID mount.
                    Source binding: tier-1/terraform/deployments/intake/terraform.tfvars.example,
                    vm_instances["intake-1"].extra_disks[interface == "scsi1"].size_gb ->
                    requestedSizeGiB -> Proxmox scsi1.size. */ }
            part <'HL-VERIFIED-PUBLICATION-INIT'> 'CloudInit drive' : VirtualGuestDisk {
                doc /* Per-guest initialization uses a resolved datastore, which may be a
                    different class alias from the local VM-image disks. */
            }
            item bootBoundary : GuestBootBoundary {
                ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            }
            part <'HL-VERIFIED-PUBLICATION-TPM'> 'Fresh vTPM 2.0' : VirtualTpm {
                ref item :>> machine = 'Verified publication reference'::'intake-1'::bootBoundary;
                doc /* Current starter requests fresh state at creation. Use an inspected,
                    TPM-free clone source; this selection provides no Secure Boot or encrypted
                    volume claim. Existing VM boot hardware is preserved. */
            }
            part <'HL-VERIFIED-PUBLICATION-TPM-STATE'> 'vTPM state' : VirtualGuestDisk;

            connection <'HL-VERIFIED-PUBLICATION-NIC-LINK'> 'build VNet · no guest tag'
                connect 'VirtIO NIC'.attachment to 'Delivery edge'.build;
            dependency <'HL-VERIFIED-PUBLICATION-ATTACHMENT-PROVIDER'> 'Uses prepared Proxmox guest attachment'
                from 'Delivery edge' to PlatformProductArchitecture::virtualization::'Guest attachment';
            dependency <'HL-VERIFIED-PUBLICATION-BOOT'> 'Boots from'
                from 'Linux guest OS' to 'scsi0 · OS disk';
            dependency <'HL-VERIFIED-PUBLICATION-MOUNT-DISK'> 'Mounts the qualified scsi1 filesystem'
                from 'Linux guest OS'::'XFS · /srv/intake' to 'scsi1 · /srv/intake';
            dependency <'HL-VERIFIED-PUBLICATION-POLICY'> 'Policy, TLS and scanner inputs'
                from 'Linux guest OS'::'intake.service' to 'scsi0 · OS disk';
            dependency <'HL-VERIFIED-PUBLICATION-PUBLISH'> 'Gated publication'
                from 'Linux guest OS'::'intake.service' to 'scsi1 · /srv/intake';
            dependency <'HL-VERIFIED-PUBLICATION-READ'> 'Reads public files only'
                from 'Linux guest OS'::'Nginx · HTTPS GET/HEAD' to 'scsi1 · /srv/intake';
            dependency <'HL-VERIFIED-PUBLICATION-TPM-DEVICE'> 'Persists guest-specific state'
                from 'Fresh vTPM 2.0' to 'vTPM state';
            dependency <'HL-VERIFIED-PUBLICATION-OS-INIT'> 'Consumes per-guest initialization'
                from 'Linux guest OS' to 'CloudInit drive';
        }
        ref item <'HL-VERIFIED-PUBLICATION-TEMPLATE'> 'Approved Linux clone source' : ManagedLinuxTemplate =
            PlatformGuestTemplates::'Approved managed Linux template';
        ref part <'HL-VERIFIED-PUBLICATION-PROXMOX'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-VERIFIED-PUBLICATION-LOCAL'> 'Local guest-disk provider' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-VERIFIED-PUBLICATION-HOST'> 'Selected Proxmox host'[0..1] : ProxmoxHostRuntime;

        dependency <'HL-VERIFIED-PUBLICATION-CLONE-SOURCE'> 'Provisioned as a full clone'
            from 'intake-1' to 'Approved Linux clone source';
        dependency <'HL-VERIFIED-PUBLICATION-CLONE-IMAGE'> 'Full boot disk copy'
            from 'intake-1'::'scsi0 · OS disk' to 'Approved Linux clone source'::'Template scsi0';
        dependency <'HL-VERIFIED-PUBLICATION-NIC-DEFAULT'> 'Initial NIC'
            from 'intake-1'::'VirtIO NIC' to 'Approved Linux clone source'::'Initial NIC and CloudInit defaults';
        dependency <'HL-VERIFIED-PUBLICATION-INIT-DEFAULT'> 'Initial device'
            from 'intake-1'::'CloudInit drive' to 'Approved Linux clone source'::'Initial NIC and CloudInit defaults';
        dependency <'HL-VERIFIED-PUBLICATION-AGENT-CHANNEL'> 'Uses a separate enabled VM channel'
            from 'intake-1'::'Proxmox QEMU channel' to 'Proxmox virtual execution';
        dependency <'HL-VERIFIED-PUBLICATION-SCSI0-STORE'> 'Boot disk backing'
            from 'intake-1'::'scsi0 · OS disk' to 'Local guest-disk provider';
        dependency <'HL-VERIFIED-PUBLICATION-SCSI1-STORE'> 'Data disk backing'
            from 'intake-1'::'scsi1 · /srv/intake' to 'Local guest-disk provider';
        dependency <'HL-VERIFIED-PUBLICATION-TPM-STORE'> 'Inherits VM-image datastore'
            from 'intake-1'::'vTPM state' to 'Local guest-disk provider';
        dependency <'HL-VERIFIED-PUBLICATION-EXECUTION'> 'Runs on the shared execution provider'
            from 'intake-1' to 'Proxmox virtual execution';
        dependency <'HL-VERIFIED-PUBLICATION-HOST-CHOICE'> 'Site-selected eligible runtime host'
            from 'Selected Proxmox host' to 'Proxmox virtual execution';

        dependency <'HL-VERIFIED-PUBLICATION-SOURCE'> 'Checks approved source identity'
            from 'intake-1'::'Linux guest OS'::'intake.service' to 'Approved publishers / definitions';
        dependency <'HL-VERIFIED-PUBLICATION-ROUTE'> 'Uses proxy if configured'
            from 'intake-1'::'Linux guest OS'::'intake.service' to 'Stage 1 Cache VIP';
        dependency <'HL-VERIFIED-PUBLICATION-GET'> 'Retrieves selected version over HTTPS'
            from 'Tier 0 verifier' to 'intake-1'::'Linux guest OS'::'Nginx · HTTPS GET/HEAD';
    }
    action <'HL-INTAKE-CAPACITY-CHANGE'> publicationCapacity : DelegateTemplateCapacity {
        attribute :>> consumer = HomelabLogicalArchitecture::TierKind::tier1;
        doc /* A separate Tier 1 request and original state for the publication worker.
            No cache approval, finding or release can authorize this guest. */
    }
    allocation <'HL-ALLOC-INTAKE-DELEGATION'> allocate publicationCapacity
        to PlatformProductArchitecture::'Protected provisioning CLI';
    dependency <'HL-PLATFORM-RESTORE-SINGLE'> 'Standalone recovery'
        from recoverPublisher to PlatformUseCases::restoreProtectedCapacity;
    action <'HL-CAP-PUBLISHER'> recoverPublisher : CapacityProtection {
        attribute :>> scope = PlatformRequirements::CapacityScope::guest;
        ref part :>> units = 'Verified publication reference'.'intake-1';
        attribute :>> selectedCount = SequenceFunctions::size('Verified publication reference'.'intake-1');
        attribute :>> changePermitted = publicationCapacity.permitted;
        attribute :>> unitLost = true;
        doc /* No running alternate publishes new versions. Recover the selected
            worker, its workspace and its authorized publication path. Previously
            verified stock is a separate capability and gives no continuity credit. */
    }
    action <'HL-INTAKE-CREATE-1'> provisionPublisher : TemplateGuestProvisioning {
        ref action :>> request = publicationCapacity;
        in part :>> guest = 'Verified publication reference'.'intake-1';
        in attribute :>> guestKey = "intake-1";
    }
    dependency <'HL-INTAKE-PROVENANCE-1'> 'Origin of intake-1'
        from 'Verified publication reference'::'intake-1' to provisionPublisher;
    dependency <'HL-INTAKE-AUTHORITY-1'> 'Approval for intake-1'
        from provisionPublisher to publicationCapacity;
    satisfy PlatformRequirements::independentTemplateClone by 'Verified publication reference'.'intake-1';
    verification <'HL-VC-INTAKE-CLONE'> checkPublicationClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : PlatformGuestTemplates::ManagedLinuxGuest = 'Verified publication reference'.'intake-1';
    }
    allocation <'HL-VERIFIED-PUBLICATION-SERVICE-REALIZATION'> allocate publicationWorker
        to 'Verified publication reference'.'intake-1'.'Linux guest OS'.'intake.service';
    verification def <'HL-VC-VERIFIED-PUBLICATION-PROVISIONING'> assessReferenceWorkerProvisioning {
        subject guest : LinuxVirtualGuest = 'Verified publication reference'.'intake-1';
        objective { doc /* Check reference VM, disk, provider and data-volume bindings against
            checked-in Tier 1 inputs. Site provisioning and runtime acceptance are separate. */ }
        doc Method /* Source: tier-1/terraform/deployments/intake/terraform.tfvars.example and
            main.tf; terraform/modules/{environment_guests,vm}; tier-1/ansible/group_vars/
            intake.yml.example and roles/software_intake/tasks/main.yml. Use existing
            tests/test_tier_intake_compute.py and tests/test_tier_data_volume.py; compare both
            disk selectors/values and selected mount. A failed check blocks reference agreement. */
        doc SiteAcceptance /* Observe the approved clone selection and agent, actual host,
            validated disk/UUID mount and application readiness independently. This reference
            assessment does not prove commissioned storage or publisher runtime acceptance. */
    }

    verification def <'HL-VC-VERIFIED-INTAKE-PUBLICATION-GATE'> assessVerifiedIntakePublicationGate {
        subject worker : VerifiedPublicationWorker = publicationWorker;
        objective { doc /* Check identity continuity and the worker's atomic selection boundary. */ }
        doc Method /* Planned. Follow the selected Stage 2 Step 15b profile. Reuse the isolated
            native checks in tests/test_tier_intake_pipeline.py and tests/test_tier_intake_repositories.py
            for accepted content, wrong trust/digest, tampering, unsupported content, failed or
            stale scanner and refused version replacement. Record only sanitized evidence. */
        doc Acceptance /* Record starting discovery and an exact candidate manifest. Establish
            applicable native publisher/scan evidence and identity of both final rehashes. Exercise
            denial before selection against a retained prior version and with no initial version.
            Refuse a retained receipt for another source or a quarantined disposition even
            when the candidate digest and policy match. Check the prior reader independently.
            Separately inject failure after atomic discovery selection and before successful
            reporting. Re-read actual discovery and qualify the exact outcome without a duplicate
            write, rollback, or private quarantine of the selected version. Exercise unavailable
            actual discovery and require an unresolved outcome until qualified reconciliation.
            These fault cases require their own authorized isolation. Fixture success does not
            qualify deployed scanner coverage, definitions, access separation, filesystem,
            accepted consumer version or recovery. No result is recorded. */
    }
    dependency <'HL-VERIFIED-INTAKE-GATE-ASSESSMENT'> 'Assesses the selected gate behavior'
        from assessVerifiedIntakePublicationGate to assessVerifiedIntakePublication;
    dependency <'HL-VERIFIED-INTAKE-GATE-PREREQUISITES'> 'Separately checks the worker provisioning prerequisites'
        from assessVerifiedIntakePublicationGate to assessReferenceWorkerProvisioning;
}
