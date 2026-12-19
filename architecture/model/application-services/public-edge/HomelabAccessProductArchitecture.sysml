package HomelabAccessProductArchitecture {
    private import KubernetesWorkloadArchitecture::KubernetesDeployment;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::DeliveryService;
    private import HomelabLogicalArchitecture::PublicEdgeService;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import PlatformBootIntegrity::GuestBootBoundary;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformLogicalArchitecture::ServerEquipmentGroup;
    private import PlatformLogicalArchitecture::StorageEquipment;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::ApprovedLinuxBootImage;
    private import PlatformProductArchitecture::ApprovedLinuxOsImageContent;
    private import PlatformProductArchitecture::ApprovedLinuxGuestTemplate;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxCloneDeviceDefaults;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::QemuGuestAgentPackage;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def ProtectedServiceExchange;
    port def ServiceEndpoint { inout item exchange : ProtectedServiceExchange; }

    part def NamedApplicationProxy {
        port listen : ServiceEndpoint;
        port origin : ServiceEndpoint;
        attribute starterListenersEnabled : Boolean;
        doc /* The optional public-HTTPS path qualifies the requested host, terminates client TLS
            and separately verifies the selected origin's TLS chain and hostname. The generic
            Stage 7 configuration does not enable these application listeners by default. */
    }
    part def ActiveAddressOwner {
        doc /* Keepalived uses one VRRP instance per configured VIP. Prefer one eligible member
            per address at a time. The role tracks local HAProxy service state; the tracker
            does not measure backend health, end-to-end availability or exact failover time. */
    }
    part def EdgeLinuxOperatingSystem specializes ProxmoxLinuxGuestOperatingSystem {
        part HAProxy : NamedApplicationProxy;
        part Keepalived : ActiveAddressOwner;
        doc /* The qualified base image supplies the QEMU guest agent for the enabled channel.
            Tier 2 configures the edge role after VM provisioning and installs HAProxy and
            Keepalived through tier-2/ansible/roles/edge_load_balancer/tasks/main.yml. */
    }
    part def EdgeOperatingSystemDisk specializes VirtualGuestDisk;
    part def EdgeListenerVip {
        port frontend : ServiceEndpoint;
        port activeMember : ServiceEndpoint;
        doc /* Per-listener reference pattern. The starter can configure multiple VRRP addresses
            with different preferred owners without enabling an application frontend. */
    }

    part def <'HL-EDGE-GUEST-TYPE'> ReferenceEdgeMember specializes TemplateDerivedLinuxGuest {
        port listen : ServiceEndpoint;
        port origin : ServiceEndpoint;
        attribute referenceVmid : Integer;
        part <'HL-EDGE-GUEST-OS'> 'Enterprise Linux guest OS' : EdgeLinuxOperatingSystem
            :>> LinuxVirtualGuest::linux {
            part <'HL-EDGE-GUEST-HAPROXY'> HAProxy : NamedApplicationProxy
                :>> EdgeLinuxOperatingSystem::HAProxy {
                attribute :>> starterListenersEnabled = false;
            }
            part <'HL-EDGE-GUEST-KEEPALIVED'> Keepalived : ActiveAddressOwner
                :>> EdgeLinuxOperatingSystem::Keepalived;
            part <'HL-EDGE-GUEST-QEMU'> 'QEMU guest agent'[1] : QemuGuestAgent
                :>> ProxmoxLinuxGuestOperatingSystem::'QEMU guest agent' {
                doc /* With the Proxmox guest-agent channel enabled, the approved clone image
                    supplies the installed guest service. Qualify package presence and service
                    operation on a disposable clone before accepting the source. Agent enablement
                    on the VM does not install the package or establish its operation.
                    Sources: docs/deployment/foundation/proxmox/templates.md, guest-agent
                    qualification, and tier-2/terraform/modules/vm/main.tf, agent enabled flag. */
            }
        }
        part <'HL-EDGE-GUEST-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
            port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
        }
        part <'HL-EDGE-GUEST-OS-DISK'> 'scsi0 · OS disk' : EdgeOperatingSystemDisk
            :>> LinuxVirtualGuest::bootDisk {
            doc Configuration /* Tier 2 owns vm_instances[*].disk_size_gb in the Edge Terraform
                deployment inputs. The environment and VM modules route it to the Proxmox scsi0 size.
                See the Edge boot disk section of docs/engineering/implementation-binding.md. */
        }
        item bootBoundary : GuestBootBoundary {
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
        }
        part <'HL-EDGE-GUEST-TPM'> 'Fresh vTPM 2.0' : VirtualTpm {
            ref item :>> machine = ReferenceEdgeMember::bootBoundary;
            doc /* Fresh VM reference. Requires inspected/applied TPM-free clone source; the
                module preserves existing guest boot hardware. This device does not imply
                Secure Boot, encrypted storage, host TPM use or attested service identity. */
        }
        part <'HL-EDGE-GUEST-TPM-STATE'> 'vTPM state' : VirtualGuestDisk;
        part <'HL-EDGE-GUEST-INIT'> 'CloudInit drive' : VirtualGuestDisk {
            doc /* This VM's initialization media. Terraform selects its datastore and supplies
                approved per-guest identity and IPv4 inputs. The Linux template preparation
                guide uses IDE slot 2 and leaves site inputs unset until cloning. */
        }
        ref item <'HL-EDGE-GUEST-TEMPLATE'> 'Approved Linux clone source' : LinuxScsiTemplate
            :>> TemplateDerivedLinuxGuest::sourceTemplate {
            part <'HL-EDGE-TEMPLATE-SCSI0'> 'Template scsi0' : VirtualGuestDisk :>> LinuxScsiTemplate::sourceDisk {
                doc /* Disk owned by the stopped template. Terraform imports the approved
                    SHA-256-pinned image to this slot. The selected Tier 2 full clone owns
                    its own disk. Sources: Tier 0 proxmox_templates and Tier 2 vm modules. */
            }
            item <'HL-EDGE-TEMPLATE-BOOT-IMAGE'> 'Approved boot image' : ApprovedLinuxBootImage
                :>> ApprovedLinuxGuestTemplate::bootImage {
                item <'HL-EDGE-TEMPLATE-OS-CONTENT'> 'Approved Enterprise Linux OS content'
                    : ApprovedLinuxOsImageContent :>> ApprovedLinuxBootImage::osContent {
                    item <'HL-EDGE-TEMPLATE-QEMU-PACKAGE'> 'QEMU guest-agent package' : QemuGuestAgentPackage {
                        doc /* Passive contents of the selected approved EL image when the
                            active Proxmox QEMU channel is selected for this edge profile. */
                    }
                }
                doc /* Image content selected and verified for template import. Exact catalog
                    revision, digest and live storage remain site inputs. */
            }
            item <'HL-EDGE-TEMPLATE-DEVICE-DEFAULTS'> 'Initial virtual hardware' : LinuxCloneDeviceDefaults
                :>> ApprovedLinuxGuestTemplate::deviceDefaults {
                doc /* The prepared Linux template provides a first VirtIO NIC and a CloudInit
                    device with site account, secret and static IP inputs unset. The VM module
                    selects the VNet ID, NIC firewall and initialization inputs for
                    the guest. The approved reusable source must exclude populated TPM state. */
            }
        }
        ref part <'HL-EDGE-GUEST-NETWORK'> 'External edge' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'External edge' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-EDGE-GUEST-RUNTIME'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-EDGE-GUEST-DATASTORE'> 'Local VM-image storage' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-EDGE-GUEST-PLACEMENT'> 'Selected Proxmox host'[0..1] : ProxmoxHostRuntime;
        ref part <'HL-EDGE-GUEST-SERVERS'> 'Physical server pool' : ServerEquipmentGroup =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers';
        ref part <'HL-EDGE-GUEST-DRIVES'> 'Physical storage backing' : StorageEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Storage devices';
        ref part <'HL-EDGE-GUEST-VIP'> 'Configured listener VIP' : EdgeListenerVip =
            'Public edge reference'.'Configured listener VIP';

        connection <'HL-EDGE-GUEST-ATTACHMENT'> 'One guest network attachment'
            connect 'VirtIO NIC'.attachment to 'External edge'.guests;
        connection 'Frontend in this guest' connect listen to 'Enterprise Linux guest OS'.HAProxy.listen;
        connection 'Origin route in this guest' connect 'Enterprise Linux guest OS'.HAProxy.origin to origin;
        dependency <'HL-EDGE-GUEST-DISK-IMAGE'> 'Copied from template scsi0'
            from 'scsi0 · OS disk' to 'Approved Linux clone source'::'Template scsi0';
        dependency <'HL-EDGE-TEMPLATE-DISK-IMPORT'> 'Imported from SHA-pinned image'
            from 'Approved Linux clone source'::'Template scsi0'
            to 'Approved Linux clone source'::'Approved boot image';
        dependency <'HL-EDGE-GUEST-NIC-DEFAULT'> 'First VirtIO NIC derives from device defaults'
            from 'VirtIO NIC' to 'Approved Linux clone source'::'Initial virtual hardware';
        dependency <'HL-EDGE-GUEST-INIT-DEFAULT'> 'CloudInit device derives from hardware defaults'
            from 'CloudInit drive' to 'Approved Linux clone source'::'Initial virtual hardware';
        dependency <'HL-EDGE-GUEST-OS-INIT'> 'Consumes per-guest initialization'
            from 'Enterprise Linux guest OS' to 'CloudInit drive';
        dependency <'HL-EDGE-GUEST-BOOT'> 'Boots from'
            from 'Enterprise Linux guest OS' to 'scsi0 · OS disk';
        dependency <'HL-EDGE-GUEST-DISK-STORE'> 'Backed by local datastore'
            from 'scsi0 · OS disk' to 'Local VM-image storage';
        dependency <'HL-EDGE-GUEST-TPM-BACKING'> 'Persists guest-specific state'
            from 'Fresh vTPM 2.0' to 'vTPM state';
        dependency <'HL-EDGE-GUEST-TPM-STORE'> 'Inherits this datastore'
            from 'vTPM state' to 'Local VM-image storage';
        dependency <'HL-EDGE-GUEST-CLONE'> 'Cloned from approved template'
            from 'Enterprise Linux guest OS' to 'Approved Linux clone source';
        dependency <'HL-EDGE-GUEST-TPM-SOURCE'> 'Requires clone source without TPM state'
            from 'Fresh vTPM 2.0' to 'Approved Linux clone source';
        dependency <'HL-EDGE-GUEST-TRACK'> 'Tracks local HAProxy service state'
            from 'Enterprise Linux guest OS'::Keepalived to 'Enterprise Linux guest OS'::HAProxy;
        dependency <'HL-EDGE-GUEST-VIP-ELIGIBILITY'> 'Eligible to advertise'
            from 'Enterprise Linux guest OS'::Keepalived to 'Configured listener VIP';
        dependency <'HL-EDGE-GUEST-VIP-NETWORK'> 'Advertised on this network'
            from 'Configured listener VIP' to 'External edge';
        dependency <'HL-EDGE-GUEST-AGENT-IMAGE'> 'Requires agent in approved image'
            from 'Enterprise Linux guest OS'::'QEMU guest agent' to 'Approved Linux clone source';
        dependency <'HL-EDGE-GUEST-AGENT-PACKAGE'> 'Installed from approved image package'
            from 'Enterprise Linux guest OS'::'QEMU guest agent'
            to 'Approved Linux clone source'::'Approved boot image'::'Approved Enterprise Linux OS content'::'QEMU guest-agent package';
        dependency <'HL-EDGE-GUEST-AGENT-CHANNEL'> 'Guest agent channel'
            from 'Enterprise Linux guest OS'::'QEMU guest agent' to 'Proxmox virtual execution';
        dependency <'HL-EDGE-GUEST-HOST-CHOICE'> 'Choose eligible runtime host'
            from 'Selected Proxmox host' to 'Proxmox virtual execution';
        dependency <'HL-EDGE-GUEST-SERVER-POOL'> 'Needs capacity on the physical host pool'
            from 'Proxmox virtual execution' to 'Physical server pool';
        dependency <'HL-EDGE-GUEST-LOCAL-DRIVES'> 'Needs local backing devices on the selected host'
            from 'Local VM-image storage' to 'Physical storage backing';
        doc /* One of the three guest examples. Tier 2 supplies selected deployment inputs;
            shared Proxmox supplies execution, the prepared network and local disk provider.
            The starter chooses a small guest. Node, datastore ID, backing device, physical
            separation and exact clone-source identity remain site inputs. One guest NIC carries
            its permitted paths via external_edge, the edge VNet in the common example. Network
            attachment and optional VIP ownership do not authorize any application or host port. */
    }

    part <'HL-PUBLIC-EDGE-REFERENCE'> 'Public edge reference' {
        ref part <'HL-PUBLIC-EDGE-REFERENCE-CLIENT'> 'Approved clients'
            : ExternalClients = HomelabLogicalArchitecture::context.Clients {
            port https : ServiceEndpoint;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-VIP'> 'Configured listener VIP' : EdgeListenerVip {
            port frontend : ServiceEndpoint :>> EdgeListenerVip::frontend;
            port activeMember : ServiceEndpoint :>> EdgeListenerVip::activeMember;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB1'> 'lb-1 · HAProxy / Keepalived' : ReferenceEdgeMember {
            attribute :>> referenceVmid = 2401;
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB2'> 'lb-2 · HAProxy / Keepalived' : ReferenceEdgeMember {
            attribute :>> referenceVmid = 2402;
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB3'> 'lb-3 · HAProxy / Keepalived' : ReferenceEdgeMember {
            attribute :>> referenceVmid = 2403;
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        ref part <'HL-EDGE-HA-RULE'> 'Public edge separation' : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 3;
            ref part :>> resources = ('lb-1 · HAProxy / Keepalived', 'lb-2 · HAProxy / Keepalived',
                'lb-3 · HAProxy / Keepalived');
            doc /* The redundant edge design requires one physical host per member.
                Confirm Platform enforcement and each enabled listener's VIP transfer separately. */
        }
        ref part <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN'> 'Approved origin'[0..1] : ApplicationService {
            port backend : ServiceEndpoint;
            doc /* Choose the separately approved application endpoint before enabling this
                listener. The starter selects no origin, including the private Lab example. */
        }
        connection <'HL-PUBLIC-EDGE-REFERENCE-LISTEN'> 'Selected HTTPS listener'
            connect 'Approved clients'.https to 'Configured listener VIP'.frontend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP1'> 'When lb-1 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-1 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP2'> 'When lb-2 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-2 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP3'> 'When lb-3 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-3 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN1'> 'Verify origin TLS via lb-1'
            connect 'lb-1 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN2'> 'Verify origin TLS via lb-2'
            connect 'lb-2 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN3'> 'Verify origin TLS via lb-3'
            connect 'lb-3 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        doc /* One conditional listener path in the Tier 2 edge VM reference. Source:
            tier-2/terraform/deployments/edge/terraform.tfvars.example,
            tier-2/ansible/playbooks/deployment/edge-proxy.yml and the edge-proxy guide.
            Each configured VIP has one active owner at a time; the reference pool can distribute
            different VIPs across preferred owners. Guards and scoped network rules apply to both
            hops. The starter enables no application listener; neither this topology nor VIP
            ownership establishes availability, and no new path to Control is selected. */
    }
    allocation <'HL-PUBLIC-EDGE-REFERENCE-REALIZATION'> allocate 'Public edge reference'
        to HomelabLogicalArchitecture::context.homelab.'Public edge';
    dependency <'HL-PUBLIC-EDGE-REFERENCE-POLICY'>
        from 'Public edge reference' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-PUBLIC-EDGE-REFERENCE-TRUST'>
        from 'Public edge reference' to HomelabRuntimeTrust::runtimeTrust;
    dependency <'HL-EDGE-LISTENER-ADMISSION'> 'Named route needs scoped network admission'
        from 'Public edge reference'::'Configured listener VIP' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-EDGE-ORIGIN-ACCESS'> 'Service independently authorizes the operation'
        from 'Public edge reference'::'Approved origin' to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-EDGE-ORIGIN-TLS'> 'Scoped origin channel checks its separate TLS peer'
        from ReferenceEdgeMember::'Enterprise Linux guest OS'::HAProxy
        to HomelabRuntimeTrust::runtimeTrust::verifyServicePeer;
    dependency <'HL-EDGE-ADMISSION-ASSESSMENT'> 'Assess route and bypass at the selected listener'
        from HomelabNetworkPolicy::assessNetworkAdmission to 'Public edge reference'::'Configured listener VIP';
    dependency <'HL-EDGE-ORIGIN-PEER-ASSESSMENT'> 'Assess wrong or untrusted origin identity at the proxy'
        from HomelabRuntimeTrust::assessRuntimePeerIdentity to ReferenceEdgeMember::'Enterprise Linux guest OS'::HAProxy;
    dependency <'HL-EDGE-ACCESS-ASSESSMENT'> 'Assess refused operation and direct backend bypass'
        from HomelabServiceAccess::assessPublishedServiceAccess to 'Public edge reference'::'Approved origin';
    dependency <'HL-EDGE-GUEST-HOST-BACKING'> 'Uses the shared Proxmox execution provider'
        from ReferenceEdgeMember to ReferenceEdgeMember::'Proxmox virtual execution';

    part <'HL-LAB-APPLICATION-REFERENCE'> 'Private lab application reference' {
        ref part <'HL-LAB-APP-CLIENT'> 'Approved service consumer'
            : ExternalClients = HomelabLogicalArchitecture::context.Clients {
            port https : ServiceEndpoint;
        }
        ref part <'HL-LAB-APP-SOURCE'> 'Allowed release origin'
            : DeliveryService = HomelabLogicalArchitecture::context.homelab.'Software Delivery';
        part <'HL-LAB-APP-INGRESS'> 'Private Ingress / ClusterIP' {
            ref part ingress : Parts::Part = LabWorkloadProductArchitecture::lab.'lab-demo'.'lab-app Ingress';
            ref part route : KubernetesWorkloadArchitecture::KubernetesServiceObject =
                LabWorkloadProductArchitecture::lab.'lab-demo'.'lab-app Service';
            port https : ServiceEndpoint;
            port backend : ServiceEndpoint;
        }
        ref part <'HL-LAB-APP-DEPLOYMENT'> 'lab-app Deployment' : KubernetesDeployment =
            LabWorkloadProductArchitecture::lab.'lab-demo'.'lab-app Deployment' {
            port service : ServiceEndpoint;
        }
        part <'HL-LAB-APP-CONTROLS'> 'Namespace controls' {
            doc /* Quota/budget, default deny network policy, Pod Security and scoped reader RBAC.
                Required enforcement is independent of route or approved source configuration. */
        }
        connection <'HL-LAB-APP-CLIENT-ROUTE'> 'Selected private HTTPS'
            connect 'Approved service consumer'.https to 'Private Ingress / ClusterIP'.https;
        connection <'HL-LAB-APP-BACKEND'> 'Selected service backend'
            connect 'Private Ingress / ClusterIP'.backend to 'lab-app Deployment'.service;
        dependency <'HL-LAB-APP-ORIGIN'> 'Uses approved digest'
            from 'lab-app Deployment' to 'Allowed release origin';
        dependency <'HL-LAB-APP-BOUNDARY'> 'Constrained by'
            from 'lab-app Deployment' to 'Namespace controls';
        doc /* Stage 10 bounded private Kubernetes sample in namespace lab-demo.
            Requires an accepted ingress, application image, trusted TLS Secret and schedulable
            nodes. See tier-2/ansible/group_vars/lab_environment.yml.example and the
            lab_environment role template. Two example replicas do not imply availability.
            Private networking confers no infrastructure authority; public publication is separate. */
    }
    allocation <'HL-LAB-APP-REFERENCE-APP'> allocate 'Private lab application reference'.'lab-app Deployment'
        to HomelabLogicalArchitecture::context.homelab.Applications;
    allocation <'HL-LAB-APP-REFERENCE-EXECUTION'> allocate 'Private lab application reference'.'lab-app Deployment'
        to HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    dependency <'HL-LAB-APP-NATIVE-CONTRACT'>
        from 'Private lab application reference' to HomelabLabEnvironmentSpecification::useIsolatedLab;

    part def PublicCertificateController {
        port acmeAccount : ServiceEndpoint;
        port deploy : ServiceEndpoint;
    }

    part <'HL-PUBLIC-CERT-REFERENCE'> 'Optional public certificate distribution' {
        part <'HL-PUBLIC-CERT-AUTHORITY'> 'Public ACME authority' {
            doc /* Stage 10 example: Let's Encrypt. */
            port acme : ServiceEndpoint;
            port validation : ServiceEndpoint;
        }
        part <'HL-PUBLIC-CERT-CONTROLLER'> 'Tier 2 Ansible controller' : PublicCertificateController {
            port acmeAccount : ServiceEndpoint :>> PublicCertificateController::acmeAccount;
            port deploy : ServiceEndpoint :>> PublicCertificateController::deploy;
            doc /* Holds private order/account state and the optional renewal timer. */
        }
        ref part <'HL-PUBLIC-CERT-EDGE'> 'Selected edge pool'
            : PublicEdgeService = HomelabLogicalArchitecture::context.homelab.'Public edge' {
            port httpOne : ServiceEndpoint;
            port deploy : ServiceEndpoint;
        }
        connection <'HL-PUBLIC-CERT-ORDER'> 'ACME order and issue'
            connect 'Tier 2 Ansible controller'.acmeAccount to 'Public ACME authority'.acme;
        connection <'HL-PUBLIC-CERT-CHALLENGE'> 'HTTP-01 through selected VIP'
            connect 'Public ACME authority'.validation to 'Selected edge pool'.httpOne;
        connection <'HL-PUBLIC-CERT-DEPLOY-CHANNEL'> 'Challenge files / verified PEM'
            connect 'Tier 2 Ansible controller'.deploy to 'Selected edge pool'.deploy;
        doc /* Optional Stage 10 action using existing edge members and existing certificate service.
            The typed channels select the structural participants. The Stage 10 issuance sequence
            defines order, verified PEM deployment and denied outcomes. The edge holds no root signing
            key, and browser trust does not replace separately verified private PKI on the origin hop.
            Sources: tier-2/ansible/playbooks/maintenance/public-certificates.yml and the Stage 10
            public HTTPS guide. No public issuance, DNS, access or runtime availability is inferred. */
    }
    enum def PublicAcmeOrderPath {
        enum authorizationRequired;
        enum existingMaterial;
        enum unavailable;
    }
    action def RemovePublicAcmeChallenges {
        out attribute cleaned : ScalarValues::Boolean;
        doc /* Remove only files belonging to this invocation on the selected edge members.
            Run on both completion and failure. Preserve unrelated challenges and live PEMs. */
    }
    action <'HL-PUBLIC-CERT-ISSUANCE-WORKFLOW'> distributePublicCertificate {
        action orderCertificate {
            out attribute path : PublicAcmeOrderPath;
            doc /* Request/reuse through the selected public authority. Existing local material
                still needs its separate checks before any deployment. */
        }
        action inspectExistingMaterial;
        action serveChallenges {
            out attribute availableOnAllPossibleVipOwners : ScalarValues::Boolean;
        }
        action validateHttpChallenge {
            out attribute authorizationAccepted : ScalarValues::Boolean;
            doc /* Observe the public authority's HTTP-01 validation through the selected VIP.
                Successful local file placement alone does not establish authorization. */
        }
        action finalizeOrder {
            out attribute completed : ScalarValues::Boolean;
        }
        action cleanForLeafCheck : RemovePublicAcmeChallenges;
        action cleanAfterFailedOrder : RemovePublicAcmeChallenges;
        action checkLeaf {
            out attribute deployable : ScalarValues::Boolean;
            doc /* Require production chain, subject alternative names, key match, and validity.
                A staging order may validate authorization without deploying a production leaf. */
        }
        action installVerifiedPem;
        action withholdInstallation {
            doc /* Pre-install refusal leaves the deployed certificate in place. A partial failure
                during actual installation has its own recovery evidence. */
        }
        first start;
        then orderCertificate;
        then decide;
        if orderCertificate.path == PublicAcmeOrderPath::authorizationRequired then serveChallenges;
        else inspectExistingMaterial;
        first inspectExistingMaterial;
        then decide;
        if orderCertificate.path == PublicAcmeOrderPath::existingMaterial then eligibleForLeafCheck;
        else orderFailed;
        first serveChallenges;
        then decide;
        if serveChallenges.availableOnAllPossibleVipOwners then validateHttpChallenge;
        else orderFailed;
        first validateHttpChallenge;
        then decide;
        if validateHttpChallenge.authorizationAccepted then finalizeOrder;
        else orderFailed;
        first finalizeOrder;
        then decide;
        if finalizeOrder.completed then eligibleForLeafCheck;
        else orderFailed;
        merge eligibleForLeafCheck;
        then cleanForLeafCheck;
        first cleanForLeafCheck;
        then decide;
        if cleanForLeafCheck.cleaned then checkLeaf;
        else withheld;
        first checkLeaf;
        then decide;
        if checkLeaf.deployable then installVerifiedPem;
        else withheld;
        merge orderFailed;
        then cleanAfterFailedOrder;
        first cleanAfterFailedOrder then withheld;
        merge withheld;
        then withholdInstallation;
        doc /* Stage 10 publishes challenge files on every possible VIP owner before validation.
            A failed challenge or ACME completion reaches attempt-local cleanup without installing
            PEM. Existing material and successful issuance both pass cleanup and production leaf
            checks before installation. Source: tier-2/ansible/roles/public_certificates/tasks/
            main.yml, order.yml and install.yml, and Stage 10 certificate order and deployment. */
    }
    allocation <'HL-PUBLIC-CERT-ORDER-AUTHORITY'> allocate distributePublicCertificate.orderCertificate
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    allocation <'HL-PUBLIC-CERT-SERVE-CHALLENGE'> allocate distributePublicCertificate.serveChallenges
        to 'Optional public certificate distribution'.'Selected edge pool';
    allocation <'HL-PUBLIC-CERT-VALIDATE-CHALLENGE'> allocate distributePublicCertificate.validateHttpChallenge
        to 'Optional public certificate distribution'.'Public ACME authority';
    allocation <'HL-PUBLIC-CERT-FINALIZE-ORDER'> allocate distributePublicCertificate.finalizeOrder
        to 'Optional public certificate distribution'.'Public ACME authority';
    allocation <'HL-PUBLIC-CERT-CLEAN-ON-COMPLETION'> allocate distributePublicCertificate.cleanForLeafCheck
        to 'Optional public certificate distribution'.'Selected edge pool';
    allocation <'HL-PUBLIC-CERT-CLEAN-ON-FAILURE'> allocate distributePublicCertificate.cleanAfterFailedOrder
        to 'Optional public certificate distribution'.'Selected edge pool';
    allocation <'HL-PUBLIC-CERT-CHECK-LEAF'> allocate distributePublicCertificate.checkLeaf
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    allocation <'HL-PUBLIC-CERT-INSTALL-PEM'> allocate distributePublicCertificate.installVerifiedPem
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    dependency <'HL-PUBLIC-CERT-WORKFLOW-BINDING'>
        from distributePublicCertificate to 'Optional public certificate distribution';
    dependency <'HL-PUBLIC-CERT-EDGE-REFERENCE'>
        from 'Optional public certificate distribution' to 'Public edge reference';
}
