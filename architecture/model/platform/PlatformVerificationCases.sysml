package PlatformVerificationCases {
    verification def <'HL-VC-INDEPENDENT-CLONE'> assessIndependentTemplateClone {
        subject guest : PlatformLogicalArchitecture::TemplateDerivedGuest;
        objective { verify PlatformRequirements::independentTemplateClone; }
        doc Method /* For each selected key trace the approved template revision to a full-copy request.
            Reject linked or unknown mode and incomplete coverage. Compare plans after selecting
            a successor. Existing keys must retain their disks without replacement or recopy.
            Verify each resulting disk identity and complete backing chain independently of the
            requested mode. On separately authorized isolated capacity, withdraw the original
            source, restart the existing guests and check retained data and service. Check a new
            clone uses the successor. Retain the versions, outputs and recovery evidence. */
        doc Acceptance /* Record creation, backing-chain inspection, restart and successor
            selection separately. A configuration value or a simulated plan alone leaves
            running disk independence open. Record a refused request against the original
            state and confirm that it created no guest and changed no existing disk. */
    }
    dependency <'HL-VC-CLONE-CREATION'> 'Exercise the creation branch'
        from assessIndependentTemplateClone to PlatformFunctionalArchitecture::provisionTemplateGuest;
    dependency <'HL-VC-CLONE-REFUSAL'> 'Check unauthorized requests separately'
        from assessIndependentTemplateClone to HomelabChangeVerification::assessChangeAuthority;

    case <'HL-VAL-PLATFORM'> validateGuestProvisioning {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor reviewer : SYSMOD::ExtendedStakeholder = HomelabConcept::owner;
        actor requester : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can a service owner obtain usable capacity from a maintained baseline
                while Tier 0 retains infrastructure authority and existing services keep working? */
        }
        doc Scenario /* On an authorized representative installation, have the service owner
            request capacity after Tier 0 publishes a successor template. Exercise an inadmissible
            request and a corrected request. Configure the new guest within the consuming tier.
            Compare the existing service and its retained data before and after the change. */
        doc Decision /* The service owner must be able to understand the refusal and use the
            new guest without obtaining host privileges or rebuilding the protected baseline.
            The Homelab owner reviews service continuity, exceptions and both users' observations.
            Record their assessment and any unresolved need. No site decision is claimed. */
    }
    dependency <'HL-VAL-PLATFORM-SCENARIO'> from validateGuestProvisioning
        to PlatformUseCases::provisionTemplateGuest;
    dependency <'HL-VAL-PLATFORM-CLONES'> from validateGuestProvisioning to assessIndependentTemplateClone;
    dependency <'HL-VAL-PLATFORM-PUBLICATION'> from validateGuestProvisioning
        to HomelabChangeVerification::assessReusableTemplates;
}
