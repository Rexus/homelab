package IdentityUseCases {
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
            Federate the identity. The consumer validates the identity and applies local policy.
            Withdraw that permission at each owner and recheck fresh and retained access. */
        doc Alternatives /* A person may still authenticate after leaving a group.
            Reject the old operation while preserving unrelated approved access.
            For departure disable the account and close the remaining access paths. */
    }
    dependency <'HL-IDENTITY-PUBLISHED-USE'> from manageHumanAccess to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-IDENTITY-WITHDRAWAL-USE'> from manageHumanAccess to IdentityFunctionalArchitecture::checkWithdrawal;

    use case <'HL-UC-IDENTITY-RECOVERY'> recoverHumanAccess : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective { doc /* Repair federation with independently authorized administrative access. */ }
        ref action assessment : IdentityFunctionalArchitecture::CheckIdentityRecovery =
            IdentityFunctionalArchitecture::checkIdentityRecovery;
        doc Scenario /* Use the retained administrative path when the directory or identity
            provider is unavailable. Recover the existing authority and service state.
            Recheck federation, continued refusals and restored protection under the approved plan. */
    }
    dependency <'HL-IDENTITY-RESTORE-USE'> from recoverHumanAccess to HomelabRecoveryRequirements::tier0Recovery;
}
