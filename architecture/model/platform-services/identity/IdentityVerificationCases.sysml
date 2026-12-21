package IdentityVerificationCases {
    private import HomelabLogicalArchitecture::context;
    private import HomelabLogicalArchitecture::Homelab;

    verification <'HL-VC-IDENTITY-FACTORS'> assessPasswordlessSignIn {
        subject system : Homelab = context.homelab;
        ref action enrollment : IdentityFunctionalArchitecture::CheckHumanEnrollment =
            IdentityFunctionalArchitecture::checkHumanEnrollment;
        objective { verify IdentityRequirements::passwordlessHumanAccess; }
        doc Method /* In authorized isolation correlate one ordinary account, client,
            credential registration and authentication challenge. Require successful
            passwordless proof with possession, presence and local user verification.
            Check the authenticator's unlock policy separately from server verification.
            Try a different account, missing verification, a stale assertion, an expired
            binding and password fallback. Withhold access on each. Check the same rules
            independently for a privileged account. Record only sanitized findings. */
        doc Commissioning /* Before activation verify supervised registration and
            recovery access. For the same ordinary person test primary and spare on the
            workstation at login and unlock, then at the selected web client in fresh
            sessions. Match local mappings, relying party and issuer to approved inputs.
            Check actual refusal of an unbound key, another user, an administrator,
            password-only access and direct grants. Recheck after a repeat apply and
            after rollback. A configuration readback cannot prove a hardware ceremony. */
    }
    dependency <'HL-VC-IDENTITY-FACTORS-PROOF'> from assessPasswordlessSignIn
        to IdentityFunctionalArchitecture::HumanProofAccepted;
    dependency <'HL-VC-IDENTITY-FACTORS-LOCAL'> from assessPasswordlessSignIn
        to IdentityProductArchitecture::'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f';
    dependency <'HL-VC-IDENTITY-FACTORS-WEB'> from assessPasswordlessSignIn
        to IdentityProductArchitecture::'Passwordless host access'::'Keycloak · user MFA';
    dependency <'HL-VAL-IDENTITY-HOST-ENROLL'> from validateHostAdministration to assessPasswordlessSignIn;
    verification <'HL-VC-IDENTITY-ACCESS'> assessIdentityAccess {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckIdentityAccess =
            IdentityFunctionalArchitecture::checkIdentityAccess;
        objective { verify IdentityRequirements::scopedIdentityAccess; }
        doc Method /* Compare the exact directory principal and issued group with a consumer's
            accepted issuer, audience, session, effective bindings and authorization result.
            Test the reader's approved namespace read and deny write, Secret read, another
            namespace and an unbound identity. Distinguish invalid identity evidence from
            authenticated refusal. A transport failure establishes neither verdict. */
        doc Withdrawal /* Revoke a disposable grant. Check effective bindings and retained
            sessions and tokens at every owner against its accepted delay. Exercise a fresh
            request for the retired operation and a still-authorized operation separately.
            A disabled account cannot stand in for testing stale access or selective withdrawal.
            Preserve independent recovery and sanitized audit evidence throughout. */
    }
    dependency <'HL-VC-IDENTITY-ACCESS-BINDING'> from assessIdentityAccess to IdentityProductArchitecture::controlHumanAccess;
    dependency <'HL-VC-IDENTITY-ACCESS-SERVICE'> from assessIdentityAccess to HomelabServiceAccess::assessPublishedServiceAccess;
    dependency <'HL-VC-IDENTITY-ACCESS-WITHDRAWAL'> from assessIdentityAccess to IdentityFunctionalArchitecture::checkWithdrawal;
    dependency <'HL-VC-IDENTITY-ACCESS-FACTORS'> from assessIdentityAccess to assessPasswordlessSignIn;

    verification <'HL-VC-IDENTITY-WITHDRAWAL'> assessWithdrawal {
        subject system : Homelab = context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckWithdrawal =
            IdentityFunctionalArchitecture::checkWithdrawal;
        objective { verify IdentityRequirements::boundedWithdrawal; }
        doc Scope /* Derive the affected owner and path set before examining results.
            Contrast a selective grant change with departure. Verify the untouched
            permission in the former case and an unrelated identity in both. Include
            every registration on a shared key, the device binding on workstation
            loss and each dependent consumer on authority loss. Reject partial coverage,
            a missing owner, duplicate records, mismatched revisions and stale reports. */
        doc Execution /* Observe fresh and retained refusal independently at the directory,
            provider, workstation, issuer, broker and affected consumers. Test pending
            challenges, issued certificates, diagnostics, switched accounts, active
            relays and target sessions. Confirm actual process and tunnel closure.
            A successful logout request or state deletion alone cannot establish closure. */
        doc Timing /* For each path compare immediate, exact, late and missing observations
            to its own approved decision and limit. Keep a proven miss after a retry.
            For losses compare service and protection milestones to the approved failure
            start. Verify independent recovery, spare custody and continued refusal.
            No isolated fixture establishes site coverage, SLA achievement or acceptance. */
    }
    dependency <'HL-VC-WITHDRAWAL-PRODUCT'> from assessWithdrawal
        to IdentityProductArchitecture::'Passwordless host access'::'Withdrawal coordinator';
    dependency <'HL-VC-WITHDRAWAL-ACCESS'> from assessWithdrawal to assessIdentityAccess;
    dependency <'HL-VC-WITHDRAWAL-HOST'> from assessWithdrawal to assessHostAccess;
    dependency <'HL-VC-WITHDRAWAL-RECOVERY'> from assessWithdrawal to assessCredentialRecovery;
    dependency <'HL-VC-WITHDRAWAL-EVIDENCE'> from assessWithdrawal
        to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;

    verification <'HL-VC-IDENTITY-ISSUE'> assessWorkstationIssuance {
        subject system : Homelab = context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckWorkstationIssuance =
            IdentityFunctionalArchitecture::checkWorkstationIssuance;
        objective { verify IdentityRequirements::deviceBoundHostCredentials; }
        doc Enrollment /* Match independent provenance and supervised device proof to the
            approved immutable subject and workstation. Reject a software copy, changed
            key, wrong subject, stale sign-in, expired grant and an unenrolled device.
            In an authorized fixture repeat a challenge concurrently and after restart.
            At most one request may obtain credentials. Verify the retained decision. */
        doc Issuance /* Compare the signed key, CA, unique serial, exact principal,
            source, permissions and expiry with the independent listener selection.
            Require one target for direct Tier 2 and a separate relay credential for
            Tier 1 or Tier 0. Verify each listener independently. Refuse mismatched
            roles, extra privileges, invalid signatures and partial sets. Shorten each
            limiting window in turn. At expiry require a new approved request. */
        doc Withdrawal /* Suspend the device before consuming a pending challenge.
            Prove denial of that request and renewal. Inspect revocation distribution
            and retained sessions independently. Restore under the approved SLA and
            requalify without reviving prior grants, serials or consumed challenges.
            Isolated signing cannot establish physical key custody or live admission. */
    }
    dependency <'HL-VC-ISSUE-PRODUCT'> from assessWorkstationIssuance
        to IdentityProductArchitecture::'Passwordless host access'::'Host access broker'::'Issuance decision';
    dependency <'HL-VC-ISSUE-CLIENT'> from assessWorkstationIssuance
        to IdentityProductArchitecture::'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Certificate client';
    dependency <'HL-VC-ISSUE-ENROLL'> from assessWorkstationIssuance to assessPasswordlessSignIn;
    dependency <'HL-VC-ISSUE-WITHDRAW'> from assessWorkstationIssuance to IdentityFunctionalArchitecture::checkWithdrawal;
    dependency <'HL-VC-ISSUE-RECOVERY'> from assessWorkstationIssuance to assessCredentialRecovery;
    dependency <'HL-VC-HOST-ISSUE'> from assessHostAccess to assessWorkstationIssuance;
    dependency <'HL-VAL-HOST-ISSUE'> from validateHostAdministration to assessWorkstationIssuance;

    verification <'HL-VC-IDENTITY-HOST'> assessHostAccess {
        subject system : Homelab = context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckHostAccess =
            IdentityFunctionalArchitecture::checkHostAccess;
        objective { verify IdentityRequirements::controlledHostAdministration; }
        doc Entry /* Observe the approved client, ordinary identity, destination and
            path at each enforcement point. Allow authorized direct Tier 2 access and
            destination-tier jump access to Tier 1 and Tier 0. Deny direct protected-tier
            access, the wrong jump, an unenrolled device, a password, administrator or
            root login. A connection failure alone cannot prove policy enforcement. */
        doc Switch /* Compare an ordinary user without a pair and an approved paired user.
            At the target verify the exact pairing, tier, resource, fresh proof and separate
            registration. Exercise two credentials on one physical device. Reject reused
            ordinary proof, another pair, a grant outside scope or a stale assertion.
            Try a different origin, a different session and two simultaneous completions
            of the same approval. Reject a substituted device, operation or verifier.
            Look for alternate transitions bypassing the constrained switch. */
        doc Elevation /* Under the switched identity demonstrate one permitted command and
            deny changed arguments, an unrelated command and shell-equivalent operations.
            For an independent unrestricted grant require fresh, one-use approval
            after the switch. Reject absent, replayed and expired approval. Withdraw the
            grant mid-session and check both fresh and retained access. Match each result
            to the original user, target and audit record within the approved window. */
        doc Execution /* Compare the effective command ID, protected executable, arguments
            and environment to independent owner policy. Reject extra arguments, a stale
            or changed session, a broader inherited grant and replay after restart.
            Check actual process identity and exit separately from a decision record.
            In the selected profile an approved unrestricted request remains an assessment
            only. Verify no executable root path. Full shell enforcement is unqualified. */
        doc Recovery /* On verifier or state loss withhold privileged operations. Use
            independent recovery under the Identity owner's SLA, reconcile withdrawals
            and consumed decisions, then requalify each affected target before reopening.
            Distinguish return of verification service from restored enforcement. */
    }
    dependency <'HL-VC-IDENTITY-HOST-PRODUCT'> from assessHostAccess
        to IdentityProductArchitecture::'Passwordless host access';
    dependency <'HL-VC-IDENTITY-HOST-FACTORS'> from assessHostAccess to assessPasswordlessSignIn;
    dependency <'HL-VC-HOST-ADMIN-RP'> from assessHostAccess
        to IdentityProductArchitecture::'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP';
    dependency <'HL-VC-HOST-GATE'> from assessHostAccess to IdentityProductArchitecture::TargetLinux::'Target authorization';
    dependency <'HL-VC-HOST-RECOVERY'> from assessHostAccess to assessCredentialRecovery;
    dependency <'HL-VC-IDENTITY-HOST-WITHDRAWAL'> from assessHostAccess to IdentityFunctionalArchitecture::checkWithdrawal;
    dependency <'HL-VC-IDENTITY-HOST-EVIDENCE'> from assessHostAccess
        to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;

    verification <'HL-VC-IDENTITY-TRANSITION'> assessAccessTransition {
        subject system : Homelab = context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckAccessTransition =
            IdentityFunctionalArchitecture::checkAccessTransition;
        objective { verify IdentityRequirements::temporaryLocalAccess; }
        doc Method /* Test named local access only during authorized commissioning. Compare
            14 and 15 character cases with disposable inputs. Refuse shared privilege
            secrets, missing private custody, expired approval, remote password or direct
            privileged login. Verify ordinary and privileged replacements and independent
            recovery before withdrawing temporary access. Check closure of old sessions,
            credentials and grants. Confirm denial during a later central identity outage. */
    }
    dependency <'HL-VC-IDENTITY-TRANSITION-START'> from assessAccessTransition
        to BootstrapVerificationCases::assessBootstrapAccess;
    dependency <'HL-VC-IDENTITY-TRANSITION-HOST'> from assessAccessTransition to assessHostAccess;

    verification <'HL-VC-IDENTITY-RECOVERY'> assessIdentityRecovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckIdentityRecovery =
            IdentityFunctionalArchitecture::checkIdentityRecovery;
        objective { verify IdentityRequirements::independentIdentityRecovery; }
        doc Method /* In authorized isolation independently exercise directory and provider
            loss. After cold start verify retained certificate-only access to the intended
            control plane directly and via the normal private endpoint. Reject the wrong
            cluster, unverified peer or reliance on an interactive federation plugin.
            Record authenticated operations separately from endpoint health. */
        doc Acceptance /* Recover the original directory and IdP database under the
            approved plan. Check authority continuity, group scope, replication, successful
            ordinary login, refused retired grants, protected records and both SLA milestones.
            No site recovery or authority acceptance follows from synthetic decisions. */
    }
    dependency <'HL-VC-IDENTITY-RECOVERY-BINDING'> from assessIdentityRecovery to IdentityProductArchitecture::controlHumanAccess;
    dependency <'HL-VC-IDENTITY-RECOVERY-API'> from assessIdentityRecovery to KubernetesVerificationCases::checkControl;
    dependency <'HL-VC-IDENTITY-RECOVERY-STATE'> from assessIdentityRecovery to HomelabRecoveryVerificationCases::assessTier0Recovery;
    dependency <'HL-VC-IDENTITY-RECOVERY-TIME'> from assessIdentityRecovery to HomelabRecoveryVerificationCases::assessFailureRestoration;

    verification <'HL-VC-IDENTITY-CREDENTIAL-RECOVERY'> assessCredentialRecovery {
        subject system : Homelab = context.homelab;
        ref action assessment : IdentityFunctionalArchitecture::CheckCredentialRecovery =
            IdentityFunctionalArchitecture::checkCredentialRecovery;
        objective { verify IdentityRequirements::independentIdentityRecovery; }
        doc Method /* Plan separate authorized trials for a lost device carrying both
            identities, an expired binding and an unavailable spare. Verify independent
            authority before replacing credentials. Require the original person's
            identity, closure of every affected registration and session and denial
            of retired privileges. Check a current replacement and separately enrolled
            spare with independent custody. Time service return and restored protection
            against the applicable plan. Synthetic examples cover decision rules only. */
    }
    dependency <'HL-VC-IDENTITY-KEY-SLA'> from assessCredentialRecovery
        to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-VC-IDENTITY-KEY-RESTORE'> from assessCredentialRecovery to assessIdentityRecovery;
    dependency <'HL-VC-IDENTITY-KEY-FACTORS'> from assessCredentialRecovery to assessPasswordlessSignIn;

    verification <'HL-VC-ID-RECEIPTS'> assessAccessReceipts {
        subject system : Homelab = context.homelab;
        objective { verify IdentityRequirements::accessReceipts; }
        doc Method /* Check every selected authority and entry route against independent
            observations. Require one outcome covering all issued SSH serials, including
            a jump when selected. Distinguish broker approval, target authorization
            and execution. Inspect each withdrawal owner separately. Exercise missing
            acknowledgments, partial signing, replay, expired grant, changed key, direct
            target access and unavailable voters. Observe denial and active session
            termination against the withdrawal SLA independently of receipt recovery. */
        doc Validation /* Ask an operator to resolve pending grants without obtaining
            new privileges and demonstrate containment despite a missing receipt.
            Record usability and recovery acceptance separately from the checks. */
    }
    verification def <'HL-VC-ID-TARGET-RECEIPTS'> assessTargetReceipts {
        subject system : Homelab = context.homelab;
        objective { verify IdentityRequirements::accessReceipts; }
        doc Method /* Exercise the paired switch and exact diagnostic independently.
            Require the current login, boot, subject, target, request and live proof.
            Interrupt each commit, lose replies, change the policy, close the session
            during witness review and replay approvals. Check that release occurs at
            most once and that root and alternate paths remain blocked. Compare
            actual process execution separately. Interrupt termination before and
            after logind. Require durable denial, exact scope and observed absence.
            Correlate a new live reply to the retained event without repeating the
            effect. Compare the first observation to the original SLA. Account for
            forwarding, sessions on other targets and eventual evidence recovery. */
        doc Validation /* Have the operator distinguish permission from execution
            and containment from confirmation during a receiver outage. Record
            their usability and recovery decision separately for each tier. */
    }
    dependency from assessTargetReceipts to assessAccessReceipts;
    dependency from assessTargetReceipts to IdentityFunctionalArchitecture::TargetRelease;
    dependency from assessTargetReceipts to IdentityFunctionalArchitecture::ClosureConfirmed;
    dependency from assessTargetReceipts to IdentityProductArchitecture::accessOperations::'Authorize target command';
    dependency from assessTargetReceipts to IdentityProductArchitecture::accessOperations::'Terminate active session';
    verification def <'HL-VC-ID-WITHDRAW-RECEIPTS'> assessWithdrawalReceipts {
        subject system : Homelab = context.homelab;
        objective { verify IdentityRequirements::accessReceipts; }
        doc Method /* Exercise an approved credential removal, user disablement and
            each online session removal independently. Match the durable realm mutation
            and administrator evidence. Refuse expiry alone, a different subject,
            rollback, missing rows, alternate writers and incomplete session coverage.
            On an enrolled workstation compare the previous and reduced roster at
            both login routes. Interrupt before and after the shared switch. Refuse
            staging alone, split routes, stale generation and a restored old selection.
            Lose a reply and continue another withdrawal. Check the original owner
            event and fresh matching proof. Reconcile without replay or reactivation.
            Verify denial at each consumer under its own original deadline. */
        doc Validation /* Have the operator explain which access is already closed,
            recover the outstanding evidence without a second change and identify any
            remaining access. Record their judgment independently of test verdicts. */
    }
    dependency from assessWithdrawalReceipts to assessAccessReceipts;
    dependency from assessWithdrawalReceipts to IdentityFunctionalArchitecture::WithdrawalAcknowledged;
    dependency from assessWithdrawalReceipts to IdentityProductArchitecture::accessOperations::'Remove realm access';
    dependency from assessWithdrawalReceipts to IdentityProductArchitecture::accessOperations::'Remove local sign-in';
    dependency from assessAccessReceipts to assessWorkstationIssuance;
    dependency from assessAccessReceipts to assessHostAccess;
    dependency from assessAccessReceipts to assessWithdrawal;
    dependency from assessAccessReceipts to ProtectedLoggingVerificationCases::assessSensitiveOperations;

    verification <'HL-VC-ID-EVENTS'> assessAccessEvents {
        subject system : Homelab = context.homelab;
        objective { verify IdentityRequirements::accessEvents; }
        doc Method /* Planned. From the approved exercise reconstruct each required decision
            independently of the received records. Trace an enrolled credential through
            local PAM and Keycloak sign-in, SSH issuance and actual listener admission.
            Compare the approval authority and the target's switch and command decisions.
            Include refusal, interrupted approval, withdrawal and per-path session closure.
            Match each owner, opaque ID, operation, result, timestamp and exact message
            against protected originals under the correct receiver binding. */
        doc Acceptance /* Check each selected owner and enforcing path. A staged mapping
            cannot demonstrate login. An issued SSH credential cannot demonstrate entry.
            A coordinator report cannot demonstrate downstream closure. Reject substituted,
            late, duplicated, missing or sensitive evidence. Keep uninstrumented paths
            visible even when an adjacent source passes. Assess actual authorization,
            withdrawal deadlines and any required receipt independently. */
    }
    dependency <'HL-VC-ID-EVENT-FUNCTION'> from assessAccessEvents to IdentityFunctionalArchitecture::reviewAccessEvents;
    dependency <'HL-VC-ID-EVENT-SOURCE'> from assessAccessEvents to ProtectedLoggingVerificationCases::assessProducerContinuity;
    dependency <'HL-VC-ID-EVENT-FACTORS'> from assessAccessEvents to assessPasswordlessSignIn;
    dependency <'HL-VC-ID-EVENT-ISSUE'> from assessAccessEvents to assessWorkstationIssuance;
    dependency <'HL-VC-ID-EVENT-HOST'> from assessAccessEvents to assessHostAccess;
    dependency <'HL-VC-ID-EVENT-WITHDRAW'> from assessAccessEvents to assessWithdrawal;
    dependency <'HL-VAL-ID-EVENTS'> from validateHostAdministration to assessAccessEvents;

    case <'HL-VAL-IDENTITY-ACCESS'> validateIdentityAccess {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner delegate and withdraw the intended access, and can the
                administrator restore ordinary access when federation is unavailable? */
        }
        doc Decision /* Ask the owner to explain an authenticated refusal, identify each
            remaining access path and judge the withdrawal delay. Ask the administrator
            to recover without a circular sign-in dependency. Record both decisions,
            limitations and evidence separately from requirement findings. */
    }
    dependency <'HL-VAL-IDENTITY-ACCESS-NEED'> from validateIdentityAccess to IdentityUseCases::manageHumanAccess;
    dependency <'HL-VAL-IDENTITY-RECOVERY-NEED'> from validateIdentityAccess to IdentityUseCases::recoverHumanAccess;
    dependency <'HL-VAL-IDENTITY-ACCESS-FINDINGS'> from validateIdentityAccess to assessIdentityAccess;
    dependency <'HL-VAL-IDENTITY-WITHDRAWAL-NEED'> from validateIdentityAccess to IdentityUseCases::withdrawHumanAccess;
    dependency <'HL-VAL-IDENTITY-WITHDRAWAL-RESULTS'> from validateIdentityAccess to assessWithdrawal;
    dependency <'HL-VAL-IDENTITY-RECOVERY-FINDINGS'> from validateIdentityAccess to assessIdentityRecovery;

    case <'HL-VAL-IDENTITY-HOST'> validateHostAdministration {
        subject system : Homelab = context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator = context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can one operator complete a bounded task and recover from loss while
                the owner can explain and withdraw every effective permission? */
        }
        doc Decision /* Walk the approved and refused routes, commissioning handover and
            loss of a shared device. Let the operator demonstrate which identity is active
            at each step and distinguish a diagnostic from an unrestricted request
            before approving it. Ask whether the device enrollment, credential refresh prompts
            and usable lifetime support the intended work on both direct and relayed
            paths. Ask the owner to judge usability, exposure, withdrawal delay,
            spare custody and recovery duties. Ask both roles to reconstruct a refused
            operation and identify any missing evidence without exposing credentials.
            Record both decisions and limitations separately from the technical findings. */
    }
    dependency <'HL-VAL-IDENTITY-HOST-NEED'> from validateHostAdministration to IdentityUseCases::administerHost;
    dependency <'HL-VAL-IDENTITY-HOST-FINDINGS'> from validateHostAdministration to assessHostAccess;
    dependency <'HL-VAL-IDENTITY-HOST-CUTOVER'> from validateHostAdministration to assessAccessTransition;
    dependency <'HL-VAL-IDENTITY-HOST-KEYS'> from validateHostAdministration to assessCredentialRecovery;
}
