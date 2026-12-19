package IdentityLogicalArchitecture {
    part def <'HL-IDENTITY-ACCESS-ROLES'> FederatedAccess {
        ref part directoryAuthority : HomelabCapabilityArchitecture::DirectoryAuthority;
        ref part federation : HomelabCapabilityArchitecture::IdentityProvider;
        ref part operator : HomelabLogicalArchitecture::Administrator;
        ref part clients : HomelabLogicalArchitecture::ExternalClients;
        dependency <'HL-IDENTITY-ACCESS-LOGIN'> from clients to federation;
        doc /* The directory owns account status and group data. The provider authenticates.
            Each consumer retains local permissions and its own session and token lifetimes.
            The operator needs independent access to restore these authorities. */
    }
    dependency <'HL-IDENTITY-ACCESS-ROLES-NEED'> from FederatedAccess to IdentityRequirements::scopedIdentityAccess;
    dependency <'HL-IDENTITY-RECOVERY-ROLES-NEED'> from FederatedAccess to IdentityRequirements::independentIdentityRecovery;
    dependency <'HL-IDENTITY-APPLICATION-DECISION'> from IdentityFunctionalArchitecture::checkIdentityAccess
        to HomelabServiceAccess::serviceAccess::authorize;
    dependency <'HL-IDENTITY-LOCAL-WITHDRAWAL'> from IdentityFunctionalArchitecture::checkWithdrawal
        to HomelabServiceAccess::serviceAccess::validate;
}
