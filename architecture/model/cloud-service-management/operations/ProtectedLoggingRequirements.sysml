package ProtectedLoggingRequirements {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import ControlFunctions::forAll;
    private import ControlFunctions::select;
    private import HomelabCapabilityArchitecture::ProtectedLogging;

    requirement <'HL-REQ-PL-HANDOFF'> evidenceContinuity : SYSMOD::ExtendedRequirement {
        subject intake : ProtectedLogging;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Claim issuer evidence coverage only after reconciling the retained journal
                and application audit history through the first authenticated, in-scope
                original. Any missing record or unaccounted interval shall withhold coverage
                for that interval. Preserve available sources and report the gap. */
        }
        doc Basis /* Stage 2 First issuer evidence, Stage 3 Check one producer and
            HL-VC-TRUST-LOGGING. An accepted new stream can coexist with incomplete history. */
    }
    requirement <'HL-REQ-PL-CUSTODY'> protectOriginals : SYSMOD::ExtendedRequirement {
        subject intake : ProtectedLogging;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Preserve authenticated originals, scope and interpretation under separate
                retention authority. Releasing a source range requires verified coverage,
                the approved protection boundary, its qualified retained copies and authority
                to release that range. Producer and search privileges shall confer no authority
                to change originals, expire them or release sources. */
        }
        doc Basis /* ProtectedEvidenceArchive and the protected logging and retention guides.
            Release here concerns source trimming. Sender queue delivery, protected archive
            expiry and acknowledgment of a Control write have their own decisions. */
    }
    dependency <'HL-PL-CONTINUITY-NEED'> from evidenceContinuity to ProtectedLoggingUseCases::commissionEvidenceIntake;
    dependency <'HL-PL-EARLY-NEED'> from evidenceContinuity to CryptographicTrustRequirements::independentIssuer;
    dependency <'HL-PL-RECEIPT-NEED'> from evidenceContinuity to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-PL-CUSTODY-NEED'> from protectOriginals to ProtectedLoggingUseCases::preserveOriginals;
    dependency <'HL-PL-ARCHIVE-AUTHORITY'> from protectOriginals to HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive;

    requirement <'HL-REQ-PL-PRODUCER'> producerContinuity : SYSMOD::ExtendedRequirement {
        subject intake : ProtectedLogging;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Protected logging shall admit each declared stream only under its
                approved identity, origin and receiver scope. Prove capture from the
                selected source through the retained original for every required stream.
                Refuse undeclared or substituted sources. After interruption keep any
                unresolved range open until replay and duplicates are reconciled.
                Verify service and protection against the approved restoration plan. */
        }
        doc Basis /* ProtectedEvidenceArchive, Stage 3 producer selection and collection
            checks. This claim applies to the selected streams and observed interval.
            A valid TLS submission alone establishes neither source capture nor recovery. */
    }
    dependency <'HL-PL-PRODUCER-NEED'> from producerContinuity to ProtectedLoggingUseCases::qualifyProducer;
    dependency <'HL-PL-PRODUCER-INTAKE'> from producerContinuity to ProtectedLoggingLogicalArchitecture::ordinaryIntake;
    dependency <'HL-PL-PRODUCER-SLA'> from producerContinuity to HomelabRecoveryRequirements::failureRestoration;

    constraint def ExactIdentitySet {
        in requiredCount : Integer;
        in requiredNames : String[0..*] ordered nonunique;
        in observedNames : String[0..*] ordered nonunique;
        requiredCount >= 1 and SequenceFunctions::size(requiredNames) == requiredCount and
            SequenceFunctions::size(observedNames) == requiredCount and
            requiredNames->forAll { in name : String;
                name != "" and
                SequenceFunctions::size(requiredNames->select { in key : String; key == name }) == 1 and
                SequenceFunctions::includes(observedNames, name)
            }
    }
    constraint def <'HL-PL-STREAM-SET'> StreamSetCovered {
        in requiredStreamCount : Integer;
        in requiredNames : String[0..*] ordered nonunique;
        in observedNames : String[0..*] ordered nonunique;
        ExactIdentitySet(requiredStreamCount, requiredNames, observedNames)
    }

    item def ProtectedEventScope {
        ref part stream[0..1] : ProtectedLogProducerRealization::AuthenticatedRawLogProducer;
        attribute eventKinds : String[1..*] ordered nonunique;
        doc /* One selected producer and its required owner.operation pairs. An unassigned
            producer leaves this scope open. A shared stream does not authenticate the
            application that generated a message. Verify the origin separately. */
    }
    item def OwnerEvent {
        attribute eventId : String;
        attribute eventKind : String;
        attribute decision : String;
        attribute eventAt : Integer;
        attribute messageSHA256 : String;
        doc /* Approved comparison fields. Use an opaque event ID and the owner.operation
            pair. Compare the exact source message and the receiver's retained message.
            Map at to eventAt in UTC seconds. A witnessed mapping from a native record
            must preserve its source and meaning. Keep restricted correlation data
            separately. This identity does not qualify a durable operation receipt. */
    }
    constraint def <'HL-PL-EVENT-MATCH'> ProtectedEventMatched {
        in item scope : ProtectedEventScope;
        in item expected : OwnerEvent;
        in streamName : String;
        in eventId : String;
        in eventKind : String;
        in decision : String;
        in eventAt : Integer;
        in messageSHA256 : String;
        in reportedAt : Integer;
        in receivedAt : Integer;
        in observedAt : Integer;
        in bindingVerified : Boolean;
        in sanitized : Boolean;
        if scope.stream === null ? false else (
            bindingVerified and sanitized and streamName != "" and
            streamName == scope.stream.enrollment.streamName and
            eventId != "" and eventId == expected.eventId and
            eventKind != "" and eventKind == expected.eventKind and
            SequenceFunctions::includes(scope.eventKinds, eventKind) and
            decision != "" and decision == expected.decision and
            messageSHA256 != "" and messageSHA256 == expected.messageSHA256 and
            eventAt == expected.eventAt and eventAt > 0 and eventAt <= reportedAt and
            reportedAt <= receivedAt and receivedAt <= observedAt)
    }
    dependency <'HL-PL-EVENT-PRODUCER'> from ProtectedEventMatched to producerContinuity;

    constraint def <'HL-PL-STREAM-REPLAY'> StreamReconciled {
        in enrollmentAccepted : Boolean;
        in sourceVerified : Boolean;
        in unauthorizedRejected : Boolean;
        in queuePreserved : Boolean;
        in sourceDigest : String;
        in originalDigest : String;
        in gapFree : Boolean;
        in duplicatesAccounted : Boolean;
        in restorationMet : Boolean;
        enrollmentAccepted and sourceVerified and unauthorizedRejected and queuePreserved and
            sourceDigest != "" and sourceDigest == originalDigest and gapFree and
            duplicatesAccounted and restorationMet
    }
    dependency <'HL-PL-SET-CRITERIA'> from StreamSetCovered to producerContinuity;
    dependency <'HL-PL-REPLAY-CRITERIA'> from StreamReconciled to producerContinuity;

    constraint def <'HL-PL-RECEIPT-PLACEMENT'> ReceiptPlacement {
        in hostCount : Integer;
        in voterCount : Integer;
        in quorum : Integer;
        in votersByHost : Integer[0..*] ordered nonunique;
        PlatformConfiguration::SeparateVmPlacement(hostCount, voterCount, votersByHost) and
            PlatformConfiguration::OneHostQuorumPlacement(hostCount, voterCount, quorum, votersByHost)
    }
    constraint def <'HL-PL-RECEIPT-QUORUM'> ReceiptQuorum {
        in voterCount : Integer;
        in quorum : Integer;
        in availableVotes : Integer;
        in membershipVerified : Boolean;
        in independentPath : Boolean;
        membershipVerified and independentPath and
            PlatformConfiguration::QuorumRetained(voterCount, quorum, availableVotes)
    }
    constraint def <'HL-PL-RECEIPT-COMMIT'> ReceiptCommitVisible {
        in acceptanceIdentity : String;
        in operationIndex : String;
        in eventIndex : String;
        in priorAcceptance : String;
        in created : Boolean;
        in readbackVerified : Boolean;
        readbackVerified and acceptanceIdentity != "" and operationIndex == acceptanceIdentity and
            eventIndex == acceptanceIdentity and
            (if created ? priorAcceptance == "" else priorAcceptance == acceptanceIdentity)
    }
    constraint def <'HL-PL-RECEIPT-VERIFY'> TerminalReceiptVerified {
        in item pending : HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
        in item reply[0..1] : HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;
        in producer : String;
        in authorizedScope : String;
        in acceptanceIdentity : String;
        in terminalVerified : Boolean;
        in mutationCount : Integer;
        in recoverableOutcome : Boolean;
        in durableState : Boolean;
        in authorityVerified : Boolean;
        in liveReplyVerified : Boolean;
        in currentWitnessVerified : Boolean;
        terminalVerified and mutationCount == 1 and recoverableOutcome and
            pending.operationIdentity != "" and pending.eventIdentity != "" and pending.contentIdentity != "" and
            producer != "" and authorizedScope != "" and acceptanceIdentity != "" and
            pending.claimedProducerIdentity == producer and pending.claimedScopeIdentity == authorizedScope and
            (if reply === null ? false else (
                reply.receiptIdentity == acceptanceIdentity and
                HomelabRecoveryRequirements::AuditRequiredControlSuccess(
                    durableState, authorityVerified and liveReplyVerified and currentWitnessVerified,
                    pending.operationIdentity, pending.eventIdentity, pending.contentIdentity,
                    producer, authorizedScope, reply)))
    }
    dependency <'HL-PL-RECEIPT-INTENT'> from TerminalReceiptVerified to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-PL-RECEIPT-STATE'> from ReceiptPlacement to HomelabRecoveryRequirements::controlWriteDurability;

    item def SensitiveOperation {
        attribute producer : String;
        attribute kind : String;
        attribute decision : String;
        attribute ingressPaths : String[1..*] ordered nonunique;
        attribute withdrawal : Boolean;
        attribute requiredBlockedPaths : String[0..*] ordered nonunique;
        doc /* One owner-qualified operation kind with its approved producer and every
            path to the same mutation or success response. Include administrative,
            recovery and legacy routes. Multiple kinds may share one producer.
            Withdrawal requires continuing denial. Identify any reviewed route that
            must stay disabled even after a valid upstream approval. */
    }
    constraint def <'HL-PL-AUDIT-ROUTE'> AuditRouteVerified {
        in item operation : SensitiveOperation;
        in path : String;
        in blocked : Boolean;
        in acknowledged : Boolean;
        SequenceFunctions::includes(operation.ingressPaths, path) and
            (if SequenceFunctions::includes(operation.requiredBlockedPaths, path) ?
                blocked and not acknowledged else acknowledged and not blocked)
    }
    constraint def <'HL-PL-AUDIT-CONTINUITY'> AuditContinuity {
        in item operation : SensitiveOperation;
        in voterCount : Integer;
        in quorum : Integer;
        in survivors : Integer;
        in minority : Integer;
        in restored : Integer;
        in independentMembership : Boolean;
        in newCommitVerified : Boolean;
        in unavailableRefused : Boolean;
        in originalRecovered : Boolean;
        in mutations : Integer;
        in replayReleased : Boolean;
        in denialMaintained : Boolean;
        in bypassDenied : Boolean;
        in restoredWithinPlan : Boolean;
        doc /* One trial per excluded voter. During loss of majority also test a
            new submission and a read of a previously committed event. Recover
            the same receipt and both indexes with quorum and after full rejoin. */
        survivors == voterCount - 1 and
            ReceiptQuorum(voterCount, quorum, survivors, independentMembership, true) and
            newCommitVerified and minority >= 0 and minority < quorum and unavailableRefused and
            restored == voterCount and ReceiptQuorum(voterCount, quorum, restored, independentMembership, true) and
            originalRecovered and mutations == 1 and not replayReleased and
            (not operation.withdrawal or denialMaintained) and bypassDenied and restoredWithinPlan
    }
    constraint def <'HL-PL-SENSITIVE-SET'> SensitiveSetMatches {
        in item selected : SensitiveOperation[0..*] ordered nonunique;
        in item observed : SensitiveOperation[0..*] ordered nonunique;
        ExactIdentitySet(SequenceFunctions::size(selected), selected.kind, observed.kind) and
            selected->forAll { in scope : SensitiveOperation;
                scope.producer != "" and observed->ControlFunctions::exists { in row : SensitiveOperation;
                    row.kind == scope.kind and row.producer == scope.producer and
                    scope.decision != "" and row.decision == scope.decision and
                    ExactIdentitySet(SequenceFunctions::size(scope.ingressPaths), scope.ingressPaths, row.ingressPaths)
                }
            }
    }
    constraint def <'HL-PL-SENSITIVE-INGRESS'> IngressVerified {
        in item effective : SensitiveOperation;
        in testedPaths : String[0..*] ordered nonunique;
        in bypassDenied : Boolean;
        in evidenceCurrent : Boolean;
        in recoveryChecked : Boolean;
        in responseChecked : Boolean;
        ExactIdentitySet(SequenceFunctions::size(effective.ingressPaths), effective.ingressPaths, testedPaths) and
            bypassDenied and evidenceCurrent and recoveryChecked and responseChecked
    }
    constraint def <'HL-PL-SENSITIVE-BINDING'> SensitiveReceiptBound {
        in item effective : SensitiveOperation;
        in terminalKind : String;
        in terminalDecision : String;
        in producer : String;
        in mayAcknowledge : Boolean;
        mayAcknowledge and producer != "" and producer == effective.producer and
            terminalKind != "" and terminalKind == effective.kind and
            terminalDecision != "" and terminalDecision == effective.decision
    }
    enum def SensitiveResult {
        enum refused;
        enum uncertain;
        enum pending;
        enum evidenceOnly;
        enum success;
    }
    calc def <'HL-PL-SENSITIVE-RESULT'> SensitiveDisposition {
        in committed : Boolean;
        in refusalConfirmed : Boolean;
        in effectVerified : Boolean;
        in receiptVerified : Boolean;
        in reconciliation : Boolean;
        in withdrawal : Boolean;
        in releaseCurrent : Boolean;
        return result : SensitiveResult =
            if not committed ?
                (if refusalConfirmed ? SensitiveResult::refused else SensitiveResult::uncertain)
            else (if refusalConfirmed or not effectVerified or not receiptVerified ? SensitiveResult::pending
            else (if reconciliation or (not withdrawal and not releaseCurrent) ?
                SensitiveResult::evidenceOnly else SensitiveResult::success));
    }
    constraint def <'HL-PL-SENSITIVE-RELEASE'> ReleasePermitted {
        in disposition : SensitiveResult;
        in withdrawal : Boolean;
        disposition == SensitiveResult::success and not withdrawal
    }
    constraint def <'HL-PL-SENSITIVE-DENIAL'> WithdrawalDenialRequired {
        in committed : Boolean;
        in withdrawal : Boolean;
        committed and withdrawal
    }
    dependency <'HL-PL-SENSITIVE-DURABLE'> from SensitiveDisposition to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-PL-SENSITIVE-RECEIPT'> from SensitiveDisposition to TerminalReceiptVerified;

    constraint def <'HL-PL-HANDOFF-COVERED'> HandoffCovered {
        in producerAccepted : Boolean;
        in localEvidenceRetained : Boolean;
        in journalAccounted : Boolean;
        in auditAccounted : Boolean;
        in handoffReconciled : Boolean;
        in noUncoveredInterval : Boolean;
        producerAccepted and localEvidenceRetained and journalAccounted and auditAccounted and
            handoffReconciled and noUncoveredInterval
    }
    constraint def <'HL-PL-SOURCE-RELEASE'> SourceReleaseAllowed {
        in coverage : Boolean;
        in acceptedProtectionBoundary : Boolean;
        in qualifyingCopyVerified : Boolean;
        in releaseAuthorized : Boolean;
        coverage and acceptedProtectionBoundary and qualifyingCopyVerified and releaseAuthorized
    }
    dependency <'HL-PL-COVERAGE-CRITERIA'> from HandoffCovered to evidenceContinuity;
    dependency <'HL-PL-RELEASE-CRITERIA'> from SourceReleaseAllowed to protectOriginals;
}
