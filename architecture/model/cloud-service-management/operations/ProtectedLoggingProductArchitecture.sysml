package ProtectedLoggingProductArchitecture {
    private import IndependentOperationsProductArchitecture::'Protected logging reference path';
    private import IndependentOperationsProductArchitecture::ProtectedLogReceiverVm;
    private import IndependentOperationsProductArchitecture::SingleTargetLogsAlias;
    private import IndependentOperationsProductArchitecture::SyslogNgReceiver;
    private import IndependentOperationsProductArchitecture::ProtectedLogDataDisk;
    private import IndependentOperationsProductArchitecture::CheckpointVerifierAndRestic;
    private import ProtectedLogProducerRealization::'Authenticated producer and reader paths';
    private import ProtectedLogProducerRealization::AuthorizedOriginalEvidenceReader;
    private import ProtectedLogProducerRealization::JournalStream;
    private import ProtectedLogProducerRealization::FileStream;
    private import ProtectedLogProducerRealization::LinuxLogForwarder;
    private import HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import HomelabIssuerProductArchitecture::IssuerGuestOperatingSystem;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import Parts::Part;

    part <'HL-PL-SOLUTION'> 'Protected logging solution' {
        ref part <'HL-PL-ISSUER'> 'ca-1 · OpenXPKI' : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        ref part <'HL-PL-EARLY'> 'ca-1 · local evidence' : IssuerGuestOperatingSystem =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS';
        ref part <'HL-PL-JOURNAL'> 'ca-1-os'[0..1] : JournalStream =
            'Authenticated producer and reader paths'.'ca-1-os';
        ref part <'HL-PL-AUDIT-STREAM'> 'ca-1-audit'[0..1] : FileStream =
            'Authenticated producer and reader paths'.'ca-1-audit';
        ref part <'HL-PL-SOURCE'> 'Enrolled producers' : Part =
            'Protected logging reference path'.'Enrolled sources';
        ref part <'HL-PL-ALIAS'> 'logs · one target' : SingleTargetLogsAlias =
            'Protected logging reference path'.'logs service alias';
        ref part <'HL-PL-RECEIVER'> 'syslog-ng' : SyslogNgReceiver =
            'Protected logging reference path'.'log-1 (syslog-ng)';
        ref part <'HL-PL-GUEST'> 'log-1' : ProtectedLogReceiverVm =
            'Protected logging reference path'.'log-1';
        ref part <'HL-PL-DISK'> 'scsi1 · originals and queue' : ProtectedLogDataDisk =
            'Protected logging reference path'.'Local log storage';
        ref part <'HL-PL-NETWORK'> 'VM administration' : GuestNetworkSegment =
            'Protected logging reference path'.'VM administration';
        ref part <'HL-PL-HOSTING'> 'Proxmox execution' : ProxmoxVirtualization =
            'Protected logging reference path'.'Proxmox virtual execution';
        ref part <'HL-PL-READER'> 'Authorized reader' : AuthorizedOriginalEvidenceReader =
            'Authenticated producer and reader paths'.'Authorized security reader';
        ref part <'HL-PL-ARCHIVE'> 'NAS checkpoints'[0..1] : Part
            subsets 'Protected logging reference path'.'Qualified NAS archive';
        ref part <'HL-PL-RECOVERY'> 'Independent restic'[0..1] : CheckpointVerifierAndRestic
            subsets 'Protected logging reference path'.'Independent recovery host / rec-1'
                .'Recovery guest OS'.'Checkpoint verifier and restic';
        assert constraint <'HL-PL-RECOVERY-SOURCE'> {
            SequenceFunctions::size('Independent restic') <= SequenceFunctions::size('NAS checkpoints')
        }

        dependency <'HL-PL-CERTS'> 'Producer identity' from 'Enrolled producers' to 'ca-1 · OpenXPKI';
        dependency <'HL-PL-SERVER-CERT'> 'Receiver identity' from 'syslog-ng' to 'ca-1 · OpenXPKI';
        dependency <'HL-PL-AUDIT'> 'Local audit' from 'ca-1 · OpenXPKI' to 'ca-1 · local evidence';
        dependency <'HL-PL-ORIGIN'> 'OS journal' from 'ca-1-os' to 'ca-1 · local evidence';
        dependency <'HL-PL-FORWARD'> 'If enrolled' from 'ca-1-os' to 'syslog-ng';
        dependency <'HL-PL-APP-INPUT'> 'Audit file' from 'ca-1-audit' to 'ca-1 · OpenXPKI';
        dependency <'HL-PL-APP-FORWARD'> 'Audit intake' from 'ca-1-audit' to 'syslog-ng';
        dependency <'HL-PL-TARGET'> 'Send to logs' from 'Enrolled producers' to 'logs · one target';
        dependency <'HL-PL-RESOLVE'> 'CNAME' from 'logs · one target' to 'log-1';
        dependency <'HL-PL-TLS'> 'Enrolled TLS' from 'Enrolled producers' to 'syslog-ng';
        dependency <'HL-PL-ON-VM'> 'Runs on' from 'syslog-ng' to 'log-1';
        dependency <'HL-PL-SDN'> 'admin VNet' from 'log-1' to 'VM administration';
        dependency <'HL-PL-EXECUTION'> 'Runtime' from 'log-1' to 'Proxmox execution';
        dependency <'HL-PL-RETAIN'> 'Original records' from 'syslog-ng' to 'scsi1 · originals and queue';
        dependency <'HL-PL-READ'> 'Scoped read' from 'Authorized reader' to 'scsi1 · originals and queue';
        dependency <'HL-PL-COPY'> 'Completed input' from 'NAS checkpoints' to 'scsi1 · originals and queue';
        dependency <'HL-PL-PULL'> 'Read-only pull' from 'Independent restic' to 'NAS checkpoints';
        doc /* Stage 3 infrastructure-issuer path. Certificate dependencies apply to enrollment
            and renewal. The local journal and application audit files survive independently
            of forwarding. Follow Issuer evidence path for the distinct audit file stream.
            Dependencies name suppliers. The original flows carry TLS submissions, retained
            records, the asynchronous push to NAS and read-only pull for independent recovery.
            The single-target alias supplies no failover. Each retention option requires its
            own commissioning. Neither intake nor checkpoint backup issues a Control receipt. */
    }
    part <'HL-PL-PATH'> 'Issuer evidence path' {
        ref part <'HL-PL-SENDER'> 'Log forwarder'[0..1] : LinuxLogForwarder =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'Log forwarder';
        ref part <'HL-PL-INTAKE-SERVICE'> 'TLS receiver' : SyslogNgReceiver =
            'Protected logging solution'.'syslog-ng';
        connection <'HL-PL-SUBMISSION'> 'Enrolled streams'
            connect 'Log forwarder'.stream.submitted to 'TLS receiver'.enrolledEvidenceIn;
        flow <'HL-PL-STREAM-RECORDS'> 'Enrolled records'
            from 'Log forwarder'.stream.submitted.payload to 'TLS receiver'.enrolledEvidenceIn.payload;
        dependency <'HL-PL-OS-TLS'> 'Journal TLS intake'
            from 'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'Log forwarder'::'ca-1-os'
            to 'Protected logging reference path'::'log-1'::'EL10 guest OS'::'syslog-ng';
        dependency <'HL-PL-AUDIT-TLS'> 'Audit TLS intake'
            from 'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'Log forwarder'::'ca-1-audit'
            to 'Protected logging reference path'::'log-1'::'EL10 guest OS'::'syslog-ng';
        dependency <'HL-PL-ACCEPT'> 'Original storage'
            from 'Protected logging reference path'::'log-1'::'EL10 guest OS'::'syslog-ng'
            to 'Protected logging reference path'::'log-1'::'scsi1 · originals and queue';
        dependency <'HL-PL-CA-ROUTE'> 'Source attachment' from 'Log forwarder'
            to 'Infrastructure issuer reference'::'Cryptographic services';
        dependency <'HL-PL-PEER'> 'Verify receiver name' from 'Log forwarder'
            to 'Protected logging solution'::'logs · one target';
        dependency <'HL-PL-APPROVAL'> 'Approve each stream' from 'Log forwarder'
            to HomelabCertificateEnrollment::'Logging certificate deployment through the infrastructure issuer';
        doc /* The connection and flow apply to every selected sender. The dependencies
            identify which intake and storage providers each named member needs. The
            receiver guest owns the flow from intake to disk. Resolve logs
            to log-1 and qualify the allowed path from the crypto network to the admin VNet.
            The receiver matches each certificate identity and observed origin separately
            before retaining an original. Its own journal has a separate enrollment. */
    }
    private import ScalarValues::Integer;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxSdnVNet;
    private import PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem;
    private import HomelabTrustAndEvidenceContracts::DurableEvidenceSubmissionInput;
    private import HomelabTrustAndEvidenceContracts::EvidenceReceiptOutput;
    private import HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceRecord;

    part def ReceiptGateway {
        port submitted : DurableEvidenceSubmissionInput;
        port accepted : EvidenceReceiptOutput;
        ref part voters[1..*] : ReceiptVoter;
        part 'Producer and scope policy';
        part 'Pinned cluster membership';
        dependency from 'Pinned cluster membership' to voters;
        doc /* Independently provisioned Tier 0 trust and mTLS. Only a terminal event
            from an admitted client can use the dedicated /v1/receipts endpoint.
            Match cluster and member identities and require quorum readback. A response
            is authoritative only on this authenticated exchange. No recursive receipt. */
    }
    part def ReceiptVoter {
        item originals[0..*] : ReceiptEligibleEvidenceRecord;
        part 'Operation and event indexes';
        ref part storage : VirtualGuestDisk;
        doc /* Each etcd member replicates the same logical records. Commit exact terminal
            bytes, indexes and acceptance ID in one compare-and-put transaction. Read
            all three keys in one current transaction. Never overwrite a conflict.
            Require independent effective flushes and exclusive authority to write. */
    }
    part def ReceiptOperatingSystem specializes ManagedLinuxGuestOperatingSystem {
        part gateway : ReceiptGateway;
        part voter : ReceiptVoter;
    }
    part def ReceiptNode specializes TemplateDerivedLinuxGuest,
        HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution {
        ref item :>> sourceTemplate = 'Protected logging reference path'.'Approved EL10 clone source';
        part linux : ReceiptOperatingSystem :>> LinuxVirtualGuest::linux;
        part stateDisk : VirtualGuestDisk;
        bind linux.voter.storage = stateDisk;
        ref part host : ProxmoxHostRuntime;
        ref part preparedVNet : ProxmoxSdnVNet = 'Protected logging reference path'.'Prepared admin VNet';
        connection connect nic.attachment to preparedVNet.guestAttachment;
        dependency from linux to LinuxVirtualGuest::bootDisk;
        dependency from stateDisk to 'Protected logging reference path'::'Proxmox local guest disks';
        dependency from bootDisk to 'Protected logging reference path'::'Proxmox local guest disks';
        doc /* One full clone per voting host. Use a distinct local data disk and private
            peer paths. Verify routing, SANs, retained trust, mount identity, disk flushes,
            permissions and available space before a member can contribute. No dependency
            on the monitored Control cluster, directory, secrets service or log-1. */
    }
    part def ReceiptCluster {
        attribute hostCount : Integer;
        attribute voterCount : Integer;
        attribute quorum : Integer;
        attribute votersByHost : Integer[hostCount] ordered nonunique;
        part members : ReceiptNode[voterCount] ordered;
        assert constraint <'HL-RC-QUORUM'> {
            SequenceFunctions::size(members) == voterCount and
            ProtectedLoggingRequirements::ReceiptPlacement(hostCount, voterCount, quorum, votersByHost)
        }
        doc /* The authority offers several entry points to one dedicated voting group.
            One OS owns one front end and one voter. The store is independent of the
            application and of Control KaaS etcd. Bind the eligible group for every gateway. */
    }
    part <'HL-RC-AUTHORITY'> 'Independent receipt authority' : ReceiptCluster {
        attribute :>> hostCount = FourHostMaintenance::configuration.hostCount;
        attribute :>> voterCount = 3;
        attribute :>> quorum = 2;
        attribute :>> votersByHost = (1, 1, 1, 0);
        part :>> members = ('receipt-1', 'receipt-2', 'receipt-3');
        part <'HL-RC-NODE-1'> 'receipt-1' : ReceiptNode subsets members {
            ref part :>> host = FourHostMaintenance::runtimes.pve01;
            part <'HL-RC-OS'> 'EL10 guest OS' : ReceiptOperatingSystem :>> ReceiptNode::linux {
                part <'HL-RC-GATEWAY'> 'Receipt API' : ReceiptGateway :>> ReceiptOperatingSystem::gateway;
                part <'HL-RC-VOTER'> 'etcd voter' : ReceiptVoter :>> ReceiptOperatingSystem::voter;
            }
            part <'HL-RC-DISK'> 'scsi1 · durable log' : VirtualGuestDisk :>> ReceiptNode::stateDisk;
        }
        part <'HL-RC-NODE-2'> 'receipt-2' : ReceiptNode subsets members {
            ref part :>> host = FourHostMaintenance::runtimes.pve02;
        }
        part <'HL-RC-NODE-3'> 'receipt-3' : ReceiptNode subsets members {
            ref part :>> host = FourHostMaintenance::runtimes.pve03;
        }
        bind 'receipt-1'.'EL10 guest OS'.'Receipt API'.voters = members.linux.voter;
        bind 'receipt-2'.linux.gateway.voters = members.linux.voter;
        bind 'receipt-3'.linux.gateway.voters = members.linux.voter;
        allocation allocate 'receipt-1' to 'receipt-1'.host;
        allocation allocate 'receipt-2' to 'receipt-2'.host;
        allocation allocate 'receipt-3' to 'receipt-3'.host;
        dependency <'HL-RC-READ'> 'Commit and read' from 'receipt-1'::'EL10 guest OS'::'Receipt API'
            to 'receipt-1'::'EL10 guest OS'::'etcd voter';
        dependency <'HL-RC-FLUSH'> 'Persist' from 'receipt-1'::'EL10 guest OS'::'etcd voter'
            to 'receipt-1'::'scsi1 · durable log';
        dependency <'HL-RC-PEER-2'> 'Same group' from 'receipt-1'::'EL10 guest OS'::'Receipt API' to 'receipt-2';
        dependency <'HL-RC-PEER-3'> 'Same voters' from 'receipt-1'::'EL10 guest OS'::'Receipt API' to 'receipt-3';
        doc /* Proposed placement only. Confirm all three voters before initial admission.
            After any one loss, both survivors must retain the current history and support
            new qualified commits. No maintenance overlap or second loss guarantee.
            tier-0/ansible/roles/audit_receipt/files/authority implements the API.
            VMs, software versions, network permissions, trust custody, local media,
            capacity, membership, restoration and live qualification are site inputs. */
    }
    allocation <'HL-RC-ARCHIVE'> allocate ProtectedLoggingLogicalArchitecture::archive
        to 'Independent receipt authority';
    dependency <'HL-RC-EXCHANGE'> from 'Independent receipt authority'
        to HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
    dependency <'HL-RC-REVIEW'> from ProtectedLoggingFunctionalArchitecture::reviewReceipt
        to 'Independent receipt authority';

    dependency <'HL-PL-COMMISSION'> from HomelabDeploymentLifecycle::CommissionReferenceInstallation::'3. Protected logging'
        to 'Protected logging solution';
    dependency <'HL-PL-ENROLLMENT'> from 'Protected logging solution'
        to HomelabCertificateEnrollment::'Logging certificate deployment through the infrastructure issuer';
    dependency <'HL-PL-LOCAL-TRACE'> from ProtectedLoggingFunctionalArchitecture::reviewHandoff
        to 'Protected logging solution'::'ca-1 · local evidence';
    dependency <'HL-PL-RECORD-TRACE'> from ProtectedLoggingFunctionalArchitecture::reviewHandoff
        to 'Protected logging solution'::'scsi1 · originals and queue';
    action <'HL-PL-CREATE'> provisionReceiver : PlatformFunctionalArchitecture::TemplateGuestProvisioning {
        ref action :>> request = HomelabChangeFunctionalArchitecture::changeCapacity;
        in part :>> guest = 'Protected logging reference path'.'log-1';
        in attribute :>> guestKey = "log-1";
        doc /* The protected Tier 0 writer uses the syslog root. Reconcile this guest's
            approved profile and observed release separately from certificate enrollment. */
    }
    dependency <'HL-PL-PROVENANCE'> from 'Protected logging solution'::'log-1' to provisionReceiver;
    satisfy PlatformRequirements::independentTemplateClone by 'Protected logging reference path'.'log-1';
}
