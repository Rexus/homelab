package PlatformUseCases {
    use case <'HL-UC-PLATFORM-GUEST'> provisionTemplateGuest : SYSMOD::SystemUseCase {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Obtain a guest from an approved template within the consuming
            tier's scope. Keep infrastructure credentials and protected settings with Tier 0. */ }
        ref action creation : PlatformFunctionalArchitecture::TemplateGuestProvisioning =
            PlatformFunctionalArchitecture::provisionTemplateGuest;
        doc Scenario /* A service owner requests new capacity against the current accepted
            revision. Infrastructure control checks the exact target, image, security profile
            and capacity. The platform creates an independent guest, checks its identity,
            disks and attachment, then returns the scoped result for guest configuration.
            Lab and Services may request their own capacity. Tier 0 retains execution authority. */
        doc Alternatives /* A denied request makes no change. An unknown or linked copy mode
            blocks creation. If the observed guest differs from the accepted request, withhold
            handoff and reconcile against the original state before retrying. Publication of a
            successor alone neither rebuilds the guest nor authorizes a workload change. */
        doc Scope /* This is the creation branch of a capacity change. The first manual
            bootstrap guest has its own procedure and shares the independent-copy obligation.
            Sources: docs/08-reference/capabilities/04-hosting/02-provisioning.md and
            docs/03-deployment/foundation/README.md. Delegated enforcement remains open. */
    }
    dependency <'HL-PLATFORM-GUEST-CAPACITY'> 'Create within an authorized capacity change'
        from provisionTemplateGuest to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-PLATFORM-GUEST-BASELINE'> 'Use a previously qualified revision'
        from provisionTemplateGuest to HomelabChangeUseCases::publishPlatformBaseline;
}
