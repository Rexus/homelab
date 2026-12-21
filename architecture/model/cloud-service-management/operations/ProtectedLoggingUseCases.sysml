package ProtectedLoggingUseCases {
    private import HomelabCapabilityArchitecture::ProtectedLogging;
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::context;
    private import ProtectedLoggingLogicalArchitecture::archive;

    use case <'HL-UC-PL-COMMISSION'> commissionEvidenceIntake : SYSMOD::SystemUseCase {
        subject intake : ProtectedLogging = archive;
        actor operator : Administrator = context.Administrators;
        actor authority : HomelabCapabilityArchitecture::CertificateIssuance =
            CryptographicTrustLogicalArchitecture::issuer;
        objective { doc /* Preserve first issuer evidence through authenticated collection. */ }
        ref action enroll : HomelabCertificateEnrollment::AssessLoggingProducerHandoff =
            HomelabCertificateEnrollment::loggingHandoff;
        ref action reconcile : ProtectedLoggingFunctionalArchitecture::ReviewEvidenceHandoff =
            ProtectedLoggingFunctionalArchitecture::reviewHandoff;
        doc Scenario /* Start with the issuer's retained journal and application audit records.
            Identify the required streams, replay window and receipt policy before commissioning.
            Enroll each peer, check the exact event on protected storage and reconcile history
            through the first observed event. Keep missing intervals open. Never use a receiver
            awaiting its first certificate to authorize that certificate's issuance. */
    }
    dependency <'HL-PL-TRUST-START'> from commissionEvidenceIntake to CryptographicTrustUseCases::commissionIssuer;
    dependency <'HL-PL-ENROLL-INTENT'> from commissionEvidenceIntake to HomelabCertificateEnrollment::enrollCertificate;

    use case <'HL-UC-PL-PRODUCER'> qualifyProducer : SYSMOD::SystemUseCase {
        subject intake : ProtectedLogging = archive;
        actor operator : Administrator = context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = ProtectedLoggingLogicalArchitecture::sourceOwner;
        objective { doc /* Demonstrate continued capture of each selected source at protected intake. */ }
        ref action assess : ProtectedLoggingFunctionalArchitecture::ReviewProducer =
            ProtectedLoggingFunctionalArchitecture::reviewProducer;
        doc Scenario /* The owner identifies required sources, stream names and recovery terms.
            The operator checks each enrollment, produces an event at its actual source
            and reads the corresponding original under separate authority. Reject an
            unapproved peer or origin. Repeat for a changed binding or renewed identity. */
        doc Interruption /* Preserve source state during a receiver outage. Restore intake,
            replay queued records and compare both ends for lost or duplicated events.
            Report the affected range and withhold continuity where the evidence runs out.
            Requalify all selected streams before accepting the producer as a whole. */
    }
    dependency <'HL-PL-COMMISSION-PRODUCER'> from commissionEvidenceIntake to qualifyProducer;
    dependency <'HL-PL-PRODUCER-RECOVERY'> from qualifyProducer to preserveOriginals;

    use case <'HL-UC-PL-RECEIPT'> reconcileReceipt : SYSMOD::SystemUseCase {
        subject intake : ProtectedLogging = archive;
        actor writer : HomelabTrustAndEvidenceContracts::EvidenceProducerContract =
            ProtectedLoggingLogicalArchitecture::acknowledgingService;
        actor operator : Administrator = context.Administrators;
        objective { doc /* Recover the exact committed outcome before reporting success for an audit-required write. */ }
        ref action assess : ProtectedLoggingFunctionalArchitecture::ReviewIndependentReceipt =
            ProtectedLoggingFunctionalArchitecture::reviewReceipt;
        doc Scenario /* The owner commits the operation and its pending terminal evidence.
            Independent intake authenticates the writer and checks the authorized scope,
            event and content. Commit the original with both identity indexes and verify
            the durable readback. The writer verifies the live receipt, its own state and
            the current protection witness before responding. */
        doc Uncertainty /* If the reply is lost, recover the original pending outcome.
            Resubmit the same event without another mutation. Resolve any prior acceptance
            to the same receipt. Quarantine conflicting reuse. Withhold success when
            protection, authority or a qualifying response cannot be established.
            Preserve pending work during repair and track return and requalification
            separately under the applicable restoration plan. */
    }
    dependency <'HL-PL-RECEIPT-OBLIGATION'> from reconcileReceipt to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-PL-RECEIPT-REPAIR'> from reconcileReceipt to HomelabRecoveryRequirements::failureRestoration;

    use case <'HL-UC-PL-SENSITIVE'> reconcileSensitiveOperations : SYSMOD::SystemUseCase {
        subject intake : ProtectedLogging = archive;
        actor writer : HomelabTrustAndEvidenceContracts::EvidenceProducerContract =
            ProtectedLoggingLogicalArchitecture::acknowledgingService;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = ProtectedLoggingLogicalArchitecture::sourceOwner;
        objective { doc /* Establish which sensitive decisions each writer can safely report and release. */ }
        doc Scope /* Select the owner policy before execution. Inventory all ways to
            submit the change, obtain a result or bypass the intended gate. Check the
            authorized producer, terminal kind and effect separately at each owner.
            A broker approval and the target's authorization are different decisions. */
        doc Interruption /* A confirmed refusal causes no mutation. If the commit is
            uncertain, inspect the original owner state before proceeding. Preserve a
            committed change pending its exact receipt. A committed withdrawal denies
            further access immediately. Verify every affected path before reporting
            closure. Recheck grants and validity on first release. A reconciliation
            returns evidence only, even when the grant is still current. */
        doc Recovery /* For each selected owner, compare new writes during single
            voter loss with the original history. Observe refusal without quorum,
            recover the lost reply without repeating the effect and check every
            prior acceptance after rejoin. Escalate gaps under the owner's SLA. */
    }
    dependency <'HL-PL-SENSITIVE-SCENARIO'> from reconcileSensitiveOperations to reconcileReceipt;
    dependency <'HL-PL-SENSITIVE-REVIEW'> from reconcileSensitiveOperations
        to ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOperations;

    use case <'HL-UC-PL-RETAIN'> preserveOriginals : SYSMOD::SystemUseCase {
        subject intake : ProtectedLogging = archive;
        actor operator : Administrator = context.Administrators;
        actor custodian : HomelabTrustAndEvidenceContracts::EvidenceRetentionAuthority =
            ProtectedLoggingLogicalArchitecture::retentionAuthority;
        objective { doc /* Recover authorized originals independently of search and the source. */ }
        doc Scenario /* With collection interrupted, preserve source data and report the last
            verified protected range. Identify the accountable owner and SLA. Recover intact
            records with independent credentials and reader tools. Reconcile replay, gaps
            and duplicates before releasing any source range. Time return of collection and
            restoration of protection separately. Analytics may rebuild approved copies. */
    }
    dependency <'HL-PL-RETAIN-INTENT'> from preserveOriginals to HomelabRecoveryRequirements::tier0Recovery;
}
