package FoundationRequirements {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;

    requirement <'HL-REQ-FOUNDATION-HANDOFF'> qualifiedFoundationHandoff : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall withhold Stage 1 until the operator verifies protected access,
                records host security and exceptions, and proves bootstrap and recovery access
                using the selected acquisition route. The tested clone must use the approved
                Linux template selected in Shared and its revision must still be approved
            for new clones. Require guest restoration and a separate state custody result
            for each in-scope root. An existing root requires the recovered original state,
            resource bindings and authorized writer. Only an independently confirmed new root
            may use a disposable state restore rehearsal before its first write. */
        }
    }
    dependency <'HL-FOUNDATION-HANDOFF-ORIGIN'> from qualifiedFoundationHandoff
        to FoundationUseCases::commissionFoundation;
    dependency <'HL-FOUNDATION-HANDOFF-CRITERIA'> from qualifiedFoundationHandoff
        to FoundationHandoffAllowed;

    dependency <'HL-FOUNDATION-BOOTSTRAP-CRITERIA'> from qualifiedFoundationHandoff
        to BootstrapRequirements::qualifiedBootstrapAccess;
    dependency <'HL-FOUNDATION-STATE-CRITERIA'> from qualifiedFoundationHandoff
        to StateCustodyReady;

    constraint def <'HL-FOUNDATION-STATE-READY'> StateCustodyReady {
        in attribute freshRoot : Boolean;
        in attribute absenceVerified : Boolean;
        in attribute rehearsalVerified : Boolean;
        in attribute originalStateRecoveryVerified : Boolean;
        in attribute writerVerified : Boolean;
        writerVerified and
            ((freshRoot and absenceVerified and rehearsalVerified and not originalStateRecoveryVerified) or
             (not freshRoot and not absenceVerified and originalStateRecoveryVerified))
    }

    doc HandoffSource /* The Foundation ready checklist in docs/deployment/foundation/README.md
        governs the handoff to Stage 1. Assess one installation and one acquisition path
        at a time. Use current results from the responsible operators. Missing, failed,
        stale or skipped checks cannot supply a positive finding. */

    constraint def <'HL-FOUNDATION-HANDOFF-ALLOWED'> FoundationHandoffAllowed {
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
        in attribute stateCustodyVerified : Boolean;
        protectedAccessVerified and hostSecurityRecorded and
            BootstrapRequirements::BootstrapAccessAllowed(
                bootstrapVerified, offline, connectedSourceVerified, offlineBundleVerified) and
            cloneQualified and testedTemplateId > 0 and testedTemplateId == sharedTemplateId and
            PlatformRequirements::TemplateSourceAllowed(true, selectedRevision, testedRevision, approvalActive) and
            guestRestoreVerified and stateCustodyVerified
    }
}
