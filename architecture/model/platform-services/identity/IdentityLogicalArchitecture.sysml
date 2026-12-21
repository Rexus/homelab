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
    part <'HL-IDENTITY-HOST-RESPONSIBILITIES'> hostAccess : FederatedAccess {
        ref part :>> directoryAuthority = HomelabLogicalArchitecture::context.homelab.Identity.Directory;
        ref part :>> federation = HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
        ref part :>> operator = HomelabLogicalArchitecture::context.Administrators;
        ref part :>> clients = HomelabLogicalArchitecture::context.Clients;
        part deviceAdmission;
        part hostCredentialIssuance;
        part scopedAuthority {
            part administratorVerification;
        }
        part destinationControl {
            part sessionCustody;
            part operationAuthorization;
            dependency from operationAuthorization to sessionCustody;
            dependency from operationAuthorization to ProtectedLoggingLogicalArchitecture::acknowledgingService;
            dependency from sessionCustody to ProtectedLoggingLogicalArchitecture::acknowledgingService;
        }
        part commissioningControl;
        part credentialCustody;
        part enrollmentControl;
        part withdrawalControl;
        dependency from withdrawalControl to directoryAuthority;
        dependency from withdrawalControl to federation;
        dependency from withdrawalControl to enrollmentControl;
        dependency from withdrawalControl to hostCredentialIssuance;
        dependency from withdrawalControl to scopedAuthority;
        dependency from withdrawalControl to destinationControl;
        dependency from withdrawalControl to ProtectedLoggingLogicalArchitecture::archive;
        dependency from withdrawalControl to HomelabServiceAccess::serviceAccessBoundary;
        dependency from credentialCustody to withdrawalControl;
        dependency from enrollmentControl to credentialCustody;
        dependency from enrollmentControl to directoryAuthority;
        dependency from enrollmentControl to federation;
        dependency from enrollmentControl to ProtectedLoggingLogicalArchitecture::ordinaryIntake;
        dependency from federation to ProtectedLoggingLogicalArchitecture::ordinaryIntake;
        dependency from scopedAuthority::administratorVerification to ProtectedLoggingLogicalArchitecture::ordinaryIntake;
        dependency from commissioningControl to enrollmentControl;
        dependency from deviceAdmission to federation;
        dependency from deviceAdmission to enrollmentControl;
        dependency from hostCredentialIssuance to deviceAdmission;
        dependency from hostCredentialIssuance to scopedAuthority;
        dependency from hostCredentialIssuance to credentialCustody;
        dependency from hostCredentialIssuance to ProtectedLoggingLogicalArchitecture::archive;
        dependency from destinationControl to hostCredentialIssuance;
        dependency from scopedAuthority to directoryAuthority;
        dependency from destinationControl to deviceAdmission;
        dependency from destinationControl to scopedAuthority;
        dependency from scopedAuthority::administratorVerification to enrollmentControl;
        dependency from scopedAuthority::administratorVerification to deviceAdmission;
        dependency from destinationControl::operationAuthorization to scopedAuthority::administratorVerification;
        dependency from destinationControl::operationAuthorization to IdentityRequirements::controlledHostAdministration;
        dependency from destinationControl to ProtectedLoggingLogicalArchitecture::archive;
        dependency from commissioningControl to BootstrapProductArchitecture::'Bootstrap execution host realization';
        dependency from commissioningControl to HomelabLogicalArchitecture::context::'Management computer';
        dependency from credentialCustody to RecoveryAccessArchitecture::'Authorized recovery path';
        doc /* One person can have many independent resource grants. A route grants no
            operation. The destination mediates every local transition and records the
            original person. Commissioning and recovery have separate entry conditions. */
    }
    allocation <'HL-IDENTITY-HOST-ENFORCER'> allocate IdentityFunctionalArchitecture::checkHostAccess
        to hostAccess.destinationControl;
    allocation <'HL-IDENTITY-ENROLL-ENFORCER'> allocate IdentityFunctionalArchitecture::checkHumanEnrollment
        to hostAccess.enrollmentControl;
    allocation <'HL-IDENTITY-ISSUE-ENFORCER'> allocate IdentityFunctionalArchitecture::checkWorkstationIssuance
        to hostAccess.hostCredentialIssuance;
    allocation <'HL-IDENTITY-TRANSITION-ENFORCER'> allocate IdentityFunctionalArchitecture::checkAccessTransition
        to hostAccess.commissioningControl;
    allocation <'HL-IDENTITY-RECOVERY-ENFORCER'> allocate IdentityFunctionalArchitecture::checkCredentialRecovery
        to hostAccess.credentialCustody;
    allocation <'HL-IDENTITY-WITHDRAWAL-ENFORCER'> allocate IdentityFunctionalArchitecture::checkWithdrawal
        to hostAccess.withdrawalControl;
    allocation <'HL-ID-EVENT-REVIEWER'> allocate IdentityFunctionalArchitecture::reviewAccessEvents
        to ProtectedLoggingLogicalArchitecture::sourceOwner;
    dependency <'HL-IDENTITY-ACCESS-ROLES-NEED'> from FederatedAccess to IdentityRequirements::scopedIdentityAccess;
    dependency <'HL-IDENTITY-RECOVERY-ROLES-NEED'> from FederatedAccess to IdentityRequirements::independentIdentityRecovery;
    dependency <'HL-IDENTITY-APPLICATION-DECISION'> from IdentityFunctionalArchitecture::checkIdentityAccess
        to HomelabServiceAccess::serviceAccess::authorize;
    dependency <'HL-IDENTITY-LOCAL-WITHDRAWAL'> from IdentityFunctionalArchitecture::checkWithdrawal
        to HomelabServiceAccess::serviceAccess::validate;
}
