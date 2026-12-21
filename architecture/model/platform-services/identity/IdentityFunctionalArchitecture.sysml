package IdentityFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabRecoveryRequirements::RestorationVerdict;

    constraint def <'HL-ID-TARGET-RELEASE'> TargetRelease {
        in item operation : ProtectedLoggingRequirements::SensitiveOperation;
        in route : String;
        in committed : Boolean;
        in exactDecision : Boolean;
        in liveReceipt : Boolean;
        in currentSession : Boolean;
        in grantCurrent : Boolean;
        in firstUse : Boolean;
        in reconciliation : Boolean;
        doc /* Release is local to this invocation. Root remains assessment only.
            A recovered decision is evidence and carries no execution authority. */
        ProtectedLoggingRequirements::SensitiveReceiptBound(
            operation, "target.authorize", "authorized", "target", liveReceipt) and
        ProtectedLoggingRequirements::ReleasePermitted(
            ProtectedLoggingRequirements::SensitiveDisposition(
                committed, false, exactDecision, liveReceipt, reconciliation, false,
                (route == "switch" or route == "command") and currentSession and grantCurrent and firstUse), false)
    }
    constraint def <'HL-ID-TARGET-CLOSED'> ClosureConfirmed {
        in item operation : ProtectedLoggingRequirements::SensitiveOperation;
        in committed : Boolean;
        in originalRetained : Boolean;
        in frozen : Boolean;
        in exactScope : Boolean;
        in absent : Boolean;
        in liveReceipt : Boolean;
        doc /* Recheck the original observation and current absence. Reconciliation
            can confirm this fact without triggering another external effect. */
        ProtectedLoggingRequirements::SensitiveReceiptBound(
            operation, "session.terminate", "terminated", "target", liveReceipt) and
        ProtectedLoggingRequirements::SensitiveDisposition(
            committed, false, originalRetained and frozen and exactScope and absent,
            liveReceipt, false, true, false) == ProtectedLoggingRequirements::SensitiveResult::success
    }
    dependency from checkHostAccess to TargetRelease;
    dependency from checkWithdrawal to ClosureConfirmed;

    constraint def <'HL-ID-WITHDRAW-ORIGINAL'> WithdrawalAcknowledged {
        in item operation : ProtectedLoggingRequirements::SensitiveOperation;
        in producer : String;
        in kind : String;
        in ownerCommitted : Boolean;
        in originalRetained : Boolean;
        in exactScope : Boolean;
        in currentDenial : Boolean;
        in attributed : Boolean;
        in liveReceipt : Boolean;
        in reconciliation : Boolean;
        doc /* Apply separately to every approved effect. An unrelated expiry is not
            proof of logout. Activation requires both sign-in routes on one generation.
            Measure containment from the original decision even if proof is pending. */
        ProtectedLoggingRequirements::SensitiveReceiptBound(
            operation, kind, "withdrawn", producer, liveReceipt) and
        ProtectedLoggingRequirements::SensitiveDisposition(
            ownerCommitted, false, originalRetained and exactScope and currentDenial and attributed,
            liveReceipt, reconciliation, true, false) == ProtectedLoggingRequirements::SensitiveResult::success
    }
    dependency from WithdrawalAcknowledged to IdentityRequirements::accessReceipts;
    dependency from checkWithdrawal to WithdrawalAcknowledged;

    constraint def <'HL-IDENTITY-PROOF'> HumanProofAccepted {
        in accountBound : Boolean;
        in credentialCurrent : Boolean;
        in passwordless : Boolean;
        in userPresent : Boolean;
        in userVerified : Boolean;
        accountBound and credentialCurrent and passwordless and userPresent and userVerified
    }
    item def HumanProof {
        attribute verifiedAccount : String;
        attribute credentialId : String;
        attribute accountBound : Boolean;
        attribute credentialCurrent : Boolean;
        attribute passwordless : Boolean;
        attribute userPresent : Boolean;
        attribute userVerified : Boolean;
        attribute accepted : Boolean = verifiedAccount != "" and credentialId != "" and HumanProofAccepted(
            accountBound, credentialCurrent, passwordless, userPresent, userVerified);
        doc /* One verified assertion for this account and attempt. Compare opaque
            registration identities, never private material or physical device IDs. */
    }
    item def FederatedProof specializes HumanProof {
        ref item authentication : HomelabServiceAccess::IdentityResult;
    }

    constraint def <'HL-ENROLL-PAIR-CHECK'> EnrolledPairAccepted {
        in ordinaryId : String;
        in verifierId : String;
        in primaryId : String;
        in spareId : String;
        in distinctDevicesVerified : Boolean;
        in spareSeparatelyHeld : Boolean;
        in registrationsApproved : Boolean;
        in primaryWorks : Boolean;
        in spareWorks : Boolean;
        in policyReadBack : Boolean;
        in bypassRefused : Boolean;
        ordinaryId != "" and verifierId != "" and primaryId != "" and spareId != "" and
            primaryId != spareId and distinctDevicesVerified and spareSeparatelyHeld and
            registrationsApproved and primaryWorks and spareWorks and policyReadBack and bypassRefused
    }
    item def EnrollmentEvidence {
        attribute ordinaryId : String;
        attribute verifierId : String;
        item primaryProof : HumanProof;
        item spareProof : HumanProof;
        attribute distinctDevicesVerified : Boolean;
        attribute spareSeparatelyHeld : Boolean;
        attribute registrationsApproved : Boolean;
        attribute policyReadBack : Boolean;
        attribute bypassRefused : Boolean;
        attribute qualified : Boolean = EnrolledPairAccepted(ordinaryId, verifierId,
            primaryProof.credentialId, spareProof.credentialId, distinctDevicesVerified,
            spareSeparatelyHeld, registrationsApproved,
            primaryProof.accepted and primaryProof.verifiedAccount == ordinaryId,
            spareProof.accepted and spareProof.verifiedAccount == ordinaryId,
            policyReadBack, bypassRefused);
        doc /* One verifier and one ordinary person. Resolve local and federated handles
            to the same immutable directory identity. Distinct registration records
            cannot establish possession of two devices or physical custody. */
    }
    constraint def <'HL-ENROLL-BOTH-CHECK'> HumanEnrollmentAccepted {
        in localId : String;
        in federatedId : String;
        in localVerifier : String;
        in webVerifier : String;
        in workstationReady : Boolean;
        in browserReady : Boolean;
        in ordinaryOnly : Boolean;
        in recoveryVerified : Boolean;
        localId != "" and localId == federatedId and localVerifier != "" and webVerifier != "" and
            localVerifier != webVerifier and workstationReady and browserReady and ordinaryOnly and recoveryVerified
    }
    action def CheckHumanEnrollment {
        in item workstation : EnrollmentEvidence;
        in item browser : EnrollmentEvidence;
        in attribute ordinaryOnly : Boolean;
        in attribute recoveryVerified : Boolean;
        out attribute passed : Boolean = HumanEnrollmentAccepted(
            workstation.ordinaryId, browser.ordinaryId, workstation.verifierId,
            browser.verifierId, workstation.qualified, browser.qualified, ordinaryOnly, recoveryVerified);
        doc /* Both verifiers must qualify separately. A device approval, realm policy,
            client binding or successful local unlock in isolation cannot qualify this handover. */
    }
    action <'HL-FN-IDENTITY-ENROLL'> checkHumanEnrollment : CheckHumanEnrollment;

    constraint def <'HL-IDENTITY-HOST-ENTRY'> HostEntryAllowed {
        in ordinaryAccount : Boolean;
        in authenticated : Boolean;
        in approvedEnrolledClient : Boolean;
        in destinationPermitted : Boolean;
        in destinationTier : TierKind;
        in viaJump : Boolean;
        in jumpTier : TierKind;
        in jumpAuthorized : Boolean;
        ordinaryAccount and authenticated and approvedEnrolledClient and destinationPermitted and
            (if destinationTier == TierKind::tier2 ? not viaJump
                else viaJump and jumpAuthorized and jumpTier == destinationTier)
    }
    constraint def <'HL-ISSUE-DEVICE-CHECK'> WorkstationApproved {
        in uid : String;
        in boundUid : String;
        in subjectId : String;
        in boundSubject : String;
        in signingKey : String;
        in boundKey : String;
        in provenanceReviewed : Boolean;
        in deviceCurrent : Boolean;
        in proofVerified : Boolean;
        in consumedOnce : Boolean;
        in challengeAgeSeconds : Integer;
        in challengeLimitSeconds : Integer;
        uid != "" and uid != "root" and uid == boundUid and
            subjectId != "" and subjectId == boundSubject and signingKey != "" and signingKey == boundKey and
            provenanceReviewed and deviceCurrent and proofVerified and consumedOnce and
            challengeAgeSeconds >= 0 and challengeAgeSeconds < challengeLimitSeconds
    }
    constraint def <'HL-ISSUE-WINDOW-CHECK'> CredentialWindow {
        in lifetimeSeconds : Integer;
        in policyLimitSeconds : Integer;
        in sessionRemainingSeconds : Integer;
        in deviceRemainingSeconds : Integer;
        in grantRemainingSeconds : Integer;
        lifetimeSeconds > 0 and lifetimeSeconds <= policyLimitSeconds and
            lifetimeSeconds <= sessionRemainingSeconds and lifetimeSeconds <= deviceRemainingSeconds and
            lifetimeSeconds <= grantRemainingSeconds
    }
    constraint def <'HL-ISSUE-LISTENERS-CHECK'> ListenerCredentialsMatch {
        in viaJump : Boolean;
        in targetCount : Integer;
        in relayCount : Integer;
        in exactPrincipals : Boolean;
        in sourcesMatched : Boolean;
        in permissionsMatched : Boolean;
        targetCount == 1 and relayCount == (if viaJump ? 1 else 0) and
            exactPrincipals and sourcesMatched and permissionsMatched
    }
    item def WorkstationBinding {
        attribute uid : String;
        attribute subjectId : String;
        attribute keyId : String;
        attribute provenanceReviewed : Boolean;
        attribute deviceCurrent : Boolean;
        attribute remainingSeconds : Integer;
        doc /* One independently approved immutable subject, ordinary login, workstation
            and key. Proof of key possession alone cannot establish hardware provenance. */
    }
    action def CheckWorkstationIssuance {
        in item deviceBinding : WorkstationBinding;
        in item signIn : FederatedProof;
        in attribute uid : String;
        in attribute subjectId : String;
        in attribute ordinaryAccount : Boolean;
        in attribute sessionCurrent : Boolean;
        in attribute signingKey : String;
        in attribute boundProofVerified : Boolean;
        in attribute consumedOnce : Boolean;
        in attribute challengeAgeSeconds : Integer;
        in attribute challengeLimitSeconds : Integer;
        in attribute grantCurrentForTarget : Boolean;
        in attribute destinationTier : TierKind;
        in attribute viaJump : Boolean;
        in attribute jumpTier : TierKind;
        in attribute jumpAuthorized : Boolean;
        in attribute lifetimeSeconds : Integer;
        in attribute policyLimitSeconds : Integer;
        in attribute sessionRemainingSeconds : Integer;
        in attribute grantRemainingSeconds : Integer;
        in attribute targetCount : Integer;
        in attribute relayCount : Integer;
        in attribute exactPrincipals : Boolean;
        in attribute sourcesMatched : Boolean;
        in attribute permissionsMatched : Boolean;
        out attribute deviceAccepted : Boolean = WorkstationApproved(uid, deviceBinding.uid,
            subjectId, deviceBinding.subjectId, signingKey, deviceBinding.keyId, deviceBinding.provenanceReviewed,
            deviceBinding.deviceCurrent, boundProofVerified, consumedOnce, challengeAgeSeconds, challengeLimitSeconds);
        out attribute mayIssue : Boolean = HostEntryAllowed(ordinaryAccount,
            sessionCurrent and signIn.accepted and signIn.verifiedAccount == uid,
            deviceAccepted, grantCurrentForTarget, destinationTier, viaJump, jumpTier, jumpAuthorized) and
            CredentialWindow(lifetimeSeconds, policyLimitSeconds, sessionRemainingSeconds,
                deviceBinding.remainingSeconds, grantRemainingSeconds) and
            ListenerCredentialsMatch(viaJump, targetCount, relayCount, exactPrincipals,
                sourcesMatched, permissionsMatched);
        doc /* Compare the verified issuer, audience, session and immutable subject with
            the enrolled person. Bind the key challenge to this person, device and exact
            request. Recheck all remaining times at issuance. Compare the candidate set
            against independent listener policy before release. Admission is a later check. */
    }
    action <'HL-FN-IDENTITY-ISSUE'> checkWorkstationIssuance : CheckWorkstationIssuance;
    dependency <'HL-ISSUE-ENROLLED'> from checkWorkstationIssuance to checkHumanEnrollment;
    dependency <'HL-ISSUE-WITHDRAWN'> from checkWorkstationIssuance to checkWithdrawal;

    constraint def <'HL-IDENTITY-PAIRED-GRANT'> PairedGrantMatches {
        in uid : String;
        in requestedAccount : String;
        in grantedAccount : String;
        in resourceId : String;
        in grantedResource : String;
        in destinationTier : TierKind;
        in grantedTier : TierKind;
        in pairingCurrent : Boolean;
        in grantCurrent : Boolean;
        uid != "" and uid != "root" and requestedAccount == (uid + "_adm") and
            requestedAccount == grantedAccount and resourceId != "" and resourceId == grantedResource and
            destinationTier == grantedTier and pairingCurrent and grantCurrent
    }
    constraint def <'HL-IDENTITY-HOST-SWITCH'> AccountSwitchAllowed {
        in ordinarySession : Boolean;
        in scopeMatched : Boolean;
        in constrainedSwitch : Boolean;
        in freshAtTarget : Boolean;
        in adminProofAccepted : Boolean;
        in ordinaryCredential : String;
        in adminCredential : String;
        ordinarySession and scopeMatched and constrainedSwitch and freshAtTarget and adminProofAccepted and
            ordinaryCredential != "" and adminCredential != "" and ordinaryCredential != adminCredential
    }
    constraint def <'HL-IDENTITY-HOST-ELEVATION'> PrivilegedActionAllowed {
        in switched : Boolean;
        in actingAsAdministrator : Boolean;
        in grantStillCurrent : Boolean;
        in unrestricted : Boolean;
        in exactCommandGranted : Boolean;
        in rootShellGranted : Boolean;
        in freshShellApproval : Boolean;
        switched and actingAsAdministrator and grantStillCurrent and
            (if unrestricted ? rootShellGranted and freshShellApproval else exactCommandGranted)
    }
    constraint def <'HL-IDENTITY-BOUND-APPROVAL'> ApprovalMatches {
        in sessionId : String;
        in verifiedSession : String;
        in operationId : String;
        in verifiedOperation : String;
        in nonce : String;
        in earlierNonce : String;
        in authenticatedExchange : Boolean;
        in consumedOnce : Boolean;
        in ageSeconds : Integer;
        in limitSeconds : Integer;
        sessionId != "" and sessionId == verifiedSession and
            operationId != "" and operationId == verifiedOperation and
            nonce != "" and earlierNonce != "" and nonce != earlierNonce and
            authenticatedExchange and consumedOnce and ageSeconds >= 0 and ageSeconds < limitSeconds
    }
    constraint def <'HL-IDENTITY-COMMAND-CHECK'> CommandMatches {
        in commandId : String;
        in grantedCommand : String;
        in vectorId : String;
        in approvedVector : String;
        in protectedExecution : Boolean;
        in limitedOperation : Boolean;
        commandId != "" and commandId == grantedCommand and vectorId != "" and
            vectorId == approvedVector and protectedExecution and limitedOperation
    }
    item def AdministratorApproval {
        item proof : HumanProof;
        attribute verifiedSession : String;
        attribute verifiedOperation : String;
        attribute nonce : String;
        attribute authenticatedExchange : Boolean;
        attribute consumedOnce : Boolean;
        attribute ageSeconds : Integer;
        attribute limitSeconds : Integer;
        doc /* The verifier authenticates an operation covering both identities, device,
            destination, tier, purpose and current policy. Check the expected relying party,
            origin, approved hardware registration, PIN policy, presence and user verification
            independently. A verifier flag alone cannot establish the activation method. */
    }
    item def AdministrativeAttempt {
        attribute requestedAccount : String;
        attribute grantedAccount : String;
        attribute grantedResource : String;
        attribute grantedTier : TierKind;
        attribute pairingCurrent : Boolean;
        attribute grantCurrent : Boolean;
        attribute constrainedSwitch : Boolean;
        attribute sessionId : String;
        attribute loginNonce : String;
        attribute admittedSessionCurrent : Boolean;
        attribute switchOperation : String;
        item switchApproval : AdministratorApproval;
        attribute freshAtTarget : Boolean = ApprovalMatches(sessionId, switchApproval.verifiedSession,
            switchOperation, switchApproval.verifiedOperation, switchApproval.nonce, loginNonce,
            switchApproval.authenticatedExchange, switchApproval.consumedOnce,
            switchApproval.ageSeconds, switchApproval.limitSeconds);
        attribute actingAsAdministrator : Boolean;
        attribute grantStillCurrent : Boolean;
        attribute operationConsumedOnce : Boolean;
        attribute unrestricted : Boolean;
        attribute commandId : String;
        attribute grantedCommand : String;
        attribute vectorId : String;
        attribute approvedVector : String;
        attribute protectedExecution : Boolean;
        attribute limitedOperation : Boolean;
        attribute exactCommandGranted : Boolean = CommandMatches(commandId, grantedCommand,
            vectorId, approvedVector, protectedExecution, limitedOperation);
        attribute rootShellGranted : Boolean;
        attribute shellOperation : String;
        attribute approvedAfterSwitch : Boolean;
        item shellApproval[0..1] : AdministratorApproval;
        attribute freshShellApproval : Boolean = if shellApproval === null ? false else
            approvedAfterSwitch and shellOperation != switchOperation and shellApproval.nonce != loginNonce and
            shellApproval.proof.accepted and shellApproval.proof.verifiedAccount == requestedAccount and
            shellApproval.proof.credentialId == switchApproval.proof.credentialId and
            ApprovalMatches(sessionId, shellApproval.verifiedSession, shellOperation,
                shellApproval.verifiedOperation, shellApproval.nonce, switchApproval.nonce,
                shellApproval.authenticatedExchange, shellApproval.consumedOnce,
                shellApproval.ageSeconds, shellApproval.limitSeconds);
        doc /* Compare the requested account with an independently authorized pairing.
            The destination verifies the fresh proof for that account and refuses a
            replayed ordinary or jump assertion. Recheck the same account, grant,
            resource and tier at elevation. Classify shell-equivalent requests as
            unrestricted. Verify a new one-use proof of the paired credential for that
            exact unrestricted request after the switch. Compare the complete ordered
            executable and argument vector against its protected catalog entry, never
            a joined shell string. Empty command handles grant no command. */
    }
    action def CheckHostAccess {
        in attribute uid : String;
        in attribute ordinaryAccount : Boolean;
        in item ordinaryProof : HumanProof;
        in attribute approvedEnrolledClient : Boolean;
        in attribute destinationPermitted : Boolean;
        in attribute resourceId : String;
        in attribute destinationTier : TierKind;
        in attribute viaJump : Boolean;
        in attribute jumpTier : TierKind;
        in attribute jumpAuthorized : Boolean;
        in item attempt[0..1] : AdministrativeAttempt;
        out attribute mayEnter : Boolean = uid != "" and uid != "root" and resourceId != "" and
            HostEntryAllowed(ordinaryAccount, ordinaryProof.accepted and ordinaryProof.verifiedAccount == uid,
                approvedEnrolledClient,
                destinationPermitted, destinationTier, viaJump, jumpTier, jumpAuthorized);
        out attribute maySwitch : Boolean = if attempt === null ? false else
            AccountSwitchAllowed(mayEnter and attempt.admittedSessionCurrent,
                PairedGrantMatches(uid, attempt.requestedAccount,
                attempt.grantedAccount, resourceId, attempt.grantedResource, destinationTier,
                attempt.grantedTier, attempt.pairingCurrent, attempt.grantCurrent),
                attempt.constrainedSwitch, attempt.freshAtTarget,
                attempt.switchApproval.proof.accepted and
                    attempt.switchApproval.proof.verifiedAccount == attempt.requestedAccount,
                ordinaryProof.credentialId, attempt.switchApproval.proof.credentialId);
        out attribute mayElevate : Boolean = if attempt === null ? false else
            PrivilegedActionAllowed(maySwitch, attempt.actingAsAdministrator,
                attempt.grantStillCurrent and attempt.operationConsumedOnce,
                attempt.unrestricted, attempt.exactCommandGranted, attempt.rootShellGranted,
                attempt.freshShellApproval);
        doc /* Normal enrolled path. The destination classifies the requested remote account.
            Both privileged account types fail ordinaryAccount. Use the actual observed
            route. For a direct Tier 2 request the unused jump fields confer no rights.
            No administrative request is needed for routine work. */
    }
    action <'HL-FN-IDENTITY-HOST'> checkHostAccess : CheckHostAccess;
    dependency <'HL-IDENTITY-HOST-ADMISSION'> from checkHostAccess to checkWorkstationIssuance;
    dependency <'HL-IDENTITY-HOST-REVOCATION'> from checkHostAccess to checkWithdrawal;

    constraint def <'HL-IDENTITY-DECISION'> ScopedDecision {
        in attribute authenticated : Boolean;
        in attribute identityAccepted : Boolean;
        in attribute scopeGranted : Boolean;
        in attribute operationPermitted : Boolean;
        in attribute observedSuccess : Boolean;
        doc /* One admitted route, one correlated principal, target, resource and operation.
            Derive the expected scope independently from the approved entitlement.
            A failed request alone cannot establish denial by the intended authority. */
        operationPermitted == (authenticated and identityAccepted and scopeGranted) and
            observedSuccess == operationPermitted
    }

    constraint def <'HL-IDENTITY-WITHDRAWAL'> WithdrawalComplete {
        in attribute ownersAccountedFor : Boolean;
        in attribute grantRemoved : Boolean;
        in attribute freshDenied : Boolean;
        in attribute priorSessionsClosed : Boolean;
        in attribute priorCredentialsClosed : Boolean;
        in attribute delaySeconds : Integer;
        in attribute limitSeconds : Integer;
        doc /* Measure the last confirmed loss of this permission from the approved withdrawal.
            Every independent access path must be covered or explicitly inapplicable. */
        ownersAccountedFor and grantRemoved and freshDenied and priorSessionsClosed and
            priorCredentialsClosed and delaySeconds >= 0 and delaySeconds <= limitSeconds
    }

    constraint def <'HL-IDENTITY-INDEPENDENT-ACCESS'> IndependentAccess {
        in attribute federationUnavailable : Boolean;
        in attribute originalAuthority : Boolean;
        in attribute independentCredential : Boolean;
        in attribute directAccess : Boolean;
        in attribute normalEndpointAccess : Boolean;
        in attribute oldGrantsDenied : Boolean;
        federationUnavailable and originalAuthority and independentCredential and
            directAccess and normalEndpointAccess and oldGrantsDenied
    }

    action def CheckIdentityAccess {
        in item operationDecision : HomelabServiceAccess::OperationPermission;
        in item proof[0..1] : FederatedProof;
        in attribute expectedScope : Boolean;
        in attribute observedSuccess : Boolean;
        in attribute decisionObserved : Boolean;
        out attribute passed : Boolean = decisionObserved and
            (if operationDecision.identity.authentication.authenticated ?
                (if proof === null ? false else
                    proof.authentication === operationDecision.identity.authentication and proof.accepted) else true) and
            operationDecision.request === operationDecision.identity.request and
            operationDecision.request === operationDecision.identity.authentication.authentication.request and
            ScopedDecision(operationDecision.identity.authentication.authenticated,
                operationDecision.identity.accepted, expectedScope, operationDecision.permitted, observedSuccess);
        doc /* Compare a complete consumer decision with the independent entitlement.
            Exercise the valid sign-in with and without a matching role separately.
            A refusal before a consumer decision must be assessed at its actual boundary. */
    }
    action <'HL-FN-IDENTITY-ACCESS'> checkIdentityAccess : CheckIdentityAccess;

    enum def WithdrawalReason {
        enum keyLoss;
        enum deviceLoss;
        enum grantWithdrawal;
        enum departure;
        enum authorityLoss;
    }
    calc def <'HL-IDENTITY-PATH-VERDICT'> WithdrawalVerdict {
        in ownerId : String;
        in reportingOwner : String;
        in approved : Boolean;
        in limitSeconds : Integer;
        in decisionAt : Integer;
        in lastObservedAt : Integer;
        in asOf : Integer;
        in verified : Boolean;
        in stillOutstanding : Boolean;
        in priorMiss : Boolean;
        attribute elapsed : Integer = lastObservedAt - decisionAt;
        attribute observationValid : Boolean = lastObservedAt >= decisionAt and lastObservedAt <= asOf;
        return result : RestorationVerdict = HomelabRecoveryRequirements::MilestoneVerdict(
            approved and ownerId != "" and ownerId == reportingOwner, limitSeconds,
            verified and observationValid, elapsed, stillOutstanding and observationValid,
            elapsed, priorMiss);
        doc /* Use the last confirmation of the required effects. Count an outstanding
            path only through the last positive observation, never through an unobserved
            interval. Keep a known miss even after closure. All timestamps use seconds
            on the same clock. Missing observations set neither evidence flag. */
    }
    constraint def <'HL-IDENTITY-WITHDRAWAL-COVERAGE'> WithdrawalCoverage {
        in reason : WithdrawalReason;
        in expectedCount : Integer;
        in observedCount : Integer;
        in exactOwnerPaths : Boolean;
        in unrelatedAccessVerified : Boolean;
        in selectedAccessPreserved : Boolean;
        in allPersonalAccessRemoved : Boolean;
        expectedCount > 0 and expectedCount == observedCount and exactOwnerPaths and
            unrelatedAccessVerified and
            (if reason == WithdrawalReason::departure ? allPersonalAccessRemoved
             else (if reason == WithdrawalReason::grantWithdrawal ?
                selectedAccessPreserved and not allPersonalAccessRemoved else true))
    }
    item def WithdrawalWindow {
        attribute pathId : String;
        attribute ownerId : String;
        attribute limitSeconds : Integer;
        attribute approved : Boolean;
        doc /* Each owner supplies the approved limit independently of observed results. */
    }
    item def WithdrawalFinding {
        ref item window : WithdrawalWindow;
        attribute pathId : String;
        attribute reportingOwner : String;
        attribute currentEvidence : Boolean;
        attribute lastObservedAt : Integer;
        attribute stillOutstanding : Boolean;
        attribute priorMiss : Boolean;
        attribute grantRemoved : Boolean;
        attribute freshDenied : Boolean;
        attribute priorSessionsClosed : Boolean;
        attribute priorCredentialsClosed : Boolean;
        attribute effectsVerified : Boolean = grantRemoved and freshDenied and priorSessionsClosed and priorCredentialsClosed;
        doc /* One path, owner, subject and approved decision. Retain the identity of
            the enforcing authority and evidence for each effect. Resolve applicability
            independently. No response is evidence of neither refusal nor continued access. */
    }
    action def CheckWithdrawal {
        in attribute reason : WithdrawalReason;
        in attribute decisionAt : Integer;
        in attribute asOf : Integer;
        in item windows[1..*] : WithdrawalWindow;
        in item findings[0..*] : WithdrawalFinding;
        in attribute exactOwnerPaths : Boolean;
        in attribute unrelatedAccessVerified : Boolean;
        in attribute selectedAccessPreserved : Boolean;
        in attribute allPersonalAccessRemoved : Boolean;
        out attribute covered : Boolean = WithdrawalCoverage(reason, SequenceFunctions::size(windows),
            SequenceFunctions::size(findings), exactOwnerPaths, unrelatedAccessVerified,
            selectedAccessPreserved, allPersonalAccessRemoved);
        out attribute observedClosed : Boolean = covered and findings->ControlFunctions::forAll {
            in row : WithdrawalFinding;
            row.pathId != "" and row.pathId == row.window.pathId and row.currentEvidence and
            row.window.ownerId != "" and row.window.ownerId == row.reportingOwner and
            row.effectsVerified and not row.stillOutstanding and
            row.lastObservedAt >= decisionAt and row.lastObservedAt <= asOf
        };
        out attribute passed : Boolean = observedClosed and findings->ControlFunctions::forAll {
            in row : WithdrawalFinding;
            WithdrawalVerdict(row.window.ownerId, row.reportingOwner, row.window.approved,
                row.window.limitSeconds, decisionAt, row.lastObservedAt, asOf, row.effectsVerified,
                row.stillOutstanding, row.priorMiss) == RestorationVerdict::met and
            WithdrawalComplete(exactOwnerPaths, row.grantRemoved, row.freshDenied, row.priorSessionsClosed,
                row.priorCredentialsClosed, row.lastObservedAt - decisionAt, row.window.limitSeconds)
        };
        doc /* Compare independent owner and path identities one to one, rejecting
            duplicate, missing and extra rows even if counts match. For selective
            withdrawal preserve the person's remaining grants. For departure check
            another unaffected person. This verdict covers closure only. */
    }
    action <'HL-FN-IDENTITY-WITHDRAWAL'> checkWithdrawal : CheckWithdrawal;

    action <'HL-FN-ID-EVENTS'> reviewAccessEvents : ProtectedLoggingFunctionalArchitecture::ReviewProtectedEvents {
        in item :>> scopes = IdentityProductArchitecture::'Access lifecycle evidence'.scopes;
        doc /* Derive the expected decisions from the selected account, device, route,
            command grant and affected withdrawal paths. Reconcile linked attempts by
            opaque event ID with separately held owner context. Keep an unobserved
            decision open even if the remaining path succeeded. */
    }
    dependency <'HL-ID-EVENT-REGISTRATION'> from reviewAccessEvents to checkHumanEnrollment;
    dependency <'HL-ID-EVENT-LOGIN'> from reviewAccessEvents to checkIdentityAccess;
    dependency <'HL-ID-EVENT-CREDENTIAL'> from reviewAccessEvents to checkWorkstationIssuance;
    dependency <'HL-ID-EVENT-OPERATION'> from reviewAccessEvents to checkHostAccess;
    dependency <'HL-ID-EVENT-WITHDRAWAL'> from reviewAccessEvents to checkWithdrawal;
    dependency <'HL-ID-EVENT-REVIEW'> from reviewAccessEvents to IdentityRequirements::accessEvents;

    constraint def <'HL-IDENTITY-TEMPORARY'> TemporaryLocalAllowed {
        in commissioning : Boolean;
        in namedAndInScope : Boolean;
        in beforeExpiry : Boolean;
        in passwordLength : Integer;
        in separatePerPrivilege : Boolean;
        in privateVault : Boolean;
        in entryRestrictionsEnforced : Boolean;
        commissioning and namedAndInScope and beforeExpiry and passwordLength >= 15 and
            separatePerPrivilege and privateVault and entryRestrictionsEnforced
    }
    constraint def <'HL-IDENTITY-TRANSITION'> TransitionComplete {
        in managedAccessVerified : Boolean;
        in independentAccessVerified : Boolean;
        in temporaryAccessClosed : Boolean;
        managedAccessVerified and independentAccessVerified and temporaryAccessClosed
    }
    action def CheckAccessTransition {
        in attribute commissioning : Boolean;
        in attribute namedAndInScope : Boolean;
        in attribute beforeExpiry : Boolean;
        in attribute passwordLength : Integer;
        in attribute separatePerPrivilege : Boolean;
        in attribute privateVault : Boolean;
        in attribute entryRestrictionsEnforced : Boolean;
        in attribute managedAccessVerified : Boolean;
        in attribute independentAccessVerified : Boolean;
        in attribute temporaryAccessClosed : Boolean;
        out attribute localUsePermitted : Boolean = TemporaryLocalAllowed(
            commissioning, namedAndInScope, beforeExpiry, passwordLength, separatePerPrivilege,
            privateVault, entryRestrictionsEnforced);
        out attribute transitioned : Boolean = not commissioning and TransitionComplete(
            managedAccessVerified, independentAccessVerified, temporaryAccessClosed);
        doc /* Assess one named pre-enrollment secret and its withdrawal. Verify remote
            entry remains key-only, ordinary and routed to the intended destination.
            Use the approved lifecycle phase, never the reachability of the directory.
            Record credential lengths as findings without collecting passwords. */
    }
    action <'HL-FN-IDENTITY-TRANSITION'> checkAccessTransition : CheckAccessTransition {
        in attribute :>> temporaryAccessClosed = checkWithdrawal.passed;
    }

    constraint def <'HL-IDENTITY-KEY-RECOVERY'> CredentialRecoveryComplete {
        in independentlyAuthorized : Boolean;
        in affectedBindingsClosed : Boolean;
        in replacementVerified : Boolean;
        in currentSpareSeparatelyEnrolled : Boolean;
        in spareIndependentlyHeld : Boolean;
        in oldAccessDenied : Boolean;
        independentlyAuthorized and affectedBindingsClosed and replacementVerified and
            currentSpareSeparatelyEnrolled and spareIndependentlyHeld and oldAccessDenied
    }
    action def CheckCredentialRecovery {
        in item plan : HomelabRecoveryRequirements::FailureRestorationPlan;
        in attribute planApproved : Boolean;
        in attribute independentlyAuthorized : Boolean;
        in attribute affectedBindingsClosed : Boolean;
        in attribute replacementVerified : Boolean;
        in attribute currentSpareSeparatelyEnrolled : Boolean;
        in attribute spareIndependentlyHeld : Boolean;
        in attribute oldAccessDenied : Boolean;
        in attribute serviceElapsedSeconds : Integer;
        in attribute protectionElapsedSeconds : Integer;
        out attribute protectionRestored : Boolean = CredentialRecoveryComplete(
            independentlyAuthorized, affectedBindingsClosed, replacementVerified,
            currentSpareSeparatelyEnrolled, spareIndependentlyHeld, oldAccessDenied);
        out attribute passed : Boolean = HomelabRecoveryRequirements::MeetsRestorationSla(
            HomelabRecoveryRequirements::PlanReady(planApproved, plan),
            replacementVerified, protectionRestored, serviceElapsedSeconds, protectionElapsedSeconds, plan.sla);
        doc /* Recover without the missing credential. Check every affected binding and
            session against the withdrawal rule. A working replacement alone cannot close
            the incident. Measure both milestones against the applicable approved plan. */
    }
    action <'HL-FN-IDENTITY-CREDENTIAL-RECOVERY'> checkCredentialRecovery : CheckCredentialRecovery;
    bind checkCredentialRecovery.affectedBindingsClosed = checkWithdrawal.observedClosed;
    dependency <'HL-IDENTITY-KEY-CLOSURE'> from checkCredentialRecovery to checkWithdrawal;
    dependency <'HL-IDENTITY-RECOVERY-MILESTONES'> from checkCredentialRecovery
        to HomelabRecoveryRequirements::AssessRestoration;

    action def CheckIdentityRecovery {
        in item plan : HomelabRecoveryRequirements::FailureRestorationPlan;
        in attribute planApproved : Boolean;
        in attribute federationUnavailable : Boolean;
        in attribute originalAuthority : Boolean;
        in attribute independentCredential : Boolean;
        in attribute directAccess : Boolean;
        in attribute normalEndpointAccess : Boolean;
        in attribute oldGrantsDenied : Boolean;
        in attribute federationRestored : Boolean;
        in attribute protectionRestored : Boolean;
        in attribute serviceElapsedSeconds : Integer;
        in attribute protectionElapsedSeconds : Integer;
        out attribute passed : Boolean = IndependentAccess(federationUnavailable, originalAuthority,
            independentCredential, directAccess, normalEndpointAccess, oldGrantsDenied) and
            HomelabRecoveryRequirements::MeetsRestorationSla(
                HomelabRecoveryRequirements::PlanReady(planApproved, plan),
                federationRestored, protectionRestored, serviceElapsedSeconds, protectionElapsedSeconds,
                plan.sla);
        doc /* Direct and normal administrative access are checked during the outage.
            After repair, retest ordinary access and revoked permissions. Qualify service
            restoration and the selected replication and recovery protection separately. */
    }
    action <'HL-FN-IDENTITY-RECOVERY'> checkIdentityRecovery : CheckIdentityRecovery;
    dependency <'HL-IDENTITY-AUTHORITY-MILESTONES'> from checkIdentityRecovery
        to HomelabRecoveryRequirements::AssessRestoration;
}
