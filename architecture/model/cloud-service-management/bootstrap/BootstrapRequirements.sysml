package BootstrapRequirements {
    private import ScalarValues::Boolean;

    requirement <'HL-REQ-BOOTSTRAP-ACCESS'> qualifiedBootstrapAccess : SYSMOD::ExtendedRequirement {
        subject host : HomelabLogicalArchitecture::ManagementComputer;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Before infrastructure work, the execution host shall provide verified tools,
                protected management access and the accepted workspace with independent
                recovery access. The selected acquisition route shall have its own evidence. */
        }
        doc Source /* Execution and acquisition criteria of the Foundation ready checklist.
            The operator verifies the host and records each finding for the current attempt. */
    }
    dependency <'HL-BOOTSTRAP-ACCESS-ORIGIN'> from qualifiedBootstrapAccess
        to BootstrapUseCases::prepareBootstrap;
    dependency <'HL-BOOTSTRAP-ACCESS-CRITERIA'> from qualifiedBootstrapAccess
        to BootstrapAccessAllowed;

    constraint def <'HL-BOOTSTRAP-ACCESS-ALLOWED'> BootstrapAccessAllowed {
        in attribute bootstrapVerified : Boolean;
        in attribute offline : Boolean;
        in attribute connectedSourceVerified : Boolean;
        in attribute offlineBundleVerified : Boolean;
        bootstrapVerified and ((offline and offlineBundleVerified) or
            (not offline and connectedSourceVerified))
    }
}
