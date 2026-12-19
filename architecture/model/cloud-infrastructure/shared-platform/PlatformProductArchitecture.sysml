package PlatformProductArchitecture {
    private import PlatformFunctionalArchitecture::CapacityProtection;
    doc /* Selected guest delivery uses prepared Proxmox SDN VNets on the fabric bridge.
        Repository implementation in
        tier-2/terraform/modules/vm/main.tf: the proxmox_virtual_environment_vm resource,
        selected datastore disks and VNet ID in the NIC bridge field. The other tier roots
        preserve their own resources/state. This captures existing selection rather than
        asserting a running site, a physical inventory or high availability. */

    part <'HL-PLATFORM-DELEGATED-CLI'> 'Protected provisioning CLI' {
        ref part authority : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        doc /* tier-0/scripts/delegated-capacity.py accepts bounded data for approved
            consumer slots. Resolve the authenticated grant, protected inputs,
            baseline registry, original tier state and credential scope outside the request.
            Run only reviewed infrastructure code through shared/scripts/deploy.sh.
            No guest configuration, template write or host administration is delegated.
            Site identity, exclusive custody, quotas, placement and actual provider
            privileges need independent qualification. No general Talos writer is selected. */
    }
    dependency <'HL-DELEGATED-CLI-BASELINE'> 'For new clones' from 'Protected provisioning CLI'
        to PlatformGuestTemplates::'Active revision';
    dependency <'HL-DELEGATED-CLI-BOUNDARY'> from 'Protected provisioning CLI'
        to PlatformLogicalArchitecture::'Delegated provisioning'::'Infrastructure control';
    dependency <'HL-DELEGATED-CLI-EXECUTION'> from 'Protected provisioning CLI'
        to PlatformFunctionalArchitecture::DelegateTemplateCapacity;

    part def <'HL-PROXMOX-DATASTORE-TYPE'> ProxmoxDatastore {
        attribute datastoreId : ScalarValues::String;
        doc /* A Proxmox storage ID identifies a storage registration. It is independent
            of a Terraform class, Ceph pool, filesystem name and individual VM volume. */
    }
    part def ProxmoxGuestDatastore specializes ProxmoxDatastore;
    part def CephFsImportStore specializes ProxmoxDatastore {
        ref part <'HL-CEPHFS-HOSTS'> storageHosts : CephHostServices[1..*] ordered;
        doc /* Import content on CephFS uses the same Ceph hosts as the block service.
            Confirm the filesystem, metadata servers, data and metadata pools and access
            on the publishing node independently of the VM disk pool. */
    }
    item def VmDiskStorageClass {
        attribute className : ScalarValues::String;
        ref part datastore : ProxmoxGuestDatastore;
    }
    item <'HL-VM-DISK-DEFAULT'> defaultVmDisks : VmDiskStorageClass {
        attribute :>> className = "shared";
        doc /* Linux guests without an explicit class select the shared class in the
            Terraform VM path. An extra disk inherits the boot datastore unless it selects
            its own class or datastore ID. Explicit local selections stay on their host.
            Talos uses the datastore ID directly. Template publication and LXC have
            independent inputs. This default never authorizes moving an existing disk. */
    }
    bind defaultVmDisks.datastore = FourHostMaintenance::sharedVmDisks;

    part def LocalGuestDiskService specializes ProxmoxGuestDatastore {
        doc /* Local guest disks require access to the selected host's storage.
            The Terraform module also permits explicitly selected datastore classes; this
            observation does not forbid other qualified storage or select them for every guest. */
    }
    part def ProxmoxGuestAttachment {
        doc /* A guest NIC needs a prepared attachment to its selected network. The configured
            firewall flag and attachment do not establish the external enforcement policy. */
    }
    part def <'HL-TAGGED-GUEST-ATTACHMENT-TYPE'> TaggedBridgeGuestAttachment specializes ProxmoxGuestAttachment {
        ref part <'HL-TAGGED-GUEST-BRIDGE'> bridge : ProxmoxHostNetworkRealization::VlanAwareBridge;
        doc /* Explicit IaC override only. The NIC selects a VLAN-aware bridge. The implementation
            provides the bridge, tag and any IPv4 settings. */
    }
    part def <'HL-PROXMOX-SDN-VNET-TYPE'> ProxmoxSdnVNet {
        ref part <'HL-SDN-VNET-SEGMENT'> network : PlatformNetworkArchitecture::GuestNetworkSegment;
        attribute referenceId[0..1] : ScalarValues::String = network.vnetName;
        ref port guestAttachment : PlatformNetworkArchitecture::GuestNetworkLink;
        binding <'HL-SDN-VNET-NETWORK'> 'Presents the shared network'
            bind guestAttachment = network.guests;
        doc /* The VNet exposes the same multipoint port used in the network views. The VNet
            applies its own tagging. Foundation Step 1c prepares it, and guest Terraform
            consumes the existing VNet by its ID. */
    }
    part def <'HL-PROXMOX-SDN-ZONE-TYPE'> ProxmoxSdnZone {
        attribute protectionAlignment[0..1] : HomelabNetworkPolicy::NetworkProtectionZone;
        part <'HL-PROXMOX-SDN-VNETS'> vnets[0..*] : ProxmoxSdnVNet;
        assert constraint <'HL-SDN-REFERENCE-ZONE-ALIGNMENT'> {
            if SequenceFunctions::size(protectionAlignment) == 1 ?
                vnets->ControlFunctions::forAll {
                    in vnet : ProxmoxSdnVNet;
                    vnet.network.protectionZone == protectionAlignment
                }
            else true
        }
        doc /* Proxmox groups VNets for deployment and permissions. When a protection
            alignment is selected, member VNets present networks in that logical zone.
            A consolidated guest group leaves alignment unset and still uses explicit
            network policy and gateway enforcement. */
    }
    part def ProxmoxSdnGroups {
        part <'HL-PROXMOX-SDN-ZONES'> sdnZones[0..*] : ProxmoxSdnZone;
    }
    part def <'HL-PROXMOX-REFERENCE-SDN-GROUPS'> ProxmoxProtectionAlignedSdnGroups specializes ProxmoxSdnGroups {
        part <'HL-PROXMOX-REFERENCE-SDN-DMZ'> 'Edge / DMZ' : ProxmoxSdnZone subsets sdnZones {
            ref part <'HL-SDN-EDGE-SCOPE'> scope : PlatformNetworkArchitecture::NetworkZone =
                PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ';
            attribute :>> protectionAlignment = scope.classification;
            part <'HL-SDN-EDGE-VNET'> 'External edge VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'External edge';
            }
            part <'HL-SDN-DELIVERY-VNET'> 'Delivery edge VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'Delivery edge';
            }
        }
        part <'HL-PROXMOX-REFERENCE-SDN-SERVICES'> Services : ProxmoxSdnZone subsets sdnZones {
            ref part <'HL-SDN-SERVICES-SCOPE'> scope : PlatformNetworkArchitecture::NetworkZone =
                PlatformNetworkArchitecture::'Platform network plan'.'Services';
            attribute :>> protectionAlignment = scope.classification;
            part <'HL-SDN-ACCESS-VNET'> 'Application access VNet'[0..1] : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application access';
            }
            part <'HL-SDN-APPLICATION-VNET'> 'Application VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services';
            }
            part <'HL-SDN-OBSERVABILITY-VNET'> 'Observability backends VNet'[0..1] : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Observability backends';
            }
            part <'HL-SDN-LAB-VNET'> 'Lab environments VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Lab environments';
            }
        }
        part <'HL-PROXMOX-REFERENCE-SDN-CONTROL'> Control : ProxmoxSdnZone subsets sdnZones {
            ref part <'HL-SDN-CONTROL-SCOPE'> scope : PlatformNetworkArchitecture::NetworkZone =
                PlatformNetworkArchitecture::'Platform network plan'.'Control';
            attribute :>> protectionAlignment = scope.classification;
            part <'HL-SDN-DIRECTORY-VNET'> 'Directory authority VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Directory authority';
            }
            part <'HL-SDN-CONTROL-VNET'> 'Control VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Control cluster';
            }
            part <'HL-SDN-ADMIN-VNET'> 'VM administration VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'VM administration';
            }
            part <'HL-SDN-CRYPTOGRAPHY-VNET'> 'Cryptographic services VNet' : ProxmoxSdnVNet subsets vnets {
                ref part :>> network = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services';
            }
        }
        doc /* The three selected groups serve guest NICs. Prepare each required VNet before
            provisioning its consumers. Host management, quorum and Ceph stay outside guest SDN. */
    }
    part def <'HL-SDN-GUEST-PROVIDER'> SdnGuestAccess specializes ProxmoxGuestAttachment {
        ref part groups : ProxmoxSdnGroups;
        doc /* One shared provider presents the prepared VNets to eligible hosts. Each NIC
            selects one VNet from these groups. Guest Terraform does not configure hosts. */
    }
    part def <'HL-SDN-GUEST-ATTACHMENT-TYPE'> PreparedSdnGuestAttachment specializes ProxmoxGuestAttachment {
        ref part <'HL-SDN-ATTACHMENT-VNET'> vnet : ProxmoxSdnVNet;
        doc /* The NIC selects the prepared VNet ID as its bridge. Tagging is owned by the VNet,
            so the NIC has no additional guest VLAN tag. IPv4 inputs may resolve via SDN lookup. */
    }
    variation part <'HL-GUEST-ATTACHMENT-VARIANTS'> guestAttachmentProfile[0..1] : ProxmoxGuestAttachment {
        variant part <'HL-GUEST-ATTACHMENT-TAGGED'> 'Tagged bridge' : TaggedBridgeGuestAttachment;
        variant part <'HL-GUEST-ATTACHMENT-SDN'> 'Prepared SDN VNet' : PreparedSdnGuestAttachment;
    }
    item def ApprovedLinuxOsImageContent {
        doc /* The operating system contents carried by an approved boot image. The approved
            source contents are separate from the operating system running in a guest. */
    }
    item def ApprovedLinuxBootImage {
        item osContent : ApprovedLinuxOsImageContent;
        doc /* Approved source filesystem and its qualified image contents. Each cloned
            guest owns its resulting disk, installed service state and machine identity. */
    }
    item def LinuxCloneDeviceDefaults {
        doc /* Initial virtual-device profile for a reusable Linux clone source. Exact
            defaults depend on the accepted template. Deployment inputs select the resulting
            guest's network, capacity, storage and initialization independently. */
    }
    item def ApprovedLinuxGuestTemplate {
        item bootImage : ApprovedLinuxBootImage;
        item deviceDefaults : LinuxCloneDeviceDefaults;
        doc /* Tier 0 qualifies the first source manually. Later deployments select an approved
            revision through the shared catalog. A clone has its own running operating system,
            disks and guest identity. The source host does not determine clone placement. */
    }
    part def ProxmoxVirtualNic {
        port attachment : PlatformNetworkArchitecture::GuestNetworkLink;
        doc /* Guest-side VirtIO device. The selected bridge and VLAN or prepared VNet are
            properties of its deployment attachment. This does not grant network access. */
    }
    part def VirtualGuestDisk;
    item def QemuGuestAgentPackage {
        doc /* Software package carried by a selected approved image for Proxmox/QEMU
            integration. The running guest agent and provider channel have separate lifecycles
            and qualification. */
    }
    part def ProxmoxQemuAgentChannel {
        attribute enabled : ScalarValues::Boolean;
        doc /* The VM's host-side channel is configured through qemu_agent. Enabling this
            channel does not install a Linux package or a Talos extension. */
    }
    part def QemuGuestAgent {
        doc /* Guest-side integration for selected Proxmox/QEMU profiles. The host-side channel
            and the agent inside the approved guest image are separately qualified. */
    }
    part def LinuxGuestOperatingSystem {
        doc /* Reusable Linux OS shape. Guest management implementation is selected by the
            hosting product and approved guest profile. */
    }
    part def ProxmoxLinuxGuestOperatingSystem specializes LinuxGuestOperatingSystem {
        part 'QEMU guest agent'[0..1] : QemuGuestAgent;
        doc /* Proxmox supports a guest OS with or without this integration. Select and check
            the in-image package when the profile enables the Proxmox QEMU channel. */
    }
    part def <'HL-PROXMOX-VM'> ProxmoxVm {
        item commitment[0..1] : PlatformConfiguration::GuestCommitment;
        doc /* One QEMU VM eligible for platform-managed placement. Its operating
            system, devices and service belong to the selected guest design. */
    }
    part def LinuxVirtualGuest specializes ProxmoxVm {
        part nic : ProxmoxVirtualNic;
        part bootDisk : VirtualGuestDisk;
        part linux : LinuxGuestOperatingSystem;
        doc /* Reusable Linux VM structure with this solution's Proxmox NIC. The owning tier
            supplies the approved clone
            source and separately selects resource placement and datastore. */
    }

    item def <'HL-LINUX-SCSI-TEMPLATE'> LinuxScsiTemplate specializes ApprovedLinuxGuestTemplate {
        part sourceDisk : VirtualGuestDisk;
        doc /* The stopped template owns scsi0 populated from its approved boot image.
            Bootstrap and managed deployments can use different qualified revisions. */
    }
    part def <'HL-TEMPLATE-DERIVED-LINUX-GUEST'> TemplateDerivedLinuxGuest
        specializes LinuxVirtualGuest, PlatformLogicalArchitecture::TemplateDerivedGuest {
        attribute :>> fullClone = true;
        ref item sourceTemplate : LinuxScsiTemplate;
        doc /* Provisioning records the source. The inherited guest boot disk is an independent
            copy of sourceTemplate.sourceDisk. Rebuilding requires an approved source again. */
    }
    dependency <'HL-LINUX-TEMPLATE-BASIS'> 'Shared template profile'
        from LinuxScsiTemplate to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-LINUX-GUEST-INDEPENDENCE'> 'Independent boot disk'
        from TemplateDerivedLinuxGuest to PlatformRequirements::independentTemplateClone;

    part def ProxmoxVirtualization {
        doc /* Supplies the selected execution provider. Terraform's qemu_agent selects the
            VM-side communication channel. A configured channel does not install the package
            or establish that the agent is operating. */
        ref part configuration : PlatformConfiguration::PlatformConfiguration;
        attribute hostCount : ScalarValues::Integer = configuration.hostCount;
        part hosts[hostCount] : ProxmoxHostRuntime;
        part <'HL-PROXMOX-PROTECTED-GROUPS'> protectedGroups[0..*] : ProxmoxHaBehavior::KeepSeparateRule {
            doc /* Tier 0 owns one rule for each redundant or HA function. Consumers
                reference the applicable rule and supply the whole VM population.
                Unprotected guests need no rule. Never merge independent functions. */
        }
        part <'HL-PRODUCT-GUEST-DISK'> 'Local guest disks' : LocalGuestDiskService;
        part <'HL-PRODUCT-GUEST-NETWORK'> 'Guest attachment' : SdnGuestAccess {
            ref part :>> groups = ProxmoxVirtualization::guestSdn;
        }
        part guestSdn : ProxmoxProtectionAlignedSdnGroups;
    }
    variation part guestSdnProfile[0..1] : ProxmoxSdnGroups {
        variant part aligned : ProxmoxProtectionAlignedSdnGroups;
        variant part consolidated : ProxmoxSdnGroups {
            part guests : ProxmoxSdnZone subsets sdnZones;
            part :>> sdnZones = guests;
        }
    }
    part <'HL-PRODUCT-PROXMOX'> virtualization : ThreeHostBaseline::ProxmoxTopology;
    action <'HL-CAP-HOSTS'> recoverHostCapacity : CapacityProtection {
        attribute :>> scope = PlatformRequirements::CapacityScope::haHosts;
        ref part :>> units = virtualization.hosts;
        attribute :>> selectedCount = virtualization.hostCount;
        attribute :>> unitLost = true;
        doc /* Evaluate each physical server loss and each affected service separately.
            Withhold the prior HA claim pending safe rejoin, membership, state and
            placement checks. The operator supplies host change authority independently
            of any guest request. A free slot does not establish access to local disks. */
    }
    dependency <'HL-CAP-HOSTS-SCOPE'> 'Apply the HA rule' from recoverHostCapacity
        to HomelabRecoveryRequirements::hostHighAvailability;
    dependency <'HL-CAP-HOSTS-RETURN'> from recoverHostCapacity::requalify
        to PlatformAvailabilityScenarios::'Platform availability mechanisms'::'Post-rejoin placement qualification';
    dependency <'HL-PROXMOX-GROUP-CONTRACT'> from ProxmoxVirtualization::protectedGroups
        to PlatformRequirements::protectVmGroup;
    ref part <'HL-SDN-ALIGNED-REFERENCE'> 'Aligned guest SDN' : ProxmoxProtectionAlignedSdnGroups
        = virtualization.guestSdn {
        doc /* Reuse the selected zones and VNets without creating a second inventory. */
    }
    part def <'HL-PROXMOX-RUNTIME-TYPE'> ProxmoxHostRuntime {
        part <'HL-PROXMOX-CEPH'> ceph[0..1] : CephHostServices;
        doc Storage /* Selecting the host's Ceph role binds that owned part to one storage
            membership. A compute-only runtime can omit the role. */
        doc /* Proxmox execution on one tangible host, not another equipment instance.
            Logical control-plane member allocations designate distinct VMs on this runtime.
            Capacity, placement enforcement, quorum and fencing remain unverified. */
    }
    allocation <'HL-PLACE-PROXMOX-A'> 'Runtime on server A' allocate virtualization.pve01
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostA;
    allocation <'HL-PLACE-PROXMOX-B'> 'Runtime on server B' allocate virtualization.pve02
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostB;
    allocation <'HL-PLACE-PROXMOX-C'> 'Runtime on server C' allocate virtualization.pve03
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostC;
    allocation <'HL-PLACE-LAB-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberA to virtualization.pve01;
    allocation <'HL-PLACE-LAB-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberB to virtualization.pve02;
    allocation <'HL-PLACE-LAB-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberC to virtualization.pve03;
    allocation <'HL-PLACE-SERVICES-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberA to virtualization.pve01;
    allocation <'HL-PLACE-SERVICES-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberB to virtualization.pve02;
    allocation <'HL-PLACE-SERVICES-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberC to virtualization.pve03;
    allocation <'HL-PLACE-CONTROL-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberA to virtualization.pve01;
    allocation <'HL-PLACE-CONTROL-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberB to virtualization.pve02;
    allocation <'HL-PLACE-CONTROL-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberC to virtualization.pve03;

    part def <'HL-CEPH-MONITOR-TYPE'> CephMonitor {
        doc /* One vote in the storage monitor map, independent of host cluster voting. */
    }
    part def <'HL-CEPH-MANAGER-TYPE'> CephManager {
        doc /* One host-owned daemon. Monitors select one active manager. The others
            are standbys on distinct hosts. Managers have no monitor votes. Surviving
            placement alone cannot prove uninterrupted management during takeover. */
    }
    part def <'HL-PRODUCT-HARDWARE-REVIEW'> ProxmoxCapacityReview {
        ref part selection : PlatformConfiguration::DeploymentTopology;
        ref item readings[0..*] : PlatformConfiguration::HostReading;
        doc Discovery /* Read online cores, kernel memory, physical disks and adapters
            on each selected server. Resolve the integrated Ceph pool through its Proxmox
            datastore. Compare the voter and manager hosts, OSD placement and replication
            settings to the approved pool. Keep disk extent qualification independent. */
        ref part workloads[1..*] : ProxmoxVm;
        ref part storage[0..*] : CephReplicatedBlockService;
        doc /* Resolve each selected VM once by VMID across all roots. Project its effective
            size and disks from the complete planned state. Compare to the approved physical
            server map and each required surviving placement. Reconcile deployed inventory,
            votes and storage eligibility before renewing any protection claim. */
    }
    dependency <'HL-SIZE-HOSTS'> 'Compute' from ProxmoxCapacityReview to PlatformLogicalArchitecture::ServerEquipment;
    dependency <'HL-SIZE-GUESTS'> 'VM demand' from ProxmoxCapacityReview to ProxmoxVm;
    dependency <'HL-SIZE-STORES'> 'RBD' from ProxmoxCapacityReview to CephReplicatedBlockService;
    dependency <'HL-SIZE-SLA'> from ProxmoxCapacityReview to PlatformConfiguration::HardwarePolicy;
    dependency <'HL-SIZE-ACTION'> 'Assesses' from ProxmoxCapacityReview to PlatformFunctionalArchitecture::assessCombinedCapacity;

    part def <'HL-CEPH-PHYSICAL-STORAGE-DEVICE-TYPE'> CephPhysicalStorageDevice
        specializes PlatformLogicalArchitecture::HostDisk {
        doc /* A tangible backing role. Actual media identifiers and common infrastructure
            come from accepted site records. A CRUSH device class does not identify this hardware. */
    }
    part def <'HL-CEPH-BLOCK-EXTENT-TYPE'> CephBlockExtent {
        attribute extentBytes : ScalarValues::Integer;
        assert constraint { extentBytes > 0 }
        ref part <'HL-CEPH-EXTENT-PHYSICAL-BACKING'> physicalBacking[1..*] : CephPhysicalStorageDevice;
        doc /* A host-local block device, partition or managed volume used as an OSD extent.
            Extents can share physical backing. An extent reference alone cannot establish
            independence from another extent or a client volume. */
    }
    calc def <'HL-CALC-CEPH-HOST-MEDIA-SCOPE'> hostMediaInScope {
        in part physicalDevices[0..*] : CephPhysicalStorageDevice;
        in part configuredExtents[0..*] : CephBlockExtent;
        return valid : ScalarValues::Boolean = configuredExtents->ControlFunctions::forAll {
            in extent : CephBlockExtent;
            SequenceFunctions::includes(physicalDevices, extent.physicalBacking)
        };
    }
    part def <'HL-CEPH-HOST-DATA-TIER-TYPE'> CephHostDataTier {
        ref part <'HL-CEPH-HOST-TIER-MEDIA'> physicalDevices[0..*] : CephPhysicalStorageDevice;
        part <'HL-CEPH-HOST-TIER-EXTENTS'> configuredExtents[0..*] : CephBlockExtent;
        assert constraint <'HL-CEPH-HOST-TIER-MEDIA-SCOPE'> {
            hostMediaInScope(physicalDevices, configuredExtents)
        }
        doc /* The owning host supplies extent allocations from its own physical backing set.
            Actual device/extent bindings and capacity are inputs. Do not infer the device count
            from the number of OSDs or use media names as a host-failure-domain proof. */
    }
    part def <'HL-CEPH-OSD-TYPE'> CephObjectStorageService {
        attribute osdUuid : ScalarValues::String;
        ref part hostDataTier : CephHostDataTier;
        ref part <'HL-CEPH-OSD-DATA-EXTENT'> dataExtent[1] : CephBlockExtent
            subsets hostDataTier.configuredExtents;
        ref part <'HL-CEPH-OSD-DB-EXTENT'> separateDbExtent[0..1] : CephBlockExtent
            subsets hostDataTier.configuredExtents;
        ref part <'HL-CEPH-OSD-WAL-EXTENT'> separateWalExtent[0..1] : CephBlockExtent
            subsets hostDataTier.configuredExtents;
        attribute <'HL-CEPH-OSD-CRUSH-CLASS'> crushDeviceClass[0..1] : ScalarValues::String;
        doc /* Required block data and separately selected BlueStore DB/WAL extent roles.
            Leaving an optional extent unselected permits co-location under the accepted
            BlueStore configuration. CRUSH class is Ceph placement metadata, including site
            classes, and is separate from the extent-to-medium binding. No client PVC is
            assigned to a fixed OSD. Source: Ceph Squid BlueStore and CRUSH references. */
    }
    part def <'HL-CEPH-HOST-SERVICES-TYPE'> CephHostServices {
        attribute monitorCount : ScalarValues::Integer;
        attribute managerCount : ScalarValues::Integer;
        attribute managerEnabled : ScalarValues::Boolean = managerCount == 1;
        part <'HL-CEPH-HOST-MON'> monitors[monitorCount] : CephMonitor;
        part <'HL-CEPH-HOST-MGR'> managers[managerCount] : CephManager;
        assert constraint { monitorCount >= 0 and (managerCount == 0 or managerCount == 1) }
        ref part publicNetwork : PlatformNetworkArchitecture::StorageSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage clients';
        ref part clusterNetwork : PlatformNetworkArchitecture::StorageSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage replication';
        port publicLink : PlatformNetworkArchitecture::StorageLink;
        port clusterLink : PlatformNetworkArchitecture::StorageLink;
        connection <'HL-CEPH-HOST-PUBLIC'> connect publicLink to publicNetwork.hosts;
        connection <'HL-CEPH-HOST-CLUSTER'> connect clusterLink to clusterNetwork.hosts;
        doc Fabric /* The selected Proxmox host fabric carries Ceph public client and monitor
            traffic separately from OSD replication, heartbeat and recovery. No guest VNet. */
        attribute osdCount : ScalarValues::Integer;
        part <'HL-CEPH-HOST-DATA-TIER'> dataTier : CephHostDataTier;
        part <'HL-CEPH-HOST-OSD-COLLECTION'> objectStorageDaemons[osdCount] : CephObjectStorageService;
        bind objectStorageDaemons.hostDataTier = dataTier;
        assert constraint { osdCount >= 1 }
        doc /* Storage-host role with a configurable OSD population. Monitor and manager counts
            are separate from daemon/disk counts. A configuration may select heterogeneous
            per-host OSD counts; actual device/capacity assignments remain site inputs. */
    }
    part def <'HL-CEPH-CLUSTER-TYPE'> CephReplicatedBlockService {
        attribute poolName : ScalarValues::String;
        attribute clusterFsid : ScalarValues::String;
        attribute crushRuleName : ScalarValues::String;
        doc Qualification /* Compare the selected RBD pool, cluster and host-separating
            placement rule with the current maps. Resolve both intended and acting
            members of every placement group through OSD UUIDs to host-owned extents.
            Use remaining space after reserves for the separate free-space assessment. */
        ref part configuration : PlatformConfiguration::CephConfiguration;
        attribute storageHostCount : ScalarValues::Integer = configuration.storageHostCount;
        attribute monitorCount : ScalarValues::Integer = configuration.monitorCount;
        ref part storageHosts : CephHostServices[storageHostCount] ordered;
        ref part monitors[monitorCount] : CephMonitor;
        attribute managerCount : ScalarValues::Integer = configuration.managerCount;
        ref part managers[managerCount] : CephManager = storageHosts.managers;
        doc Membership /* A pool references the host-owned services. The same ordered
            storage membership selects per-host OSD counts, physical slots and daemon
            roles. A change of active manager leaves the daemon ownership unchanged. */
        assert constraint {
            (1..storageHostCount)->ControlFunctions::forAll {
                in i : ScalarValues::Integer;
                storageHosts#(i).osdCount == configuration.osdCountsByHost#(i) and
                storageHosts#(i).monitorCount == configuration.monitorsByHost#(configuration.storageHostIndices#(i)) and
                storageHosts#(i).managerCount == configuration.managersByHost#(configuration.storageHostIndices#(i))
            }
        }
        attribute replicas : ScalarValues::Integer = configuration.poolReplicaCount;
        attribute minimumReplicasForIO : ScalarValues::Integer = configuration.minimumReplicasForIO;
        attribute monitorQuorum : ScalarValues::Integer = configuration.monitorQuorum;
        doc DesignStatus /* Proposed realization reviewed with the owner on 2026-12-05;
            not an installed or fully qualified Ceph selection. Use replicated RBD with
            host-level CRUSH separation. storageHosts follows configuration.storageHostIndices;
            its per-host OSD populations match the aligned configuration vector. A healthy
            object's replica count and admitted
            placement patterns are selected independently of total host/OSD count.
            After one host loss, the configured I/O floor must remain available after safe
            peering. A three-storage-host baseline cannot restore three distinct host copies
            until repair/replacement. Never lower the
            durability floor to keep writes available. Underlying flushes must reach durable
            media; client cache acknowledgment alone does not establish a durable service write.
            This block contract selects neither CephFS nor an object gateway nor a backup. */
        doc Sources /* https://docs.ceph.com/en/squid/rados/operations/pools/ ;
            https://docs.ceph.com/en/squid/rados/operations/monitoring-osd-pg/ ;
            https://docs.ceph.com/en/squid/rbd/rbd-config-ref/#cache-settings .
            Existing shared/ansible/roles/cluster_platform consumes a commissioned Ceph pool
            through RBD CSI; it does not establish these pool or physical placement settings. */
    }
    ref part <'HL-PRODUCT-CEPH-DEPLOYMENT'> deployedStorage : CephReplicatedBlockService =
        FourHostMaintenance::storage;
    doc ProductSelection /* The four-host deployment owns the selected storage membership.
        The smaller HA analysis below remains bound to its own host and workload placements. */
    part <'HL-PRODUCT-CEPH'> replicatedBlock : ThreeHostBaseline::CephTopology;
    allocation <'HL-PLACE-CEPH-A'> allocate replicatedBlock.hostA to virtualization.pve01;
    allocation <'HL-PLACE-CEPH-B'> allocate replicatedBlock.hostB to virtualization.pve02;
    allocation <'HL-PLACE-CEPH-C'> allocate replicatedBlock.hostC to virtualization.pve03;
    dependency <'HL-CEPH-STORAGE-EQUIPMENT'> 'Requires qualified physical storage'
        from replicatedBlock
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';

    allocation <'HL-ALLOC-HOSTING-PRODUCT'> 'VM execution' allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting
        to FourHostMaintenance::runtimes;
    allocation <'HL-ALLOC-STORAGE-PRODUCT'> 'Local disks' allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage'.local
        to FourHostMaintenance::runtimes.'Local guest disks';
    allocation <'HL-ALLOC-REPLICATED-STORAGE'> 'Shared VM disks' allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage'.replicated
        to FourHostMaintenance::sharedVmDisks;
    allocation <'HL-ALLOC-NETWORK-PRODUCT'> 'NIC attachment' allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest network'
        to FourHostMaintenance::runtimes.'Guest attachment';

    dependency <'HL-HOSTING-EQUIPMENT'> 'Requires physical server capacity'
        from virtualization
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Physical servers';
    dependency <'HL-STORAGE-EQUIPMENT'> 'Reference local storage backing'
        from virtualization::'Local guest disks'
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';
    dependency <'HL-NETWORK-EQUIPMENT'> 'Reference host network backing'
        from virtualization::'Guest attachment'
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Network equipment';

    doc /* Backing dependencies identify required resource kinds, not actual host/drive/switch
        inventory. Host allocations above add accepted to-be placement while preserving these
        resource-kind dependencies. Proxmox does not absorb independent offline custody.
        Sources: legacy architecture/models/platform/SharedPlatform.sysml and current
        docs/reference/capabilities/04-hosting/01-runtime.md. Owner decisions on 2026-12-05
        select exactly three shared Proxmox hosts. Reserve CPU/RAM, disk I/O and network for
        Control and Ceph on the surviving two hosts, including backfill; Lab must not starve them.
        Local control-plane boot disks remain allowed: the failed member may stay down until
        repair. VM restart elsewhere requires its complete disk/device/network set and safe
        fencing, not merely one accessible data disk. No deployment or outage test is claimed. */
}
