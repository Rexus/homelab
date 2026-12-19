package IdentityVerificationCases {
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
    dependency <'HL-VAL-IDENTITY-RECOVERY-FINDINGS'> from validateIdentityAccess to assessIdentityRecovery;
}
