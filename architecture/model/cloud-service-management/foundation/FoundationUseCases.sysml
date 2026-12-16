package FoundationUseCases {
    use case <'HL-UC-FOUNDATION'> commissionFoundation : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            FoundationLogicalArchitecture::commissioning.administrator;
        actor executionHost : HomelabLogicalArchitecture::ManagementComputer =
            FoundationLogicalArchitecture::commissioning.executionHost;
        objective {
            doc /* Commission Foundation or recover control after loss using the approved
                execution host and independent inputs. Withhold Stage 1 until the checks pass. */
        }
        doc Preconditions /* Select an authorized clean execution/recovery host and accepted
            procedures. Record static addressing, route, independent name resolution and time,
            verified SSH/console recovery, API trust and retained code/state/credential records.
            The bootstrap host's recovery path must remain usable without that host or target. */
        doc Scenario /* Establish scoped management connectivity and accepted time/resolution.
            Verify console/SSH and the selected infrastructure API trust before provisioning.
            Select either approved connected acquisition through a scoped existing route or a
            verified, independently prepared offline bundle. Restore or initialize only the
            explicitly authorized state. Retain each tier's existing resource/state ownership.
            Establish the selected Foundation providers and check their accepted handoff before
            commissioning dependent services or retiring temporary acquisition access. */
        doc Alternatives /* Unavailable hosted source control, normal SSO or Tier 2 intake does
            not authorize bypass or recreation of an existing signing identity/state. Use the
            accepted independent path. Stop when required inputs, trust or recovery access are
            missing. Offline acquisition is a separate accepted variant, not a claim that every
            subsequent deployment can run without externally prepared inputs. */
        doc Status /* Recovered intended scenario from docs/deployment/foundation/bootstrap/
            README.md and step-3e-bootstrap-offline.md, foundation/network/firewall.md and
            docs/reference/capabilities/04-hosting/02-provisioning.md. Site provider choices,
            procedures, scopes and observations remain open. No commissioning run is claimed. */
    }
    dependency <'HL-FOUNDATION-BOOTSTRAP-SCENARIO'> from commissionFoundation
        to BootstrapUseCases::prepareBootstrap;
}
