package BootstrapLogicalArchitecture {
    private import HomelabLogicalArchitecture::ManagementComputer;
    private import PlatformLogicalArchitecture::RetainedRecoveryInputs;

    item def LocalExecutionWorkspace {
        doc /* Repositories, approved artifacts, local inputs and current state used by the
            execution host. A local working copy is distinct from an independently usable
            backup, and the original state retains its owning tier and single writer. */
    }

    part <'HL-BOOTSTRAP-EXECUTION'> execution {
        ref part host : ManagementComputer = HomelabLogicalArchitecture::context.'Management computer';
        ref item recoveryInputs : RetainedRecoveryInputs = host.'Retained recovery inputs';
        doc /* One execution role serves both host choices. Independent resolution, time
            and retained recovery inputs belong to the shared execution-host contract.
            Recovery must remain possible when this execution host cannot be used. */
    }
}
