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
    viewpoint def <'HL-VP-PLATFORM-PROVIDERS'> SharedPlatformProvidersViewpoint {
        doc /* Which execution, storage, network and physical backing roles serve the tiers? */
    }
    viewpoint sharedPlatformProvidersViewpoint : SharedPlatformProvidersViewpoint;
    view <'HL-VIEW-PLATFORM-PROVIDERS'> sharedPlatformProviders {
        satisfy sharedPlatformProvidersViewpoint;
        expose PlatformLogicalArchitecture::PlatformServices;
        expose PlatformLogicalArchitecture::EquipmentPlatform;
    }
    viewpoint def <'HL-VP-DELEGATED-PROVISIONING'> DelegatedProvisioningViewpoint {
        doc /* Who controls the baseline, guest lifecycle and capacity for each tier? */
    }
    viewpoint delegatedProvisioningViewpoint : DelegatedProvisioningViewpoint;
    view <'HL-VIEW-DELEGATED-PROVISIONING'> delegatedProvisioning {
        satisfy delegatedProvisioningViewpoint;
        expose PlatformLogicalArchitecture::'Delegated provisioning';
    }
    viewpoint def <'HL-VP-CONTROL-WRITE-COVERAGE'> ControlWriteCoverageViewpoint {
        doc /* Which eight datasets have distinct successful-write boundaries? */
    }
    viewpoint controlWriteCoverageViewpoint : ControlWriteCoverageViewpoint;
    view <'HL-VIEW-CONTROL-WRITE-COVERAGE'> controlWriteCoverage {
        satisfy controlWriteCoverageViewpoint;
        expose HomelabControlWriteCoverage::*;
    }
    viewpoint def <'HL-VP-PROTECTED-EVIDENCE-RECEIPT'> ProtectedEvidenceReceiptViewpoint {
        doc /* Which terminal event and correlated receipt cross the independent logging boundary? */
    }
    viewpoint protectedEvidenceReceiptViewpoint : ProtectedEvidenceReceiptViewpoint;
    view <'HL-VIEW-PROTECTED-EVIDENCE-RECEIPT'> protectedEvidenceReceipt {
        satisfy protectedEvidenceReceiptViewpoint;
        expose HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
    }
    viewpoint def <'HL-VP-LOGGING-AND-TELEMETRY'> LoggingAndTelemetryViewpoint {
        doc /* Who owns protected originals, derived queries and compatible recovery copies? */
    }
    viewpoint loggingAndTelemetryViewpoint : LoggingAndTelemetryViewpoint;
    view <'HL-VIEW-LOGGING-AND-TELEMETRY'> loggingAndTelemetry {
        satisfy loggingAndTelemetryViewpoint;
        expose HomelabCapabilityArchitecture::OperationsAndRecovery;
    }
    viewpoint def <'HL-VP-VERIFIED-SOFTWARE-PUBLICATION'> VerifiedSoftwarePublicationViewpoint {
        doc /* Where does Tier 1 qualify and publish content, and who verifies it independently? */
    }
    viewpoint verifiedSoftwarePublicationViewpoint : VerifiedSoftwarePublicationViewpoint;
    view <'HL-VIEW-VERIFIED-SOFTWARE-PUBLICATION'> verifiedSoftwarePublication {
        satisfy verifiedSoftwarePublicationViewpoint;
        expose SoftwareIntakeProductArchitecture::'Verified publication reference';
    }
    viewpoint def <'HL-VP-APPROVED-ARTIFACT-DELIVERY'> ApprovedArtifactDeliveryViewpoint {
        doc /* Which authorities publish, authorize and retrieve an approved OCI digest? */
    }
    viewpoint approvedArtifactDeliveryViewpoint : ApprovedArtifactDeliveryViewpoint;
    view <'HL-VIEW-APPROVED-ARTIFACT-DELIVERY'> approvedArtifactDelivery {
        satisfy approvedArtifactDeliveryViewpoint;
        expose HomelabArtifactSupply::'Approved OCI delivery';
    }
    viewpoint def <'HL-VP-IDENTITY-REFERENCE-DEPLOYMENT'> IdentityReferenceDeploymentViewpoint {
        doc /* Where do the reference directory, identity provider and its database run, and which paths join them? */
    }
    viewpoint identityReferenceDeploymentViewpoint : IdentityReferenceDeploymentViewpoint;
    view <'HL-VIEW-IDENTITY-REFERENCE-DEPLOYMENT'> identityReferenceDeployment {
        satisfy identityReferenceDeploymentViewpoint;
        expose IdentityProductArchitecture::'Identity deployment reference';
    }
    viewpoint def <'HL-VP-PRIVATE-KUBERNETES-API-ENDPOINT'> PrivateKubernetesApiEndpointViewpoint {
        doc /* How does the private Control API VIP reach Control KaaS through independent gateways? */
    }
    viewpoint privateKubernetesApiEndpointViewpoint : PrivateKubernetesApiEndpointViewpoint;
    view <'HL-VIEW-PRIVATE-KUBERNETES-API-ENDPOINT'> privateKubernetesApiEndpoint {
        satisfy privateKubernetesApiEndpointViewpoint;
        expose HomelabPrivateApiEndpoint::'Private Control API reference';
    }
    viewpoint def <'HL-VP-PUBLISHED-SERVICE-REFERENCE'> PublishedServiceReferenceViewpoint {
        doc /* How do a configured VIP and the Tier 2 edge pool publish one approved application origin? */
    }
    viewpoint publishedServiceReferenceViewpoint : PublishedServiceReferenceViewpoint;
    view <'HL-VIEW-PUBLISHED-SERVICE-REFERENCE'> publishedServiceReference {
        satisfy publishedServiceReferenceViewpoint;
        expose HomelabAccessProductArchitecture::'Public edge reference';
    }
    viewpoint def <'HL-VP-LAB-APPLICATION-ACCESS'> LabApplicationAccessViewpoint {
        doc /* Which ingress, release and isolation boundaries apply to the reference Lab application? */
    }
    viewpoint labApplicationAccessViewpoint : LabApplicationAccessViewpoint;
    view <'HL-VIEW-LAB-APPLICATION-ACCESS'> labApplicationAccess {
        satisfy labApplicationAccessViewpoint;
        expose HomelabAccessProductArchitecture::'Private lab application reference';
    }
    viewpoint def <'HL-VP-PUBLIC-CERTIFICATE-DISTRIBUTION'> PublicCertificateDistributionViewpoint {
        doc /* Where does the Tier 2 controller order and deploy the public leaf, and where does the public challenge arrive? */
    }
    viewpoint publicCertificateDistributionViewpoint : PublicCertificateDistributionViewpoint;
    view <'HL-VIEW-PUBLIC-CERTIFICATE-DISTRIBUTION'> publicCertificateDistribution {
        satisfy publicCertificateDistributionViewpoint;
        expose HomelabAccessProductArchitecture::'Optional public certificate distribution';
    }
    viewpoint def <'HL-VP-DELIVERY-FLUX-AUTHORITY'> DeliveryFluxAuthorityViewpoint {
        doc /* Which Tier 1 actor can advance each source and reconcile the accepted revision? */
    }
    viewpoint deliveryFluxAuthorityViewpoint : DeliveryFluxAuthorityViewpoint;
    view <'HL-VIEW-DELIVERY-FLUX-AUTHORITY'> deliveryFluxAuthority {
        satisfy deliveryFluxAuthorityViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority';
    }
    viewpoint def <'HL-VP-DELIVERY-GITLAB-RUNTIME'> DeliveryGitlabRuntimeViewpoint {
        doc /* Where does GitLab run, and which independently operated data and identity services does it use? */
    }
    viewpoint deliveryGitlabRuntimeViewpoint : DeliveryGitlabRuntimeViewpoint;
    view <'HL-VIEW-DELIVERY-GITLAB-RUNTIME'> deliveryGitlabRuntime {
        satisfy deliveryGitlabRuntimeViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'GitLab reference placement';
    }
    viewpoint def <'HL-VP-DELIVERY-CI-EXECUTION'> DeliveryCiExecutionViewpoint {
        doc /* How are general CI jobs and optional privileged infrastructure execution separated? */
    }
    viewpoint deliveryCiExecutionViewpoint : DeliveryCiExecutionViewpoint;
    view <'HL-VIEW-DELIVERY-CI-EXECUTION'> deliveryCiExecution {
        satisfy deliveryCiExecutionViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Build execution boundaries';
    }
    viewpoint def <'HL-VP-DELIVERY-SPINNAKER-RECOVERY'> DeliverySpinnakerRecoveryViewpoint {
        doc /* Where does Spinnaker retain its state, and how does the file-backup path recover it? */
    }
    viewpoint deliverySpinnakerRecoveryViewpoint : DeliverySpinnakerRecoveryViewpoint;
    view <'HL-VIEW-DELIVERY-SPINNAKER-RECOVERY'> deliverySpinnakerRecovery {
        satisfy deliverySpinnakerRecoveryViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Spinnaker runtime and recovery';
    }
    viewpoint def <'HL-VP-DELIVERY-HARBOR-RUNTIME'> DeliveryHarborRuntimeViewpoint {
        doc /* Which endpoint, services and retained datasets support scoped OCI access? */
    }
    viewpoint deliveryHarborRuntimeViewpoint : DeliveryHarborRuntimeViewpoint;
    view <'HL-VIEW-DELIVERY-HARBOR-RUNTIME'> deliveryHarborRuntime {
        satisfy deliveryHarborRuntimeViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Harbor registry reference';
    }
    viewpoint def <'HL-VP-DELIVERY-BOOT-IMAGE-PUBLICATION'> DeliveryBootImagePublicationViewpoint {
        doc /* How does a candidate bootable disk become an approved Tier 0 template? */
    }
    viewpoint deliveryBootImagePublicationViewpoint : DeliveryBootImagePublicationViewpoint;
    view <'HL-VIEW-DELIVERY-BOOT-IMAGE-PUBLICATION'> deliveryBootImagePublication {
        satisfy deliveryBootImagePublicationViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Boot image publication';
    }
    viewpoint def <'HL-VP-OBSERVABILITY-SIGNAL-PATHS'> ObservabilitySignalPathsViewpoint {
        doc /* Where do approved operational signals go, and where does protected evidence retain separate authority? */
    }
    viewpoint observabilitySignalPathsViewpoint : ObservabilitySignalPathsViewpoint;
    view <'HL-VIEW-OBSERVABILITY-SIGNAL-PATHS'> observabilitySignalPaths {
        satisfy observabilitySignalPathsViewpoint;
        expose ObservabilityProductArchitecture::'Approved observability signal paths';
    }
    viewpoint def <'HL-VP-OBSERVABILITY-READER-PATHS'> ObservabilityReaderPathsViewpoint {
        doc /* Which authorization and query paths serve metrics readers and search readers? */
    }
    viewpoint observabilityReaderPathsViewpoint : ObservabilityReaderPathsViewpoint;
    view <'HL-VIEW-OBSERVABILITY-READER-PATHS'> observabilityReaderPaths {
        satisfy observabilityReaderPathsViewpoint;
        expose ObservabilityProductArchitecture::'Observability reader authorization';
    }
    viewpoint def <'HL-VP-OBSERVABILITY-WORKLOAD-EXPORT'> ObservabilityWorkloadExportViewpoint {
        doc /* How do scoped Lab signals pass through the namespace collector to central Tier 1 ingestion? */
    }
    viewpoint observabilityWorkloadExportViewpoint : ObservabilityWorkloadExportViewpoint;
    view <'HL-VIEW-OBSERVABILITY-WORKLOAD-EXPORT'> observabilityWorkloadExport {
        satisfy observabilityWorkloadExportViewpoint;
        expose ObservabilityProductArchitecture::'Lab scoped telemetry export';
    }
    viewpoint def <'HL-VP-INDEPENDENT-HEALTH-RUNTIME'> IndependentHealthRuntimeViewpoint {
        doc /* How do target alerts and detector-liveness alerts reach an operator when ordinary telemetry is unavailable? */
    }
    viewpoint independentHealthRuntimeViewpoint : IndependentHealthRuntimeViewpoint;
    view <'HL-VIEW-INDEPENDENT-HEALTH-RUNTIME'> independentHealthRuntime {
        satisfy independentHealthRuntimeViewpoint;
        expose IndependentOperationsProductArchitecture::'Independent monitoring runtime';
    }
    viewpoint def <'HL-VP-PROTECTED-LOGGING-REFERENCE-PATH'> ProtectedLoggingReferencePathViewpoint {
        doc /* Where are protected originals retained in the reference, and how do completed checkpoint copies cross to the NAS? */
    }
    viewpoint protectedLoggingReferencePathViewpoint : ProtectedLoggingReferencePathViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-REFERENCE-PATH'> protectedLoggingReferencePath {
        satisfy protectedLoggingReferencePathViewpoint;
        expose IndependentOperationsProductArchitecture::'Protected logging reference path';
    }
    viewpoint def <'HL-VP-AUTHORIZED-RECOVERY-PATH'> AuthorizedRecoveryPathViewpoint {
        doc /* How does the affected tier’s approved writer obtain a compatible independent copy and verify an isolated restore? */
    }
    viewpoint authorizedRecoveryPathViewpoint : AuthorizedRecoveryPathViewpoint;
    view <'HL-VIEW-AUTHORIZED-RECOVERY-PATH'> authorizedRecoveryPath {
        satisfy authorizedRecoveryPathViewpoint;
        expose RecoveryAccessArchitecture::'Authorized recovery path';
    }
    viewpoint def <'HL-VP-CONTROL-APPLICATION-REFERENCE'> ControlApplicationReferenceViewpoint {
        doc /* Which named product roles share Control KaaS, and which depend on separate Tier 0 runtime and protected logging? */
    }
    viewpoint controlApplicationReferenceViewpoint : ControlApplicationReferenceViewpoint;
    view <'HL-VIEW-CONTROL-APPLICATION-REFERENCE'> controlApplicationReference {
        satisfy controlApplicationReferenceViewpoint;
        expose ControlApplicationsReference::'Control application reference placement';
    }
    viewpoint def <'HL-VP-OBSERVABILITY-APPROVED-SIDE-PATHS'> ObservabilityApprovedSidePathsViewpoint {
        doc /* Which protected projections and independent health measurements may cross to Tier 1, and who retains the originals? */
    }
    viewpoint observabilityApprovedSidePathsViewpoint : ObservabilityApprovedSidePathsViewpoint;
    view <'HL-VIEW-OBSERVABILITY-APPROVED-SIDE-PATHS'> observabilityApprovedSidePaths {
        satisfy observabilityApprovedSidePathsViewpoint;
        expose ObservabilityProductArchitecture::'Approved Tier 0 telemetry exports';
    }
    doc /* SkyView's shared-view sidecar selects concrete native identities and stores layout.
        Native viewpoints/views describe intent. Current renderer supports structural selections;
        it does not claim complete native view-filter execution or actor/use-case glyph support. */
}
