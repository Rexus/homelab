package TalosKaasMemberRealization {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::ProxmoxQemuAgentChannel;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    constraint def <'HL-TALOS-PRODUCT-VOTER-COUNT'> TalosVoterCountSupported {
        in controlPlaneCount : Integer;
        doc /* Observed create-time precondition in main.tf of all three tier-local Talos
            Terraform roots. Check this in addition to the generic one-host quorum condition.
            It is neither the list of safe failure-domain placements nor a Proxmox host limit. */
        controlPlaneCount == 1 or controlPlaneCount == 3 or controlPlaneCount == 5
    }
    calc def EvaluateTalosVoterCount {
        in controlPlaneCount : Integer;
        return supported : Boolean = TalosVoterCountSupported(controlPlaneCount);
    }

    part def <'HL-TALOS-ROOT-CONTRACT'> TierLocalTalosRoot {
        ref part cluster : KubernetesService;
        assert constraint <'HL-TALOS-ROOT-VOTER-COUNT'> { TalosVoterCountSupported(cluster.controlPlaneMemberCount) }
        doc /* A tier owns its cluster state, node inventory and bootstrap inputs. The root
            requires exactly matching, disjoint control-plane and worker inventories, a voting
            bootstrap node and workload placement on workers or explicitly schedulable control
            planes. Node key, VMID, MAC, IP and host selection still require commissioning. */
    }

    part def EtcdVoter;
    part def TalosNodeOperatingSystem {
        part 'QEMU guest agent'[0..1] : QemuGuestAgent {
            doc /* Guest software delivered by the approved Talos artifacts as a system extension.
                It belongs to the OS. A Proxmox setting alone neither installs it nor verifies it runs. */
        }
    }
    part def TalosControlPlaneOperatingSystem specializes TalosNodeOperatingSystem {
        part 'etcd voter' : EtcdVoter;
    }
    part def TalosVmDatastore {
        attribute inputDatastoreId : String;
        doc /* Proxmox datastore input for this VM. The example name shared does not identify a
            storage technology, Ceph pool, placement guarantee or shared failure tolerance. */
    }
    item def TalosQemuSystemExtension {
        attribute extensionId : String = "siderolabs/qemu-guest-agent";
    }
    item def AgentCapableTalosArtifact {
        attribute releaseId : String;
        attribute schematicId : String;
        item extension : TalosQemuSystemExtension;
    }
    part def <'HL-TALOS-SIGNED-AGENT-INPUTS-TYPE'> TalosSignedAgentInputs {
        item <'HL-TALOS-AGENT-IMAGE'> 'Approved Talos boot image' : AgentCapableTalosArtifact;
        item <'HL-TALOS-AGENT-INSTALLER'> 'Selected NoCloud installer' : AgentCapableTalosArtifact;
        bind 'Approved Talos boot image'.releaseId = 'Selected NoCloud installer'.releaseId;
        bind 'Approved Talos boot image'.schematicId = 'Selected NoCloud installer'.schematicId;
        doc /* The signed Tier 0, Tier 1 and Tier 2 references require the same approved Talos
            release and extension-bearing schematic for the boot ISO and its selected installer.
            Match the installer too so the installed OS retains the guest-side extension.
            Exact release, schematic ID, ISO hash and acceptance remain commissioning inputs. */
    }
    part def TalosKubePrismEndpoint {
        doc /* Optional node-local API proxy. Check the effective Talos machine configuration. */
    }
    part def TalosVirtualMachine specializes PlatformProductArchitecture::ProxmoxVm {
        part localKubePrism[0..1] : TalosKubePrismEndpoint;
        doc /* Common runtime target for the signed Control and tier-local Talos guest realizations. */
    }
    part def <'HL-TALOS-KAAS-REUSABLE-GUEST'> TalosNodeGuest specializes TalosVirtualMachine {
        part 'Talos OS' : TalosNodeOperatingSystem;
        part 'VirtIO NIC' : ProxmoxVirtualNic {
            port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
        }
        part 'scsi0 · system disk' : VirtualGuestDisk;
        part <'HL-TALOS-KAAS-AGENT-CHANNEL'> 'Proxmox QEMU agent channel' : ProxmoxQemuAgentChannel;
        ref part attachment : GuestNetworkSegment {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part datastore : TalosVmDatastore;
        ref part host : ProxmoxHostRuntime;
        connection 'One cluster attachment' connect 'VirtIO NIC'.attachment to attachment.guests;
        dependency 'Boots Talos from' from 'Talos OS' to 'scsi0 · system disk';
        dependency 'Uses VM datastore' from 'scsi0 · system disk' to datastore;
        dependency <'HL-TALOS-KAAS-AGENT-GUEST'> 'Needs the agent supplied by Talos when enabled'
            from 'Proxmox QEMU agent channel' to 'Talos OS'::'QEMU guest agent';
        doc /* Common member contract in all three machines.tf roots. Talos owns machine
            configuration and cluster identity; Proxmox owns the VM lifecycle and supplies
            its optional QEMU channel. Only the single cluster NIC and primary system disk
            are common here. Signed installer, full clone, NoCloud bootstrapping, firmware,
            TPM and encryption settings depend on the selected installation profile. */
    }
    part def <'HL-TALOS-KAAS-REUSABLE-CONTROL-PLANE'> TalosControlPlaneGuest specializes TalosNodeGuest {
        part 'Talos OS' : TalosControlPlaneOperatingSystem :>> TalosNodeGuest::'Talos OS';
    }
    part def <'HL-TALOS-KAAS-REFERENCE-RUNTIME'> TalosClusterRuntime specializes TierLocalTalosRoot {
        ref part execution : ProxmoxVirtualization;
        ref part clusterNetwork : GuestNetworkSegment;
        ref part starterDatastore : TalosVmDatastore;
        attribute controlPlaneCount : Integer = cluster.controlPlaneMemberCount;
        ref part <'HL-TALOS-VOTER-HA-RULE'> voterSeparation : ProxmoxHaBehavior::KeepSeparateRule
            subsets execution.protectedGroups;
        bind voterSeparation.resourceCount = controlPlaneCount;
        bind voterSeparation.resources = controlPlaneGuests;
        attribute workerCount : Integer = cluster.workerCount;
        part <'HL-TALOS-KAAS-CONTROL-PLANES'> controlPlaneGuests[controlPlaneCount] : TalosControlPlaneGuest {
            ref part :>> attachment = TalosClusterRuntime::clusterNetwork;
            ref part :>> datastore = TalosClusterRuntime::starterDatastore;
        }
        part <'HL-TALOS-KAAS-WORKERS'> workerGuests[workerCount] : TalosNodeGuest {
            ref part :>> attachment = TalosClusterRuntime::clusterNetwork;
            ref part :>> datastore = TalosClusterRuntime::starterDatastore;
        }
        doc /* Projects a single-datastore reference policy; the native guest definition and
            IaC allow per-VM datastore selection. The collections follow the contextual KaaS
            configuration. Optional starter profiles record the example member-to-guest bindings.
            Bind and read back actual site placement before accepting its voter vector. */
    }

    part def SharedStarterDatastore specializes TalosVmDatastore {
        attribute :>> inputDatastoreId = "shared";
    }
    part <'HL-TALOS-LAB-REFERENCE-RUNTIME'> 'Lab Talos reference runtime' : TalosClusterRuntime {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        ref part :>> execution = PlatformProductArchitecture::virtualization;
        ref part :>> clusterNetwork = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Lab environments';
        part 'Reference datastore input' : SharedStarterDatastore;
        ref part :>> starterDatastore = 'Reference datastore input';
        doc /* Tier 2 uses the prepared lab VNet. Node name and datastore backing remain site inputs. */
    }
    part <'HL-TALOS-SERVICES-REFERENCE-RUNTIME'> 'Services Talos reference runtime' : TalosClusterRuntime {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part :>> execution = PlatformProductArchitecture::virtualization;
        ref part :>> clusterNetwork = PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services';
        part 'Reference datastore input' : SharedStarterDatastore;
        ref part :>> starterDatastore = 'Reference datastore input';
        doc /* Tier 1 example prepared app VNet with no second VLAN tag. */
    }
    item def TalosStarterVoterMapping {
        attribute nodeInputKey : ScalarValues::String;
        ref part logicalMember : HomelabLogicalArchitecture::ClusterControlPlaneMember;
        ref part starterGuest : TalosControlPlaneGuest;
        ref part initialRuntime : ProxmoxHostRuntime;
        allocation <'HL-ALLOC-TALOS-STARTER-VOTER'> allocate logicalMember to starterGuest;
        bind starterGuest.host = initialRuntime;
        doc /* One example Terraform node key maps to the existing logical voter, an existing
            Talos guest in the selected runtime collection, and the same planned Proxmox runtime
            slot. The binding is restricted to the applicable starter profile. Site configuration
            owns actual node names, VMIDs, placement, networks, disks and proof of eligibility. */
    }

    part <'HL-TALOS-LAB-STARTER-PLACEMENT'> 'Lab three-voter starter placement'[0..1] {
        doc /* Reference mapping of the three named control-plane examples in
            tier-2/terraform/deployments/kubernetes/terraform.tfvars.example. Select only with this
            three-voter starter. Reuse its members and planned slots. Larger, smaller or separately
            commissioned configurations keep their own mappings and readback. */
        item <'HL-TALOS-LAB-STARTER-A'> 'wctl-1 · voter A' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "wctl-1";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberA;
            ref part :>> starterGuest subsets 'Lab Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve01;
        }
        item <'HL-TALOS-LAB-STARTER-B'> 'wctl-2 · voter B' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "wctl-2";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberB;
            ref part :>> starterGuest subsets 'Lab Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve02;
        }
        item <'HL-TALOS-LAB-STARTER-C'> 'wctl-3 · voter C' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "wctl-3";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberC;
            ref part :>> starterGuest subsets 'Lab Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve03;
        }
    }

    part <'HL-TALOS-SERVICES-STARTER-PLACEMENT'> 'Services three-voter starter placement'[0..1] {
        doc /* Reference mapping of the three named control-plane examples in
            tier-1/terraform/deployments/kubernetes/terraform.tfvars.example. Select only with this
            three-voter starter. Reuse its members and planned slots. Larger, smaller or separately
            commissioned configurations keep their own mappings and readback. */
        item <'HL-TALOS-SERVICES-STARTER-A'> 'pctl-1 · voter A' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "pctl-1";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberA;
            ref part :>> starterGuest subsets 'Services Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve01;
        }
        item <'HL-TALOS-SERVICES-STARTER-B'> 'pctl-2 · voter B' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "pctl-2";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberB;
            ref part :>> starterGuest subsets 'Services Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve02;
        }
        item <'HL-TALOS-SERVICES-STARTER-C'> 'pctl-3 · voter C' : TalosStarterVoterMapping {
            attribute :>> nodeInputKey = "pctl-3";
            ref part :>> logicalMember = HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberC;
            ref part :>> starterGuest subsets 'Services Talos reference runtime'.controlPlaneGuests;
            ref part :>> initialRuntime = PlatformProductArchitecture::virtualization.pve03;
        }
    }

    dependency <'HL-TALOS-LAB-STARTER-PLACEMENT-CHECK'> 'Read back Lab voter assignments from this root'
        from HomelabRecoveryVerificationCases::assessKaasHostLoss to 'Lab three-voter starter placement';
    dependency <'HL-TALOS-SERVICES-STARTER-PLACEMENT-CHECK'> 'Read back Services voter assignments from this root'
        from HomelabRecoveryVerificationCases::assessKaasHostLoss to 'Services three-voter starter placement';

    part <'HL-TALOS-CONTROL-ROOT-CONTRACT'> 'Control Talos root contract' : TierLocalTalosRoot {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    }
    part <'HL-TALOS-SIGNED-AGENT-INPUTS'> 'Signed agent-enabled starter contract' : TalosSignedAgentInputs;
    dependency <'HL-TALOS-LAB-AGENT-INPUTS'> 'Signed agent-enabled input contract for the Tier 2 example'
        from 'Lab Talos reference runtime' to 'Signed agent-enabled starter contract';
    dependency <'HL-TALOS-SERVICES-AGENT-INPUTS'> 'Signed agent-enabled input contract for the Tier 1 example'
        from 'Services Talos reference runtime' to 'Signed agent-enabled starter contract';
    dependency <'HL-TALOS-CONTROL-AGENT-INPUTS'> 'Signed agent-enabled input contract for the Tier 0 example'
        from ControlKaasTalosReference::'Signed Control starter example' to 'Signed agent-enabled starter contract';
    dependency <'HL-TALOS-CONTROL-COUNT-CONTRACT'> 'Uses this Terraform root count contract'
        from ControlKaasTalosReference::'Signed Control starter example' to 'Control Talos root contract';
}
