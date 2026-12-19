package FoundationFunctionalArchitecture {
    private import FoundationRequirements::FoundationHandoffAllowed;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;

    action def <'HL-FOUNDATION-ASSESS-HANDOFF'> AssessFoundationHandoff {
        ref part <'HL-FOUNDATION-HANDOFF-ASSESSOR'> assessor : HomelabLogicalArchitecture::Administrator =
            FoundationLogicalArchitecture::commissioning.administrator;
        in attribute protectedAccessVerified : Boolean;
        in attribute hostSecurityRecorded : Boolean;
        in attribute bootstrapVerified : Boolean;
        in attribute offline : Boolean;
        in attribute connectedSourceVerified : Boolean;
        in attribute offlineBundleVerified : Boolean;
        in attribute cloneQualified : Boolean;
        in attribute testedTemplateId : Integer;
        in attribute sharedTemplateId : Integer;
        in attribute testedRevision : String;
        in attribute selectedRevision : String;
        in attribute approvalActive : Boolean;
        in attribute guestRestoreVerified : Boolean;
        in attribute freshRoot : Boolean;
        in attribute absenceVerified : Boolean;
        in attribute rehearsalVerified : Boolean;
        in attribute originalStateRecoveryVerified : Boolean;
        in attribute writerVerified : Boolean;
        out attribute stateCustodyVerified : Boolean = FoundationRequirements::StateCustodyReady(
            freshRoot, absenceVerified, rehearsalVerified, originalStateRecoveryVerified, writerVerified);
        out attribute ready : Boolean = FoundationHandoffAllowed(
            protectedAccessVerified, hostSecurityRecorded, bootstrapVerified,
            offline, connectedSourceVerified, offlineBundleVerified,
            cloneQualified, testedTemplateId, sharedTemplateId,
            testedRevision, selectedRevision, approvalActive,
            guestRestoreVerified, stateCustodyVerified);

        doc Access /* Check the protected host and network paths, record actual host security,
            Secure Boot, TPM state and hardware exceptions. Use Bootstrap's findings for the
            selected execution host and acquisition route. Neither path requires the Stage 1 cache. */
        doc Selection /* Match the disposable clone's source VMID to the reviewed Shared
            default_linux_vm_template_id for this cluster. Withhold cloneQualified unless the
            approved revision, digest and source record match and the clone passes boot,
            initialization and guest-control checks. Compare the approval identity retained
            with that trial against the current Tier 0 selection for Shared's VMID. Withhold
            approvalActive for absent, withdrawn or superseded approval. Shared selects the
            VMID only. An image checksum or a successful apply cannot substitute for approval.
            The manual template used to create boot-1 is a separate, earlier selection.
            A protected existing host can supply the same execution role. */
        doc Recovery /* Always restore a disposable guest. For each existing root recover
            original state, resource bindings and the sole approved writer. For a new root
            verify no prior resources or state exist and rehearse independent state recovery.
            Unknown history blocks both routes. After the first write preserve the resulting
            state and always use the existing-root branch for that root.
            On refusal, keep the prior accepted state and withhold the handoff. This decision
            neither performs the restore nor grants permission to apply a deployment. */
    }

    dependency <'HL-FOUNDATION-HANDOFF-DECISION'> from AssessFoundationHandoff
        to FoundationRequirements::qualifiedFoundationHandoff;
    dependency <'HL-FOUNDATION-HANDOFF-NETWORK'> from AssessFoundationHandoff::protectedAccessVerified
        to FoundationNetworkCommissioning::'Foundation network commissioning'::commissionNetwork;
    dependency <'HL-FOUNDATION-HANDOFF-SECURITY'> from AssessFoundationHandoff::hostSecurityRecorded
        to PlatformBootIntegrity::bootIntegrity;
    dependency <'HL-FOUNDATION-HANDOFF-EXECUTOR'> from AssessFoundationHandoff::bootstrapVerified
        to BootstrapFunctionalArchitecture::assessExecutionAccess::bootstrapVerified;
    dependency <'HL-FOUNDATION-HANDOFF-PUBLICATION'> from AssessFoundationHandoff::testedTemplateId
        to HomelabChangeFunctionalArchitecture::publishPlatformBaseline;
    dependency <'HL-FOUNDATION-HANDOFF-TEMPLATE'> from AssessFoundationHandoff::cloneQualified
        to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-FOUNDATION-TESTED-REVISION'> from AssessFoundationHandoff::testedRevision
        to PlatformGuestTemplates::'Qualify independent clone'::reviewed;
    dependency <'HL-FOUNDATION-SELECTED-REVISION'> from AssessFoundationHandoff::selectedRevision
        to PlatformGuestTemplates::'Active revision';
    dependency <'HL-FOUNDATION-REVISION-STATUS'> from AssessFoundationHandoff::approvalActive
        to PlatformGuestTemplates::'Publish approved revision';
    dependency <'HL-FOUNDATION-HANDOFF-STATE'> from AssessFoundationHandoff::originalStateRecoveryVerified
        to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-FOUNDATION-HANDOFF-WRITER'> from AssessFoundationHandoff::writerVerified
        to HomelabSystemSpecification::changeStateCustody;
}
