package BootstrapUseCases {
    use case <'HL-UC-BOOTSTRAP'> prepareBootstrap : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor executionHost : HomelabLogicalArchitecture::ManagementComputer =
            BootstrapLogicalArchitecture::execution.host;
        objective {
            doc /* Start or recover authorized infrastructure work without relying on the
                failed host, hosted source control or the Stage 1 software cache. */
        }
        doc Scenario /* Prepare the selected execution host and check its protected route,
            independent resolution and time. Verify the workspace and tooling before using
            the original state. Acquire approved inputs through the scoped connected route
            or a separately prepared offline bundle. Retain the authorized writer. */
        doc Refusal /* Missing trust, an unverified acquisition path or inaccessible recovery
            inputs blocks the handoff. Do not initialize replacement state during restoration. */
        doc Source /* docs/deployment/foundation/bootstrap/README.md and step-3e-bootstrap-offline.md. */
    }
}
