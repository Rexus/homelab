package IdentityUseCases {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::ServiceOwner;
    private import HomelabLogicalArchitecture::context;

    use case <'HL-UC-IDENTITY-ACCESS'> manageHumanAccess : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Grant an approved human operation and withdraw it across the affected services. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckIdentityAccess =
            IdentityFunctionalArchitecture::checkIdentityAccess;
        doc Scenario /* Agree a principal, consuming authority, resource scope and operation.
            Authenticate the ordinary account using its current passwordless factors.
            Federate the identity. The consumer validates the identity and applies local policy.
            Withdraw that permission at each owner and recheck fresh and retained access. */
        doc Alternatives /* A person may still authenticate after leaving a group.
            Reject the old operation while preserving unrelated approved access.
            For departure disable the account and close the remaining access paths. */
        doc Evidence /* Trace each decision at its enforcing owner. Match a sanitized
            event from the approved producer to its protected original. Keep the
            identity mapping restricted to authorized investigators. Report which
            decisions remain unaccounted for when a source or receiver is unavailable. */
    }
    dependency <'HL-IDENTITY-PUBLISHED-USE'> from manageHumanAccess to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-IDENTITY-WITHDRAWAL-USE'> from manageHumanAccess to IdentityFunctionalArchitecture::checkWithdrawal;

    use case <'HL-UC-IDENTITY-WITHDRAWAL'> withdrawHumanAccess : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        actor owner : ServiceOwner = context.'Service owners';
        objective { doc /* Stop affected access within each owner's window and preserve unrelated access. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckWithdrawal =
            IdentityFunctionalArchitecture::checkWithdrawal;
        doc Scenario /* Record the approved decision and enumerate affected paths independently
            of execution results. Contact each responsible owner. Stop new access and renewal,
            invalidate prior credentials and pending approvals, terminate affected sessions,
            then demonstrate both fresh and retained refusal at each consumer.
            Correlate each owner's observed closure to the approved decision.
            A withdrawal request alone leaves termination unproven. Freeze the login
            and continue containment even when evidence delivery fails. Confirm the
            original closure against the target and its independent receipt. */
        doc Scope /* Remove a single grant without removing unrelated permissions. For departure
            close all of the person's accounts and delegated rights. For a lost authenticator
            find every local, ordinary and administrator registration on it. For a lost workstation
            include its device binding, credentials, relays and active target sessions.
            When an authority is lost withhold dependent access and use independent recovery. */
        doc Continuity /* Preserve an unaffected control path. After a loss, qualify restored
            service and protection against their separate milestones. Never renew a retired grant. */
    }
    dependency <'HL-WITHDRAWAL-SCOPE'> from withdrawHumanAccess to manageHumanAccess;
    dependency <'HL-WITHDRAWAL-HOST'> from withdrawHumanAccess to administerHost;
    dependency <'HL-WITHDRAWAL-REPAIR'> from withdrawHumanAccess to recoverHumanAccess;

    use case <'HL-UC-IDENTITY-ENROLL'> enrollHumanAuthenticator : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        actor owner : ServiceOwner = context.'Service owners';
        objective { doc /* Commission passwordless access without losing independent recovery. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckHumanEnrollment =
            IdentityFunctionalArchitecture::checkHumanEnrollment;
        doc Scenario /* Verify one ordinary directory identity and its client. Supervise
            registration of a personal key and separately held spare at each verifier.
            Stage workstation authentication and the selected browser client separately.
            Exercise both keys at both verifiers, prove refusal of invalid attempts,
            read back each active policy and preserve the operator's independent route. */
        doc Alternate /* On lost custody, stale mappings, failed proof or partial rollout,
            withhold handover. Restore the last reviewed configuration under independent
            authorization and check for retained sessions. Never substitute a registration
            from another verifier or infer administrator or SSH access from this ceremony. */
    }
    dependency <'HL-ENROLL-HUMAN-USE'> from manageHumanAccess to enrollHumanAuthenticator;
    dependency <'HL-ENROLL-HUMAN-RECOVERY'> from enrollHumanAuthenticator to recoverHumanAccess;

    use case <'HL-UC-IDENTITY-ISSUE'> obtainHostCredentials : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        actor owner : ServiceOwner = context.'Service owners';
        objective { doc /* Reach one authorized host from the enrolled workstation as the ordinary user. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckWorkstationIssuance =
            IdentityFunctionalArchitecture::checkWorkstationIssuance;
        doc Enrollment /* Independently review the named workstation, key provenance,
            ordinary account and immutable identity. Supervise proof of possession before
            accepting the device binding. The owner approves destinations separately. */
        doc Scenario /* Select a destination. Bind a fresh challenge to the workstation,
            ordinary user and requested route. Check the current sign-in, device and
            grant again before issuing a bounded credential for each required listener.
            Authenticate to the target independently of any relay. Repeat for renewal. */
        doc Replacement /* On loss or reassignment, withdraw the binding, refuse outstanding
            requests and prevent renewal. Close issued credentials and retained sessions
            separately. Re-enroll replacement hardware under independent authorization. */
    }
    dependency <'HL-ISSUE-ORDINARY'> from obtainHostCredentials to enrollHumanAuthenticator;
    dependency <'HL-ISSUE-REPLACEMENT'> from obtainHostCredentials to recoverHumanAccess;

    use case <'HL-UC-IDENTITY-HOST'> administerHost : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        actor owner : ServiceOwner = context.'Service owners';
        objective { doc /* Perform one approved host operation with attributable privilege. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckHostAccess =
            IdentityFunctionalArchitecture::checkHostAccess;
        doc Scenario /* Start as the ordinary user on an approved enrolled client.
            For Tier 1 or Tier 0 enter through the jump service of the destination tier.
            Authenticate only the ordinary account for remote login. At the target request
            the paired administrator account for this resource. The target checks the grant
            and requires fresh proof for that account. Authorize the requested command
            separately. Record the person, identities, target, grant and result.
            Reconcile the approval and target decision separately. A verified
            approval cannot establish that the authorized command actually ran.
            Withhold the transition until the target verifies its own receipt and
            rechecks the grant and session. A later receipt cannot start a task. */
        doc LimitedTask /* The owner permits one diagnostic on a lab target. The operator
            confirms the paired identity, target and task on the enrolled workstation.
            Complete the switch and run the diagnostic in the same admitted session.
            A second task requires a new decision. Leave the privileged context when done. */
        doc UnrestrictedTask /* Only an independently eligible administrator can seek an
            unrestricted shell. Confirm this distinct operation afresh after the switch.
            On loss of the authority or session refuse further transitions and invoke
            the owner's withdrawal and recovery procedure. */
        doc Refusal /* Without an administrator account the ordinary session still works.
            Reject a bypassed jump, direct privileged login, another person's account,
            a stale switch or a grant for another target. An unrestricted root shell needs
            its own authorization even when a command is permitted. */
    }
    dependency <'HL-IDENTITY-HOST-USER'> from administerHost to manageHumanAccess;
    dependency <'HL-IDENTITY-HOST-CREDENTIALS'> from administerHost to obtainHostCredentials;
    dependency <'HL-IDENTITY-HOST-ROLES'> from administerHost to IdentityLogicalArchitecture::hostAccess;

    use case <'HL-UC-IDENTITY-TRANSITION'> transitionHostAccess : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        objective { doc /* Commission named local access and retire it after proving its replacement. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckAccessTransition =
            IdentityFunctionalArchitecture::checkAccessTransition;
        doc Scenario /* Before central identity is ready, authorize named local accounts for
            the installation scope and record expiry. Keep recovery access independent.
            Prove the ordinary and privileged paths as applicable, withdraw the temporary
            grants and credentials, close sessions and check denial within the agreed window.
            An outage after handover cannot reactivate a commissioning account. */
    }
    dependency <'HL-IDENTITY-LOCAL-START'> from transitionHostAccess to BootstrapUseCases::prepareBootstrap;
    dependency <'HL-IDENTITY-LOCAL-RETURN'> from transitionHostAccess to administerHost;

    use case <'HL-UC-IDENTITY-RECOVERY'> recoverHumanAccess : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective { doc /* Repair federation with independently authorized administrative access. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckIdentityRecovery =
            IdentityFunctionalArchitecture::checkIdentityRecovery;
        ref action credentialReview : IdentityFunctionalArchitecture::CheckCredentialRecovery =
            IdentityFunctionalArchitecture::checkCredentialRecovery;
        doc Scenario /* Use the retained administrative path when the directory or identity
            provider is unavailable. Recover the existing authority and service state.
            Recheck federation, continued refusals and restored protection under the approved plan. */
        doc KeyLoss /* Report loss or expiry. Identify every affected account and credential,
            including both credentials if one device carried both. Use the separately
            enrolled spare or the independently authorized recovery process. Revoke lost
            bindings, close affected sessions and verify replacement and spare separately.
            Reject stale grants and expired credentials. Retain the audit trail and time
            service return and restored protection from the agreed incident start. */
    }
    dependency <'HL-IDENTITY-RESTORE-USE'> from recoverHumanAccess to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-IDENTITY-RESTORE-ACCESS'> from recoverHumanAccess
        to RecoveryAccessArchitecture::'Authorized recovery path';
}
