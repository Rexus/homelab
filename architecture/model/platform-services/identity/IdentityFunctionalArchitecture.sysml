package IdentityFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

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
        in attribute expectedScope : Boolean;
        in attribute observedSuccess : Boolean;
        in attribute decisionObserved : Boolean;
        out attribute passed : Boolean = decisionObserved and
            operationDecision.request === operationDecision.identity.request and
            operationDecision.request === operationDecision.identity.authentication.authentication.request and
            ScopedDecision(operationDecision.identity.authentication.authenticated,
                operationDecision.identity.accepted, expectedScope, operationDecision.permitted, observedSuccess);
        doc /* Compare a complete consumer decision with the independent entitlement.
            Exercise the valid sign-in with and without a matching role separately.
            A refusal before a consumer decision must be assessed at its actual boundary. */
    }
    action <'HL-FN-IDENTITY-ACCESS'> checkIdentityAccess : CheckIdentityAccess;

    action <'HL-FN-IDENTITY-WITHDRAWAL'> checkWithdrawal {
        in attribute ownersAccountedFor : Boolean;
        in attribute grantRemoved : Boolean;
        in attribute freshDenied : Boolean;
        in attribute priorSessionsClosed : Boolean;
        in attribute priorCredentialsClosed : Boolean;
        in attribute delaySeconds : Integer;
        in attribute limitSeconds : Integer;
        out attribute passed : Boolean = WithdrawalComplete(ownersAccountedFor, grantRemoved,
            freshDenied, priorSessionsClosed, priorCredentialsClosed, delaySeconds, limitSeconds);
    }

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
}
