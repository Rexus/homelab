package BootstrapVerificationCases {
    private import BootstrapProductArchitecture::ManualBootstrapVm;
    private import BootstrapProductArchitecture::'Bootstrap execution host realization';
    private import PlatformLogicalArchitecture::RetainedRecoveryInputs;

    verification def <'HL-VC-BOOTSTRAP-ACCESS'> assessBootstrapAccess {
        subject host : HomelabLogicalArchitecture::ManagementComputer =
            'Bootstrap execution host realization'.executionRole;
        objective { verify BootstrapRequirements::qualifiedBootstrapAccess; }
        doc Method /* For the selected manual VM or existing Linux host, record the operator,
            host identity, approved tool revisions, verified management path and workspace.
            Check the selected filesystem before writing state. Confirm independent recovery
            access and the authorized writer. A pre-existing host needs no clone result. */
        doc Refusal /* Exercise connected and offline acquisition separately. Withhold the
            selected route's source or manifest evidence while supplying the other result.
            Run both routes on each host. Change the workspace, remove API trust,
            withhold independent access and substitute a linked disk on the VM path.
            Each must block that attempt. A prior host's evidence cannot qualify a replacement.
            Record observations separately from the Boolean decision. Site exercise planned. */
    }
    dependency <'HL-BOOTSTRAP-VERIFY-DECISION'> from assessBootstrapAccess
        to BootstrapFunctionalArchitecture::assessExecutionAccess;

    verification <'HL-VC-BOOT1-CLONE'> checkBootstrapClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : ManualBootstrapVm = 'Bootstrap execution host realization'.'boot-1 · manual full clone';
        doc /* Manual VM path only. Record the approved image, source VMID and disk, operator
            full-copy task, resulting disk and backing chain. Reject an unknown or linked base.
            Preserve the original manual approval and protected profile as the guest's
            birth revision. A later catalog adoption or replacement preserves that record
            and the existing boot and workspace disks. The existing Linux host path has
            no clone to assess. */
    }
    dependency <'HL-BOOT1-VERIFY-CLONE'> 'Qualify the manual VM when selected'
        from assessBootstrapAccess to checkBootstrapClone;
    dependency <'HL-BOOT1-VERIFY-ORIGIN'> 'Retain the manual approval'
        from checkBootstrapClone to 'Bootstrap execution host realization'::'boot-1 · manual full clone'::birthRevision;

    verification <'HL-VC-BOOTSTRAP-RETURN'> checkBootstrapRestoration :
        HomelabRecoveryVerificationCases::assessFailureRestoration {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref item recovery : RetainedRecoveryInputs =
            BootstrapLogicalArchitecture::execution.recoveryInputs;
        doc /* On loss of the selected execution host, restore control from independent inputs
            on the approved replacement. Check API trust, SSH and original workspace bindings
            with a single authorized writer. Check fresh independent recoverability separately.
            Apply the plan's two SLA deadlines even if all existing guest services stayed up. */
    }
    dependency <'HL-BOOTSTRAP-VERIFY-RESTORATION'>
        from assessBootstrapAccess to checkBootstrapRestoration;

    dependency <'HL-BOOT1-VERIFY-FOUNDATION'> 'Assess selected host, workspace and retained inputs'
        from assessBootstrapAccess to 'Bootstrap execution host realization';
}
