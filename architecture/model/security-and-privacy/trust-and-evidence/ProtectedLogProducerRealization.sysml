package ProtectedLogProducerRealization {
    private import ControlKaasTalosReference::StarterSignedTalosVm;
    private import ControlKaasTalosReference::TalosSystemVolume;
    private import HomelabCertificateEnrollment::IssuedCertificate;
    private import IndependentOperationsProductArchitecture::EnrolledEvidenceInput;
    private import IndependentOperationsProductArchitecture::EnrolledEvidenceOutput;
    private import IndependentOperationsProductArchitecture::ProtectedLogDataDisk;
    private import IndependentOperationsProductArchitecture::SyslogNgReceiver;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;

    doc /* Stage 3 producer scope and Stage 4 protected cluster collection realize raw
        evidence transport to the existing Tier 0 receiver. Both use EvidenceSubmission.
        Continued receipt-qualified Control writes require the separately modeled terminal
        outcome, independent durable receipt authority and qualified failure boundary. */

    item def EnrolledSourceBinding {
        attribute streamName : ScalarValues::String;
        attribute expectedSubject : ScalarValues::String;
        attribute receiverObservedAddress : ScalarValues::String;
        ref item clientLeaf : IssuedCertificate;
        doc /* One accepted client-auth identity and one observed IPv4 origin per selected
            stream. The receiver checks the exact TLS DN, matches CN to its catalogued stream
            name, and applies the observed-address filter. Account for NAT at intake. Claimed
            HOST/app/tier are message content. These fields contain no credentials. */
    }
    part def AuthenticatedRawLogProducer {
        item enrollment : EnrolledSourceBinding;
        port submitted : EnrolledEvidenceOutput;
    }
    part def IssuerJournalProducer specializes AuthenticatedRawLogProducer {
        ref part origin : HomelabIssuerProductArchitecture::IssuerGuestOperatingSystem;
        doc /* The producer reads the selected OS journal. Application audit files have
            their own stream enrollment. This role has no signing or approval authority. */
    }
    part def ProxmoxJournalProducer specializes AuthenticatedRawLogProducer {
        ref part hostPool : PlatformProductArchitecture::ProxmoxVirtualization;
        doc /* Selected Proxmox OS/security journal or allowed added file stream. The Shared
            log_forwarder role configures native rsyslog forwarding under Tier 0's enrollment.
            This is hypervisor evidence, separate from a Talos VM and its Fluent Bit collector. */
    }
    part def NetworkDeviceProducer specializes AuthenticatedRawLogProducer {
        ref part equipment : PlatformLogicalArchitecture::NetworkEquipment;
        doc /* Approved native device export with an authenticated intake producer or accepted
            relay. A relay identity establishes the enrolled relay scope. Legacy isolated UDP
            has lower assurance and a separate receiver policy. Actual devices remain selected
            by the owner. */
    }
    part def AuthorizedOriginalEvidenceReader {
        doc /* Explicit operator authorization to investigate selected raw records. Tier 0
            controls the reader group and archive scope. The submission path grants append
            only. It grants no read, mutation, or deletion of protected originals. */
    }

    part <'HL-LOG-PRODUCER-REFERENCE'> 'Authenticated producer and reader paths' {
        part <'HL-LOG-PRODUCER-PROXMOX'> 'Proxmox host OS and audit' : ProxmoxJournalProducer {
            ref part :>> ProxmoxJournalProducer::hostPool = PlatformProductArchitecture::virtualization;
        }
        part <'HL-LOG-PRODUCER-DEVICES'> 'Gateway and switch export' : NetworkDeviceProducer {
            ref part :>> NetworkDeviceProducer::equipment =
                HomelabLogicalArchitecture::context.homelab.Hardware.'Network equipment';
        }
        part <'HL-LOG-PRODUCER-OTHER'> 'Other approved tier producers'[0..*] : AuthenticatedRawLogProducer;
        part <'HL-LOG-ISSUER-JOURNAL'> 'ca-1-os'[0..1] : IssuerJournalProducer subsets 'Other approved tier producers' {
            ref part :>> origin =
                HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS';
            item :>> enrollment { attribute :>> streamName = "ca-1-os"; }
            doc /* Optional Stage 3 producer in tier-0/ansible/group_vars/logging_producers.yml.example.
                Inherits the approved tier submission to log-1 through the selected collection. */
        }
        part <'HL-LOG-PRODUCER-READER'> 'Authorized security reader' : AuthorizedOriginalEvidenceReader;
        ref part <'HL-LOG-PRODUCER-INTAKE'> 'log-1 · syslog-ng TLS' : SyslogNgReceiver =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'log-1 (syslog-ng)' {
            port enrolledEvidenceIn : EnrolledEvidenceInput :>> SyslogNgReceiver::enrolledEvidenceIn;
        }
        ref part <'HL-LOG-PRODUCER-ORIGINALS'> 'Local disk · originals and queue' : ProtectedLogDataDisk =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Local log storage';
        flow <'HL-LOG-PRODUCER-HOST-TLS'> 'Approved TLS submission'
            from 'Proxmox host OS and audit'.submitted.payload to 'log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        flow <'HL-LOG-PRODUCER-DEVICE-TLS'> 'Authenticated device export'
            from 'Gateway and switch export'.submitted.payload to 'log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        flow <'HL-LOG-PRODUCER-OTHER-TLS'> 'Approved tier submission'
            from 'Other approved tier producers'.submitted.payload to 'log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        dependency <'HL-LOG-PRODUCER-RETAIN'> 'Retains admitted originals'
            from 'log-1 · syslog-ng TLS' to 'Local disk · originals and queue';
        dependency <'HL-LOG-PRODUCER-READ-SCOPE'> 'Authorized read and audit'
            from 'Authorized security reader' to 'Local disk · originals and queue';
    }

    item def NodeLocalLogRecord;
    port def NodeLocalRecordOutput { out item payload : NodeLocalLogRecord; }
    port def NodeLocalRecordInput { in item payload : NodeLocalLogRecord; }

    part def NodeLocalLogSources {
        port records : NodeLocalRecordOutput;
        doc /* Talos system events enter by loopback TCP. Selected API-server nodes use the
            local API audit files. Pod records come from the local read-only CRI log tree.
            Loopback and hostPath do not attest each Kubernetes workload. Capture this trust
            boundary and protect the namespace, node/runtime and matching Secret. */
    }
    part def NodeLogQueueAndCursor {
        doc /* Each selected guest has its own persistent hostPath, SQLite input cursors and
            checksummed chunks. Outputs have bounded backlogs and discard oldest chunks at
            capacity. Node/disk loss, loopback downtime, rotation and size limits can lose
            evidence. Queue state is not replicated between collectors. */
    }
    item def CollectorClientSecret {
        ref item leaf : IssuedCertificate;
        doc /* One selected Kubernetes Secret supplies the accepted client leaf, matching private
            key and CA bundle. Namespace and node/runtime privileges can access or use that key.
            This model contains no secret material. */
    }
    part def NodeFluentBitCollector specializes AuthenticatedRawLogProducer {
        port localRecords : NodeLocalRecordInput;
        item clientSecret : CollectorClientSecret {
            ref item :>> CollectorClientSecret::leaf = NodeFluentBitCollector::enrollment.clientLeaf;
        }
        doc /* On the selected guest, one host-network DaemonSet release reads local sources
            and mounts only the selected per-node Secret. The authorized installer or existing
            Secret owner supplies the issued leaf, matching private key and CA bundle. Fluent
            Bit verifies the receiver CA and SAN before authenticated RFC5424 output. */
    }
    part def ControlTalosLogCollection {
        ref part guest : StarterSignedTalosVm;
        ref part guestVar : TalosSystemVolume = guest.'scsi0 · system disk'.'EPHEMERAL · /var and etcd';
        part inputs : NodeLocalLogSources;
        part collector : NodeFluentBitCollector;
        part cursorAndQueue : NodeLogQueueAndCursor;
        dependency 'Scheduled on the selected Talos guest' from collector to guest;
        dependency 'Uses the selected Talos var storage' from cursorAndQueue to guestVar;
    }

    part def ControlProtectedNodeCollectionReference;
    part <'HL-LOG-CONTROL-NODE-COLLECTION'> 'Control protected node collection reference' : ControlProtectedNodeCollectionReference {
        ref part controlCluster : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        ref part controlNetwork : GuestNetworkSegment = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Control cluster';
        part <'HL-LOG-CONTROL-NODE-1'> 'k8ctl-1 · Talos node collection' : ControlTalosLogCollection {
            ref part :>> ControlTalosLogCollection::guest = ControlKaasTalosReference::'Signed Control starter example'.'k8ctl-1';
            part <'HL-LOG-CONTROL-INPUTS-1'> 'Talos, API audit and pod logs' : NodeLocalLogSources :>> ControlTalosLogCollection::inputs;
            part <'HL-LOG-CONTROL-AGENT-1'> 'security-log-control-k8ctl-1' : NodeFluentBitCollector :>> ControlTalosLogCollection::collector;
            part <'HL-LOG-CONTROL-QUEUE-1'> 'Node-local queue and cursors' : NodeLogQueueAndCursor :>> ControlTalosLogCollection::cursorAndQueue;
            flow <'HL-LOG-CONTROL-READ-1'> 'Node-local reads'
                from 'Talos, API audit and pod logs'.records.payload to 'security-log-control-k8ctl-1'.localRecords.payload;
            dependency <'HL-LOG-CONTROL-STATE-1'> 'Local replay state' from 'security-log-control-k8ctl-1' to 'Node-local queue and cursors';
        }
        part <'HL-LOG-CONTROL-NODE-2'> 'k8ctl-2 · Talos node collection' : ControlTalosLogCollection {
            ref part :>> ControlTalosLogCollection::guest = ControlKaasTalosReference::'Signed Control starter example'.'k8ctl-2';
            part <'HL-LOG-CONTROL-INPUTS-2'> 'Talos, API audit and pod logs' : NodeLocalLogSources :>> ControlTalosLogCollection::inputs;
            part <'HL-LOG-CONTROL-AGENT-2'> 'security-log-control-k8ctl-2' : NodeFluentBitCollector :>> ControlTalosLogCollection::collector;
            part <'HL-LOG-CONTROL-QUEUE-2'> 'Node-local queue and cursors' : NodeLogQueueAndCursor :>> ControlTalosLogCollection::cursorAndQueue;
            flow <'HL-LOG-CONTROL-READ-2'> 'Node-local reads'
                from 'Talos, API audit and pod logs'.records.payload to 'security-log-control-k8ctl-2'.localRecords.payload;
            dependency <'HL-LOG-CONTROL-STATE-2'> 'Local replay state' from 'security-log-control-k8ctl-2' to 'Node-local queue and cursors';
        }
        part <'HL-LOG-CONTROL-NODE-3'> 'k8ctl-3 · Talos node collection' : ControlTalosLogCollection {
            ref part :>> ControlTalosLogCollection::guest = ControlKaasTalosReference::'Signed Control starter example'.'k8ctl-3';
            part <'HL-LOG-CONTROL-INPUTS-3'> 'Talos, API audit and pod logs' : NodeLocalLogSources :>> ControlTalosLogCollection::inputs;
            part <'HL-LOG-CONTROL-AGENT-3'> 'security-log-control-k8ctl-3' : NodeFluentBitCollector :>> ControlTalosLogCollection::collector;
            part <'HL-LOG-CONTROL-QUEUE-3'> 'Node-local queue and cursors' : NodeLogQueueAndCursor :>> ControlTalosLogCollection::cursorAndQueue;
            flow <'HL-LOG-CONTROL-READ-3'> 'Node-local reads'
                from 'Talos, API audit and pod logs'.records.payload to 'security-log-control-k8ctl-3'.localRecords.payload;
            dependency <'HL-LOG-CONTROL-STATE-3'> 'Local replay state' from 'security-log-control-k8ctl-3' to 'Node-local queue and cursors';
        }
        ref part <'HL-LOG-CONTROL-INTAKE'> 'Existing log-1 · syslog-ng TLS' : SyslogNgReceiver =
            'Authenticated producer and reader paths'.'log-1 · syslog-ng TLS' {
            port enrolledEvidenceIn : EnrolledEvidenceInput :>> SyslogNgReceiver::enrolledEvidenceIn;
        }
        flow <'HL-LOG-CONTROL-TLS-1'> 'k8ctl-1: RFC5424 / mTLS'
            from 'k8ctl-1 · Talos node collection'.'security-log-control-k8ctl-1'.submitted.payload
            to 'Existing log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        flow <'HL-LOG-CONTROL-TLS-2'> 'k8ctl-2: RFC5424 / mTLS'
            from 'k8ctl-2 · Talos node collection'.'security-log-control-k8ctl-2'.submitted.payload
            to 'Existing log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        flow <'HL-LOG-CONTROL-TLS-3'> 'k8ctl-3: RFC5424 / mTLS'
            from 'k8ctl-3 · Talos node collection'.'security-log-control-k8ctl-3'.submitted.payload
            to 'Existing log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        doc /* The Tier 0 starter selects the three existing control-plane guests in the
            cluster-security-logging namespace. An accepted site may enroll more or different
            nodes using its own inputs and compatible pins. The receiver is outside Control KaaS.
            This model assigns neither node, network, credential nor collector commissioning. */
    }

    dependency <'HL-LOG-PRODUCER-ACCOUNTABILITY'> 'Assess enrolled producer and reader separation'
        from HomelabTrustAndEvidenceVerification::assessEvidenceAuthority to 'Authenticated producer and reader paths';
    dependency <'HL-LOG-PRODUCER-REFERENCE-DETAIL'> 'Selected producer and reader roles'
        from IndependentOperationsProductArchitecture::'Protected logging reference path'::'Enrolled sources'
        to 'Authenticated producer and reader paths';
    dependency <'HL-LOG-VAULT-STDOUT-COLLECTOR'> 'Uses the node collector for configured stdout'
        from ControlApplicationsReference::'Control application reference placement'::'Fluent Bit / cluster-security'
        to 'Control protected node collection reference';
    verification def <'HL-VC-CONTROL-NODE-LOGS'> assessControlProtectedNodeLogs {
        subject collection : ControlProtectedNodeCollectionReference = 'Control protected node collection reference';
        objective { doc /* Assess node-local collection and independent intake scope. */ }
        doc Method /* Planned inspection of selected inputs and authorized isolated marker,
            identity rejection, and interrupted-delivery checks. */
        doc Acceptance /* Record Talos, applicable API audit and pod markers under each accepted
            CN/origin with raw content retained. Reject wrong client identity/origin and wrong
            receiver CA/SAN. Exercise bounded queues and restart, and account for gaps/duplicates.
            Archive custody and any qualified operation receipt have separate assessments. */
    }
    dependency <'HL-LOG-CONTROL-ACCOUNTABILITY'> 'Reuses the protected evidence authority checks'
        from assessControlProtectedNodeLogs to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
    dependency <'HL-LOG-CONTROL-CERTIFICATE-TRUST'> 'Uses separately accepted producer credentials'
        from 'Control protected node collection reference' to HomelabCertificateEnrollment::enrollCertificate;
}
