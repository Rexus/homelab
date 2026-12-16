package FoundationLogicalArchitecture {
    part <'HL-FOUNDATION-COMMISSIONING'> commissioning {
        ref part administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        ref part executionHost : HomelabLogicalArchitecture::ManagementComputer =
            BootstrapLogicalArchitecture::execution.host;
        ref part control : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        ref item recoveryInputs : PlatformLogicalArchitecture::RetainedRecoveryInputs =
            BootstrapLogicalArchitecture::execution.recoveryInputs;

        dependency <'HL-FOUNDATION-OPERATOR-ACCESS'> 'Uses protected execution'
            from administrator to executionHost;
        dependency <'HL-FOUNDATION-CONTROL-ACCESS'> 'Uses scoped infrastructure authority'
            from executionHost to control;
        dependency <'HL-FOUNDATION-INDEPENDENT-ACCESS'> 'Recovers without the failed execution host'
            from administrator to recoveryInputs;
        doc /* The administrator assesses readiness using the selected execution host.
            Its name resolution and time source must remain usable during commissioning
            and recovery. Keep an independent route to retained inputs if that host fails.
            Each tier retains authority over its own state. */
    }
}
