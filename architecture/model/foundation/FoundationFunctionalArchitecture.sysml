package FoundationFunctionalArchitecture {
    private import FoundationRequirements::FoundationHandoffAllowed;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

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
        in attribute guestRestoreVerified : Boolean;
        in attribute originalStateRecoveryVerified : Boolean;
        out attribute ready : Boolean = FoundationHandoffAllowed(
            protectedAccessVerified, hostSecurityRecorded, bootstrapVerified,
            offline, connectedSourceVerified, offlineBundleVerified,
            cloneQualified, testedTemplateId, sharedTemplateId,
            guestRestoreVerified, originalStateRecoveryVerified);

        doc Access /* Check the protected host and network paths, record actual host security,
            Secure Boot, TPM state and hardware exceptions. Verify tools, SSH, API trust and
            independent recovery access on the selected execution path. For connected acquisition
            verify the authorized route and sources. For offline acquisition verify the prepared
            bundle, manifest and target compatibility. Neither path requires the Stage 1 cache. */
        doc Selection /* Match the disposable clone's source VMID to the reviewed Shared
            default_linux_vm_template_id for this cluster. Withhold cloneQualified unless the
            approved revision, digest and source record match and the clone passes boot,
            initialization and guest-control checks. A reused VMID alone cannot qualify it.
            The manual template used to create boot-1 is a separate, earlier selection.
            A protected existing host can supply the same execution role. */
        doc Recovery /* Require separate recorded results for restoring a disposable guest
            and recovering the original state with its resource bindings and writer custody.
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
        to HomelabFoundationReference::'Bootstrap execution host realization';
    dependency <'HL-FOUNDATION-HANDOFF-PUBLICATION'> from AssessFoundationHandoff::testedTemplateId
        to HomelabChangeFunctionalArchitecture::publishPlatformBaseline;
    dependency <'HL-FOUNDATION-HANDOFF-TEMPLATE'> from AssessFoundationHandoff::cloneQualified
        to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-FOUNDATION-HANDOFF-STATE'> from AssessFoundationHandoff::originalStateRecoveryVerified
        to HomelabSystemSpecification::changeStateCustody;
}
