package IdentityRequirements {
    requirement <'HL-REQ-IDENTITY-ACCESS'> scopedIdentityAccess : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For a federated human operation the consuming service shall accept only
                its verified identity evidence and locally authorized scope. On withdrawal,
                the responsible owners shall close the withdrawn permission on fresh and
                retained access paths within their accepted revocation windows. */
        }
        doc Source /* docs/operations/04-identity.md at 0d56d44. Review when an issuer,
            client, entitlement, namespace, session policy or credential owner changes. */
    }
    dependency <'HL-IDENTITY-ACCESS-NEED'> from scopedIdentityAccess to IdentityUseCases::manageHumanAccess;
    dependency <'HL-IDENTITY-ACCESS-POLICY'> from scopedIdentityAccess to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-IDENTITY-ACCESS-TEST'> from scopedIdentityAccess to IdentityFunctionalArchitecture::ScopedDecision;
    dependency <'HL-IDENTITY-ACCESS-WITHDRAWAL'> from scopedIdentityAccess to IdentityFunctionalArchitecture::WithdrawalComplete;

    requirement <'HL-REQ-IDENTITY-WITHDRAWAL'> boundedWithdrawal : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For every affected access path the responsible owner shall demonstrate
                removal, refusal of new and retained authorization and termination of affected
                sessions by the deadline measured from the approved withdrawal decision.
                Verify unrelated authorized access remains available. Withhold acceptance
                for missing, stale, late, inconsistent or unaccounted evidence. */
        }
        doc Scope /* Owners approve nonnegative windows per path. Use the last observed
            required result, never a request timestamp or nominal credential expiry.
            Time recovery separately from the governing SLA's own start event. */
    }
    dependency <'HL-WITHDRAWAL-NEED'> from boundedWithdrawal to IdentityUseCases::withdrawHumanAccess;
    dependency <'HL-WITHDRAWAL-ACCESS'> from boundedWithdrawal to scopedIdentityAccess;
    dependency <'HL-WITHDRAWAL-CHECK'> from boundedWithdrawal to IdentityFunctionalArchitecture::checkWithdrawal;
    dependency <'HL-WITHDRAWAL-LOSS'> from boundedWithdrawal to independentIdentityRecovery;
    dependency <'HL-WITHDRAWAL-AUDIT'> from boundedWithdrawal
        to HomelabLogicalArchitecture::context::homelab::'Operations and recovery'::'Protected logging';

    requirement <'HL-REQ-IDENTITY-PASSWORDLESS'> passwordlessHumanAccess : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* After identity enrollment, interactive human authentication shall require
                passwordless multifactor proof bound to the named account. Verify a current
                enrolled credential, user presence and local user verification. Refuse an
                account password, stale proof or silent fallback when an authority fails.
                Maintain a separately enrolled spare in independent custody for each
                applicable account. */
        }
        doc Scope /* Apply separately to the ordinary identity and any privileged identity.
            Authenticator unlock is distinct from a login password. The same physical
            authenticator may hold separately enrolled credentials. */
    }
    dependency <'HL-IDENTITY-PASSWORDLESS-NEED'> from passwordlessHumanAccess to IdentityUseCases::manageHumanAccess;
    dependency <'HL-IDENTITY-PASSWORDLESS-ENROLL'> from passwordlessHumanAccess to IdentityUseCases::enrollHumanAuthenticator;
    dependency <'HL-IDENTITY-ENROLL-CHECK'> from passwordlessHumanAccess to IdentityFunctionalArchitecture::checkHumanEnrollment;
    dependency <'HL-IDENTITY-PASSWORDLESS-TEST'> from passwordlessHumanAccess
        to IdentityFunctionalArchitecture::HumanProofAccepted;

    requirement <'HL-REQ-IDENTITY-ISSUE'> deviceBoundHostCredentials : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Bind each ordinary account and immutable subject to an independently
                approved workstation and its non-exportable key. Issue or renew only
                after current passwordless sign-in, a fresh one-use proof of that key
                for this request and a current grant for the selected route. Issue one
                credential per required listener with one exact principal, approved
                source and role permissions. Bound validity by the approved short lifetime
                and remaining sign-in, device and grant validity. Refuse issuance on
                withdrawal, replay, inconsistent evidence or loss of required authority. */
        }
        doc Scope /* Issuance grants neither administrator access nor proof of listener
            admission. Terminate retained access separately under the withdrawal policy. */
    }
    dependency <'HL-ISSUE-NEED'> from deviceBoundHostCredentials to IdentityUseCases::obtainHostCredentials;
    dependency <'HL-ISSUE-FACTORS'> from deviceBoundHostCredentials to passwordlessHumanAccess;
    dependency <'HL-ISSUE-SCOPE'> from deviceBoundHostCredentials to scopedIdentityAccess;
    dependency <'HL-ISSUE-CHECK'> from deviceBoundHostCredentials to IdentityFunctionalArchitecture::checkWorkstationIssuance;

    requirement <'HL-REQ-IDENTITY-HOST'> controlledHostAdministration : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Permit interactive remote shell entry only to a named ordinary account
                from an approved enrolled client, with no password login. Require
                direct entry for Tier 2 and an authorized jump through the destination
                tier for Tier 1 and Tier 0.
                Deny direct interactive administrator and root login. The ordinary account
                shall have no privileged operation except a constrained account switch.
                At the destination require a current personal pairing, a grant for this
                resource and tier, and fresh administrator authentication using a distinct
                credential. Bind each fresh approval to one operation in the admitted
                session and consume it once. Permit only the complete approved executable
                and argument vector under the switched identity. Require a separate grant
                and another fresh approval after the switch for an unrestricted root shell
                or equivalent operation. Refuse elevation on missing, inconsistent, stale
                or withdrawn authorization. */
        }
        doc Scope /* The optional administrator identity is named <uid>_adm. Name matching
            alone grants nothing. Recheck effective authorization for each requested action
            and retain attributable findings for admission, switch, elevation and refusal.
            Machine automation and independent recovery have their own authorization. */
    }
    dependency <'HL-IDENTITY-HOST-NEED'> from controlledHostAdministration to IdentityUseCases::administerHost;
    dependency <'HL-IDENTITY-HOST-FACTORS'> from controlledHostAdministration to passwordlessHumanAccess;
    dependency <'HL-IDENTITY-HOST-ISSUE'> from controlledHostAdministration to deviceBoundHostCredentials;
    dependency <'HL-IDENTITY-HOST-POLICY'> from controlledHostAdministration to IdentityFunctionalArchitecture::checkHostAccess;
    dependency <'HL-IDENTITY-HOST-AUDIT'> from controlledHostAdministration
        to HomelabLogicalArchitecture::context::homelab::'Operations and recovery'::'Protected logging';

    requirement <'HL-REQ-ID-RECEIPTS'> accessReceipts : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall require durable owner state and a matching independent
                receipt before acknowledging each selected enrollment, issuance,
                privileged authorization and removal of access. Withhold unconfirmed
                privileges. Recheck validity before release. Reconciliation shall never
                release a credential, renew a grant, rerun a command or revive access.
                Block the affected access and continue withdrawal within its SLA even
                when the acknowledgment path is unavailable. */
        }
    }
    dependency from accessReceipts to IdentityUseCases::withdrawHumanAccess;
    dependency from accessReceipts to IdentityUseCases::administerHost;
    dependency from accessReceipts to IdentityFunctionalArchitecture::TargetRelease;
    dependency from accessReceipts to IdentityFunctionalArchitecture::ClosureConfirmed;
    dependency from accessReceipts to IdentityFunctionalArchitecture::WithdrawalAcknowledged;
    dependency from accessReceipts to accessEvents;
    dependency from accessReceipts to deviceBoundHostCredentials;
    dependency from accessReceipts to controlledHostAdministration;
    dependency from accessReceipts to boundedWithdrawal;
    dependency from accessReceipts to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency from accessReceipts to ProtectedLoggingUseCases::reconcileSensitiveOperations;

    requirement <'HL-REQ-ID-EVENTS'> accessEvents : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For each selected access path Homelab shall preserve attributable
                enrollment, local and federated authentication, host credential issuance,
                admission, approval, command authorization and withdrawal decisions.
                Include refusals and incomplete closure. Correlate each required event
                with the actual enforcing owner and the protected original in the
                approved stream. Exclude secrets, authentication proofs and raw command
                arguments. Withhold coverage for unresolved events or missing owners. */
        }
        doc Scope /* Keep person, session, resource and operation correlation under
            restricted access. Recording a result confers no grant, establishes no
            session termination and supplies no independent audit receipt. */
    }
    dependency <'HL-ID-EVENT-ACCESS'> from accessEvents to IdentityUseCases::manageHumanAccess;
    dependency <'HL-ID-EVENT-ENROLL'> from accessEvents to IdentityUseCases::enrollHumanAuthenticator;
    dependency <'HL-ID-EVENT-SSH'> from accessEvents to IdentityUseCases::obtainHostCredentials;
    dependency <'HL-ID-EVENT-HOST'> from accessEvents to IdentityUseCases::administerHost;
    dependency <'HL-ID-EVENT-CLOSE'> from accessEvents to IdentityUseCases::withdrawHumanAccess;
    dependency <'HL-ID-EVENT-INTAKE'> from accessEvents to ProtectedLoggingRequirements::producerContinuity;
    dependency <'HL-ID-EVENT-RECEIPT'> from accessEvents to HomelabRecoveryRequirements::controlAuditReceipt;

    requirement <'HL-REQ-IDENTITY-TRANSITION'> temporaryLocalAccess : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Until central identity is commissioned, any temporary local password
                shall belong to a named account, be at least 15 characters, independent
                across privilege levels and held in a private vault. Bound temporary grants
                to an approved scope and expiry. Preserve the ordinary remote entry and
                privileged switch restrictions. Never accept passwords for remote login.
                Complete handover only after testing replacement and recovery access and
                withdrawing temporary credentials, grants and sessions within policy. */
        }
        doc Scope /* This is an explicit commissioning phase. Central service failure,
            key loss or expiry shall never reopen this path. Keep values outside the model. */
    }
    dependency <'HL-IDENTITY-TRANSITION-NEED'> from temporaryLocalAccess to IdentityUseCases::transitionHostAccess;
    dependency <'HL-IDENTITY-TRANSITION-BOOTSTRAP'> from temporaryLocalAccess to BootstrapRequirements::qualifiedBootstrapAccess;
    dependency <'HL-IDENTITY-TRANSITION-CHECK'> from temporaryLocalAccess to IdentityFunctionalArchitecture::checkAccessTransition;
    dependency <'HL-IDENTITY-TRANSITION-EXPIRY'> from temporaryLocalAccess to IdentityFunctionalArchitecture::WithdrawalComplete;

    requirement <'HL-REQ-IDENTITY-RECOVERY'> independentIdentityRecovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* During federation loss Homelab shall retain independently authorized access
                to the hosting control plane. Restore the original authority and its selected
                protection under the approved SLA while preserving withdrawn permissions.
                For lost or expired authentication keys, recover through independently
                authorized means. Verify closure of every affected credential and session,
                replacement access and restored spare custody before closing the incident. */
        }
        doc Source /* docs/deployment/stage-05-identity/procedures/kubernetes-sso.md and
            docs/operations/04-identity.md at 0d56d44. Requalify after changing the hosting
            cluster, recovery identity, access route or recovery set. */
    }
    dependency <'HL-IDENTITY-RECOVERY-NEED'> from independentIdentityRecovery to IdentityUseCases::recoverHumanAccess;
    dependency <'HL-IDENTITY-RECOVERY-SLA'> from independentIdentityRecovery to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-IDENTITY-RECOVERY-CLUSTER'> from independentIdentityRecovery to KubernetesRequirements::independentAuthority;
    dependency <'HL-IDENTITY-RECOVERY-TEST'> from independentIdentityRecovery to IdentityFunctionalArchitecture::IndependentAccess;
    dependency <'HL-IDENTITY-RECOVERY-KEYS'> from independentIdentityRecovery to IdentityFunctionalArchitecture::checkCredentialRecovery;
}
