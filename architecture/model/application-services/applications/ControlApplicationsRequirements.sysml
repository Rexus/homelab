package ControlApplicationsRequirements {
    requirement <'HL-REQ-CONTROL-APPLICATION-SERVICE'> applicationService : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For each selected Control application Homelab shall deliver the authorized
                operation on the accepted revision and state, enforce refusal outside scope
                without the requested effect and retain the required protected evidence.
                Preserve the independent startup and recovery of that service. */
        }
        doc Source /* Control application acceptance and recovery, stages 5 and 6 at
            0d56d44. Review on a change of target, writer, grant, issuer, stored state,
            protection profile or recovery provider. */
    }
    dependency <'HL-CTRL-REQ-USE'> 'Intended operation' from applicationService to ControlApplicationsUseCases::operateApplication;
    dependency <'HL-CTRL-REQ-SCOPE'> 'Local enforcement' from applicationService to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-CTRL-REQ-CHANGE'> 'Approved change' from applicationService to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CTRL-REQ-START'> 'Independent startup' from applicationService to HomelabSystemSpecification::lowerTierOperation;
    dependency <'HL-CTRL-REQ-RECOVERY'> 'Original state' from applicationService to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-CTRL-REQ-RULE'> 'Acceptance rule' from applicationService to ControlApplicationsFunctionalArchitecture::ApplicationServiceReady;
}
