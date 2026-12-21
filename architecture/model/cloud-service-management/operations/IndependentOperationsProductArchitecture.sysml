package IndependentOperationsProductArchitecture {
    private import PlatformGuestTemplates::ManagedLinuxTemplate;
    private import PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::ProxmoxSdnVNet;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;

    doc /* Repository product reference for protected logging and critical infrastructure
        monitoring. These runtime and custody boundaries do not establish commissioned endpoints,
        physical placement or qualified failure independence. */

    port def CompletedCheckpointInput { in item payload : HomelabTrustAndEvidenceContracts::ProtectedEvidenceCheckpoint; }
    port def CompletedCheckpointOutput { out item payload : HomelabTrustAndEvidenceContracts::ProtectedEvidenceCheckpoint; }
    port def DetectorLivenessInput { in item payload : HomelabCapabilityArchitecture::DetectorHeartbeat; }
    port def DetectorLivenessOutput { out item payload : HomelabCapabilityArchitecture::DetectorHeartbeat; }
    port def EnrolledEvidenceInput { in item payload : HomelabTrustAndEvidenceContracts::EvidenceSubmission; }
    port def EnrolledEvidenceOutput { out item payload : HomelabTrustAndEvidenceContracts::EvidenceSubmission; }
    item def HealthSamples;
    port def HealthSamplesInput { in item payload : HealthSamples; }
    port def HealthSamplesOutput { out item payload : HealthSamples; }
    port def OperatorHealthNoticeInput { in item payload : HomelabCapabilityArchitecture::InfrastructureHealthNotice; }
    port def OperatorHealthNoticeOutput { out item payload : HomelabCapabilityArchitecture::InfrastructureHealthNotice; }
    port def OriginalEvidenceRecordInput { in item payload : HomelabTrustAndEvidenceContracts::ProtectedEvidenceRecord; }
    port def OriginalEvidenceRecordOutput { out item payload : HomelabTrustAndEvidenceContracts::ProtectedEvidenceRecord; }

    part def SyslogNgReceiver {
        port enrolledEvidenceIn : EnrolledEvidenceInput;
        port originalEvidenceRecordOut : OriginalEvidenceRecordOutput;
        attribute referenceTlsPort : ScalarValues::Integer = 6514;
        doc /* Dedicated network-only syslog-ng instance. Preserve RAWMSG with enrolled source
            metadata, independent of normalization. The reference checks TLS identity and
            source address; an unauthenticated transport is not equivalent. Local fsync and
            transport ACK do not implement correlated durable operation receipt. */
    }
    part def ProtectedLogDataDisk specializes VirtualGuestDisk {
        port originalEvidenceRecordIn : OriginalEvidenceRecordInput;
        port completedCheckpointOut : CompletedCheckpointOutput;
        item originals[0..*] : HomelabTrustAndEvidenceContracts::ProtectedEvidenceRecord;
        doc /* Separate local scsi1 volume, guarded XFS UUID mount `/srv/security-logging` in the
            reference. Retains raw record and provenance JSONL per source under `records/` and
            reliable receiver disk buffer under `.state`. The accepted mount, capacity, physical
            disk and actual durable tail are site evidence. */
    }
    part def ProtectedLogGuestOs specializes ManagedLinuxGuestOperatingSystem {
        part receiver : SyslogNgReceiver;
        ref item staticAddress : PlatformNetworkArchitecture::StaticGuestIpv4;
    }
    part def ProtectedLogReceiverVm specializes TemplateDerivedLinuxGuest,
        HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution {
        part linux : ProtectedLogGuestOs :>> LinuxVirtualGuest::linux;
        part recordsDisk : ProtectedLogDataDisk;
        ref part host[0..1] : ProxmoxHostRuntime;
        part agentChannel : PlatformProductArchitecture::ProxmoxQemuAgentChannel {
            attribute :>> enabled = true;
        }
        part initialization : VirtualGuestDisk;
        item bootBoundary : PlatformBootIntegrity::GuestBootBoundary {
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
        }
        part freshTpm[0..1] : PlatformBootIntegrity::VirtualTpm {
            ref item :>> machine = ProtectedLogReceiverVm::bootBoundary;
        }
        ref part preparedVNet : ProxmoxSdnVNet;
        connection <'HL-OPS-LOG-SDN'> 'Via prepared VNet' connect nic.attachment to preparedVNet.guestAttachment;
        bind linux.staticAddress.guestLink = nic.attachment;
        dependency <'HL-OPS-LOG-IP-INIT'> 'Static address and route' from linux::staticAddress to initialization;
        dependency <'HL-OPS-LOG-AGENT'> 'Enabled channel' from linux::'QEMU guest agent' to agentChannel;
        dependency <'HL-OPS-LOG-BOOT'> 'Boots from' from linux to LinuxVirtualGuest::bootDisk;
        flow from linux.receiver.originalEvidenceRecordOut.payload to recordsDisk.originalEvidenceRecordIn.payload;
        doc /* Both receivers, if provisioned, use the same OS, NIC and two separate disk roles.
            Selected host and storage identifiers come from site inputs. A vTPM is offered in
            the fresh-VM example. Secure Boot and encryption require separate decisions/evidence. */
    }
    part def SingleTargetLogsAlias {
        ref part receiver : ProtectedLogReceiverVm;
        doc /* Reference DNS CNAME `logs` targets log-1. The sender selects one destination
            and separately verifies the peer identity. DNS alone does not provide failover. */
    }
    part def RedundantLogRouting {
        ref part primary : ProtectedLogReceiverVm;
        ref part secondary : ProtectedLogReceiverVm;
        doc /* Optional integration. Independently placed receivers keep separate local state and
            keys. Bind both receiver roles when selecting an integration. Qualification must verify
            separate physical failure domains, sender queue and duplicate behavior, protected
            handoff, and committed originals after failure. */
    }
    part def SenderBasedLogRouting specializes RedundantLogRouting {
        doc /* Direct machine endpoints. Choose sender failover or dual submission with different
            queue and duplicate behavior. The current sender template has one target. */
    }
    part def SharedLogsVipRouting specializes RedundantLogRouting {
        doc /* Retains the service name via a selected VIP A record, with each receiver using its
            own key and certificate valid for the service SAN. Preserve source address and
            producer TLS identity if a TCP intermediary participates. No VIP is installed by
            the receiver recipe and endpoint failover does not replicate stored originals. */
    }
    item def EncryptedLoggingBackup {
        doc /* Independent restic snapshot derived from a verified checkpoint. The reference NAS
            and recovery identities remain separate from producers and each other. */
    }
    port def EncryptedLoggingBackupInput { in item payload : EncryptedLoggingBackup; }
    port def EncryptedLoggingBackupOutput { out item payload : EncryptedLoggingBackup; }
    part def CheckpointVerifierAndRestic {
        port verifiedCheckpointIn : CompletedCheckpointInput;
        port encryptedBackupOut : EncryptedLoggingBackupOutput;
    }
    part def CheckpointRecoveryGuestOs specializes LinuxGuestOperatingSystem {
        part restic : CheckpointVerifierAndRestic;
    }
    part def CheckpointRecoveryVm specializes LinuxVirtualGuest,
        HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution {
        part linux : CheckpointRecoveryGuestOs :>> LinuxVirtualGuest::linux;
        doc /* Stage 3 retention option: `rec-1` or an independently commissioned existing recovery
            host pulls completed verified checkpoints from the NAS read-only. Backup storage,
            authentication, capacity and restore evidence are independent inputs. */
    }

    part <'HL-OPS-HEALTH'> 'Independent monitoring runtime' {
        doc /* Sources: stage-06-secrets independent-monitoring procedure and
            infrastructure_monitoring role. Tier 0 operates the reference mon-1 detector outside
            Control Kubernetes, with an authorized existing host alternative. A separate observer is
            required to detect loss of the detector. */
        part <'HL-OPS-HEALTH-TARGETS'> 'Infrastructure targets' {
            doc /* Approved read-only Proxmox API and optional Redfish and authority endpoints. */
        }
        ref part <'HL-OPS-HEALTH-NETDATA'> 'Netdata parent' : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health' {
            doc /* Reference mon-1 processing and local health evaluation. */
            port healthSamplesOut : HealthSamplesOutput;
            port operatorHealthNoticeOut : OperatorHealthNoticeOutput;
        }
        part <'HL-OPS-HEALTH-HISTORY'> 'Netdata dbengine' {
            doc /* Local bounded history. Long-range analytics remains a separate Tier 1 path. */
            port healthSamplesIn : HealthSamplesInput;
        }
        part <'HL-OPS-HEALTH-HEART'> 'infrastructure-heartbeat timer' {
            doc /* The infrastructure-heartbeat.timer unit runs the local netdatacli ping check
                before sending positive liveness. */
            port detectorLivenessOut : DetectorLivenessOutput;
        }
        part <'HL-OPS-HEALTH-OBSERVER'> 'External heartbeat observer' {
            doc /* Separate deadline and notification path. Site observer and route require
                qualification. */
            port detectorLivenessIn : DetectorLivenessInput;
            port operatorHealthNoticeOut : OperatorHealthNoticeOutput;
        }
        part <'HL-OPS-HEALTH-OPERATOR'> 'Authorized operator' {
            doc /* Receives local target alerts and independent missing-heartbeat notifications. */
            port operatorHealthNoticeIn : OperatorHealthNoticeInput;
        }
        dependency <'HL-OPS-HEALTH-R1'> 'Read-only health checks'
            from 'Netdata parent' to 'Infrastructure targets';
        flow <'HL-OPS-HEALTH-R2'> 'Local bounded history'
            from 'Netdata parent'.healthSamplesOut.payload
            to 'Netdata dbengine'.healthSamplesIn.payload;
        dependency <'HL-OPS-HEALTH-R3'> 'Local health check'
            from 'infrastructure-heartbeat timer' to 'Netdata parent';
        flow <'HL-OPS-HEALTH-R4'> 'Healthy heartbeat'
            from 'infrastructure-heartbeat timer'.detectorLivenessOut.payload
            to 'External heartbeat observer'.detectorLivenessIn.payload;
        flow <'HL-OPS-HEALTH-R5'> 'Native target alert'
            from 'Netdata parent'.operatorHealthNoticeOut.payload
            to 'Authorized operator'.operatorHealthNoticeIn.payload;
        flow <'HL-OPS-HEALTH-R6'> 'Missing heartbeat'
            from 'External heartbeat observer'.operatorHealthNoticeOut.payload
            to 'Authorized operator'.operatorHealthNoticeIn.payload;
    }

    allocation <'HL-OPS-WATCHDOG-ROLE'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health'.'Heartbeat observer'
        to 'Independent monitoring runtime'.'External heartbeat observer';
    allocation <'HL-OPS-SOURCE-WATCH'> allocate
        OperationsVisibilityFunctionalArchitecture::checkIndependentResponse.sourceProgress
        to 'Independent monitoring runtime'.'Netdata parent';
    allocation <'HL-OPS-DETECTOR-WATCH'> allocate
        OperationsVisibilityFunctionalArchitecture::checkIndependentResponse.detectorLiveness
        to 'Independent monitoring runtime'.'External heartbeat observer';
    dependency <'HL-OPS-RESPONSE-RECIPIENT'> 'Verify receipt by the authorized responder'
        from OperationsVisibilityFunctionalArchitecture::checkIndependentResponse
        to 'Independent monitoring runtime'::'Authorized operator';
    doc Coverage /* Source freshness requires an approved health input at the detector.
        For the enrolled journal example use a receiver-side progress indicator for
        the expected stream without granting access to originals. The repository's
        disk-pressure rule and local heartbeat timer cannot supply that input.
        The independent observer, deadlines and delivery route require commissioning. */

    part def NetdataMonitoringProcess;

    part def InfrastructureHeartbeatTimer;

    part def IndependentMonitoringOs specializes LinuxGuestOperatingSystem {
        part netdata : NetdataMonitoringProcess;
        part heartbeat[0..1] : InfrastructureHeartbeatTimer;
        doc /* The Tier 0 infrastructure_monitoring role installs native Netdata and bounded
            dbengine history. The separate systemd timer checks detector liveness when enabled. */
    }

    part def IndependentMonitoringDeployment {
        doc /* The monitoring OS must run separately from the observed Kubernetes clusters
            and from protected logging receivers. Qualify runtime placement and recoverability. */
    }

    part def ManagedMonitoringVm specializes IndependentMonitoringDeployment, TemplateDerivedLinuxGuest,
        HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution {
        part linux : IndependentMonitoringOs :>> LinuxVirtualGuest::linux;
        ref part host[0..1] : ProxmoxHostRuntime;
        ref part managementNetwork : GuestNetworkSegment {
            port admin : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        connection <'HL-OPS-MONITOR-MGMT-CONNECTION'> 'Attaches to management'
            connect nic.attachment to managementNetwork.admin;
        doc /* The foundation VM recipe uses one guest disk for boot and local Netdata history.
            Actual Proxmox host, template, storage and network inputs require site approval. */
    }

    part def AcceptedExistingMonitoringHost specializes IndependentMonitoringDeployment {
        part linux : IndependentMonitoringOs;
        doc /* A qualified existing RedHat-family host retains its own provisioning and state
            owner. Inspect its actual network, storage and recovery evidence separately. */
    }

    part <'HL-OPS-MONITOR-PLACEMENT'> 'Independent monitoring placement reference' {
        doc /* Tier 0 foundation and the infrastructure_monitoring Ansible role provide the
            managed and existing-host methods. Runtime separation is a placement obligation.
            The reference does not choose a site host or show physical failure independence. */
        variation part placement[0..1] : IndependentMonitoringDeployment {
            variant part managed : ManagedMonitoringVm;
            variant part existing : AcceptedExistingMonitoringHost;
        }
        ref part <'HL-OPS-MONITOR-VM'> 'mon-1'[0..1] : ManagedMonitoringVm subsets placement {
            ref item :>> sourceTemplate = 'Independent monitoring placement reference'.'Approved RedHat-family clone source';
            part <'HL-OPS-MONITOR-OS'> 'RedHat-family guest OS' : IndependentMonitoringOs
                :>> ManagedMonitoringVm::linux {
                part <'HL-OPS-MONITOR-NETDATA'> 'Native Netdata parent' : NetdataMonitoringProcess
                    :>> IndependentMonitoringOs::netdata;
                part <'HL-OPS-MONITOR-TIMER'> 'Optional heartbeat timer'[0..1] : InfrastructureHeartbeatTimer
                    :>> IndependentMonitoringOs::heartbeat;
            }
            part <'HL-OPS-MONITOR-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OPS-MONITOR-BOOT-DISK'> 'scsi0 · OS and local history' : VirtualGuestDisk
                :>> LinuxVirtualGuest::bootDisk;
            ref part :>> ManagedMonitoringVm::managementNetwork =
                PlatformNetworkArchitecture::'Platform network plan'.'Control'.'VM administration';
        }
        ref part <'HL-OPS-MONITOR-EXISTING'> 'Accepted existing host'[0..1]
            : AcceptedExistingMonitoringHost subsets placement;
        ref part <'HL-OPS-MONITOR-MGMT'> 'VM administration' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'VM administration' {
            port admin : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-OPS-MONITOR-PROXMOX'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-OPS-MONITOR-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        item <'HL-OPS-MONITOR-TEMPLATE'> 'Approved RedHat-family clone source' : LinuxScsiTemplate;

        dependency <'HL-OPS-MONITOR-MGMT-ADMISSION'> 'Uses management'
            from 'mon-1'::'VirtIO NIC' to 'VM administration';
        dependency <'HL-OPS-MONITOR-HOSTING'> 'Runs on managed Proxmox'
            from 'mon-1' to 'Proxmox virtual execution';
        dependency <'HL-OPS-MONITOR-TEMPLATE-CHOICE'> 'Cloned from approved template'
            from 'mon-1'::'RedHat-family guest OS' to 'Approved RedHat-family clone source';
        dependency <'HL-OPS-MONITOR-LOCAL-BACKING'> 'Uses local guest-disk role'
            from 'mon-1'::'scsi0 · OS and local history' to 'Proxmox local guest disks';
        dependency <'HL-OPS-MONITOR-LOCAL-HISTORY'> 'Persists bounded dbengine history'
            from 'mon-1'::'RedHat-family guest OS'::'Native Netdata parent' to 'mon-1'::'scsi0 · OS and local history';

        allocation <'HL-OPS-MONITOR-EXECUTION-ALLOCATION'> allocate
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health'.execution to 'mon-1';
        allocation <'HL-OPS-MONITOR-NETDATA-ALLOCATION'> allocate
            'Independent monitoring runtime'.'Netdata parent' to 'mon-1'.'RedHat-family guest OS'.'Native Netdata parent';
        allocation <'HL-OPS-MONITOR-HISTORY-ALLOCATION'> allocate
            'Independent monitoring runtime'.'Netdata dbengine' to 'mon-1'.'scsi0 · OS and local history';
        allocation <'HL-OPS-MONITOR-TIMER-ALLOCATION'> allocate
            'Independent monitoring runtime'.'infrastructure-heartbeat timer' to 'mon-1'.'RedHat-family guest OS'.'Optional heartbeat timer';
    }

    part <'HL-OPS-LOG'> 'Protected logging reference path' {
        doc /* Sources: stage-03-logging reference path and syslog_ng, logging_archive and
            logging_backup roles. The single receiver records originals locally and sends completed
            hash-addressed checkpoints to a qualified NAS asynchronously. Qualified durable receipt for
            audit-required Control success is the separate to-be contract. The optional log-2 or
            shared endpoint requires separate integration and acceptance. */
        part <'HL-OPS-LOG-PRODUCERS'> 'Enrolled sources' {
            doc /* Approved sources and an enrolled producer TLS identity. */
            port enrolledEvidenceOut : EnrolledEvidenceOutput;
        }
        ref part <'HL-OPS-LOG-CAPABILITY'> 'Protected logging capability' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        ref part <'HL-OPS-LOG-INDEPENDENT-EXECUTION'> 'Independent logging VM execution'
            : HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution =
                HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging'.execution;
        part <'HL-OPS-LOG-VM'> 'log-1' : ProtectedLogReceiverVm {
            ref item :>> sourceTemplate = 'Protected logging reference path'.'Approved EL10 clone source';
            ref part :>> preparedVNet = 'Protected logging reference path'.'Prepared admin VNet';
            part <'HL-OPS-LOG-TPM'> 'Fresh vTPM 2.0'[1] : PlatformBootIntegrity::VirtualTpm
                :>> ProtectedLogReceiverVm::freshTpm;
            item <'HL-OPS-LOG-DEMAND'> 'Guest commitment'[1] : PlatformConfiguration::GuestCommitment
                :>> PlatformProductArchitecture::ProxmoxVm::commitment {
                ref item :>> profile = 'Protected logging reference path'.'Receiver size';
                attribute :>> coresPerSocket = 'Protected logging reference path'.'Receiver size'.cores;
                attribute :>> memoryMiB = 'Protected logging reference path'.'Receiver size'.memoryMiB;
                doc /* Resolve sockets from the VM module. Count the boot size and the
                    separate scsi1 size from vm_instances[log-1] once in combined demand. */
            }
            part <'HL-OPS-LOG-OS'> 'EL10 guest OS' : ProtectedLogGuestOs :>> ProtectedLogReceiverVm::linux {
                part <'HL-OPS-LOG-JOURNAL'> 'Local journal' : ProtectedLogProducerRealization::PersistentJournal;
                part <'HL-OPS-LOG-SENDER'> 'Receiver host forwarder' : ProtectedLogProducerRealization::LinuxLogForwarder {
                    attribute :>> streamCount = 1;
                    part :>> stream = 'log-1-os';
                    part <'HL-OPS-LOG-OS-STREAM'> 'log-1-os' : ProtectedLogProducerRealization::JournalStream subsets stream {
                        ref part :>> journal = 'EL10 guest OS'::'Local journal';
                        item :>> enrollment { attribute :>> streamName = "log-1-os"; }
                    }
                    doc /* The default log-1 entry selects its own journal through the same
                        network intake as other producers. The local sender and receiver
                        share one guest and provide no independent protection from its loss. */
                }
                part <'HL-OPS-LOG-SYSLOG-NG'> 'syslog-ng' : SyslogNgReceiver :>> ProtectedLogGuestOs::receiver;
            }
            part <'HL-OPS-LOG-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OPS-LOG-BOOT-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OPS-LOG-RECORDS-DISK'> 'scsi1 · originals and queue' : ProtectedLogDataDisk
                :>> ProtectedLogReceiverVm::recordsDisk;
            doc /* Follow tier-0/terraform/deployments/syslog/terraform.tfvars.example through
                modules/environment_guests and modules/vm. Check the selected agent-bearing
                EL10 source, full copy, fresh state from a TPM-free source, exact provider
                placement and independent agent response before configuring the receiver. */
        }
        ref item <'HL-OPS-LOG-SIZE'> 'Receiver size' : PlatformConfiguration::GuestSize {
            attribute :>> key = "small";
        }
        part <'HL-OPS-LOG-OPTIONAL-VM'> 'log-2 / optional'[0..1] : ProtectedLogReceiverVm {
            ref item :>> sourceTemplate = 'Protected logging reference path'.'Approved EL10 clone source';
            ref part :>> preparedVNet = 'Protected logging reference path'.'Prepared admin VNet';
            doc /* The commented Terraform/Ansible example adds VMID 502 with its own local disks
                and same management network and receiver recipe. Choose a separate physical host
                and verify independence. Neither routing nor replication is installed by this. */
        }
        item <'HL-OPS-LOG-TEMPLATE'> 'Approved EL10 clone source' : ManagedLinuxTemplate;
        ref part <'HL-OPS-LOG-VNET'> 'Prepared admin VNet' : ProxmoxSdnVNet =
            'Protected logging reference path'.'Proxmox virtual execution'.guestSdn.Control.'VM administration VNet';
        ref part <'HL-OPS-LOG-NETWORK'> 'VM administration' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'VM administration' {
            port admin : GuestNetworkLink :>> GuestNetworkSegment::guests;
            item <'HL-OPS-LOG-SUBNET'> 'IPv4 subnet and DNS' : PlatformNetworkArchitecture::GuestIpv4Subnet
                subsets subnet;
            item <'HL-OPS-LOG-IP'> 'log-1 address' : PlatformNetworkArchitecture::StaticGuestIpv4
                subsets staticAddresses {
                ref item :>> settings = 'IPv4 subnet and DNS';
                doc /* platform_host_ips in tier-0/ansible/group_vars/syslog.yml supplies
                    the guest address. management resolves admin, prefix and gateway.
                    Leave the guest tag unset and verify site DNS separately. */
            }
        }
        ref part <'HL-OPS-LOG-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            FourHostMaintenance::runtimes;
        ref part <'HL-OPS-LOG-RUNTIME'> 'Selected receiver host'[1] : ProxmoxHostRuntime
            subsets 'Proxmox virtual execution'.hosts;
        bind 'log-1'.host = 'Selected receiver host';
        allocation <'HL-OPS-LOG-PLACEMENT'> 'Initial placement' allocate 'log-1' to 'Selected receiver host';
        ref part <'HL-OPS-LOG-LOCAL-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            'Proxmox virtual execution'.'Local guest disks';
        item <'HL-OPS-LOG-DISK-CLASS'> 'Receiver disk class' : PlatformProductArchitecture::VmDiskStorageClass {
            attribute :>> className = "local";
            doc /* The starter explicitly selects local on scsi0 and scsi1. Check
                effective backing and the data mount separately. Neither spare compute
                nor another guest with the same datastore name recovers originals. */
        }
        bind 'Receiver disk class'.datastore = 'Proxmox local guest disks';
        part <'HL-OPS-LOG-DEFAULT-ALIAS'> 'logs service alias' : SingleTargetLogsAlias {
            ref part :>> receiver = 'Protected logging reference path'::'log-1';
        }
        part <'HL-OPS-LOG-OPTIONAL-ROUTING'> 'Unselected redundant routing' {
            variation part choice[0..1] : RedundantLogRouting {
                variant part senderBased : SenderBasedLogRouting;
                variant part sharedVip : SharedLogsVipRouting;
            }
            ref part <'HL-OPS-LOG-SENDER-ROUTING'> 'Sender failover or dual submission'[0..1]
                : SenderBasedLogRouting subsets choice;
            ref part <'HL-OPS-LOG-SHARED-VIP'> 'Shared logging VIP'[0..1] : SharedLogsVipRouting subsets choice;
        }
        ref part <'HL-OPS-LOG-HOST'> 'log-1 (syslog-ng)' : SyslogNgReceiver =
            'Protected logging reference path'::'log-1'.'EL10 guest OS'.'syslog-ng' {
            port enrolledEvidenceIn : EnrolledEvidenceInput :>> SyslogNgReceiver::enrolledEvidenceIn;
            port originalEvidenceRecordOut : OriginalEvidenceRecordOutput :>> SyslogNgReceiver::originalEvidenceRecordOut;
        }
        ref part <'HL-OPS-LOG-DISK'> 'Local log storage' : ProtectedLogDataDisk =
            'Protected logging reference path'::'log-1'.'scsi1 · originals and queue' {
            port originalEvidenceRecordIn : OriginalEvidenceRecordInput :>> ProtectedLogDataDisk::originalEvidenceRecordIn;
            port completedCheckpointOut : CompletedCheckpointOutput :>> ProtectedLogDataDisk::completedCheckpointOut;
        }
        part <'HL-OPS-LOG-NAS'> 'Qualified NAS archive' {
            doc /* Separate accepted destination for completed checkpoint bundles. Retention and
                recovery need qualification. */
            port completedCheckpointIn : CompletedCheckpointInput;
            port completedCheckpointOut : CompletedCheckpointOutput;
        }
        part <'HL-OPS-LOG-RECOVERY-HOST'> 'Independent recovery host / rec-1' : CheckpointRecoveryVm {
            part <'HL-OPS-LOG-RECOVERY-OS'> 'Recovery guest OS' : CheckpointRecoveryGuestOs :>> CheckpointRecoveryVm::linux {
                part <'HL-OPS-LOG-RESTIC'> 'Checkpoint verifier and restic' : CheckpointVerifierAndRestic
                    :>> CheckpointRecoveryGuestOs::restic;
            }
        }
        part <'HL-OPS-LOG-BACKUP-REPO'> 'Independent encrypted restic repository' {
            port encryptedBackupIn : EncryptedLoggingBackupInput;
        }

        allocation <'HL-OPS-LOG-CAPABILITY-REALIZATION'> allocate 'Protected logging capability'
            to 'log-1'.'EL10 guest OS'.'syslog-ng';
        allocation <'HL-OPS-LOG-EXECUTION-REALIZATION'> allocate 'Independent logging VM execution' to 'log-1';
        connection <'HL-OPS-LOG-NETWORK-ATTACHMENT'> 'Attached to management network'
            connect 'log-1'.'VirtIO NIC'.attachment to 'VM administration'.admin;
        bind 'Attached to management network' = 'log-1'.'Via prepared VNet';
        bind 'log-1'.'EL10 guest OS'.staticAddress = 'VM administration'.'log-1 address';
        dependency <'HL-OPS-LOG-DISK-COPY'> 'Full boot disk copy'
            from 'log-1'::'scsi0 · OS disk' to 'Approved EL10 clone source'::'Template scsi0';
        dependency <'HL-OPS-LOG-MANAGEMENT-ADMISSION'> 'Requires approved management attachment'
            from 'log-1'::'VirtIO NIC' to 'VM administration';
        dependency <'HL-OPS-LOG-TEMPLATE-CLONE'> 'Cloned from approved template'
            from 'log-1'::'EL10 guest OS' to 'Approved EL10 clone source';
        dependency <'HL-OPS-LOG-VM-HOSTING'> 'Uses Proxmox virtual execution' from 'log-1' to 'Proxmox virtual execution';
        dependency <'HL-OPS-LOG-BOOT-BACKING'> 'Boot disk backing'
            from 'log-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OPS-LOG-DATA-BACKING'> 'Evidence disk backing'
            from 'log-1'::'scsi1 · originals and queue' to 'Proxmox local guest disks';
        dependency <'HL-OPS-LOG-ALIAS-TARGET'> 'Default CNAME target' from 'logs service alias' to 'log-1';
        dependency <'HL-OPS-LOG-PRODUCER-TARGET'> 'One sender target' from 'Enrolled sources' to 'logs service alias';
        dependency <'HL-OPS-LOG-ALTERNATE-NETWORK'> 'Same management attachment if selected'
            from 'log-2 / optional' to 'VM administration';
        dependency <'HL-OPS-LOG-SENDER-INGRESS-OPTION'> 'Direct TLS peers if selected'
            from 'Enrolled sources' to 'Unselected redundant routing'::'Sender failover or dual submission' {
            doc /* Conditional design dependency only. Selected senders would use the receiver A
                records and separately verified peer names under their qualified sender integration.
                Neither DNS nor the supplied one-target template implements this option. */
        }
        dependency <'HL-OPS-LOG-VIP-INGRESS-OPTION'> 'logs VIP A record if selected'
            from 'Enrolled sources' to 'Unselected redundant routing'::'Shared logging VIP' {
            doc /* Conditional design dependency only. Keep the sender service and verified peer
                names on logs, and replace the single-target CNAME after the VIP and selected
                receiver identity and source-address behavior are separately qualified. */
        }
        dependency <'HL-OPS-LOG-SENDER-PRIMARY'> 'Direct primary endpoint'
            from 'Unselected redundant routing'::'Sender failover or dual submission' to 'log-1';
        dependency <'HL-OPS-LOG-SENDER-SECONDARY'> 'Future alternate or second copy'
            from 'Unselected redundant routing'::'Sender failover or dual submission' to 'log-2 / optional';
        dependency <'HL-OPS-LOG-VIP-PRIMARY'> 'Future active receiver'
            from 'Unselected redundant routing'::'Shared logging VIP' to 'log-1';
        dependency <'HL-OPS-LOG-VIP-SECONDARY'> 'Future standby receiver'
            from 'Unselected redundant routing'::'Shared logging VIP' to 'log-2 / optional';
        flow <'HL-OPS-LOG-R1'> 'Authenticated evidence / TLS'
            from 'Enrolled sources'.enrolledEvidenceOut.payload
            to 'log-1 (syslog-ng)'.enrolledEvidenceIn.payload;
        flow <'HL-OPS-LOG-R2'> 'Original records'
            from 'log-1 (syslog-ng)'.originalEvidenceRecordOut.payload
            to 'Local log storage'.originalEvidenceRecordIn.payload;
        flow <'HL-OPS-LOG-R3'> 'Completed checkpoint copy'
            from 'Local log storage'.completedCheckpointOut.payload
            to 'Qualified NAS archive'.completedCheckpointIn.payload;
        flow <'HL-OPS-LOG-CHECKPOINT-RECOVERY'> 'Read-only pull of verified checkpoints'
            from 'Qualified NAS archive'.completedCheckpointOut.payload
            to 'Independent recovery host / rec-1'.'Recovery guest OS'.'Checkpoint verifier and restic'.verifiedCheckpointIn.payload;
        flow <'HL-OPS-LOG-ENCRYPTED-BACKUP'> 'Encrypted checkpoint backup'
            from 'Independent recovery host / rec-1'.'Recovery guest OS'.'Checkpoint verifier and restic'.encryptedBackupOut.payload
            to 'Independent encrypted restic repository'.encryptedBackupIn.payload;
        doc Acceptance /* Source: stage-03-logging procedures, tier-0 Terraform syslog deployment,
            `syslog_ng`, `logging_archive`, `logging_backup` and shared `log_forwarder`. NAS protection
            is a separate commissioning choice with an exposed checkpoint tail. No receiver choice,
            transport ACK, local disk, NAS copy or backup instantiates the independent receipt. */
    }

    dependency <'HL-OPS-LOG-RECEIPT-BOUNDARY'> 'Separate Control acknowledgment obligation'
        from 'Protected logging reference path' to HomelabRecoveryRequirements::controlAuditReceipt;
}
