package BootstrapFunctionalArchitecture {
    private import ScalarValues::Boolean;

    action <'HL-BOOTSTRAP-ASSESS-ACCESS'> assessExecutionAccess {
        in attribute bootstrapVerified : Boolean;
        in attribute offline : Boolean;
        in attribute connectedSourceVerified : Boolean;
        in attribute offlineBundleVerified : Boolean;
        out attribute ready : Boolean = BootstrapRequirements::BootstrapAccessAllowed(
            bootstrapVerified, offline, connectedSourceVerified, offlineBundleVerified);
        doc Host /* Check the selected execution host, authorized SSH, API trust, tools,
            original workspace and independent recovery inputs. Missing or stale evidence
            withholds bootstrapVerified. Check the manual clone only on the VM path. */
        doc Acquisition /* Verify the authorized route and sources for connected acquisition.
            For offline acquisition check the bundle, its manifest and target compatibility.
            A positive result covers this bootstrap path alone. */
    }
    dependency <'HL-BOOTSTRAP-ACCESS-DECISION'> from assessExecutionAccess
        to BootstrapRequirements::qualifiedBootstrapAccess;
    dependency <'HL-BOOTSTRAP-ACCESS-SUBJECT'> from assessExecutionAccess
        to BootstrapLogicalArchitecture::execution::host;
}
