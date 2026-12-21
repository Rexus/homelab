package ProtectedLoggingFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import ControlFunctions::forAll;
    private import ProtectedLoggingProductArchitecture::'Issuer evidence path';
    private import ProtectedLoggingProductArchitecture::'Independent receipt authority';
    private import ProtectedLoggingRequirements::StreamSetCovered;
    private import ProtectedLoggingRequirements::StreamReconciled;
    private import ProtectedLoggingRequirements::ProtectedEventScope;
    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import ProtectedLoggingRequirements::SensitiveResult;
    private import HomelabCertificateEnrollment::AssessLoggingProducerHandoff;
    private import ProtectedLoggingRequirements::HandoffCovered;
    private import ProtectedLoggingRequirements::SourceReleaseAllowed;

    action def ReviewStream {
        ref action handoff : AssessLoggingProducerHandoff;
        action restoration : HomelabRecoveryRequirements::AssessRestoration;
        in attribute sourceVerified : Boolean;
        in attribute unauthorizedRejected : Boolean;
        in attribute queuePreserved : Boolean;
        in attribute sourceDigest : String;
        in attribute originalDigest : String;
        in attribute gapFree : Boolean;
        in attribute duplicatesAccounted : Boolean;
        out attribute reconciled : Boolean = StreamReconciled(handoff.accepted, sourceVerified,
            unauthorizedRejected, queuePreserved, sourceDigest, originalDigest, gapFree,
            duplicatesAccounted, restoration.plan.affectedService == handoff.receivedStream and
                restoration.verdict == HomelabRecoveryRequirements::RestorationVerdict::met);
        doc /* Use the enrollment for this stream and its approved receiver binding.
            Match the same event emitted during interruption and read after replay.
            Compare digests of the source message on both sides, excluding transport
            framing. Qualify loss, duplicates and the approved SLA independently.
            An ordinary probe sent directly to the receiver bypasses source capture. */
    }
    action def ReviewProducer {
        in attribute requiredStreamCount : Integer;
        in attribute requiredNames : String[0..*] ordered nonunique;
        action trial[requiredStreamCount] : ReviewStream;
        out attribute qualified : Boolean =
            StreamSetCovered(requiredStreamCount, requiredNames, trial.handoff.receivedStream) and
            trial->forAll { in finding : ReviewStream; finding.reconciled };
        doc /* One complete trial per distinct selected stream for this producer, receiver
            and configuration. Correlate both restoration milestones to each trial's
            incident. Withhold qualification on incomplete or stale trials.
            This check gives no authority to trim sources or acknowledge Control writes. */
    }
    action <'HL-FN-PL-PRODUCER'> reviewProducer : ReviewProducer {
        in attribute :>> requiredStreamCount =
            if SequenceFunctions::size('Issuer evidence path'.'Log forwarder') == 1 ?
                'Issuer evidence path'.'Log forwarder'.streamCount else 0;
        in attribute :>> requiredNames = 'Issuer evidence path'.'Log forwarder'.stream.enrollment.streamName;
    }
    allocation <'HL-PL-PRODUCER-OWNER'> allocate reviewProducer to ProtectedLoggingLogicalArchitecture::sourceOwner;
    dependency <'HL-PL-PRODUCER-REVIEW'> from reviewProducer to 'Issuer evidence path'::'TLS receiver';
    dependency <'HL-PL-PRODUCER-ORIGINALS'> from reviewProducer
        to ProtectedLoggingProductArchitecture::'Protected logging solution'::'scsi1 · originals and queue';

    item def ProtectedEventComparison {
        ref item scope : ProtectedEventScope;
        ref item original : HomelabTrustAndEvidenceContracts::ProtectedEvidenceRecord;
        ref item expected : ProtectedLoggingRequirements::OwnerEvent;
        item retained : ProtectedLoggingRequirements::OwnerEvent;
        attribute authenticatedStream : String;
        attribute reportedAt : Integer;
        attribute receivedAt : Integer;
        attribute observedAt : Integer;
        attribute bindingVerified : Boolean;
        attribute sanitized : Boolean;
        attribute matched : Boolean = ProtectedLoggingRequirements::ProtectedEventMatched(
            scope, expected, authenticatedStream, retained.eventId, retained.eventKind,
            retained.decision, retained.eventAt, retained.messageSHA256, reportedAt,
            receivedAt, observedAt, bindingVerified, sanitized);
        doc /* Compare an independently selected owner outcome with the original at
            protected intake. Verify the producer enrollment, owner, source binding,
            receiver scope, freshness and clocks for this interval. A direct TLS probe bypasses
            the owner. Missing provenance or sensitive content withholds the match. */
    }
    action def ReviewProtectedEvents {
        in item scopes[1..*] : ProtectedEventScope;
        in item expectedEvents[1..*] : ProtectedLoggingRequirements::OwnerEvent;
        in item findings[0..*] : ProtectedEventComparison;
        out attribute covered : Boolean =
            ProtectedLoggingRequirements::ExactIdentitySet(SequenceFunctions::size(expectedEvents),
                expectedEvents.eventId, findings.retained.eventId) and
            ProtectedLoggingRequirements::ExactIdentitySet(SequenceFunctions::size(expectedEvents),
                expectedEvents.messageSHA256, findings.retained.messageSHA256) and
            findings->forAll { in row : ProtectedEventComparison;
                row.matched and SequenceFunctions::includes(scopes, row.scope) and
                    SequenceFunctions::includes(expectedEvents, row.expected)
            } and scopes->forAll { in selected : ProtectedEventScope;
                selected.eventKinds->forAll { in kind : String;
                    findings->ControlFunctions::exists { in row : ProtectedEventComparison;
                        row.scope === selected and row.retained.eventKind == kind
                    }
                }
            };
        doc /* Compare the complete approved exercise across all selected sources.
            Declare the expected IDs and owner outcomes independently of receiver data.
            A single stream comparison can pass while other required sources remain
            uncovered. Check replay, SLA restoration and Control receipts separately. */
    }
    dependency <'HL-PL-EVENT-CAPTURE'> from ReviewProtectedEvents to ReviewStream;

    action def ReviewIndependentReceipt {
        ref action acceptance : HomelabTrustAndEvidenceContracts::AcceptEvidenceSubmission;
        in item pending : HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
        bind acceptance.submission = pending;
        in item reply[0..1] : HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;
        in attribute producer : String;
        in attribute authorizedScope : String;
        in attribute hostCount : Integer;
        in attribute voterCount : Integer;
        in attribute quorum : Integer;
        in attribute votersByHost : Integer[0..*] ordered nonunique;
        in attribute availableVotes : Integer;
        in attribute membershipVerified : Boolean;
        in attribute independentPath : Boolean;
        in attribute operationIndex : String;
        in attribute eventIndex : String;
        in attribute priorAcceptance : String;
        in attribute created : Boolean;
        in attribute readbackVerified : Boolean;
        in attribute terminalVerified : Boolean;
        in attribute mutationCount : Integer;
        in attribute recoverableOutcome : Boolean;
        in attribute durableState : Boolean;
        in attribute liveReplyVerified : Boolean;
        in attribute currentWitnessVerified : Boolean;
        attribute acceptanceIdentity : String = acceptance.assess.finding.record.acceptanceIdentity;
        out attribute mayIssue : Boolean =
            terminalVerified and acceptance.receiptEligible and
            ProtectedLoggingRequirements::ReceiptPlacement(hostCount, voterCount, quorum, votersByHost) and
            ProtectedLoggingRequirements::ReceiptQuorum(voterCount, quorum, availableVotes,
                membershipVerified, independentPath) and
            ProtectedLoggingRequirements::ReceiptCommitVisible(acceptanceIdentity, operationIndex,
                eventIndex, priorAcceptance, created, readbackVerified);
        out attribute mayAcknowledge : Boolean = ProtectedLoggingRequirements::TerminalReceiptVerified(
            pending, reply, producer, authorizedScope, acceptanceIdentity, terminalVerified,
            mutationCount, recoverableOutcome, durableState, mayIssue, liveReplyVerified,
            currentWitnessVerified);
        out attribute keepPending : Boolean = not mayAcknowledge;
        doc Authority /* Inspect the authenticated producer, server-authorized scope and
            canonical committed terminal outcome. Verify the independent authority,
            cluster and voting membership through the commit and current readback.
            Resolve both indexes to the same original and acceptance. A retry finds
            the prior acceptance at the authority even if the caller lost the reply.
            Reject conflicting reuse without modifying the original. */
        doc Owner /* Recover the exact outcome from the owner's durable change and
            pending evidence. Verify the live response against independent producer
            and scope configuration and a fresh authenticated state and protection
            witness. Preserve uncertain work. Investigate conflicts before any retry.
            No branch of this review reapplies the owner's mutation. */
    }
    action <'HL-FN-PL-RECEIPT'> reviewReceipt : ReviewIndependentReceipt {
        ref action :>> acceptance = HomelabTrustAndEvidenceContracts::acceptEvidence;
        bind hostCount = 'Independent receipt authority'.hostCount;
        bind voterCount = 'Independent receipt authority'.voterCount;
        bind quorum = 'Independent receipt authority'.quorum;
        bind votersByHost = 'Independent receipt authority'.votersByHost;
    }
    allocation <'HL-PL-RECEIPT-OWNER'> allocate reviewReceipt to ProtectedLoggingLogicalArchitecture::acknowledgingService;
    dependency <'HL-PL-RECEIPT-EXCHANGE'> from reviewReceipt
        to HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
    dependency <'HL-PL-RECEIPT-COMPLETION'> from reviewReceipt to HomelabRecoveryRequirements::controlAuditReceipt;

    action def ReviewSensitiveOutcome {
        in item effective : SensitiveOperation;
        ref action receipt[0..1] : ReviewIndependentReceipt;
        in attribute terminalKind : String;
        in attribute terminalDecision : String;
        in attribute committed : Boolean;
        in attribute refusalConfirmed : Boolean;
        in attribute effectVerified : Boolean;
        in attribute reconciliation : Boolean;
        attribute withdrawal : Boolean = effective.withdrawal;
        in attribute releaseCurrent : Boolean;
        attribute receiptVerified : Boolean =
            if receipt === null ? false else ProtectedLoggingRequirements::SensitiveReceiptBound(
                effective, terminalKind, terminalDecision, receipt.producer, receipt.mayAcknowledge);
        out attribute result : SensitiveResult = ProtectedLoggingRequirements::SensitiveDisposition(
            committed, refusalConfirmed, effectVerified, receiptVerified, reconciliation, withdrawal, releaseCurrent);
        out attribute mayRelease : Boolean = ProtectedLoggingRequirements::ReleasePermitted(result, withdrawal);
        out attribute denyWithdrawnAccess : Boolean =
            ProtectedLoggingRequirements::WithdrawalDenialRequired(committed, withdrawal);
        doc /* Establish commitment, refusal and actual effect at the enforcing owner.
            Match terminalKind from the verified terminal content. Recheck eligibility,
            validity and grant status immediately before first release. Reconciliation
            reads the original outcome and never repeats a mutation, signs again or
            returns usable credentials. Enforce a committed withdrawal immediately,
            even with a pending receipt. An unknown outcome requires investigation. */
    }
    action def ReviewSensitiveOperation {
        action outcome : ReviewSensitiveOutcome;
        in attribute testedPaths : String[0..*] ordered nonunique;
        in attribute bypassDenied : Boolean;
        in attribute evidenceCurrent : Boolean;
        in attribute recoveryChecked : Boolean;
        in attribute responseChecked : Boolean;
        out attribute qualified : Boolean = ProtectedLoggingRequirements::IngressVerified(
            outcome.effective, testedPaths, bypassDenied, evidenceCurrent, recoveryChecked, responseChecked) and
            outcome.result == SensitiveResult::success;
        doc /* One positive completion plus current evidence for every ingress. Verify
            refusal, uncertainty, withheld release, retry and expiry behavior separately.
            A blocked alternate route requires observed denial. A successful response on
            another route cannot cover a direct path or an older writer. */
    }
    action def ReviewSensitiveOperations {
        in item selected : SensitiveOperation[1..*] ordered nonunique;
        action trial[0..*] : ReviewSensitiveOperation;
        out attribute covered : Boolean =
            ProtectedLoggingRequirements::SensitiveSetMatches(selected, trial.outcome.effective) and
            trial->forAll { in finding : ReviewSensitiveOperation; finding.qualified };
        doc /* Enumerate operations and ingress independently of the trial results.
            Require one complete finding per unique kind under its approved producer.
            Any unassessed required owner, operation or route leaves the selection open. */
    }
    dependency <'HL-PL-SENSITIVE-EXCHANGE'> from ReviewSensitiveOutcome to ReviewIndependentReceipt;

    action def ReviewAuditContinuity {
        in item selected : SensitiveOperation;
        in attribute excludedVoter : String;
        in attribute testedPath : String;
        in attribute routeBlocked : Boolean;
        in attribute normalAcknowledgment : Boolean;
        in attribute survivingVotes : Integer;
        in attribute minorityVotes : Integer;
        in attribute restoredVotes : Integer;
        in attribute independentMembership : Boolean;
        in attribute newCommitVerified : Boolean;
        in attribute unavailableRefused : Boolean;
        in attribute originalRecovered : Boolean;
        in attribute mutations : Integer;
        in attribute replayReleased : Boolean;
        in attribute denialMaintained : Boolean;
        in attribute bypassDenied : Boolean;
        in attribute restoredWithinPlan : Boolean;
        out attribute passed : Boolean = excludedVoter != "" and
            ProtectedLoggingRequirements::AuditRouteVerified(
                selected, testedPath, routeBlocked, normalAcknowledgment) and
            ProtectedLoggingRequirements::AuditContinuity(
                selected, 'Independent receipt authority'.voterCount, 'Independent receipt authority'.quorum,
                survivingVotes, minorityVotes, restoredVotes, independentMembership, newCommitVerified,
                unavailableRefused, originalRecovered, mutations, replayReleased, denialMaintained,
                bypassDenied, restoredWithinPlan);
        doc /* Review every route independently. For a disabled path observe refusal.
            Exercise authority continuity on an enabled path of that same operation.
            Match the excluded identities against all selected voters. */
    }
    dependency from ReviewAuditContinuity to ReviewSensitiveOperations;
    dependency from ReviewAuditContinuity to reviewReceipt;

    action def ReviewEvidenceHandoff {
        ref action producer : AssessLoggingProducerHandoff;
        in attribute journalAccounted : Boolean;
        in attribute auditAccounted : Boolean;
        in attribute handoffReconciled : Boolean;
        in attribute noUncoveredInterval : Boolean;
        in attribute acceptedProtectionBoundary : Boolean;
        in attribute qualifyingCopyVerified : Boolean;
        in attribute releaseAuthorized : Boolean;
        out attribute covered : Boolean = HandoffCovered(producer.accepted, producer.localEvidenceRetained,
            journalAccounted, auditAccounted, handoffReconciled, noUncoveredInterval);
        out attribute mayTrimSource : Boolean = SourceReleaseAllowed(covered, acceptedProtectionBoundary,
            qualifyingCopyVerified, releaseAuthorized);
        doc Evidence /* Review one declared source scope and interval. Match the retained start,
            journal and audit ranges and cutover with the first receiver original. Locate
            readable early records in retained local custody or a verified export. Record
            missing or stale findings as false. New traffic alone cannot prove backfill. */
        doc Refusal /* On a gap preserve source state, identify the uncovered interval, recover
            or replay what remains and repeat the comparison. Hold trimming if a required
            copy is absent. Neither output authorizes an audit-required write. The original
            completion check keeps a committed issuance pending until its matching independent
            receipt qualifies. Reconcile the original operation without issuing again. */
    }
    action <'HL-FN-PL-HANDOFF'> reviewHandoff : ReviewEvidenceHandoff {
        ref action :>> producer = HomelabCertificateEnrollment::loggingHandoff;
    }
    allocation <'HL-PL-REVIEW-OWNER'> allocate reviewHandoff to HomelabLogicalArchitecture::context.Administrators;
    dependency <'HL-PL-ACCEPT-PRODUCER'> from reviewHandoff to HomelabCertificateEnrollment::loggingHandoff;
    dependency <'HL-PL-RELEASE-AUTHORITY'> from reviewHandoff to ProtectedLoggingLogicalArchitecture::retentionAuthority;
    dependency <'HL-PL-RELEASE-CHECKPOINT'> from reviewHandoff to ProtectedLoggingLogicalArchitecture::archive;
}
