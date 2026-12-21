package HomelabViews {
    viewpoint def <'HL-VP-PRIVATE-BOUNDARY'> PrivateCloudBoundaryViewpoint {
        doc /* Service owner concern. Which scoped user and capacity requests enter one
            organization's platform and which integrations remain optional outside it? */
    }
    viewpoint privateCloudBoundaryViewpoint : PrivateCloudBoundaryViewpoint;
    view <'HL-VIEW-PRIVATE-BOUNDARY'> privateCloudBoundary {
        satisfy privateCloudBoundaryViewpoint;
        expose HomelabLogicalArchitecture::context;
        expose HomelabLogicalArchitecture::Homelab;
    }
    viewpoint def <'HL-VP-INTAKE-INCREMENTS'> IntakeCommissioningViewpoint {
        doc /* Installer concern. At what handoff can the operator return to Stage 1
            intake and add a trusted publication worker? Successful selected path only. */
    }
    viewpoint intakeCommissioningViewpoint : IntakeCommissioningViewpoint;
    view <'HL-VIEW-INTAKE-INCREMENTS'> intakeCommissioning {
        satisfy intakeCommissioningViewpoint;
        expose HomelabDeploymentLifecycle::CommissionVerifiedIntake;
    }
    viewpoint def <'HL-VP-INTAKE-CONTINUITY'> IntakeContinuityViewpoint {
        doc /* Operator concern. Which service checks, acquisition restrictions,
            recovery inputs and re-entry criteria apply while Tier 2 is withheld? */
    }
    viewpoint intakeContinuityViewpoint : IntakeContinuityViewpoint;
    view <'HL-VIEW-INTAKE-CONTINUITY'> intakeContinuity {
        satisfy intakeContinuityViewpoint;
        expose SoftwareIntakeUseCases::withholdIntake;
        expose SoftwareIntakeFunctionalArchitecture::'Check commissioned services';
        expose SoftwareIntakeFunctionalArchitecture::'Defer new downloads';
        expose SoftwareIntakeFunctionalArchitecture::'Check retained software';
        expose SoftwareIntakeFunctionalArchitecture::'Recheck the rebuilt route';
        expose HomelabSystemSpecification::lowerTierOperation;
        expose SoftwareIntakeRequirements::noBypass;
        expose RecoveryAccessArchitecture::'Authorized recovery path'::'Independent retained copy';
        expose SoftwareIntakeVerificationCases::deniedHttpAndConnect;
    }
    viewpoint def <'HL-VP-CONTEXT'> SystemContextViewpoint {
        doc /* Owner/operator concern: what is inside Homelab and which external roles interact
            with it? Black-box system context; dependency labels retain their exact meaning. */
    }
    viewpoint def <'HL-VP-OVERALL'> SystemOverallViewpoint {
        doc /* How do external users and operators reach the private cloud, which services
            and resources realize it, and how are security, privacy and management addressed
            across tiers? Trace a maintenance scenario from need to verification and the
            separate validation plan. Show provider responsibilities without moving authority
            or treating a reference concept as a runtime component. */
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
        expose HomelabLogicalArchitecture::context;
        expose HomelabLogicalArchitecture::Homelab;
        expose HomelabConcept::operationalPurpose;
        expose HomelabConcept::operationalNeeds;
        expose HomelabCloudReference::*;
        expose HomelabCloudArchitecture::*;
        expose HomelabSystemSpecification::maintainSoftware;
        expose HomelabSystemSpecification::tier0Independence;
        expose HomelabVerificationCases::assessTier0Independence;
        expose HomelabVerificationCases::'Stakeholder validation plan';
        expose BootstrapLogicalArchitecture::execution;
        expose PlatformLogicalArchitecture::'Delegated provisioning';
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
    viewpoint def <'HL-VP-MANAGED-LINUX'> ManagedLinuxViewpoint {
        doc /* What does Tier 0 prepare once and which management components belong to
            each guest after cloning? Distinguish the package, process and VM channel. */
    }
    viewpoint managedLinuxViewpoint : ManagedLinuxViewpoint;
    view <'HL-VIEW-MANAGED-LINUX'> managedLinuxTemplate {
        satisfy managedLinuxViewpoint;
        expose PlatformGuestTemplates::'Template imports';
        expose FourHostMaintenance::templateImports;
        expose HomelabSystemSpecification::reusableGuestTemplates;
        expose PlatformGuestTemplates::ManagedLinuxTemplate;
        expose PlatformGuestTemplates::'Approved managed Linux template';
        expose PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem;
        expose PlatformGuestTemplates::ManagedLinuxGuest;
        expose HomelabChangeVerification::assessReusableTemplates;
    }
    viewpoint def <'HL-VP-PLATFORM-BASELINE-LIFECYCLE'> PlatformBaselineLifecycleViewpoint {
        doc /* When can Tier 0 release a new source and what do existing guests retain
            after the selected revision changes? */
    }
    viewpoint platformBaselineLifecycleViewpoint : PlatformBaselineLifecycleViewpoint;
    view <'HL-VIEW-PLATFORM-BASELINE-LIFECYCLE'> platformBaselineLifecycle {
        satisfy platformBaselineLifecycleViewpoint;
        expose PlatformGuestTemplates::'Applied template candidate';
        expose PlatformGuestTemplates::'Qualify independent clone';
        expose PlatformGuestTemplates::'Publish approved revision';
        expose PlatformGuestTemplates::'Withhold publication';
        expose PlatformGuestTemplates::'Active revision';
        expose PlatformGuestTemplates::'Select for new VM';
        expose PlatformGuestTemplates::'Retained provenance';
        expose PlatformGuestTemplates::'Existing full clone';
        expose HomelabChangeVerification::assessReusableTemplates;
    }
    viewpoint def <'HL-VP-CACHE-SERVICE'> CacheServiceViewpoint {
        doc /* How many VMs may share the listener and what must return after failure?
            Select the reusable member collection. Follow the Stage 1 deployment for
            named VM identities, local volumes and the eligible paths to the same VIP. */
    }
    viewpoint cacheServiceViewpoint : CacheServiceViewpoint;
    view <'HL-VIEW-CACHE-SERVICE'> cacheService {
        satisfy cacheServiceViewpoint;
        expose SoftwareIntakeProductArchitecture::CacheService;
    }
    viewpoint def <'HL-VP-CONTROLLED-PROXY-PAIR'> ControlledProxyPairViewpoint {
        doc /* Stage 1 operator concern. Which already-owned clients and approved upstreams connect
            to the example Tier 2 cache pair? Which network owns the floating endpoint,
            where do the guest NICs attach and which volumes are independent? */
    }
    viewpoint controlledProxyPairViewpoint : ControlledProxyPairViewpoint;
    view <'HL-VIEW-CONTROLLED-PROXY-PAIR'> controlledProxyPair {
        satisfy controlledProxyPairViewpoint;
        expose SoftwareIntakeProductArchitecture::referenceExample;
    }
    viewpoint def <'HL-VP-CACHE-HOST-PLACEMENT'> CacheHostPlacementViewpoint {
        doc /* Which hosts initially run the cache members and who keeps them apart
            when placement changes? Trace the shared rule to Tier 0 and each guest
            through its Proxmox runtime to the physical failure boundary. */
    }
    viewpoint cacheHostPlacementViewpoint : CacheHostPlacementViewpoint;
    view <'HL-VIEW-CACHE-HOST-PLACEMENT'> cacheHostPlacement {
        satisfy cacheHostPlacementViewpoint;
        expose SoftwareIntakeProductArchitecture::referenceExample;
        expose PlatformProductArchitecture::virtualization;
        expose ProxmoxHaBehavior::'Proxmox HA reference operating boundary';
        expose HomelabLogicalArchitecture::context::homelab::Hardware::'Physical servers';
    }
    viewpoint def <'HL-VP-SOFTWARE-INTAKE-LOGICAL'> SoftwareIntakeLogicalViewpoint {
        doc /* Architect and operator concern. How do separately owned update consumers and
            approved upstreams connect through the reusable listener, policy proxy and
            disposable cache? Show typed structural access and the Tier 2 service boundary. */
    }
    viewpoint softwareIntakeLogicalViewpoint : SoftwareIntakeLogicalViewpoint;
    view <'HL-VIEW-SOFTWARE-INTAKE-LOGICAL'> softwareIntakeLogical {
        satisfy softwareIntakeLogicalViewpoint;
        expose HomelabLogicalArchitecture::Homelab::'Software Intake';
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
    viewpoint def <'HL-VP-PLATFORM-USE-CASES'> PlatformUseCaseViewpoint {
        doc /* Which responsibilities do the service owner and administrator have
            when requesting a guest, maintaining protection and recovering capacity? */
    }
    viewpoint platformUseCaseViewpoint : PlatformUseCaseViewpoint;
    view <'HL-VIEW-PLATFORM-USE-CASES'> platformUseCases {
        satisfy platformUseCaseViewpoint;
        expose PlatformUseCases::provisionTemplateGuest;
        expose PlatformUseCases::maintainProtectedCapacity;
        expose PlatformUseCases::restoreProtectedCapacity;
        expose HomelabLogicalArchitecture::context::'Service owners';
        expose HomelabLogicalArchitecture::context::Administrators;
        expose HomelabChangeUseCases::publishPlatformBaseline;
    }
    viewpoint def <'HL-VP-PLATFORM-OBLIGATIONS'> PlatformObligationsViewpoint {
        doc /* What must hold for each new guest, and what more is required
            before the service can claim protection against a host failure? */
    }
    viewpoint platformObligationsViewpoint : PlatformObligationsViewpoint;
    view <'HL-VIEW-PLATFORM-OBLIGATIONS'> platformObligations {
        satisfy platformObligationsViewpoint;
        expose PlatformUseCases::provisionTemplateGuest;
        expose PlatformRequirements::independentTemplateClone;
        expose PlatformRequirements::confirmedGuestHandoff;
        expose PlatformFunctionalArchitecture::protectVmGroup;
        expose PlatformRequirements::protectVmGroup;
        expose HomelabSystemSpecification::reusableGuestTemplates;
        expose HomelabSystemSpecification::changeAuthority;
        expose HomelabSystemSpecification::changeStateCustody;
        expose HomelabRecoveryRequirements::separateVmHosts;
        expose HomelabRecoveryRequirements::hostHighAvailability;
    }
    viewpoint def <'HL-VP-PLATFORM-GUEST-PROVISIONING'> PlatformGuestProvisioningViewpoint {
        doc /* What permits creation and which observations determine whether the
            owning tier receives a configuration release or must reconcile first? */
    }
    viewpoint platformGuestProvisioningViewpoint : PlatformGuestProvisioningViewpoint;
    view <'HL-VIEW-PLATFORM-GUEST-PROVISIONING'> platformGuestProvisioning {
        satisfy platformGuestProvisioningViewpoint;
        expose PlatformFunctionalArchitecture::TemplateGuestProvisioning;
        expose PlatformFunctionalArchitecture::TemplateGuestProvisioning::*;
    }
    viewpoint def <'HL-VP-PLATFORM-PROTECTED-CAPACITY'> ProtectedCapacityViewpoint {
        doc /* What admits a selection, withdraws a claim and permits its return? */
    }
    viewpoint protectedCapacityViewpoint : ProtectedCapacityViewpoint;
    view <'HL-VIEW-PLATFORM-PROTECTED-CAPACITY'> protectedCapacity {
        satisfy protectedCapacityViewpoint;
        expose PlatformFunctionalArchitecture::CapacityProtection;
        expose PlatformFunctionalArchitecture::CapacityProtection::*;
    }
    viewpoint def <'HL-VP-PLATFORM-DEGRADATION'> PlatformDegradationViewpoint {
        doc /* After one VM or host loss, what can survive and what must be verified? */
    }
    viewpoint platformDegradationViewpoint : PlatformDegradationViewpoint;
    view <'HL-VIEW-PLATFORM-DEGRADATION'> platformDegradation {
        satisfy platformDegradationViewpoint;
        expose PlatformAvailabilityScenarios::'Platform availability mechanisms';
        expose SoftwareIntakeProductArchitecture::'Verified publication reference'::'intake-1';
        expose SoftwareIntakeProductArchitecture::referenceExample;
        expose PlatformProductArchitecture::virtualization;
        expose SoftwareIntakeProductArchitecture::recoverPublisher;
        expose SoftwareIntakeProductArchitecture::protectCachePair;
        expose PlatformProductArchitecture::recoverHostCapacity;
        expose SoftwareIntakeVerificationCases::checkPublisherRestoration;
        expose SoftwareIntakeVerificationCases::assessCacheVmLoss;
        expose ThreeHostBaseline::checkHostLoss;
    }
    viewpoint def <'HL-VP-SERVICE-PROTECTION-RESTORATION'> RestorationViewpoint {
        doc /* How does one service owner assess two deadlines for the same failure? */
    }
    viewpoint restorationViewpoint : RestorationViewpoint;
    view <'HL-VIEW-SERVICE-PROTECTION-RESTORATION'> serviceProtectionRestoration {
        satisfy restorationViewpoint;
        expose HomelabRecoveryRequirements::AssessRestoration;
        expose HomelabRecoveryRequirements::AssessRestoration::*;
        expose HomelabRecoveryRequirements::FailureRestorationPlan;
        expose HomelabRecoveryRequirements::RestorationSla;
        expose HomelabRecoveryRequirements::MeetsRestorationSla;
        expose HomelabRecoveryRequirements::failureRestoration;
    }
    viewpoint def <'HL-VP-PLATFORM-GUEST-EXAMPLES'> PlatformGuestExamplesViewpoint {
        doc /* How do the cache pair and publication worker reuse one provisioning
            behavior while keeping authority, evidence and protection distinct? */
    }
    viewpoint platformGuestExamplesViewpoint : PlatformGuestExamplesViewpoint;
    view <'HL-VIEW-PLATFORM-GUEST-EXAMPLES'> platformGuestExamples {
        satisfy platformGuestExamplesViewpoint;
        expose SoftwareIntakeProductArchitecture::referenceExample::'cache-1';
        expose SoftwareIntakeProductArchitecture::referenceExample::'cache-2';
        expose SoftwareIntakeProductArchitecture::HostSeparatedCacheService::'Keep Separate';
        expose SoftwareIntakeProductArchitecture::'Verified publication reference'::'intake-1';
        expose SoftwareIntakeProductArchitecture::cacheCapacity;
        expose SoftwareIntakeProductArchitecture::publicationCapacity;
        expose SoftwareIntakeProductArchitecture::provisionFirstCache;
        expose SoftwareIntakeProductArchitecture::provisionSecondCache;
        expose SoftwareIntakeProductArchitecture::provisionPublisher;
    }
    viewpoint def <'HL-VP-CEPH-DEPLOYMENT'> CephDeploymentViewpoint {
        doc /* Which Proxmox runtime hosts each monitor and OSD population, which media
            back those OSDs and which host networks must be ready? */
    }
    viewpoint cephDeploymentViewpoint : CephDeploymentViewpoint;
    view <'HL-VIEW-CEPH-DEPLOYMENT'> cephHostDeployment {
        satisfy cephDeploymentViewpoint;
        expose PlatformProductArchitecture::virtualization;
        expose FourHostMaintenance::runtimes;
        expose FourHostMaintenance::storage;
        expose PlatformProductArchitecture::deployedStorage;
        expose CephPlacementViews::deployment;
        expose PlatformNetworkArchitecture::'Platform network plan'::'Fabric';
    }
    viewpoint def <'HL-VP-SURVIVING-HARDWARE'> HardwareSizingViewpoint {
        doc /* Can the physical servers left after the selected outage carry every guest
            and its replicated disks with the required growth margin? */
    }
    viewpoint hardwareSizingViewpoint : HardwareSizingViewpoint;
    view <'HL-VIEW-SURVIVING-HARDWARE'> survivingHardware {
        satisfy hardwareSizingViewpoint;
        expose PlatformProductArchitecture::ProxmoxCapacityReview;
        expose PlatformProductArchitecture::ProxmoxVm;
        expose PlatformProductArchitecture::CephReplicatedBlockService;
        expose PlatformLogicalArchitecture::ServerEquipment;
        expose PlatformFunctionalArchitecture::assessCombinedCapacity;
        expose PlatformConfiguration::HardwarePolicy;
    }
    viewpoint def <'HL-VP-COMBINED-CAPACITY'> CombinedCapacityViewpoint {
        doc /* Can this exact topology carry all selected workloads together during
            normal service, each host loss and the selected maintenance windows? */
    }
    viewpoint combinedCapacityViewpoint : CombinedCapacityViewpoint;
    view <'HL-VIEW-COMBINED-CAPACITY'> combinedWorkloadCapacity {
        satisfy combinedCapacityViewpoint;
        expose PlatformUseCases::selectTopology;
        expose PlatformRequirements::combinedCapacity;
        expose PlatformFunctionalArchitecture::assessCombinedCapacity;
        expose PlatformVerificationCases::assessCombinedCapacity;
        expose PlatformConfiguration::DeploymentTopology;
        expose ThreeHostBaseline::configuration;
        expose FourHostMaintenance::configuration;
    }
    viewpoint def <'HL-VP-HOST-MAINTENANCE'> HostMaintenanceViewpoint {
        doc /* Why do we need at least four independent hosts to maintain any one
            while retaining HA, and what else must the operator verify? */
    }
    viewpoint hostMaintenanceViewpoint : HostMaintenanceViewpoint;
    view <'HL-VIEW-HOST-MAINTENANCE-WINDOW'> hostMaintenanceWindow {
        satisfy hostMaintenanceViewpoint;
        expose HomelabSystemSpecification::maintainHost;
        expose HomelabRecoveryRequirements::hostMaintenance;
        expose HomelabRecoveryVerificationCases::assessHostMaintenance;
        expose PlatformFunctionalArchitecture::maintainHostCapacity;
        expose FourHostMaintenance::configuration;
        expose FourHostMaintenance::runtimes;
        expose FourHostMaintenance::servers;
    }
    viewpoint def <'HL-VP-PLATFORM-SOLUTION'> SharedPlatformSolutionViewpoint {
        doc /* How does Tier 0 provide guests and spread independently protected VM groups?
            Which four hosts supply execution and replicated storage, and what limits maintenance? */
    }
    viewpoint sharedPlatformSolutionViewpoint : SharedPlatformSolutionViewpoint;
    view <'HL-VIEW-PLATFORM-SOLUTION'> sharedPlatformSolution {
        satisfy sharedPlatformSolutionViewpoint;
        expose HomelabRecoveryRequirements::hostMaintenance;
        expose PlatformFunctionalArchitecture::maintainHostCapacity;
        expose HomelabChangeFunctionalArchitecture::changeCapacity;
        expose PlatformVerificationCases::assessProtectedVmGroup;
        expose HomelabLogicalArchitecture::context::homelab::'Shared platform';
        expose PlatformFunctionalArchitecture::provisionTemplateGuest;
        expose PlatformFunctionalArchitecture::protectVmGroup;
        expose HomelabChangeFunctionalArchitecture::publishPlatformBaseline;
        expose PlatformGuestTemplates::'Approved managed Linux template';
        expose FourHostMaintenance::runtimes;
        expose FourHostMaintenance::servers;
        expose FourHostMaintenance::sharedVmDisks;
        expose PlatformProductArchitecture::defaultVmDisks;
        expose FourHostMaintenance::storage;
        expose HomelabLogicalArchitecture::context::homelab::Hardware;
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
    viewpoint def <'HL-VP-SENSITIVE'> SensitiveOperationViewpoint {
        doc /* Which Trust and Identity operations must independently confirm their
            committed outcome before reporting success? */
    }
    viewpoint sensitiveOperationViewpoint : SensitiveOperationViewpoint;
    view <'HL-VIEW-SENSITIVE'> sensitiveOperationCoverage {
        satisfy sensitiveOperationViewpoint;
        expose CryptographicTrustProductArchitecture::issuerOperations;
        expose IdentityProductArchitecture::accessOperations;
        expose ProtectedLoggingProductArchitecture::'Independent receipt authority';
        expose ProtectedLoggingFunctionalArchitecture::ReviewAuditContinuity;
        expose ProtectedLoggingVerificationCases::assessAuditContinuity;
    }
    viewpoint def <'HL-VP-AUDITED-RETIREMENT'> AuditedRetirementViewpoint {
        doc /* Where are retirement and its terminal outcome committed and which independent
            evidence must be verified before an individual success can be returned? */
    }
    viewpoint auditedRetirementViewpoint : AuditedRetirementViewpoint;
    view <'HL-VIEW-AUDITED-RETIREMENT'> auditedRetirement {
        satisfy auditedRetirementViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP';
        expose ProtectedLoggingProductArchitecture::'Independent receipt authority';
        expose ProtectedLoggingFunctionalArchitecture::reviewReceipt;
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
    viewpoint def <'HL-VP-ARTIFACT-REGISTRY-AUTHORITY'> ArtifactRegistryAuthorityViewpoint {
        doc /* How do authorized clients publish candidates and pull approved artifact versions? */
    }
    viewpoint artifactRegistryAuthorityViewpoint : ArtifactRegistryAuthorityViewpoint;
    view <'HL-VIEW-ARTIFACT-REGISTRY-AUTHORITY'> artifactRegistryAuthority {
        satisfy artifactRegistryAuthorityViewpoint;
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
    viewpoint def <'HL-VP-IDENTITY-FACTORS'> HumanSignInViewpoint {
        doc /* Which credentials and authorities distinguish ordinary sign-in from approval of an account switch? */
    }
    viewpoint humanSignInViewpoint : HumanSignInViewpoint;
    view <'HL-VIEW-IDENTITY-FACTORS'> passwordlessAccess {
        satisfy humanSignInViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::HumanProofAccepted;
    }
    viewpoint def <'HL-VP-IDENTITY-ENROLL'> HumanEnrollmentViewpoint {
        doc /* Where are the personal and spare keys registered and which policies enforce each sign-in? */
    }
    viewpoint humanEnrollmentViewpoint : HumanEnrollmentViewpoint;
    view <'HL-VIEW-IDENTITY-ENROLL'> humanEnrollment {
        satisfy humanEnrollmentViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::checkHumanEnrollment;
    }
    viewpoint def <'HL-VP-IDENTITY-ISSUE'> WorkstationIssuanceViewpoint {
        doc /* How does the broker bind a verified sign-in and local device proof to a short-lived listener certificate? */
    }
    viewpoint workstationIssuanceViewpoint : WorkstationIssuanceViewpoint;
    view <'HL-VIEW-IDENTITY-ISSUE'> workstationIssuance {
        satisfy workstationIssuanceViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::checkWorkstationIssuance;
    }
    viewpoint def <'HL-VP-IDENTITY-ELEVATION'> AdministratorElevationViewpoint {
        doc /* How does a managed target distinguish the paired switch, a diagnostic and an unrestricted request? */
    }
    viewpoint administratorElevationViewpoint : AdministratorElevationViewpoint;
    view <'HL-VIEW-IDENTITY-ELEVATION'> administratorElevation {
        satisfy administratorElevationViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::checkHostAccess;
    }
    viewpoint def <'HL-VP-TARGET-RECEIPTS'> TargetReceiptsViewpoint {
        doc /* Which host decision permits one transition, and when can the
            operator confirm an active session has ended? */
    }
    viewpoint targetReceiptsViewpoint : TargetReceiptsViewpoint;
    view <'HL-VIEW-TARGET-RECEIPTS'> targetReceipts {
        satisfy targetReceiptsViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access'::'Control target';
        expose IdentityProductArchitecture::accessOperations::'Authorize target command';
        expose IdentityProductArchitecture::accessOperations::'Terminate active session';
        expose IdentityFunctionalArchitecture::TargetRelease;
        expose IdentityFunctionalArchitecture::ClosureConfirmed;
        expose ProtectedLoggingProductArchitecture::'Independent receipt authority';
        expose IdentityVerificationCases::assessTargetReceipts;
    }
    viewpoint def <'HL-VP-WITHDRAWAL-RECEIPTS'> WithdrawalReceiptsViewpoint {
        doc /* Which original supports each denial, and which live evidence
            allows the operator to report that withdrawal as confirmed? */
    }
    viewpoint withdrawalReceiptsViewpoint : WithdrawalReceiptsViewpoint;
    view <'HL-VIEW-WITHDRAWAL-RECEIPTS'> withdrawalReceipts {
        satisfy withdrawalReceiptsViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityProductArchitecture::accessOperations::'Remove realm access';
        expose IdentityProductArchitecture::accessOperations::'Remove local sign-in';
        expose IdentityFunctionalArchitecture::WithdrawalAcknowledged;
        expose ProtectedLoggingProductArchitecture::'Independent receipt authority';
        expose IdentityVerificationCases::assessWithdrawalReceipts;
    }

    viewpoint def <'HL-VP-IDENTITY-WITHDRAWAL'> IdentityWithdrawalViewpoint {
        doc /* Which owners must confirm denial and active session termination within their approved windows? */
    }
    viewpoint identityWithdrawalViewpoint : IdentityWithdrawalViewpoint;
    view <'HL-VIEW-IDENTITY-WITHDRAWAL'> identityWithdrawal {
        satisfy identityWithdrawalViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::checkWithdrawal;
        expose IdentityFunctionalArchitecture::checkCredentialRecovery;
    }
    viewpoint def <'HL-VP-IDENTITY-EVIDENCE'> AccessEvidenceViewpoint {
        doc /* Which host or pod supplies each decision and where is its protected original? */
    }
    viewpoint accessEvidenceViewpoint : AccessEvidenceViewpoint;
    view <'HL-VIEW-IDENTITY-EVIDENCE'> identityProtectedEvidence {
        satisfy accessEvidenceViewpoint;
        expose IdentityProductArchitecture::'Access lifecycle evidence';
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::reviewAccessEvents;
    }
    viewpoint def <'HL-VP-IDENTITY-SSH'> HostAdministrationViewpoint {
        doc /* Which SSH routes reach each tier and where is privileged work authorized? */
    }
    viewpoint hostAdministrationViewpoint : HostAdministrationViewpoint;
    view <'HL-VIEW-IDENTITY-SSH'> hostAdministration {
        satisfy hostAdministrationViewpoint;
        expose IdentityProductArchitecture::'Passwordless host access';
        expose IdentityFunctionalArchitecture::checkHostAccess;
    }
    viewpoint def <'HL-VP-PRIVATE-KUBERNETES-API-ENDPOINT'> PrivateKubernetesApiEndpointViewpoint {
        doc /* How does the private Control API VIP reach Control KaaS through independent gateways? */
    }
    viewpoint privateKubernetesApiEndpointViewpoint : PrivateKubernetesApiEndpointViewpoint;
    view <'HL-VIEW-PRIVATE-KUBERNETES-API-ENDPOINT'> privateKubernetesApiEndpoint {
        satisfy privateKubernetesApiEndpointViewpoint;
        expose HomelabPrivateApiEndpoint::'Private Control API reference';
    }

    viewpoint def <'HL-VP-PRIVATE-API-GATEWAY-BACKING'> PrivateApiGatewayBackingViewpoint {
        doc /* Which distinct example hosts carry the existing gateway guests and what confirms
            that the surviving gateway owns the same private VIP after a single active-peer loss? */
    }
    viewpoint privateApiGatewayBackingViewpoint : PrivateApiGatewayBackingViewpoint;
    view <'HL-VIEW-PRIVATE-API-GATEWAY-BACKING'> privateApiGatewayBacking {
        satisfy privateApiGatewayBackingViewpoint;
        expose HomelabPrivateApiEndpoint::'Private Control API reference';
        expose HomelabPrivateApiEndpoint::assessPrivateApiGatewayLoss;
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

    viewpoint def <'HL-VP-DELIVERY-PROMOTION-BOUNDARY'> DeliveryPromotionBoundaryViewpoint {
        doc /* How does Spinnaker call the selected promotion authority and where do the Git
            and signing privileges stay before Tier 1 Flux reads the accepted revision? */
    }
    viewpoint deliveryPromotionBoundaryViewpoint : DeliveryPromotionBoundaryViewpoint;
    view <'HL-VIEW-DELIVERY-PROMOTION-BOUNDARY'> deliveryPromotionBoundary {
        satisfy deliveryPromotionBoundaryViewpoint;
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
    viewpoint def <'HL-VP-DELIVERY-KUBERNETES-JOB-IMAGE-START'> DeliveryKubernetesJobImageStartViewpoint {
        doc /* Which existing Kubernetes runtime starts the approved image after the
            manager creates a bounded job pod in the selected runner profile? */
    }
    viewpoint deliveryKubernetesJobImageStartViewpoint : DeliveryKubernetesJobImageStartViewpoint;
    view <'HL-VIEW-DELIVERY-KUBERNETES-JOB-IMAGE-START'> deliveryKubernetesJobImageStart {
        satisfy deliveryKubernetesJobImageStartViewpoint;
        expose HomelabDeliveryReferenceBehavior::runKubernetesBuildJob::startImage;
        expose HomelabLogicalArchitecture::context::homelab::'Services KaaS';
        expose HomelabDeliveryReferenceBehavior::'Starts the approved Kubernetes job image';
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
    viewpoint def <'HL-VP-LOG-AND-TRACE-QUERIES'> LogAndTraceQueriesViewpoint {
        doc /* How does OpenSearch Dashboards query its approved OpenSearch indices? */
    }
    viewpoint logAndTraceQueriesViewpoint : LogAndTraceQueriesViewpoint;
    view <'HL-VIEW-LOG-AND-TRACE-QUERIES'> logAndTraceQueries {
        satisfy logAndTraceQueriesViewpoint;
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
    viewpoint def <'HL-VP-DEPLOYMENT-ORDER'> ReferenceInstallationOrderViewpoint {
        doc /* What outcome follows each stage along the new-installation reference path? */
    }
    viewpoint referenceInstallationOrderViewpoint : ReferenceInstallationOrderViewpoint;
    view <'HL-VIEW-DEPLOYMENT-ORDER'> referenceInstallationOrder {
        satisfy referenceInstallationOrderViewpoint;
        expose HomelabDeploymentLifecycle::CommissionReferenceInstallation;
    }
    viewpoint def <'HL-VP-FOUNDATION-REFERENCE'> FoundationBootstrapReferenceViewpoint {
        doc /* How does an authorized workstation prepare the platform through the execution host? */
    }
    viewpoint foundationBootstrapReferenceViewpoint : FoundationBootstrapReferenceViewpoint;
    view <'HL-VIEW-FOUNDATION-REFERENCE'> foundationBootstrapReference {
        satisfy foundationBootstrapReferenceViewpoint;
        expose HomelabFoundationReference::'Foundation bootstrap reference';
    }
    viewpoint def <'HL-VP-TIER-OWNERSHIP'> TierRepositoryOwnershipViewpoint {
        doc /* Which repositories own tier resources and state, and what is Shared's role? */
    }
    viewpoint tierRepositoryOwnershipViewpoint : TierRepositoryOwnershipViewpoint;
    view <'HL-VIEW-TIER-OWNERSHIP'> tierRepositoryOwnership {
        satisfy tierRepositoryOwnershipViewpoint;
        expose HomelabTierOwnership::RepositoryOwnership;
    }
    viewpoint def <'HL-VP-PLATFORM-NETWORK-PLAN'> PlatformNetworkPlanViewpoint {
        doc /* Which reference networks belong to each protection zone, and which host transport is separate? */
    }
    viewpoint platformNetworkPlanViewpoint : PlatformNetworkPlanViewpoint;
    view <'HL-VIEW-PLATFORM-NETWORK-PLAN'> platformNetworkPlan {
        satisfy platformNetworkPlanViewpoint;
        expose PlatformNetworkArchitecture::'Platform network plan';
    }

    viewpoint def <'HL-VP-PLATFORM-NETWORK-ATTACHMENTS'> PlatformNetworkAttachmentsViewpoint {
        doc /* How do selected deployment owners consume purpose networks without making tiers into zone memberships? */
    }
    viewpoint platformNetworkAttachmentsViewpoint : PlatformNetworkAttachmentsViewpoint;
    view <'HL-VIEW-PLATFORM-NETWORK-ATTACHMENTS'> platformNetworkAttachments {
        satisfy platformNetworkAttachmentsViewpoint;
        expose SoftwareIntakeProductArchitecture::'Software Intake proxy pair';
        expose PlatformNetworkArchitecture::'Lab KaaS node interfaces';
        expose PlatformNetworkArchitecture::'runner-1 / Podman option';
        expose PlatformNetworkArchitecture::'Services KaaS node interfaces';
        expose PlatformNetworkArchitecture::'Control KaaS node interfaces';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Edge / DMZ'::'External edge';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Edge / DMZ'::'Delivery edge';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Services'::'Application services';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Services'::'Lab environments';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Control'::'Control cluster';
    }
    viewpoint def <'HL-VP-CACHE-GUEST-REALIZATION'> CacheGuestRealizationViewpoint {
        doc /* What does each cache VM own? Follow the shared definition through Linux,
            Squid, keepalived, the guest agent, local disks and initialization. Which
            network supplies the static configuration and prepared VNet port? */
    }
    viewpoint cacheGuestRealizationViewpoint : CacheGuestRealizationViewpoint;
    view <'HL-VIEW-CACHE-GUEST-REALIZATION'> cacheGuestRealization {
        satisfy cacheGuestRealizationViewpoint;
        expose SoftwareIntakeProductArchitecture::VirtualCacheGuest;
        expose SoftwareIntakeProductArchitecture::referenceExample::'External edge';
        expose SoftwareIntakeProductArchitecture::CacheGuestOnPreparedEdge;
    }
    viewpoint def <'HL-VP-CACHE-CLONES'> CacheClonesViewpoint {
        doc /* Which two guests derive from the approved Linux template? Distinguish the
            original image and source disk from the guest devices and their runtime providers. */
    }
    viewpoint cacheClonesViewpoint : CacheClonesViewpoint;
    view <'HL-VIEW-CACHE-CLONES'> cacheClones {
        satisfy cacheClonesViewpoint;
        expose SoftwareIntakeProductArchitecture::referenceExample;
        expose PlatformRequirements::independentTemplateClone;
        expose SoftwareIntakeProductArchitecture::checkFirstClone;
        expose SoftwareIntakeProductArchitecture::checkSecondClone;
    }
    viewpoint def <'HL-VP-SOFTWARE-INTAKE-OBLIGATIONS'> SoftwareIntakeObligationsViewpoint {
        doc /* Which roles own admission, response reuse, integrity, independent recovery and egress? */
    }
    viewpoint softwareIntakeObligationsViewpoint : SoftwareIntakeObligationsViewpoint;
    view <'HL-VIEW-SOFTWARE-INTAKE-OBLIGATIONS'> softwareIntakeObligations {
        satisfy softwareIntakeObligationsViewpoint;
        expose SoftwareIntakeRequirements::*;
    }
    viewpoint def <'HL-VP-INFRASTRUCTURE-TRUST-CHAIN'> InfrastructureTrustChainViewpoint {
        doc /* How does the relying party tie the service leaf to the exact approved infrastructure chain? */
    }
    viewpoint infrastructureTrustChainViewpoint : InfrastructureTrustChainViewpoint;
    view <'HL-VIEW-INFRASTRUCTURE-TRUST-CHAIN'> infrastructureTrustChain {
        satisfy infrastructureTrustChainViewpoint;
        expose HomelabInfrastructureTrustChain::infrastructureTrustChain;
    }
    viewpoint def <'HL-VP-CRYPTOGRAPHIC-TRUST-SOLUTION'> CryptographicTrustSolutionViewpoint {
        doc /* What must be ready for an application to use the infrastructure CA?
            Distinguish the offline ceremony, online issuer, publication, signing
            provider, independent recovery and shared guest infrastructure. */
    }
    viewpoint cryptographicTrustSolutionViewpoint : CryptographicTrustSolutionViewpoint;
    view <'HL-VIEW-CRYPTOGRAPHIC-TRUST-SOLUTION'> cryptographicTrustSolution {
        satisfy cryptographicTrustSolutionViewpoint;
        expose CryptographicTrustProductArchitecture::'Certificate authority solution';
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
        expose HomelabOfflineCertificateAuthority::ceremony;
        expose HomelabRuntimeTrust::runtimeTrust;
    }
    viewpoint def <'HL-VP-CERTIFICATE-LIFECYCLE'> CertificateLifecycleViewpoint {
        doc /* When can the service install a replacement and how does a client
            demonstrate rejection of the revoked certificate? */
    }
    viewpoint certificateLifecycleViewpoint : CertificateLifecycleViewpoint;
    view <'HL-VIEW-CERTIFICATE-LIFECYCLE'> certificateLifecycle {
        satisfy certificateLifecycleViewpoint;
        expose CryptographicTrustProductArchitecture::'Certificate lifecycle';
        expose CryptographicTrustUseCases::replaceOrWithdrawLeaf;
        expose CryptographicTrustRequirements::leafLifecycle;
        expose CryptographicTrustVerificationCases::assessLeafLifecycle;
    }
    viewpoint def <'HL-VP-ISSUER-RECEIPT'> IssuerReceiptViewpoint {
        doc /* What withholds a new leaf, preserves denial and confirms the original
            OpenXPKI workflow after the issuer commits its decision? */
    }
    viewpoint issuerReceiptViewpoint : IssuerReceiptViewpoint;
    view <'HL-VIEW-ISSUER-RECEIPT'> issuerReceipt {
        satisfy issuerReceiptViewpoint;
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
        expose CryptographicTrustProductArchitecture::issuerOperations;
        expose CryptographicTrustRequirements::issuerReceipts;
        expose CryptographicTrustVerificationCases::assessIssuerReceipts;
    }
    viewpoint def <'HL-VP-PROTECTED-LOGGING-SOLUTION'> ProtectedLoggingSolutionViewpoint {
        doc /* Which paths deliver enrolled records to the collector and who
            retains the earlier issuer records and the subsequent originals? */
    }
    viewpoint protectedLoggingSolutionViewpoint : ProtectedLoggingSolutionViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-SOLUTION'> protectedLoggingSolution {
        satisfy protectedLoggingSolutionViewpoint;
        expose ProtectedLoggingProductArchitecture::'Protected logging solution';
        expose ProtectedLoggingFunctionalArchitecture::reviewHandoff;
        expose ProtectedLoggingVerificationCases::assessProtectedHandoff;
        expose ProtectedLoggingVerificationCases::assessOriginalCustody;
    }
    viewpoint def <'HL-VP-PROTECTED-LOGGING-PRODUCER'> ProtectedLoggingProducerViewpoint {
        doc /* Which local sources feed each enrolled stream, where does the receiver
            retain the originals and how is continuity checked after interruption? */
    }
    viewpoint protectedLoggingProducerViewpoint : ProtectedLoggingProducerViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-PRODUCER'> protectedLoggingProducer {
        satisfy protectedLoggingProducerViewpoint;
        expose ProtectedLoggingProductArchitecture::'Issuer evidence path';
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference'::'ca-1';
        expose IndependentOperationsProductArchitecture::'Protected logging reference path'::'log-1';
        expose ProtectedLoggingFunctionalArchitecture::reviewProducer;
        expose ProtectedLoggingVerificationCases::assessProducerContinuity;
    }
    viewpoint def <'HL-VP-OBSERVABILITY-SOLUTION'> ObservabilitySolutionViewpoint {
        doc /* How do approved signals reach the Services KaaS readers while
            original custody and independent monitoring remain available separately? */
    }
    viewpoint observabilitySolutionViewpoint : ObservabilitySolutionViewpoint;
    view <'HL-VIEW-OBSERVABILITY-SOLUTION'> observabilitySolution {
        satisfy observabilitySolutionViewpoint;
        expose ObservabilityProductArchitecture::'Services KaaS observability solution';
        expose ObservabilityRequirements::completeRead;
        expose ObservabilityRequirements::restrictedCopy;
        expose ObservabilityVerificationCases::assessQueryRecovery;
        expose ObservabilityVerificationCases::assessSearchScope;
    }
    viewpoint def <'HL-VP-TRUST-ISSUER-HANDOFF'> TrustIssuerHandoffViewpoint {
        doc /* Which commissioning, use and recovery scenarios must the operator
            demonstrate, and what technical checks inform the owner's decision? */
    }
    viewpoint trustIssuerHandoffViewpoint : TrustIssuerHandoffViewpoint;
    view <'HL-VIEW-TRUST-ISSUER-HANDOFF'> trustIssuerHandoff {
        satisfy trustIssuerHandoffViewpoint;
        expose CryptographicTrustUseCases::commissionIssuer;
        expose CryptographicTrustUseCases::useInfrastructureTrust;
        expose CryptographicTrustUseCases::recoverIssuer;
        expose CryptographicTrustRequirements::independentIssuer;
        expose CryptographicTrustFunctionalArchitecture::assessActivation;
        expose CryptographicTrustVerificationCases::assessIssuerReadiness;
        expose CryptographicTrustVerificationCases::checkIssuerRestoration;
        expose HomelabIssuerProductArchitecture::checkIssuerClone;
        expose PlatformVerificationCases::assessGuestHandoff;
        expose HomelabInfrastructureTrustChain::assessInfrastructureTrustPath;
        expose HomelabIssuerProductArchitecture::assessOriginalIssuerRecovery;
    }
    viewpoint def <'HL-VP-INFRASTRUCTURE-ISSUER-REALIZATION'> InfrastructureIssuerRealizationViewpoint {
        doc /* How is the selected OpenXPKI issuer deployed, attached and backed by shared providers? */
    }
    viewpoint infrastructureIssuerRealizationViewpoint : InfrastructureIssuerRealizationViewpoint;
    view <'HL-VIEW-INFRASTRUCTURE-ISSUER-REALIZATION'> infrastructureIssuerRealization {
        satisfy infrastructureIssuerRealizationViewpoint;
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
    }
    viewpoint def <'HL-VP-ISSUER-ORIGINAL-RECOVERY'> OriginalIssuerRecoveryViewpoint {
        doc /* How does the original infrastructure issuer preserve its compatible
            independent recovery inputs and resume only the approved Tier 0 writer? */
    }
    viewpoint originalIssuerRecoveryViewpoint : OriginalIssuerRecoveryViewpoint;
    view <'HL-VIEW-ISSUER-ORIGINAL-RECOVERY'> originalIssuerRecovery {
        satisfy originalIssuerRecoveryViewpoint;
        expose HomelabIssuerProductArchitecture::'Original infrastructure issuer recovery';
        expose HomelabIssuerProductArchitecture::assessOriginalIssuerRecovery;
    }


    viewpoint def <'HL-VP-INFRASTRUCTURE-ISSUER-ROUTINE-PUBLIC-OBJECTS'> InfrastructureIssuerPublicObjectsViewpoint {
        doc /* How does the selected issuer supply its signed public authority objects to the
            distinct publication responsibility? */
    }
    viewpoint infrastructureIssuerPublicObjectsViewpoint : InfrastructureIssuerPublicObjectsViewpoint;
    view <'HL-VIEW-INFRASTRUCTURE-ISSUER-ROUTINE-PUBLIC-OBJECTS'> infrastructureIssuerPublicObjects {
        satisfy infrastructureIssuerPublicObjectsViewpoint;
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
        expose HomelabTrustAndEvidenceVerification::assessPublicTrustObjects;
    }
    viewpoint def <'HL-VP-BOOT-INTEGRITY-KEY-PROTECTION'> BootIntegrityAndKeyProtectionViewpoint {
        doc /* How do signed boot, peer trust, enrolled storage and independent recovery
            protect distinct parts of a selected host or guest installation? */
    }
    viewpoint bootIntegrityAndKeyProtectionViewpoint : BootIntegrityAndKeyProtectionViewpoint;
    view <'HL-VIEW-BOOT-INTEGRITY-KEY-PROTECTION'> bootIntegrityAndKeyProtection {
        satisfy bootIntegrityAndKeyProtectionViewpoint;
        expose HomelabLogicalArchitecture::Homelab::Trust;
        expose PlatformBootIntegrity::bootProtectionReview;
        expose HomelabRuntimeTrust::runtimeTrust;
        expose HomelabOfflineCertificateAuthority::ceremony;
    }
    doc /* SkyView's shared-view sidecar selects concrete native identities and stores layout.
        Native viewpoints/views describe intent. Published views include structural selections
        and a straight-line commissioning path. Their saved selections do not establish
        general native view-filter execution. */

    viewpoint def <'HL-VP-KUBERNETES-CLUSTER-PROVISIONING'> ClusterProvisioningViewpoint {
        doc /* Which tier owns each cluster's infrastructure and bootstrap state, and
            which provider supplies the virtual machines for all three clusters? */
    }
    viewpoint clusterProvisioningViewpoint : ClusterProvisioningViewpoint;
    view <'HL-VIEW-KUBERNETES-CLUSTER-PROVISIONING'> clusterProvisioning {
        satisfy clusterProvisioningViewpoint;
        expose KubernetesProductArchitecture::'Cluster provisioning';
        expose KubernetesProductArchitecture::'Cluster provisioning'::*;
    }

    viewpoint def <'HL-VP-CONTROL-BASIC-PLATFORM'> ControlBasicPlatformViewpoint {
        doc /* Which Stage 4 products and dependencies make Control KaaS ready for its applications? */
    }
    viewpoint controlBasicPlatformViewpoint : ControlBasicPlatformViewpoint;
    view <'HL-VIEW-CONTROL-BASIC-PLATFORM'> controlBasicPlatform {
        satisfy controlBasicPlatformViewpoint;
        expose ControlPlatformProductArchitecture::'Basic Control platform reference';
    }

    viewpoint def <'HL-VP-CONTROL-TALOS-VM-REALIZATION'> ControlTalosVmRealizationViewpoint {
        doc /* How does a selected signed Talos Control VM place guest services on its own
            operating system and use network, firmware, TPM, installation and live storage
            inputs? Follow the existing Control member allocations for the physical slots. */
    }
    viewpoint controlTalosVmRealizationViewpoint : ControlTalosVmRealizationViewpoint;
    view <'HL-VIEW-CONTROL-TALOS-VM-REALIZATION'> controlTalosVmRealization {
        satisfy controlTalosVmRealizationViewpoint;
        expose ControlKaasTalosReference::SignedTalosControlPlaneVm;
    }

    viewpoint def <'HL-VP-INFRASTRUCTURE-ISSUER-OBLIGATIONS'> InfrastructureIssuerObligationsViewpoint {
        doc /* Which native enrollment obligation and separate signing and completion
            contracts govern the selected infrastructure issuer, and which runtime realizes it? */
    }
    viewpoint infrastructureIssuerObligationsViewpoint : InfrastructureIssuerObligationsViewpoint;
    view <'HL-VIEW-INFRASTRUCTURE-ISSUER-OBLIGATIONS'> infrastructureIssuerObligations {
        satisfy infrastructureIssuerObligationsViewpoint;
        expose HomelabRuntimeTrust::runtimeTrust;
        expose HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
        expose HomelabCertificateEnrollment::certificateEnrollmentBoundary;
        expose HomelabCertificateEnrollment::IssuanceCompletion;
        expose HomelabRecoveryRequirements::controlAuditReceipt;
    }

    viewpoint def <'HL-VP-DIRECT-CEPH-FABRIC'> DirectCephFabricViewpoint {
        doc /* How can three existing Proxmox hosts use an optional OVS/RSTP storage fabric,
            which dedicated NIC and cable roles provide it, and which two Ceph paths need
            independent network qualification? */
    }
    viewpoint directCephFabricViewpoint : DirectCephFabricViewpoint;
    view <'HL-VIEW-DIRECT-CEPH-FABRIC'> directCephFabric {
        satisfy directCephFabricViewpoint;
        expose ProxmoxHostNetworkRealization::DirectMeshStorageTopology;
        expose ProxmoxHostNetworkRealization::assessDirectCephFabric;
    }


    viewpoint def <'HL-VP-PROXMOX-HOST-UNDERLAY'> ProxmoxHostUnderlayViewpoint {
        doc /* Which interfaces and settings belong to each bond, which bond feeds each bridge,
            and which host VLAN owns the default route? Trace the two Corosync paths to
            distinct bonds. Follow guest DHCP and DNS separately. */
    }
    viewpoint proxmoxHostUnderlayViewpoint : ProxmoxHostUnderlayViewpoint;
    view <'HL-VIEW-PROXMOX-HOST-UNDERLAY'> proxmoxHostUnderlay {
        satisfy proxmoxHostUnderlayViewpoint;
        expose ProxmoxHostNetworkRealization::SwitchedDualHostPaths;
        expose PlatformRequirements::redundantCorosync;
        expose ProxmoxHostNetworkRealization::assessSwitchedHost;
    }

    viewpoint def <'HL-VP-VAULT-PERSISTENCE-AND-PLACEMENT'> VaultPersistenceAndPlacementViewpoint {
        doc /* How do separate Raft data and local file audit claims reach the selected block
            class, and where would the proposed Raft backing place Ceph services? Member A
            illustrates the claims shared by the same member type on A, B and C. Choosing a
            CSI owner does not select the proposed pool or assign a PVC to an OSD. */
    }
    viewpoint vaultPersistenceAndPlacementViewpoint : VaultPersistenceAndPlacementViewpoint;
    view <'HL-VIEW-VAULT-PERSISTENCE-AND-PLACEMENT'> vaultPersistenceAndPlacement {
        satisfy vaultPersistenceAndPlacementViewpoint;
        expose ControlServicesProductArchitecture::secretService;
        expose ControlPlatformProductArchitecture::'Basic Control platform reference';
        expose PlatformProductArchitecture::replicatedBlock;
        expose PlatformProductArchitecture::virtualization;
        expose HomelabLogicalArchitecture::context::homelab::Hardware::'Physical servers';
    }

    viewpoint def <'HL-VP-SECRET-ACCESS-AND-RECOVERY-CONTEXT'> SecretAccessAndRecoveryContextViewpoint {
        doc /* How does an authorized consumer use the scoped secret service, and where do
            its durable state, protected audit and independent recovery inputs belong? */
    }
    viewpoint secretAccessAndRecoveryContextViewpoint : SecretAccessAndRecoveryContextViewpoint;
    view <'HL-VIEW-SECRET-ACCESS-AND-RECOVERY-CONTEXT'> secretAccessAndRecoveryContext {
        satisfy secretAccessAndRecoveryContextViewpoint;
        expose HomelabSecretAccess::retrieveScopedSecret;
        expose HomelabSecretAccess::scopedSecretAccess;
        expose HomelabSecretAccess::assessScopedSecretAccess;
        expose HomelabCapabilityArchitecture::TrustServices::Secrets;
        expose ControlServicesProductArchitecture::secretService;
        expose ControlApplicationsReference::'Control application reference placement';
        expose HomelabRecoveryRequirements::controlAuditReceipt;
        expose RecoveryAccessArchitecture::'Authorized recovery path';
    }

    viewpoint def <'HL-VP-VAULT-AUDIT-DELIVERY-AND-ACCEPTANCE'> VaultAuditDeliveryAndAcceptanceViewpoint {
        doc /* Where are Vault's local file audit and configured stdout/Fluent Bit forwarding,
            and which independent receipt must a classified persistent write wait for? The
            committed terminal outcome is required. The repository does not establish a
            qualified production bridge from this forwarding path to the receipt exchange. */
    }
    viewpoint vaultAuditDeliveryAndAcceptanceViewpoint : VaultAuditDeliveryAndAcceptanceViewpoint;
    view <'HL-VIEW-VAULT-AUDIT-DELIVERY-AND-ACCEPTANCE'> vaultAuditDeliveryAndAcceptance {
        satisfy vaultAuditDeliveryAndAcceptanceViewpoint;
        expose ControlServicesProductArchitecture::secretService;
        expose ControlApplicationsReference::'Control application reference placement';
        expose HomelabRecoveryRequirements::controlAuditReceipt;
        expose HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
    }

    viewpoint def <'HL-VP-PUBLIC-EDGE-GUEST'> PublicEdgeGuestViewpoint {
        doc /* How does a selected public-edge example member host the VIP and listener software,
            attach to the same edge network and use a local datastore on an eligible Proxmox node? */
    }
    viewpoint publicEdgeGuestViewpoint : PublicEdgeGuestViewpoint;
    view <'HL-VIEW-PUBLIC-EDGE-GUEST'> publicEdgeGuest {
        satisfy publicEdgeGuestViewpoint;
        expose HomelabAccessProductArchitecture::ReferenceEdgeMember;
    }

    viewpoint def <'HL-VP-IDENTITY-GUEST-REALIZATION'> IdentityGuestRealizationViewpoint {
        doc /* How do the selected dedicated directory members use the approved guest
            image, directory network, processor and local storage providers? */
    }
    viewpoint identityGuestRealizationViewpoint : IdentityGuestRealizationViewpoint;
    view <'HL-VIEW-IDENTITY-GUEST-REALIZATION'> identityGuestRealization {
        satisfy identityGuestRealizationViewpoint;
        expose HomelabLogicalArchitecture::Homelab::Identity;
        expose IdentityProductArchitecture::'Identity deployment reference';
    }

    viewpoint def <'HL-VP-PROTECTED-LOGGING-RECEIVER'> ProtectedLoggingReceiverViewpoint {
        doc /* How does log-1 realize independent intake on a Tier 0 VM, attach to the
            management network and retain originals on dedicated host-local storage? */
    }
    viewpoint protectedLoggingReceiverViewpoint : ProtectedLoggingReceiverViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-RECEIVER'> protectedLoggingReceiver {
        satisfy protectedLoggingReceiverViewpoint;
        expose IndependentOperationsProductArchitecture::'Protected logging reference path';
    }

    viewpoint def <'HL-VP-PROTECTED-LOGGING-ROUTING'> ProtectedLoggingRoutingViewpoint {
        doc /* Which endpoint does the reference sender use, and what producer or shared
            endpoint integration would add the optional second receiver? Separate receiver
            custody remains independent from endpoint and receipt choices. */
    }
    viewpoint protectedLoggingRoutingViewpoint : ProtectedLoggingRoutingViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-ROUTING'> protectedLoggingRouting {
        satisfy protectedLoggingRoutingViewpoint;
        expose IndependentOperationsProductArchitecture::'Protected logging reference path';
    }

    viewpoint def <'HL-VP-PROTECTED-CHECKPOINT-RECOVERY'> ProtectedCheckpointRecoveryViewpoint {
        doc /* Where are the originals and selected checkpoint/backup copies retained, and what
            remains outside the independent producer-visible receipt qualification? */
    }
    viewpoint protectedCheckpointRecoveryViewpoint : ProtectedCheckpointRecoveryViewpoint;
    view <'HL-VIEW-PROTECTED-CHECKPOINT-RECOVERY'> protectedCheckpointRecovery {
        satisfy protectedCheckpointRecoveryViewpoint;
        expose IndependentOperationsProductArchitecture::'Protected logging reference path';
        expose HomelabRecoveryRequirements::controlAuditReceipt;
    }

    viewpoint def <'HL-VP-PUBLIC-EDGE-CLONE-PROVENANCE'> PublicEdgeCloneProvenanceViewpoint {
        doc /* What does the approved Linux template supply to the edge guest, and which
            device settings and initialization inputs belong to the resulting guest? */
    }
    viewpoint publicEdgeCloneProvenanceViewpoint : PublicEdgeCloneProvenanceViewpoint;
    view <'HL-VIEW-PUBLIC-EDGE-CLONE-PROVENANCE'> publicEdgeCloneProvenance {
        satisfy publicEdgeCloneProvenanceViewpoint;
        expose HomelabAccessProductArchitecture::ReferenceEdgeMember;
    }

    viewpoint def <'HL-VP-PUBLIC-EDGE-TEMPLATE-CONTENTS'> PublicEdgeTemplateContentsViewpoint {
        doc /* Which approved image contents and initial devices belong to the selected
            stopped Proxmox template used by the edge guest? */
    }
    viewpoint publicEdgeTemplateContentsViewpoint : PublicEdgeTemplateContentsViewpoint;
    view <'HL-VIEW-PUBLIC-EDGE-TEMPLATE-CONTENTS'> publicEdgeTemplateContents {
        satisfy publicEdgeTemplateContentsViewpoint;
        expose HomelabAccessProductArchitecture::ReferenceEdgeMember;
    }

    viewpoint def <'HL-VP-CEPH-OSD-PHYSICAL-BACKING'> CephOsdPhysicalBackingViewpoint {
        doc /* How does an OSD trace its required data and optional separate DB/WAL extents
            to its own host's configured data tier and to physical media? Distinguish Ceph's
            observed or configured CRUSH device class from physical identity and placement.
            This view concerns reusable allocation roles. Site hardware bindings remain open. */
    }
    viewpoint cephOsdPhysicalBackingViewpoint : CephOsdPhysicalBackingViewpoint;
    view <'HL-VIEW-CEPH-OSD-PHYSICAL-BACKING'> cephOsdPhysicalBacking {
        satisfy cephOsdPhysicalBackingViewpoint;
        expose PlatformProductArchitecture::deployedStorage;
        expose PlatformProductArchitecture::CephHostServices;
        expose PlatformProductArchitecture::CephObjectStorageService;
        expose PlatformProductArchitecture::CephHostDataTier;
        expose PlatformProductArchitecture::CephBlockExtent;
        expose PlatformProductArchitecture::CephPhysicalStorageDevice;
        expose HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';
    }

    viewpoint def <'HL-VP-PROTECTED-INFRASTRUCTURE-RUNNER'> ProtectedInfrastructureRunnerViewpoint {
        doc /* How does the optional protected infrastructure runner realize the existing
            trusted execution role, and how is its recovery independent? */
    }
    viewpoint protectedInfrastructureRunnerViewpoint : ProtectedInfrastructureRunnerViewpoint;
    view <'HL-VIEW-PROTECTED-INFRASTRUCTURE-RUNNER'> protectedInfrastructureRunner {
        satisfy protectedInfrastructureRunnerViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Build execution boundaries';
    }

    viewpoint def <'HL-VP-VERIFIED-PUBLICATION-GUEST'> VerifiedPublicationGuestViewpoint {
        doc /* How does the Tier 1 worker use its approved clone source, prepared network,
            independently owned virtual disks and a local datastore on one eligible host? */
    }
    viewpoint verifiedPublicationGuestViewpoint : VerifiedPublicationGuestViewpoint;
    view <'HL-VIEW-VERIFIED-PUBLICATION-GUEST'> verifiedPublicationGuest {
        satisfy verifiedPublicationGuestViewpoint;
        expose SoftwareIntakeProductArchitecture::'Verified publication reference';
    }


    viewpoint def <'HL-VP-GUEST-ATTACHMENT-VARIANTS'> GuestAttachmentVariantsViewpoint {
        doc /* Which Proxmox zones and VNets supply the selected guests, and how does
            an explicit tagged-bridge override in IaC differ from that selection? */
    }
    viewpoint guestAttachmentVariantsViewpoint : GuestAttachmentVariantsViewpoint;
    view <'HL-VIEW-GUEST-ATTACHMENT-VARIANTS'> guestAttachmentVariants {
        satisfy guestAttachmentVariantsViewpoint;
        expose PlatformProductArchitecture::'Aligned guest SDN';
        expose PlatformProductArchitecture::guestAttachmentProfile;
        expose PlatformProductArchitecture::TaggedBridgeGuestAttachment;
        expose PlatformProductArchitecture::ProxmoxSdnZone;
        expose PlatformProductArchitecture::ProxmoxProtectionAlignedSdnGroups;
        expose PlatformProductArchitecture::ProxmoxSdnVNet;
    }

    viewpoint def <'HL-VP-GITLAB-DATA-BACKUP'> GitLabDataBackupViewpoint {
        doc /* How does each GitLab data VM retain its encrypted cold component copy away
            from live storage, and who can use that copy in an isolated restore? */
    }
    viewpoint gitLabDataBackupViewpoint : GitLabDataBackupViewpoint;
    view <'HL-VIEW-GITLAB-DATA-BACKUP'> gitLabDataBackup {
        satisfy gitLabDataBackupViewpoint;
        expose GitLabDataBackupRealization::'GitLab data VM filesystem backup reference';
    }

    viewpoint def <'HL-VP-KEYCLOAK-FILES-BACKUP'> KeycloakFilesBackupViewpoint {
        doc /* How does the selected file-mode job read the existing Keycloak database
            and retain verified complete sets on an independently commissioned NAS? */
    }
    viewpoint keycloakFilesBackupViewpoint : KeycloakFilesBackupViewpoint;
    view <'HL-VIEW-KEYCLOAK-FILES-BACKUP'> keycloakFilesBackup {
        satisfy keycloakFilesBackupViewpoint;
        expose ControlApplicationsReference::'Control application reference placement';
        expose ControlApplicationsReference::'Keycloak database file-mode backup';
    }

    viewpoint def <'HL-VP-OFFSITE-RECOVERY-PATH'> OffsiteRecoveryPathViewpoint {
        doc /* How does an authorized recovery retain and select an independently available
            offsite copy when the first repository is lost? */
    }
    viewpoint offsiteRecoveryPathViewpoint : OffsiteRecoveryPathViewpoint;
    view <'HL-VIEW-OFFSITE-RECOVERY-PATH'> offsiteRecoveryPath {
        satisfy offsiteRecoveryPathViewpoint;
        expose RecoveryAccessArchitecture::'Authorized recovery path';
    }

    viewpoint def <'HL-VP-KEYCLOAK-FILES-RECOVERY'> KeycloakFilesRecoveryViewpoint {
        doc /* How does the approved writer use one retained Keycloak database file set,
            restore staging and independent identity inputs to qualify a fresh target? */
    }
    viewpoint keycloakFilesRecoveryViewpoint : KeycloakFilesRecoveryViewpoint;
    view <'HL-VIEW-KEYCLOAK-FILES-RECOVERY'> keycloakFilesRecovery {
        satisfy keycloakFilesRecoveryViewpoint;
        expose ControlApplicationsReference::'Isolated Keycloak backup endpoint recovery';
        expose ControlApplicationsReference::assessKeycloakFileRecovery;
    }

    viewpoint def <'HL-VP-NETBOX-PAIRED-RECOVERY'> NetBoxPairedRecoveryViewpoint {
        doc /* Which separately retained NetBox database and media points form the accepted pair,
            and what must the isolated application check before authority returns? */
    }
    viewpoint netBoxPairedRecoveryViewpoint : NetBoxPairedRecoveryViewpoint;
    view <'HL-VIEW-NETBOX-PAIRED-RECOVERY'> netBoxPairedRecovery {
        satisfy netBoxPairedRecoveryViewpoint;
        expose ControlApplicationsReference::'Control application reference placement';
        expose ControlApplicationsReference::'NetBox paired files recovery';
        expose ControlApplicationsReference::assessNetBoxPairedRecovery;
    }

    viewpoint def <'HL-VP-CEREMONY-ENVIRONMENT'> CeremonyEnvironmentViewpoint {
        doc /* How does connected preparation supply public tools by an approved handoff
            to independent local administration and root custody? Which original state
            and recovery media remain separate from that public image? */
    }
    viewpoint ceremonyEnvironmentViewpoint : CeremonyEnvironmentViewpoint;
    view <'HL-VIEW-CEREMONY-ENVIRONMENT'> ceremonyEnvironment {
        satisfy ceremonyEnvironmentViewpoint;
        expose CeremonyEnvironmentReference::'Ceremony environment reference';
        expose CeremonyEnvironmentReference::assessCeremonyEnvironment;
    }

    viewpoint def <'HL-VP-ORCA-CUSTODY'> OrcaOriginalStateCustodyViewpoint {
        doc /* What separately authorizes volume unlock, original root key use and
            isolated recovery of an independently retained root state archive? */
    }
    viewpoint orcaOriginalStateCustodyViewpoint : OrcaOriginalStateCustodyViewpoint;
    view <'HL-VIEW-ORCA-CUSTODY'> orcaOriginalStateCustody {
        satisfy orcaOriginalStateCustodyViewpoint;
        expose HomelabOfflineCertificateAuthority::ceremony;
        expose HomelabOfflineCertificateAuthority::'ORCA original-state custody';
        expose HomelabOfflineCertificateAuthority::assessOrcaOriginalStateRecovery;
    }

    viewpoint def <'HL-VP-INDEPENDENT-MONITORING-PLACEMENT'> IndependentMonitoringPlacementViewpoint {
        doc /* Where do the monitoring services and their local history run, and how does
            the managed VM attach to management independently of the observed cluster? */
    }
    viewpoint independentMonitoringPlacementViewpoint : IndependentMonitoringPlacementViewpoint;
    view <'HL-VIEW-INDEPENDENT-MONITORING-PLACEMENT'> independentMonitoringPlacement {
        satisfy independentMonitoringPlacementViewpoint;
        expose IndependentOperationsProductArchitecture::'Independent monitoring placement reference';
        expose IndependentOperationsProductArchitecture::'Protected logging reference path'::'log-1';
        expose PlatformNetworkArchitecture::'Control KaaS node interfaces';
        expose PlatformNetworkArchitecture::'Platform network plan'::'Control'::'Control cluster';
    }


    viewpoint def <'HL-VP-OBS-VM-DEDICATED'> DedicatedObservabilityVmViewpoint {
        doc /* How do the reference observability guests process and query signals, and
            which runtime services, owned data disks and shared providers support them? */
    }
    viewpoint dedicatedObservabilityVmViewpoint : DedicatedObservabilityVmViewpoint;
    view <'HL-VIEW-OBS-VM-DEDICATED'> dedicatedObservabilityVms {
        satisfy dedicatedObservabilityVmViewpoint;
        expose ObservabilityVmRealization::'Dedicated observability VMs';
    }

    viewpoint def <'HL-VP-OBS-VM-DELIVERY'> DedicatedObservabilityDeliveryViewpoint {
        doc /* Which independent VictoriaMetrics stores and OpenSearch members are
            configured destinations of each dedicated observability gateway? */
    }
    viewpoint dedicatedObservabilityDeliveryViewpoint : DedicatedObservabilityDeliveryViewpoint;
    view <'HL-VIEW-OBS-VM-DELIVERY'> dedicatedObservabilityDelivery {
        satisfy dedicatedObservabilityDeliveryViewpoint;
        expose ObservabilityVmRealization::'Dedicated observability VMs';
    }

    viewpoint def <'HL-VP-OBS-DEPLOYMENT-PROFILES'> ObservabilityDeploymentProfilesViewpoint {
        doc /* Which alternative runtimes can realize the same central telemetry responsibilities? */
    }
    viewpoint observabilityDeploymentProfilesViewpoint : ObservabilityDeploymentProfilesViewpoint;
    view <'HL-VIEW-OBS-DEPLOYMENT-PROFILES'> observabilityDeploymentProfiles {
        satisfy observabilityDeploymentProfilesViewpoint;
        expose ObservabilityDeploymentProfiles::'Central observability deployment';
        expose ObservabilityDeploymentProfiles::'Services KaaS observability';
        expose ObservabilityDeploymentProfiles::'Dedicated VM observability';
    }

    viewpoint def <'HL-VP-FOUNDATION-NETWORK-COMMISSIONING-PATH'> FoundationNetworkCommissioningPathViewpoint {
        doc /* Which independent controls and switch paths must be prepared for clients and Proxmox? */
    }
    viewpoint foundationNetworkCommissioningPathViewpoint : FoundationNetworkCommissioningPathViewpoint;
    view <'HL-VIEW-FOUNDATION-NETWORK-COMMISSIONING-PATH'> foundationNetworkCommissioningPath {
        satisfy foundationNetworkCommissioningPathViewpoint;
        expose FoundationNetworkCommissioning::'Foundation network commissioning';
    }

    viewpoint def <'HL-VP-FOUNDATION-NETWORK-COMMISSIONING-ORDER'> FoundationNetworkCommissioningOrderViewpoint {
        doc /* In which order does the Tier 0 operator establish independent control, prepare connections and retain evidence? */
    }
    viewpoint foundationNetworkCommissioningOrderViewpoint : FoundationNetworkCommissioningOrderViewpoint;
    view <'HL-VIEW-FOUNDATION-NETWORK-COMMISSIONING-ORDER'> foundationNetworkCommissioningOrder {
        satisfy foundationNetworkCommissioningOrderViewpoint;
        expose FoundationNetworkCommissioning::CommissionFoundationNetwork;
    }
    viewpoint def <'HL-VP-VMID-FULL-CLONE-CUTOVER'> VmidFullCloneCutoverViewpoint {
        doc /* How does an authorized operator replace a VMID on one host while
            retaining the original identity, copied state and one scoped writer? */
    }
    viewpoint vmidFullCloneCutoverViewpoint : VmidFullCloneCutoverViewpoint;
    view <'HL-VIEW-VMID-FULL-CLONE-CUTOVER'> vmidFullCloneCutover {
        satisfy vmidFullCloneCutoverViewpoint;
        expose HomelabVmidCutoverReference::'Same-host VMID cutover';
        expose HomelabVmidCutoverReference::assessVmidCutover;
    }
    viewpoint def <'HL-VP-GITLAB-VM-STANDALONE'> StandaloneGitLabVmViewpoint {
        doc /* How does the standalone GitLab option connect approved clients to its native
            service, persist local state, and consume the shared hosting providers? */
    }
    viewpoint standaloneGitLabVmViewpoint : StandaloneGitLabVmViewpoint;
    view <'HL-VIEW-GITLAB-VM-STANDALONE'> standaloneGitLabVm {
        satisfy standaloneGitLabVmViewpoint;
        expose GitLabStandaloneVmRealization::'Standalone GitLab VM reference';
    }

    viewpoint def <'HL-VP-FOUNDATION-BOOTSTRAP-GUEST-REALIZATION'> BootstrapGuestRealizationViewpoint {
        doc /* How does the manual boot-1 VM supply the existing Foundation execution role, and
            which network, original template, guest disks and independent recovery inputs does it use? */
    }
    viewpoint bootstrapGuestRealizationViewpoint : BootstrapGuestRealizationViewpoint;
    view <'HL-VIEW-FOUNDATION-BOOTSTRAP-GUEST-REALIZATION'> bootstrapGuestRealization {
        satisfy bootstrapGuestRealizationViewpoint;
        expose BootstrapProductArchitecture::'Bootstrap execution host realization';
        expose HomelabFoundationReference::'Foundation bootstrap reference';
    }
    viewpoint def <'HL-VP-PODMAN-RUNNER-VM'> GeneralPodmanRunnerVmViewpoint {
        doc /* How does the optional general build VM receive accepted jobs and publish
            candidates while keeping protected execution and deployment authority separate? */
    }
    viewpoint generalPodmanRunnerVmViewpoint : GeneralPodmanRunnerVmViewpoint;
    view <'HL-VIEW-PODMAN-RUNNER-VM'> generalPodmanRunnerVm {
        satisfy generalPodmanRunnerVmViewpoint;
        expose PodmanRunnerVmRealization::'General Podman runner reference';
    }
    viewpoint def <'HL-VP-LOG-CERTIFICATE-ENROLLMENT'> LoggingCertificateEnrollmentViewpoint {
        doc /* How does Stage 03 retain the producer key, resume the same approved issuer
            workflow, and install only verified public identity? */
    }
    viewpoint loggingCertificateEnrollmentViewpoint : LoggingCertificateEnrollmentViewpoint;
    view <'HL-VIEW-LOG-CERTIFICATE-ENROLLMENT'> loggingCertificateEnrollment {
        satisfy loggingCertificateEnrollmentViewpoint;
        expose HomelabCertificateEnrollment::'Logging certificate deployment through the infrastructure issuer';
        expose HomelabCertificateEnrollment::certificateEnrollment;
        expose HomelabCertificateEnrollment::assessCertificateEnrollment;
    }

    viewpoint def <'HL-VP-TIER-GUEST-INPUTS'> TierGuestInputsViewpoint {
        doc /* How does the owning tier keep one guest key across provisioning and
            configuration and resolve the selected guest against delegated providers? */
    }
    viewpoint tierGuestInputsViewpoint : TierGuestInputsViewpoint;
    view <'HL-VIEW-TIER-GUEST-INPUTS'> tierGuestInputs {
        satisfy tierGuestInputsViewpoint;
        expose GuestProvisioningInputs::'Lab VM provisioning input example';
    }

    viewpoint def <'HL-VP-LAB-RUNTIME-PROFILES'> LabRuntimeProfilesViewpoint {
        doc /* Which independently selected Stage 10 roots consume the existing platform, and
            where do their runtime network attachments and protected execution differ? */
    }
    viewpoint labRuntimeProfilesViewpoint : LabRuntimeProfilesViewpoint;
    view <'HL-VIEW-LAB-RUNTIME-PROFILES'> labRuntimeProfiles {
        satisfy labRuntimeProfilesViewpoint;
        expose HomelabLabEnvironmentSpecification::'Stage 10 workload deployment choices';
        expose HomelabLabEnvironmentSpecification::useIsolatedLab;
    }

    viewpoint def <'HL-VP-PROTECTED-LOG-PRODUCER-SCOPE'> ProtectedLogProducerScopeViewpoint {
        doc /* Which host, device and tier producers can submit originals, and who can read the retained stream? */
    }
    viewpoint protectedLogProducerScopeViewpoint : ProtectedLogProducerScopeViewpoint;
    view <'HL-VIEW-PROTECTED-LOG-PRODUCER-SCOPE'> protectedLogProducerScope {
        satisfy protectedLogProducerScopeViewpoint;
        expose ProtectedLogProducerRealization::'Authenticated producer and reader paths';
    }

    viewpoint def <'HL-VP-PROTECTED-CONTROL-NODE-COLLECTION'> ProtectedControlNodeCollectionViewpoint {
        doc /* How do separate Talos-node collectors forward their local inputs to existing protected Tier 0 intake? */
    }
    viewpoint protectedControlNodeCollectionViewpoint : ProtectedControlNodeCollectionViewpoint;
    view <'HL-VIEW-PROTECTED-CONTROL-NODE-COLLECTION'> protectedControlNodeCollection {
        satisfy protectedControlNodeCollectionViewpoint;
        expose ProtectedLogProducerRealization::'Control protected node collection reference';
    }

    viewpoint def <'HL-VP-ARGO-SCOPED-APP'> ArgoCdApplicationViewpoint {
        doc /* How does the optional Stage 07 Argo CD deployment restrict identity, source,
            namespace and application ownership while using the existing Services KaaS? */
    }
    viewpoint argoCdApplicationViewpoint : ArgoCdApplicationViewpoint;
    view <'HL-VIEW-ARGO-SCOPED-APP'> argoCdApplication {
        satisfy argoCdApplicationViewpoint;
        expose ArgoCdApplicationRealization::'Argo CD scoped application alternative';
        expose ArgoCdApplicationRealization::assessArgoCdApplicationScope;
    }

    viewpoint def <'HL-VP-NETWORK-HSM-ISSUER-ALTERNATIVE'> NetworkHsmIssuerAlternativeViewpoint {
        doc /* How would the existing issuer use the optional private appliance partition
            while keeping client access, administration and recovery authority separate? */
    }
    viewpoint networkHsmIssuerAlternativeViewpoint : NetworkHsmIssuerAlternativeViewpoint;
    view <'HL-VIEW-NETWORK-HSM-ISSUER-ALTERNATIVE'> networkHsmIssuerAlternative {
        satisfy networkHsmIssuerAlternativeViewpoint;
        expose NetworkHsmIssuerRealization::'Network HSM issuer alternative';
        expose NetworkHsmIssuerRealization::assessNetworkHsmIssuer;
    }

    viewpoint def <'HL-VP-K8S-NETBOX-CACHE'> NetBoxCacheWorkloadViewpoint {
        doc /* How do the NetBox namespace, headless Service and StatefulSet relate to the cache Pods? */
    }
    viewpoint netBoxCacheWorkloadViewpoint : NetBoxCacheWorkloadViewpoint;
    view <'HL-VIEW-K8S-NETBOX-CACHE'> netBoxCacheWorkload {
        satisfy netBoxCacheWorkloadViewpoint;
        expose ControlWorkloadArchitecture::'Control Kubernetes cluster'::netbox;
        expose ControlWorkloadArchitecture::assessNetBoxCacheRender;
    }

    viewpoint def <'HL-VP-K8S-NETBOX-NETWORK'> NetBoxNetworkDependenciesViewpoint {
        doc /* Which DNS, ingress, Service and API dependencies must be available to the NetBox deployment? */
    }
    viewpoint netBoxNetworkDependenciesViewpoint : NetBoxNetworkDependenciesViewpoint;
    view <'HL-VIEW-K8S-NETBOX-NETWORK'> netBoxNetworkDependencies {
        satisfy netBoxNetworkDependenciesViewpoint;
        expose ControlWorkloadArchitecture::'Control Kubernetes cluster';
        expose ControlWorkloadArchitecture::'Site-owned NetBox hostname';
        expose ControlWorkloadArchitecture::assessNetBoxNetworkBindings;
    }

    viewpoint def <'HL-VP-K8S-SERVICES-WORKLOADS'> ServicesPromotionWorkloadsViewpoint {
        doc /* Which namespace and controller own each promotion workload? */
    }
    viewpoint servicesPromotionWorkloadsViewpoint : ServicesPromotionWorkloadsViewpoint;
    view <'HL-VIEW-K8S-SERVICES-WORKLOADS'> servicesPromotionWorkloads {
        satisfy servicesPromotionWorkloadsViewpoint;
        expose ServicesWorkloadArchitecture::'Services KaaS workloads';
        expose ServicesWorkloadArchitecture::assessServicesPromotionWorkloads;
    }

    viewpoint def <'HL-VP-K8S-SERVICES-NETWORK'> ServicesPromotionNetworkViewpoint {
        doc /* Which DNS and API paths reach promotion Jobs and the isolated authority? */
    }
    viewpoint servicesPromotionNetworkViewpoint : ServicesPromotionNetworkViewpoint;
    view <'HL-VIEW-K8S-SERVICES-NETWORK'> servicesPromotionNetwork {
        satisfy servicesPromotionNetworkViewpoint;
        expose ServicesWorkloadArchitecture::'Services KaaS workloads';
        expose ServicesWorkloadArchitecture::assessServicesPromotionWorkloads;
    }

    viewpoint def <'HL-VP-CNPG-CLAIM-COLLECTION'> CnpgClaimCollectionViewpoint {
        doc /* Which named application database belongs to each PostgreSQL cluster, which
            native collection provides its instances, and how is each instance claim qualified? */
    }
    viewpoint cnpgClaimCollectionViewpoint : CnpgClaimCollectionViewpoint;
    view <'HL-VIEW-CNPG-CLAIM-COLLECTION'> cnpgClaimCollection {
        satisfy cnpgClaimCollectionViewpoint;
        expose ControlServicesProductArchitecture::identityDatabase;
        expose ControlServicesProductArchitecture::inventoryDatabase;
        expose ControlServicesProductArchitecture::CnpgProposedDataVolume;
        expose ControlServicesProductArchitecture::assessCnpgClaimStorage;
        expose ThreeHostBaseline::postgresMemberCount;
    }

    viewpoint def <'HL-VP-CNPG-CLAIM-STORAGE-AND-BACKING'> CnpgClaimStorageAndBackingViewpoint {
        doc /* Which class do the six Keycloak and NetBox reference claims request, and
            how do authorized readbacks qualify the actual backing against the RBD proposal?
            One site observation must cover each selected PVC and its real device mapping.
            The case is planned. The diagram does not allocate any individual PVC to an OSD. */
    }
    viewpoint cnpgClaimStorageAndBackingViewpoint : CnpgClaimStorageAndBackingViewpoint;
    view <'HL-VIEW-CNPG-CLAIM-STORAGE-AND-BACKING'> cnpgClaimStorageAndBacking {
        satisfy cnpgClaimStorageAndBackingViewpoint;
        expose ControlServicesProductArchitecture::identityDatabase;
        expose ControlServicesProductArchitecture::inventoryDatabase;
        expose ControlServicesProductArchitecture::assessCnpgClaimStorage;
        expose ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
        expose PlatformProductArchitecture::replicatedBlock;
        expose HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';
    }

    viewpoint def <'HL-VP-VAULT-DEDICATED-VM'> DedicatedVaultVmViewpoint {
        doc /* How do authorized operators reach the dedicated Vault VM on its approved
            TLS endpoint? Which network, hosting and local Raft disk does it use, and
            where do independent unseal custody and recovery remain? */
    }
    viewpoint dedicatedVaultVmViewpoint : DedicatedVaultVmViewpoint;
    view <'HL-VIEW-VAULT-DEDICATED-VM'> dedicatedVaultVm {
        satisfy dedicatedVaultVmViewpoint;
        expose VaultServerDeploymentProfiles::'Dedicated Vault VM';
        expose VaultServerDeploymentProfiles::assessDedicatedVaultVm;
    }

    viewpoint def <'HL-VP-TRANSIT-ALTERNATIVE'> VaultTransitAlternativeViewpoint {
        doc /* How can a restarting Vault use an independently recoverable seal provider and fail closed? */
    }
    viewpoint vaultTransitAlternativeViewpoint : VaultTransitAlternativeViewpoint;
    view <'HL-VIEW-TRANSIT-ALTERNATIVE'> vaultTransitAlternative {
        satisfy vaultTransitAlternativeViewpoint;
        expose VaultTransitUnsealRealization::'Vault Transit unseal alternative';
        expose VaultTransitUnsealRealization::assessIndependentTransitStartup;
    }

    viewpoint def <'HL-VP-WINDOWS-IDENTITY-COMPATIBILITY'> WindowsIdentityCompatibilityViewpoint {
        doc /* Which optional mode covers the Windows client need and where does authority stay? */
    }
    viewpoint windowsIdentityCompatibilityViewpoint : WindowsIdentityCompatibilityViewpoint;
    view <'HL-VIEW-WINDOWS-IDENTITY-COMPATIBILITY'> windowsIdentityCompatibility {
        satisfy windowsIdentityCompatibilityViewpoint;
        expose WindowsIdentityCompatibilityReference::'Windows identity compatibility comparison';
        expose WindowsIdentityCompatibilityReference::assessWindowsCompatibilityMode;
    }

    viewpoint def <'HL-VP-PROTECTED-LOGGING-JOB-HEALTH'> ProtectedLoggingJobHealthViewpoint {
        doc /* How do the distinct checkpoint and backup jobs report health independently
            of storage snapshot, restore and Control's durable receipt? */
    }
    viewpoint protectedLoggingJobHealthViewpoint : ProtectedLoggingJobHealthViewpoint;
    view <'HL-VIEW-PROTECTED-LOGGING-JOB-HEALTH'> protectedLoggingJobHealth {
        satisfy protectedLoggingJobHealthViewpoint;
        expose ProtectedLoggingJobHealth::'Protected logging job health';
        expose ProtectedLoggingJobHealth::assessLoggingJobCheckIns;
    }

    viewpoint def <'HL-VP-LAB-RUNTIME'> LabRuntimeViewpoint {
        doc /* How does an approved private request reach the selected revision, and
            which subjects consume the TLS material, reader grant and workload identity? */
    }
    viewpoint labRuntimeViewpoint : LabRuntimeViewpoint;
    view <'HL-VIEW-LAB-RUNTIME'> labRuntime {
        satisfy labRuntimeViewpoint;
        expose LabWorkloadProductArchitecture::lab;
        expose LabWorkloadProductArchitecture::lab::'lab-demo';
        expose LabWorkloadProductArchitecture::lab::'lab-demo'::*;
    }
    viewpoint def <'HL-VP-LAB-HANDOFF'> LabHandoffViewpoint {
        doc /* What evidence must the operator reconcile before accepting the selected release? */
    }
    viewpoint labHandoffViewpoint : LabHandoffViewpoint;
    view <'HL-VIEW-LAB-HANDOFF'> labHandoff {
        satisfy labHandoffViewpoint;
        expose DeliveryVerificationCases::assessApplicationHandoff;
        expose LabWorkloadProductArchitecture::checkLabApplication;
        expose KubernetesVerificationCases::checkLab;
        expose IdentityVerificationCases::assessIdentityAccess;
        expose HomelabSecretAccess::assessSecretLifecycle;
        expose HomelabLabEnvironmentSpecification::assessLabEnvironmentIsolation;
    }

    viewpoint def <'HL-VP-SERVICE-CONTINUITY'> ServiceContinuityViewpoint {
        doc /* How do operation, authorized change and independent recovery contribute
            to a service review, and where must the operator look for separate results? */
    }
    viewpoint serviceContinuityViewpoint : ServiceContinuityViewpoint;
    view <'HL-VIEW-SERVICE-CONTINUITY'> serviceContinuityReview {
        satisfy serviceContinuityViewpoint;
        expose HomelabVerificationCases::reviewServiceLifecycle;
        expose HomelabVerificationCases::reviewOperations;
        expose ServiceRouteVerificationCases::assessServiceRoute;
        expose ControlApplicationsVerificationCases::assessApplicationService;
        expose HomelabVerificationCases::reviewAuthority;
        expose HomelabChangeVerification::assessChangeStateCustody;
        expose DeliveryVerificationCases::assessApplicationHandoff;
        expose HomelabVerificationCases::reviewControlRestore;
        expose PersistenceRecoveryVerificationCases::checkKeycloakRecovery;
        expose PersistenceRecoveryVerificationCases::checkNetBoxRecovery;
        expose HomelabVerificationCases::reviewSharedRestore;
        expose GitLabDataBackupRealization::assessGitLabComponentCopy;
        expose HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    }

    viewpoint def <'HL-VP-PROTECTED-SOURCE-RESPONSE'> ProtectedSourceResponseViewpoint {
        doc /* How can the operator verify a trusted producer and respond to loss of
            visibility without relying on search, normal sign-on or a live detector? */
    }
    viewpoint protectedSourceResponseViewpoint : ProtectedSourceResponseViewpoint;
    view <'HL-VIEW-PROTECTED-SOURCE-RESPONSE'> protectedSourceResponse {
        satisfy protectedSourceResponseViewpoint;
        expose OperationsVisibilityVerificationCases::assessIndependentResponse;
        expose HomelabTrustAndEvidenceVerification::assessIndependentHealthNotification;
        expose HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff;
        expose HomelabCertificateEnrollment::assessCertificateEnrollment;
        expose HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
        expose HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;
    }

    viewpoint def <'HL-VP-KAAS-DIAGNOSTIC-EXPORT'> KubernetesDiagnosticExportViewpoint {
        doc /* How do Kubernetes diagnostics travel from Tier 1 agents to the stream parents,
            optional approved export, existing gateway and two independent metric stores? */
    }
    viewpoint kubernetesDiagnosticExportViewpoint : KubernetesDiagnosticExportViewpoint;
    view <'HL-VIEW-KAAS-DIAGNOSTIC-EXPORT'> kubernetesDiagnosticExport {
        satisfy kubernetesDiagnosticExportViewpoint;
        expose KubernetesDiagnosticRealization::'Kubernetes diagnostic metric export';
        expose KubernetesDiagnosticRealization::assessKubernetesDiagnosticExport;
    }

    viewpoint def <'HL-VP-PUBLISHED-TLS-QUALIFICATION'> PublishedTlsQualificationViewpoint {
        doc /* What evidence separately qualifies each public TLS hop and its certificate signature path? */
    }
    viewpoint publishedTlsQualificationViewpoint : PublishedTlsQualificationViewpoint;
    view <'HL-VIEW-PUBLISHED-TLS-QUALIFICATION'> publishedTlsQualification {
        satisfy publishedTlsQualificationViewpoint;
        expose PublishedTlsQualification::'Published TLS qualification scope';
        expose PublishedTlsQualification::assessPublishedTlsMigration;
    }

    viewpoint def <'HL-VP-VMID-ALLOCATION'> VmidAllocationViewpoint {
        doc /* How do owners distinguish new VMID choices, shared reservation and existing identities? */
    }
    viewpoint vmidAllocationViewpoint : VmidAllocationViewpoint;
    view <'HL-VIEW-VMID-ALLOCATION'> vmidAllocation {
        satisfy vmidAllocationViewpoint;
        expose HomelabVmidAllocationReference::'Proxmox VMID allocation reference';
        expose HomelabVmidAllocationReference::assessVmidAllocationFormat;
    }

    viewpoint def <'HL-VP-SOFTWARE-ISSUER-KEY-CUSTODY'> SoftwareIssuerKeyCustodyViewpoint {
        doc /* How does OpenXPKI use the optional local software token or retain its
            existing encrypted key-file profile? Which original state and independently
            held credentials are needed to recover the same software-token identity? */
    }
    viewpoint softwareIssuerKeyCustodyViewpoint : SoftwareIssuerKeyCustodyViewpoint;
    view <'HL-VIEW-SOFTWARE-ISSUER-KEY-CUSTODY'> softwareIssuerKeyCustody {
        satisfy softwareIssuerKeyCustodyViewpoint;
        expose SoftwareIssuerKeyRealization::'Software issuer key profiles';
        expose SoftwareIssuerKeyRealization::assessSoftwareIssuerKey;
    }

    viewpoint def <'HL-VP-OBS-VM-INITIAL-PLACEMENT'> ObservabilityInitialPlacementViewpoint {
        doc /* Where does the optional Stage 08 starter put each existing dedicated VM? */
    }
    viewpoint observabilityInitialPlacementViewpoint : ObservabilityInitialPlacementViewpoint;
    view <'HL-VIEW-OBS-VM-INITIAL-PLACEMENT'> observabilityInitialPlacement {
        satisfy observabilityInitialPlacementViewpoint;
        expose ObservabilityInitialPlacementReference::'Dedicated observability initial placement';
        expose ObservabilityInitialPlacementReference::assessDedicatedInitialPlacement;
    }

    viewpoint def <'HL-VP-PLATFORM-RECOVERY-CUTOVER'> PlatformRecoveryCutoverViewpoint {
        doc /* How does the accepted platform recovery keep each owning tier fenced until
            native product verification and operating evidence authorize its scoped cutover? */
    }
    viewpoint platformRecoveryCutoverViewpoint : PlatformRecoveryCutoverViewpoint;
    view <'HL-VIEW-PLATFORM-RECOVERY-CUTOVER'> platformRecoveryCutover {
        satisfy platformRecoveryCutoverViewpoint;
        expose PlatformRecoveryCutover::'Accepted platform recovery and cutover';
        expose PlatformRecoveryCutover::assessPlatformRecoveryCutover;
    }

    viewpoint def <'HL-VP-PROXMOX-HOST-MGMT'> DirectProxmoxHostManagementViewpoint {
        doc /* How does the Tier 0 execution role connect to the selected installed Proxmox hosts? */
    }
    viewpoint directProxmoxHostManagementViewpoint : DirectProxmoxHostManagementViewpoint;
    view <'HL-VIEW-PROXMOX-HOST-MGMT'> directProxmoxHostManagement {
        satisfy directProxmoxHostManagementViewpoint;
        expose ProxmoxHostManagementReference::'Tier 0 Proxmox host management';
        expose ProxmoxHostManagementReference::assessDirectHostManagement;
    }

    viewpoint def <'HL-VP-LINUX-GUEST-DEPLOYMENT-STATE'> LinuxGuestDeploymentStateViewpoint {
        doc /* How does the Linux saved-plan deployment retain the owning tier's original
            state and resume configuration after a completed infrastructure apply? */
    }
    viewpoint linuxGuestDeploymentStateViewpoint : LinuxGuestDeploymentStateViewpoint;
    view <'HL-VIEW-LINUX-GUEST-DEPLOYMENT-STATE'> linuxGuestDeploymentState {
        satisfy linuxGuestDeploymentStateViewpoint;
        expose GuestProvisioningInputs::'Lab VM provisioning input example';
        expose GuestProvisioningInputs::assessLinuxGuestDeploymentStateHandoff;
    }

    viewpoint def <'HL-VP-INDEPENDENT-OPENBAO-SIGNING'> IndependentOpenBaoSigningViewpoint {
        doc /* How does the optional signing API reach its three reference member VMs,
            local Raft storage and qualified HSM key domain? Which original service state and
            device keys have independently governed recovery paths? */
    }
    viewpoint independentOpenBaoSigningViewpoint : IndependentOpenBaoSigningViewpoint;
    view <'HL-VIEW-INDEPENDENT-OPENBAO-SIGNING'> independentOpenBaoSigning {
        satisfy independentOpenBaoSigningViewpoint;
        expose OpenBaoSigningReference::'Independent OpenBao signing reference';
        expose OpenBaoSigningReference::assessIndependentOpenBaoDeployment;
        expose PlatformProductArchitecture::virtualization;
    }

    viewpoint def <'HL-VP-LOCAL-USB-ISSUER'> LocalUsbIssuerViewpoint {
        doc /* How does the existing issuer use its one approved USB token on the
            selected Proxmox node, and how are original device key and issuer state
            recovered independently of the active guest and hardware? */
    }
    viewpoint localUsbIssuerViewpoint : LocalUsbIssuerViewpoint;
    view <'HL-VIEW-LOCAL-USB-ISSUER'> localUsbIssuer {
        satisfy localUsbIssuerViewpoint;
        expose LocalUsbIssuerRealization::'Single local USB issuer';
        expose LocalUsbIssuerRealization::assessLocalUsbIssuer;
    }

    viewpoint def <'HL-VP-USB-PROVIDER-MEMBERS-AND-RECOVERY'> UsbProviderMembersAndRecoveryViewpoint {
        doc /* How do the distinct provider members serve approved client sessions
            and retain original-key recovery without a runtime path to offline custody? */
    }
    viewpoint usbProviderMembersAndRecoveryViewpoint : UsbProviderMembersAndRecoveryViewpoint;
    view <'HL-VIEW-USB-PROVIDER-MEMBERS-AND-RECOVERY'> usbProviderMembersAndRecovery {
        satisfy usbProviderMembersAndRecoveryViewpoint;
        expose HomelabHsmAccess::remoteAccessExample;
        expose HomelabHsmAccess::assessRestrictedPkcs11Access;
    }

    viewpoint def <'HL-VP-AVAILABILITY-POST-REJOIN'> AvailabilityPostRejoinViewpoint {
        doc /* Which operating policies can move an enrolled guest after a host rejoins,
            and which conditions make a destination eligible for either move? */
    }
    viewpoint availabilityPostRejoinViewpoint : AvailabilityPostRejoinViewpoint;
    view <'HL-VIEW-AVAILABILITY-POST-REJOIN'> availabilityPostRejoin {
        satisfy availabilityPostRejoinViewpoint;
        expose PlatformAvailabilityScenarios::'Platform availability mechanisms'::'Post-rejoin placement qualification';
        expose PlatformAvailabilityScenarios::assessPostRejoinPlacementPolicy;
    }

    viewpoint def <'HL-VP-RESOURCE-ACCESS-BOUNDARIES'> ResourceAccessBoundariesViewpoint {
        doc /* Which boundaries qualify a protected operation and who authorizes it? */
    }
    viewpoint resourceAccessBoundariesViewpoint : ResourceAccessBoundariesViewpoint;
    view <'HL-VIEW-RESOURCE-ACCESS-BOUNDARIES'> resourceAccessBoundaries {
        satisfy resourceAccessBoundariesViewpoint;
        expose HomelabServiceAccess::'Resource authorization boundaries';
        expose HomelabServiceAccess::accessPublishedService;
        expose HomelabServiceAccess::serviceAccessBoundary;
    }

    viewpoint def <'HL-VP-DELIVERY-CROSS-TIER'> CrossTierDeliveryAuthorityViewpoint {
        doc /* Which authority advances accepted application intent and which reconciler may
            apply it, while the independent Control scope and Tier 2 boundary remain visible? */
    }
    viewpoint crossTierDeliveryAuthorityViewpoint : CrossTierDeliveryAuthorityViewpoint;
    view <'HL-VIEW-DELIVERY-CROSS-TIER'> crossTierDeliveryAuthority {
        satisfy crossTierDeliveryAuthorityViewpoint;
        expose HomelabDeliveryReferenceConfigurations::'Delivery authority across tiers';
        expose HomelabDeliveryIntegration::assessDeliveryIntegration;
    }

    viewpoint def <'HL-VP-CONTROL-STATE-BACKING'> ControlStateBackingViewpoint {
        doc /* Which reference runtime and state holders need observation for successful
            Control API, directory and issuer writes during a host-loss trial? */
    }
    viewpoint controlStateBackingViewpoint : ControlStateBackingViewpoint;
    view <'HL-VIEW-CONTROL-STATE-BACKING'> controlStateBacking {
        satisfy controlStateBackingViewpoint;
        expose HomelabControlWriteCoverage::'Control KaaS API state';
        expose HomelabControlWriteCoverage::'Control KaaS API state'::'k8ctl-1 etcd voter';
        expose HomelabControlWriteCoverage::'Control KaaS API state'::'k8ctl-2 etcd voter';
        expose HomelabControlWriteCoverage::'Control KaaS API state'::'k8ctl-3 etcd voter';
        expose HomelabControlWriteCoverage::'Control KaaS API state'::'Starter datastore · vm-data';
        expose HomelabControlWriteCoverage::'FreeIPA directory and DNS';
        expose HomelabControlWriteCoverage::'FreeIPA directory and DNS'::'idm-1 FreeIPA runtime';
        expose HomelabControlWriteCoverage::'FreeIPA directory and DNS'::'idm-2 FreeIPA runtime';
        expose HomelabControlWriteCoverage::'FreeIPA directory and DNS'::'idm-1 directory state · scsi0';
        expose HomelabControlWriteCoverage::'FreeIPA directory and DNS'::'idm-2 directory state · scsi0';
        expose HomelabControlWriteCoverage::'OpenXPKI issuer state';
        expose HomelabControlWriteCoverage::'OpenXPKI issuer state'::'ca-1 OpenXPKI';
        expose HomelabControlWriteCoverage::'OpenXPKI issuer state'::'ca-1 MariaDB';
        expose HomelabControlWriteCoverage::'OpenXPKI issuer state'::'ca-1 issuer data · scsi1';
        expose HomelabRecoveryVerificationCases::assessControlHostLossWrites;
    }

    viewpoint def <'HL-VP-DIRECTORY-INITIAL'> DirectoryInitialPlacementViewpoint {
        doc /* How are the original directory guests separated before failure, and where does
            the illustrative scenario retain eligible recovery capacity? */
    }
    viewpoint directoryInitialPlacementViewpoint : DirectoryInitialPlacementViewpoint;
    view <'HL-VIEW-DIRECTORY-INITIAL'> directoryInitialPlacement {
        satisfy directoryInitialPlacementViewpoint;
        expose ProxmoxHaBehavior::'Illustrative directory placement before failure';
        expose ProxmoxHaBehavior::assessProxmoxHaControlBoundary;
    }

    viewpoint def <'HL-VP-DIRECTORY-POST-FENCE'> DirectoryPostFencePlacementViewpoint {
        doc /* Under the illustrated confirmed-fence and original-resource premises, where do
            the surviving directory guest and the original restarting guest run? */
    }
    viewpoint directoryPostFencePlacementViewpoint : DirectoryPostFencePlacementViewpoint;
    view <'HL-VIEW-DIRECTORY-POST-FENCE'> directoryPostFencePlacement {
        satisfy directoryPostFencePlacementViewpoint;
        expose ProxmoxHaBehavior::'Illustrative directory placement after fenced restart';
        expose ProxmoxHaBehavior::assessProxmoxHaControlBoundary;
    }

    viewpoint def <'HL-VP-PLATFORM-AVAILABILITY-MECHANISMS'> PlatformAvailabilityMechanismsViewpoint {
        doc /* How does the operator distinguish transfer of one running guest, a cold restart
            of the original guest after fencing, and continuity on members already running? */
    }
    viewpoint platformAvailabilityMechanismsViewpoint : PlatformAvailabilityMechanismsViewpoint;
    view <'HL-VIEW-PLATFORM-AVAILABILITY-MECHANISMS'> platformAvailabilityMechanisms {
        satisfy platformAvailabilityMechanismsViewpoint;
        expose PlatformAvailabilityScenarios::'Platform availability mechanisms';
        expose PlatformAvailabilityScenarios::'Planned live VM migration';
        expose PlatformAvailabilityScenarios::'Fenced restart of original VM';
        expose PlatformAvailabilityScenarios::'Fail over to running application members';
        expose PlatformAvailabilityScenarios::assessEligibleDestination;
        expose PlatformAvailabilityScenarios::assessPlannedLiveMigration;
        expose HomelabRecoveryVerificationCases::assessKaasHostLoss;
    }

    viewpoint def <'HL-VP-AVAILABILITY-LIVE-PHASES'> PlannedLiveMigrationViewpoint {
        doc /* How does one running guest move to a qualified host during planned work? */
    }
    viewpoint plannedLiveMigrationViewpoint : PlannedLiveMigrationViewpoint;
    view <'HL-VIEW-AVAILABILITY-LIVE-PHASES'> plannedLiveMigration {
        satisfy plannedLiveMigrationViewpoint;
        expose PlatformAvailabilityScenarios::QualifyPlannedLiveMigration;
    }

    viewpoint def <'HL-VP-AVAILABILITY-RESTART-PHASES'> FencedVmRestartViewpoint {
        doc /* When may the original guest cold-start elsewhere after source host loss? */
    }
    viewpoint fencedVmRestartViewpoint : FencedVmRestartViewpoint;
    view <'HL-VIEW-AVAILABILITY-RESTART-PHASES'> fencedVmRestart {
        satisfy fencedVmRestartViewpoint;
        expose PlatformAvailabilityScenarios::QualifyFencedGuestRestart;
    }

    viewpoint def <'HL-VP-AVAILABILITY-APP-PHASES'> RunningMemberFailoverViewpoint {
        doc /* How does the private Control API recover its path to already-running members? */
    }
    viewpoint runningMemberFailoverViewpoint : RunningMemberFailoverViewpoint;
    view <'HL-VIEW-AVAILABILITY-APP-PHASES'> runningMemberFailover {
        satisfy runningMemberFailoverViewpoint;
        expose PlatformAvailabilityScenarios::QualifySurvivingApplicationPath;
    }

    viewpoint def <'HL-VP-OBSERVABILITY-PIPELINE-PLACEMENT'> ObservabilityPipelinePlacementViewpoint {
        doc /* How does the selected Services KaaS reference buffer admitted OTLP, write both
            independent metrics copies, and index logs and traces through verified TLS? */
    }
    viewpoint observabilityPipelinePlacementViewpoint : ObservabilityPipelinePlacementViewpoint;
    view <'HL-VIEW-OBSERVABILITY-PIPELINE-PLACEMENT'> observabilityPipelinePlacement {
        satisfy observabilityPipelinePlacementViewpoint;
        expose ObservabilityProductArchitecture::'Approved observability signal paths';
        expose ObservabilityProductArchitecture::assessKubernetesSignalPaths;
    }

    viewpoint def <'HL-VP-OBSERVABILITY-WORKLOAD-PLACEMENT'> ObservabilityWorkloadPlacementViewpoint {
        doc /* Where do the instrumented Lab application, namespace Service, StatefulSet replicas,
            and their separate queue claims sit, and where does their protected export terminate? */
    }
    viewpoint observabilityWorkloadPlacementViewpoint : ObservabilityWorkloadPlacementViewpoint;
    view <'HL-VIEW-OBSERVABILITY-WORKLOAD-PLACEMENT'> observabilityWorkloadPlacement {
        satisfy observabilityWorkloadPlacementViewpoint;
        expose ObservabilityProductArchitecture::'Lab scoped telemetry export';
        expose ObservabilityProductArchitecture::scopedWorkloadHandoff;
        expose ObservabilityProductArchitecture::assessScopedWorkloadHandoff;
    }

    viewpoint def <'HL-VP-HA-MAINTENANCE-ACCEPTANCE'> HaMaintenanceAcceptanceViewpoint {
        doc /* Which evidence permits work during a planned cluster disarm, allows rearming,
            and qualifies restored protection? */
    }
    viewpoint haMaintenanceAcceptanceViewpoint : HaMaintenanceAcceptanceViewpoint;
    view <'HL-VIEW-HA-MAINTENANCE-ACCEPTANCE'> haMaintenanceAcceptance {
        satisfy haMaintenanceAcceptanceViewpoint;
        expose ProxmoxHaBehavior::QualifyClusterHaMaintenancePath;
        expose ProxmoxHaBehavior::qualifiedClusterHaMaintenanceTrace;
        expose ProxmoxHaBehavior::assessProxmoxHaControlBoundary;
    }

    viewpoint def <'HL-VP-INTAKE-USE-CASE-COVERAGE'> SoftwareIntakeUseCaseCoverageViewpoint {
        doc /* How do software maintenance, controlled retrieval and a bootstrap checkout
            relate to the Intake function, the two retrieval guardrails and Squid checks?
            Show the admitted CONNECT and denied HTTP and CONNECT examples. Client
            verification and implementation acceptance remain outside the proxy. */
    }
    viewpoint softwareIntakeUseCaseCoverageViewpoint : SoftwareIntakeUseCaseCoverageViewpoint;
    view <'HL-VIEW-INTAKE-USE-CASE-COVERAGE'> softwareIntakeUseCaseCoverage {
        satisfy softwareIntakeUseCaseCoverageViewpoint;
        expose HomelabSystemSpecification::maintainSoftware;
        expose SoftwareIntakeUseCases::retrieveAndVerify;
        expose SoftwareIntakeUseCases::cloneRepositoryOverHttps;
        expose SoftwareIntakeFunctionalArchitecture::provideControlledSoftware;
        expose SoftwareIntakeRequirements::admittedRequests;
        expose SoftwareIntakeRequirements::consumerVerification;
        expose SoftwareIntakeUseCases::retrieveAndVerify::httpsAllowed;
        expose SoftwareIntakeUseCases::retrieveAndVerify::httpDenied;
        expose SoftwareIntakeUseCases::retrieveAndVerify::httpsDenied;
        expose SoftwareIntakeVerificationCases::connectRelay;
        expose SoftwareIntakeVerificationCases::assessBootstrapRepositoryCheckout;
        expose SoftwareIntakeVerificationCases::deniedHttpAndConnect;
        expose SoftwareIntakeProductArchitecture::SquidProxy;
    }

    viewpoint def <'HL-VP-COMPLETE-HOST-LOSS-RECOVERY'> CompleteHostLossRecoveryViewpoint {
        doc /* What must an operator recover in order after complete host loss,
            and what must be verified before closing the next recovery point? */
    }
    viewpoint completeHostLossRecoveryViewpoint : CompleteHostLossRecoveryViewpoint;
    view <'HL-VIEW-COMPLETE-HOST-LOSS-RECOVERY'> completeHostLossRecovery {
        satisfy completeHostLossRecoveryViewpoint;
        expose RecoveryAccessArchitecture::QualifyCompleteHostLossRecovery;
        expose HomelabRecoveryVerificationCases::assessCompleteHostLossRecovery;
    }
}
