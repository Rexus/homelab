package HomelabViews {
    viewpoint def <'HL-VP-CONTEXT'> SystemContextViewpoint {
        doc /* Owner/operator concern: what is inside Homelab and which external roles interact
            with it? Black-box system context; dependency labels retain their exact meaning. */
    }
    viewpoint def <'HL-VP-OVERALL'> SystemOverallViewpoint {
        doc /* Owner/architect concern: which main roles belong to the intended tiered system,
            how do their runtime providers relate, and how can controlled software supply and
            independent offline recovery cross those boundaries? Logical detail only. */
    }
    viewpoint contextViewpoint : SystemContextViewpoint;
    viewpoint overallViewpoint : SystemOverallViewpoint;
    viewpoint def <'HL-VP-PLACEMENT'> ThreeHostPlacementViewpoint {
        doc /* Owner/architect concern: where do the Lab, Services and Control KaaS members,
            proposed Ceph services, per-service PostgreSQL instances and Vault voters run
            across the three shared Proxmox hosts? Show distinct contextual members and their
            exclusive volumes. Annotation host frames convey reviewed placement, not native
            composition or network permissions. Primaries/leaders remain dynamic. */
    }
    viewpoint placementViewpoint : ThreeHostPlacementViewpoint;
    viewpoint def <'HL-VP-CONFIGURATION'> ConfigurationDesignViewpoint {
        doc /* Which independent count, placement and resilience parameters define a usable
            configuration family? Distinguish the reusable contracts from selected baselines,
            illustrative inputs, runtime states and qualified site evidence. */
    }
    viewpoint configurationViewpoint : ConfigurationDesignViewpoint;
    view <'HL-VIEW-CONFIGURATION'> configurationDesign {
        satisfy configurationViewpoint;
        expose PlatformConfiguration::*;
    }
    view <'HL-VIEW-CONTEXT'> systemContext {
        satisfy contextViewpoint;
        expose HomelabLogicalArchitecture::context;
    }
    view <'HL-VIEW-OVERALL'> systemOverall {
        satisfy overallViewpoint;
        expose HomelabLogicalArchitecture::Homelab;
    }
    view <'HL-VIEW-PLACEMENT'> threeHostPlacement {
        satisfy placementViewpoint;
        expose HomelabPlacementViews::placementContext;
        doc /* Proposed solution placement for owner review; not a discovered site inventory.
            The saved selection references explicit redefinitions of the existing inherited
            member/volume roles. These establish contextual identities without adding members,
            changing their counts or weakening their types. Native placement allocations remain
            authoritative; the current SkyView renderer cannot draw allocation edges. Local
            KaaS boot disks remain allowed. Ceph backs the selected member volumes without
            making a concurrently shared data directory or replacing independent backups.
            Review zero acknowledged-write loss and few-minute Control recovery separately
            from model validity. Numeric deadline and runtime qualification remain open. */
    }
    viewpoint def <'HL-VP-CONTROLLED-PROXY-PAIR'> ControlledProxyPairViewpoint {
        doc /* Stage 1 operator concern. Which already-owned clients and approved upstreams connect
            to the example Tier 2 cache pair, and where are the active-owner listener and independent
            guest cache volumes? Distinguish reference placement, request path and commissioned evidence. */
    }
    viewpoint controlledProxyPairViewpoint : ControlledProxyPairViewpoint;
    view <'HL-VIEW-CONTROLLED-PROXY-PAIR'> controlledProxyPair {
        satisfy controlledProxyPairViewpoint;
        expose SoftwareIntakeProductArchitecture::referenceExample;
    }
    viewpoint def <'HL-VP-SOFTWARE-INTAKE-LOGICAL'> SoftwareIntakeLogicalViewpoint {
        doc /* Architect and operator concern. How do separately owned update consumers and
            approved upstreams connect through the reusable listener, policy proxy and
            disposable cache? Show typed structural access and the Tier 2 service boundary. */
    }
    viewpoint softwareIntakeLogicalViewpoint : SoftwareIntakeLogicalViewpoint;
    view <'HL-VIEW-SOFTWARE-INTAKE-LOGICAL'> softwareIntakeLogical {
        satisfy softwareIntakeLogicalViewpoint;
        expose SoftwareIntakeLogicalArchitecture::IntakeService;
    }
    viewpoint def <'HL-VP-HSM-CLIENT-PATH'> HsmClientPathViewpoint {
        doc /* Trust operator concern: how does an existing authorized application reach
            optional native PKCS#11 providers through pinned SSH and host-local USB? */
    }
    viewpoint hsmClientPathViewpoint : HsmClientPathViewpoint;
    view <'HL-VIEW-HSM-CLIENT-PATH'> hsmClientPath {
        satisfy hsmClientPathViewpoint;
        expose HomelabHsmAccess::remoteAccessExample;
    }
    viewpoint def <'HL-VP-USB-HSM-INTERNALS'> UsbHsmInternalsViewpoint {
        doc /* Application and custody concern: where do authorization, session ownership,
            the hardware attachment and protected key operations sit in each supported path? */
    }
    viewpoint usbHsmInternalsViewpoint : UsbHsmInternalsViewpoint;
    view <'HL-VIEW-USB-HSM-INTERNALS'> usbHsmInternals {
        satisfy usbHsmInternalsViewpoint;
        expose HomelabUsbHsm::'USB key service integration';
    }
    viewpoint def <'HL-VP-OFFLINE-CA-CEREMONY'> OfflineCaCeremonyViewpoint {
        doc /* Issuer and custodian concern: which public inputs and signed outputs
            cross the manual handoff and where does each signing key stay? */
    }
    viewpoint offlineCaCeremonyViewpoint : OfflineCaCeremonyViewpoint;
    view <'HL-VIEW-OFFLINE-CA-CEREMONY'> offlineCaCeremony {
        satisfy offlineCaCeremonyViewpoint;
        expose HomelabOfflineCertificateAuthority::ceremony;
    }
    viewpoint def <'HL-VP-RUNTIME-SERVICE-TRUST'> RuntimeServiceTrustViewpoint {
        doc /* Client and operator concern: how does the issued leaf reach the serving endpoint,
            what does the client verify, and which actions use issuer key and offline root custody? */
    }
    viewpoint runtimeServiceTrustViewpoint : RuntimeServiceTrustViewpoint;
    view <'HL-VIEW-RUNTIME-SERVICE-TRUST'> runtimeServiceTrust {
        satisfy runtimeServiceTrustViewpoint;
        expose HomelabRuntimeTrust::runtimeTrust;
    }
    doc /* SkyView's shared-view sidecar selects concrete native identities and stores layout.
        Native viewpoints/views describe intent. Current renderer supports structural selections;
        it does not claim complete native view-filter execution or actor/use-case glyph support. */
}
