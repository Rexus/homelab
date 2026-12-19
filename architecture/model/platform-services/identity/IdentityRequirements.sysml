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

    requirement <'HL-REQ-IDENTITY-RECOVERY'> independentIdentityRecovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* During federation loss Homelab shall retain independently authorized access
                to the hosting control plane. Restore the original authority and its selected
                protection under the approved SLA while preserving withdrawn permissions. */
        }
        doc Source /* docs/deployment/stage-05-identity/procedures/kubernetes-sso.md and
            docs/operations/04-identity.md at 0d56d44. Requalify after changing the hosting
            cluster, recovery identity, access route or recovery set. */
    }
    dependency <'HL-IDENTITY-RECOVERY-NEED'> from independentIdentityRecovery to IdentityUseCases::recoverHumanAccess;
    dependency <'HL-IDENTITY-RECOVERY-SLA'> from independentIdentityRecovery to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-IDENTITY-RECOVERY-CLUSTER'> from independentIdentityRecovery to KubernetesRequirements::independentAuthority;
    dependency <'HL-IDENTITY-RECOVERY-TEST'> from independentIdentityRecovery to IdentityFunctionalArchitecture::IndependentAccess;
}
