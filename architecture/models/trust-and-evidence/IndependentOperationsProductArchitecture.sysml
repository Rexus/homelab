package IndependentOperationsProductArchitecture {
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

    part <'HL-OPS-LOG'> 'Protected logging reference path' {
        doc /* Sources: stage-03-logging reference path and syslog_ng, logging_archive and
            logging_backup roles. The single receiver records originals locally and sends completed
            signed checkpoints to a qualified NAS asynchronously. Qualified durable receipt for
            audit-required Control success is the separate to-be contract. The optional log-2 or
            shared endpoint requires separate integration and acceptance. */
        part <'HL-OPS-LOG-PRODUCERS'> 'Enrolled sources' {
            doc /* Approved sources and an enrolled producer TLS identity. */
            port enrolledEvidenceOut : EnrolledEvidenceOutput;
        }
        ref part <'HL-OPS-LOG-HOST'> 'log-1 (syslog-ng)' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            doc /* Independent receiver VM. Intake does not imply the separate host-loss receipt
                contract. */
            port enrolledEvidenceIn : EnrolledEvidenceInput;
            port originalEvidenceRecordOut : OriginalEvidenceRecordOutput;
        }
        part <'HL-OPS-LOG-DISK'> 'Local log storage' {
            doc /* Original records on receiver disk, separate from diagnostic logs. */
            port originalEvidenceRecordIn : OriginalEvidenceRecordInput;
            port completedCheckpointOut : CompletedCheckpointOutput;
        }
        part <'HL-OPS-LOG-NAS'> 'Qualified NAS archive' {
            doc /* Separate accepted destination for completed checkpoint bundles. Retention and
                recovery need qualification. */
            port completedCheckpointIn : CompletedCheckpointInput;
        }
        flow <'HL-OPS-LOG-R1'> 'Authenticated evidence / TLS'
            from 'Enrolled sources'.enrolledEvidenceOut.payload
            to 'log-1 (syslog-ng)'.enrolledEvidenceIn.payload;
        flow <'HL-OPS-LOG-R2'> 'Original records'
            from 'log-1 (syslog-ng)'.originalEvidenceRecordOut.payload
            to 'Local log storage'.originalEvidenceRecordIn.payload;
        flow <'HL-OPS-LOG-R3'> 'Completed checkpoint copy'
            from 'Local log storage'.completedCheckpointOut.payload
            to 'Qualified NAS archive'.completedCheckpointIn.payload;
    }
}
