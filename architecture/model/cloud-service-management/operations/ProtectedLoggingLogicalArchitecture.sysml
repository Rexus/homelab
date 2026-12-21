package ProtectedLoggingLogicalArchitecture {
    private import HomelabLogicalArchitecture::context;
    private import HomelabCapabilityArchitecture::ProtectedLogging;
    private import HomelabTrustAndEvidenceContracts::EvidenceRetentionAuthority;

    ref part <'HL-PL-INTAKE'> archive : ProtectedLogging =
        context.homelab.'Operations and recovery'.'Protected logging';
    ref port <'HL-PL-SUBMISSIONS'> ordinaryIntake : HomelabTrustAndEvidenceContracts::EvidenceSubmissionInput =
        archive.submissions;
    ref part <'HL-PL-ACKNOWLEDGING-SERVICE'> acknowledgingService : HomelabTrustAndEvidenceContracts::EvidenceProducerContract =
        HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange'.'Acknowledging Control service';
    dependency <'HL-PL-RECEIPT-AUTHORITY'> from acknowledgingService to archive {
        doc /* The producer retains the pending terminal evidence and owns the success
            response. The independent archive owns the original and its replay-safe
            acceptance identity. Use the existing durable submission and receipt flows. */
    }
    ref part <'HL-PL-SOURCE-OWNER'> sourceOwner : HomelabLogicalArchitecture::ServiceOwner =
        context.'Service owners';
    dependency <'HL-PL-SOURCE-SCOPE'> from sourceOwner to ordinaryIntake {
        doc /* The owner declares required streams and verifies their coverage through
            ordinary intake. The receiver derives scope from the approved binding.
            Source ownership confers no authority to read or expire protected records. */
    }
    ref part <'HL-PL-RETENTION-OWNER'> retentionAuthority : EvidenceRetentionAuthority =
        archive.retentionAuthority;
    ref part <'HL-PL-ANALYTICS'> queryConsumer : HomelabCapabilityArchitecture::OperationalTelemetry =
        context.homelab.'Operations and recovery'.'Operational telemetry';
    ref part <'HL-PL-RECOVERY-OWNER'> checkpointConsumer : HomelabCapabilityArchitecture::BackupRecovery =
        context.homelab.'Operations and recovery'.Recovery;
    dependency <'HL-PL-PROJECTION'> 'Approved query copies' from queryConsumer to archive;
    dependency <'HL-PL-RECOVERY-INPUT'> 'Protected checkpoints' from checkpointConsumer to archive;
    dependency <'HL-PL-EXPIRY-AUTHORITY'> from archive to retentionAuthority;
    doc /* The operations service owns the approved projection and checkpoint flows.
        Search receives only approved copies and may be absent throughout. The archive's
        separate durable submission and receipt ports belong to the qualified audit
        exchange. The Stage 3 ordinary receiver does not implement that exchange. */
}
