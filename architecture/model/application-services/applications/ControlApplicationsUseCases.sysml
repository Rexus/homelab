package ControlApplicationsUseCases {
    use case <'HL-UC-CONTROL-APPLICATION-SERVICE'> operateApplication : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Use the intended Control service and recognize an incomplete handoff. */ }
        doc Scenario /* Agree the operation, application state, release, caller and scope.
            After initial setup, an approved change or recovery, use the private endpoint.
            Confirm the intended effect and a refusal outside the grant at the responsible
            service. Correlate both outcomes with protected records. */
        doc Alternative /* Withhold acceptance after partial preparation, a stale result
            or an uncertain change. Reconcile retained state under the original authority
            before retry. Recover independently of the failed service and higher tiers. */
    }
    dependency <'HL-CTRL-USE-NEED'> 'Operate services' from operateApplication to HomelabConcept::operationalNeeds;
    dependency <'HL-CTRL-USE-ACCESS'> 'Scoped request' from operateApplication to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-CTRL-USE-CHANGE'> 'Authorized revision' from operateApplication to HomelabSystemSpecification::maintainSoftware;
}
