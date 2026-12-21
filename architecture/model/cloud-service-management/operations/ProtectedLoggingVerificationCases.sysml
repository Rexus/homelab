package ProtectedLoggingVerificationCases {
    private import HomelabCapabilityArchitecture::ProtectedLogging;
    private import HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff;
    private import HomelabTrustAndEvidenceVerification::validateTrustLoggingHandoff;
    private import ProtectedLoggingLogicalArchitecture::archive;
    private import ProtectedLoggingFunctionalArchitecture::reviewHandoff;

    verification <'HL-VC-PL-CLONE'> checkReceiverClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : IndependentOperationsProductArchitecture::ProtectedLogReceiverVm =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'log-1';
    }
    verification def <'HL-VC-PL-HANDOFF'> assessProtectedHandoff {
        subject intake : ProtectedLogging = archive;
        objective { verify ProtectedLoggingRequirements::evidenceContinuity; }
        doc Setup /* Planned. Select the ca-1-os journal and separately identify issuer
            application audit files. Keep the retained start, last local boundary, original
            source identities, first matched event and any missing range. Distinguish the
            operating system audit log from the application audit files. */
        doc Method /* Compare the exact enrollment and receiver findings from the Trust
            handoff. Demonstrate that approved custody retains both early sources across
            restart. Withhold each input separately. Show a successful new submission
            alongside missing early records. Block any first issuance whose required
            independent receipt would rely on the receiver awaiting its certificate. */
        doc Acceptance /* Require no unaccounted interval. Withhold coverage and source
            release on missing evidence. A successful marker establishes only that marker.
            Preserve the original operation and pending outcome until required evidence
            qualifies. The bounded TrustLoggingProbe evaluates decisions only. */
    }
    dependency <'HL-PL-VC-REVIEW'> from assessProtectedHandoff to reviewHandoff;
    dependency <'HL-PL-VC-ISSUER'> from assessProtectedHandoff to CryptographicTrustVerificationCases::assessIssuerReadiness;
    dependency <'HL-PL-VC-PRODUCER'> from assessProtectedHandoff to assessTrustLoggingHandoff;
    dependency <'HL-PL-VC-RECEIPT'> from assessProtectedHandoff to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;
    dependency <'HL-PL-VC-GUEST'> from assessProtectedHandoff to PlatformVerificationCases::assessGuestHandoff;
    dependency <'HL-PL-VC-CLONE'> from assessProtectedHandoff to checkReceiverClone;
    dependency <'HL-PL-VC-PLACEMENT'> from assessProtectedHandoff to ProtectedLoggingProductArchitecture::'Protected logging solution';

    verification def <'HL-VC-PL-PRODUCER'> assessProducerContinuity {
        subject intake : ProtectedLogging = archive;
        objective { verify ProtectedLoggingRequirements::producerContinuity; }
        doc Setup /* Planned. Select a producer, its required streams and the receiver.
            Review the effective source, sender state, receiver catalog, trust path,
            storage mount, replay window and approved restoration plan. For ca-1 use
            the OS journal and the actual OpenXPKI audit appender. A transport probe
            or OS audit event cannot stand in for an application event. */
        doc Method /* In an authorized isolated run check each peer and enrollment.
            Reject a wrong peer, origin or scope. Interrupt collection, record sender
            state and emit a distinct event at the selected source. Restore service,
            locate that event in the correct original on log-1 and compare its content.
            Reconcile the entire interval, including rotation, backlog and duplicates.
            Assess return of service and restored protection against the same incident. */
        doc Acceptance /* Require one qualifying result per required stream under the same
            selection. A passing journal leaves a missing audit stream open. Exercise
            a journal-only producer separately and refuse empty, duplicate or incomplete
            selections. Preserve gaps, failed probes and SLA misses. ProtectedLogProducerProbe
            checks bounded native choices and predicates. Site evidence is still required. */
    }
    dependency <'HL-PL-VC-TRIAL'> from assessProducerContinuity to ProtectedLoggingFunctionalArchitecture::reviewProducer;
    dependency <'HL-PL-VC-ENROLL'> from assessProducerContinuity to assessTrustLoggingHandoff;
    dependency <'HL-PL-VC-DEADLINES'> from assessProducerContinuity to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-PL-VAL-TRIAL'> from validateTrustLoggingHandoff to assessProducerContinuity;

    verification def <'HL-VC-PL-RECEIPT'> assessReceiptRecovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabRecoveryRequirements::controlAuditReceipt; }
        doc Setup /* Planned isolated exercise. Select administrator credential retirement
            under its approved policy. Retain the authoritative result, pending evidence,
            actual success interface and trusted state and protection witness. Check the
            distinct voter hosts, persistent disks, quorum, cluster identity and independent
            access path against the approved configuration. Identify the accountable owner,
            timing plan and observer outside each host under test. */
        doc Recovery /* Interrupt before and after the owner commit, original commit and
            response. Resume the same committed operation after a process restart or lost
            reply. Require one mutation and one protected original. Read both indexes,
            recover the same acceptance identity and check the response at the client.
            Repeat after each single host loss including new writes on surviving voters.
            Compare all previously acknowledged results after repair and rejoin. */
        doc Refusal /* Exercise an intent, unauthorized peer, altered scope, changed body,
            reused event or operation, conflicting receipt, broken index, stale or unrelated
            witness, wrong cluster, failed flush, missing quorum and unavailable state.
            Require refusal or uncertainty without a second mutation or unsafe success.
            Check direct and legacy paths for bypass. An ordinary log record, transport
            acknowledgment or detached receipt cannot close a pending operation. */
        doc Acceptance /* Require independent evidence for every claimed service success.
            Qualify state durability, authority protection and restoration against their
            actual boundaries. Untested paths remain open. The reference assessment cannot
            qualify other writers, classify their operations or prove site resilience. */
    }
    dependency <'HL-PL-VC-RECONCILE'> from assessReceiptRecovery to ProtectedLoggingUseCases::reconcileReceipt;
    dependency <'HL-PL-VC-ACK'> from assessReceiptRecovery to ProtectedLoggingFunctionalArchitecture::reviewReceipt;
    dependency <'HL-PL-VC-VOTERS'> from assessReceiptRecovery
        to ProtectedLoggingProductArchitecture::'Independent receipt authority';
    dependency <'HL-PL-VC-RETIREMENT'> from assessReceiptRecovery to IdentityVerificationCases::assessWithdrawal;
    dependency <'HL-PL-VC-REPAIR'> from assessReceiptRecovery to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-PL-VAL-RECONCILE'> from validateTrustLoggingHandoff to assessReceiptRecovery;

    verification def <'HL-VC-PL-SENSITIVE'> assessSensitiveOperations {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabRecoveryRequirements::controlAuditReceipt; }
        doc Setup /* Planned per owner. Compare an independently approved nonempty policy
            with the effective writers, operations and ingress paths. Identify the
            authority that commits each outcome, the resource it affects, the actual
            success and release interfaces and the applicable independent witness.
            Include legacy clients, direct routes, recovery and bypass attempts. */
        doc Method /* Require the exact kinds, producers and path sets in any order.
            Prove each allowed response at its enforcing owner and each blocked route
            by observed denial. Substitute a producer, terminal kind, path or witness.
            Withhold the receipt before first release, expire or withdraw the grant
            and reconcile after restart. Observe the actual target separately from
            an approval, credential, session request or producer log. */
        doc Acceptance /* Require one mutation for a committed operation, none on refusal
            or retry. Verify the exact protected terminal event and current independent
            witness before success. A pending withdrawal must already stop use. Require
            separate observations of termination and actual effect. Evidence recovery
            cannot return a usable approval or credential. Reject duplicate findings,
            missing routes, stale evidence and any unguarded path. Keep each uncovered
            operation open even when another writer or operation qualifies. */
    }
    dependency <'HL-PL-VC-SENSITIVE-PATH'> from assessSensitiveOperations
        to ProtectedLoggingUseCases::reconcileSensitiveOperations;
    dependency <'HL-PL-VC-SENSITIVE-RESULT'> from assessSensitiveOperations
        to ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOperations;
    dependency <'HL-PL-VC-SENSITIVE-COMMIT'> from assessSensitiveOperations to assessReceiptRecovery;
    dependency <'HL-PL-VAL-SENSITIVE'> from validateTrustLoggingHandoff to assessSensitiveOperations;

    verification def <'HL-VC-PL-AUDIT-CONTINUITY'> assessAuditContinuity {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabRecoveryRequirements::controlAuditReceipt; }
        doc Setup /* Use the published issuer and access selections, actual producer
            rights and all selected voter identities. Keep a separate plan, accountable
            owner, witness and recovery deadline for each failure. Run in isolation. */
        doc Method /* Require the intended result on every entry path. Attempt an
            unguarded write or release, a wrong producer and a replay. Retain the
            refusal and independent effect observations. For every kind and every
            excluded voter verify a new commit, then check earlier receipts after
            repair. Lose a reply after independent commit. Withhold majority and
            check both write and lookup refusal. Preserve pending withdrawals.
            Restore quorum and rejoin. Compare the original event, receipt and both
            indexes. No extra mutation, grant or delivery is permitted on recovery. */
        doc Validation /* Ask the operator to identify the affected scope, maintain
            containment and recover evidence without repeating the action. Record
            service return, protection restoration and owner judgment separately. */
    }
    dependency from assessAuditContinuity to ProtectedLoggingFunctionalArchitecture::ReviewAuditContinuity;
    dependency from assessAuditContinuity to assessSensitiveOperations;
    dependency from assessAuditContinuity to CryptographicTrustVerificationCases::assessIssuerReceipts;
    dependency from assessAuditContinuity to IdentityVerificationCases::assessAccessReceipts;
    dependency from assessAuditContinuity to IdentityVerificationCases::assessWithdrawalReceipts;
    dependency from assessAuditContinuity to IdentityVerificationCases::assessTargetReceipts;
    dependency from assessAuditContinuity to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency from validateTrustLoggingHandoff to assessAuditContinuity;

    verification def <'HL-VC-PL-CUSTODY'> assessOriginalCustody {
        subject intake : ProtectedLogging = archive;
        objective { verify ProtectedLoggingRequirements::protectOriginals; }
        doc Method /* Planned. Compare approved EL10 full clone, placement and local disks
            to the provider and active UUID mount. Verify the TLS stream on the prepared
            admin VNet and the exact original on scsi1. Exercise missing mounts, unauthorized
            origin, producer read or deletion and mutation of a query copy. Check recovery
            with search unavailable. Inspect the selected policy, recovery kit, actual
            protected boundary, independent copy and any tail still at risk. */
        doc Acceptance /* Withhold release under missing coverage, unaccepted protection,
            absent copies or absent authority. Check denial without losing retained history.
            Verify restored readability, permissions and protection independently. Observe
            SLA service and protection milestones in a separately authorized exercise. */
    }
    dependency <'HL-PL-VC-ORIGINALS'> from assessOriginalCustody to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
    dependency <'HL-PL-VC-CHECKPOINT'> from assessOriginalCustody to HomelabTrustAndEvidenceVerification::assessOfflineEvidenceCheckpoint;
    dependency <'HL-PL-VC-SLA'> from assessOriginalCustody to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-PL-VC-RELEASE'> from assessOriginalCustody to reviewHandoff;
    dependency <'HL-PL-VAL-COVERAGE'> from validateTrustLoggingHandoff to assessProtectedHandoff;
    dependency <'HL-PL-VAL-RETENTION'> from validateTrustLoggingHandoff to assessOriginalCustody;
    doc Validation /* Use the existing operator and owner walk-through. Record whether the
        exposed tail, blocked operations and recovery duties are acceptable separately
        from the technical findings. Have the operator locate an application event when
        only journal traffic has resumed. Ask the owner which source remains uncovered
        and what can proceed. A missing interval remains visible to both roles. */
}
