package HomelabProject {
    public import HomelabConcept::*;
    public import HomelabLogicalArchitecture::*;
    public import HomelabSystemSpecification::*;
    public import HomelabVerificationCases::*;
    public import HomelabChangeUseCases::*;
    public import HomelabChangeFunctionalArchitecture::*;
    public import HomelabChangeVerification::*;
    public import HomelabTrustAndEvidenceContracts::*;
    public import HomelabTrustAndEvidenceVerification::*;
    occurrence <'HL-PROJECT'> project : SYSMOD::Project {
        attribute :>> purpose = "A navigable, verifiable Homelab architecture foundation";
        doc /* Adopted project artifacts and context subjects are bound below to their single
            authoritative usages. Product/functional/verification context completion is not
            asserted. The inherited generic systemRequirementSpecification is not the accepted
            Tier 0 guardrail; inherited library satisfaction does not target that guardrail.
            The default methodology process is reference content, not an executed workflow. */
    }
    bind project.projectOwner = HomelabConcept::owner;
    bind project.problemStatement = HomelabConcept::problemStatement;
    bind project.stakeholderNeeds = HomelabConcept::stakeholderNeeds;
    bind project.systemObjectives = HomelabConcept::systemObjectives;
    bind project.brownfieldContext.soi = HomelabConcept::brownfield;
    bind project.brownfieldContextImpl.soiImpl = HomelabConcept::brownfield;
    bind project.systemIdeaContext.soi = HomelabLogicalArchitecture::context.homelab;
    bind project.systemIdeaContextImpl.soiImpl = HomelabLogicalArchitecture::context.homelab;
    bind project.specificationContext.soi = HomelabLogicalArchitecture::context.homelab;
    bind project.logicalContext.soi = HomelabLogicalArchitecture::context.homelab;
    bind project.logicalContextImpl.soiImpl = HomelabLogicalArchitecture::context.homelab;
    dependency <'HL-PROJECT-CLOUD'> from project to HomelabCloudArchitecture::'Provider responsibilities';
    dependency <'HL-PROJECT-CONCEPT'> from project to HomelabConcept;
    dependency <'HL-PROJECT-SPEC'> from project to HomelabSystemSpecification;
    dependency <'HL-PROJECT-LOGICAL'> from project to HomelabLogicalArchitecture;
    dependency <'HL-PROJECT-FUNCTIONAL'> from project to SoftwareIntakeFunctionalArchitecture;
    dependency <'HL-PROJECT-PRODUCT'> from project to SoftwareIntakeProductArchitecture;
    dependency <'HL-PROJECT-VERIFICATION'> from project to HomelabVerificationCases;
    dependency <'HL-PROJECT-CAPABILITIES'> from project to HomelabCapabilityArchitecture;
    dependency <'HL-PROJECT-VIEWS'> from project to HomelabViews;
    dependency <'HL-PROJECT-TRUST-SCENARIOS'> from project to CryptographicTrustUseCases;
    dependency <'HL-PROJECT-TRUST-SPEC'> from project to CryptographicTrustRequirements;
    dependency <'HL-PROJECT-TRUST-FUNCTIONS'> from project to CryptographicTrustFunctionalArchitecture;
    dependency <'HL-PROJECT-TRUST-LOGICAL'> from project to CryptographicTrustLogicalArchitecture;
    dependency <'HL-PROJECT-TRUST-PRODUCT'> from project to CryptographicTrustProductArchitecture;
    dependency <'HL-PROJECT-TRUST-CASES'> from project to CryptographicTrustVerificationCases;
    dependency <'HL-PROJECT-ISSUER-PRODUCT'> from project to HomelabIssuerProductArchitecture;
    dependency <'HL-PROJECT-INFRASTRUCTURE-TRUST-CHAIN'> from project to HomelabInfrastructureTrustChain;
    dependency <'HL-PROJECT-NETWORK-PLAN'> from project to PlatformNetworkArchitecture;
    dependency <'HL-PROJECT-NETWORK-UNDERLAY'> from project to ProxmoxHostNetworkRealization;
    dependency <'HL-PROJECT-DEPLOYMENT-LIFECYCLE'> from project to HomelabDeploymentLifecycle;
    dependency <'HL-PROJECT-FOUNDATION-REFERENCE'> from project to HomelabFoundationReference;
    dependency <'HL-PROJECT-PLATFORM'> from project to PlatformLogicalArchitecture;
    dependency <'HL-PROJECT-PLATFORM-PRODUCT'> from project to PlatformProductArchitecture;
    dependency <'HL-PROJECT-BOOT-INTEGRITY'> from project to PlatformBootIntegrity;
    dependency <'HL-PROJECT-CONTROL-BASIC-PLATFORM'> from project to ControlPlatformProductArchitecture;
    dependency <'HL-PROJECT-CONTROL-TALOS-REFERENCE'> from project to ControlKaasTalosReference;
    dependency <'HL-PROJECT-TALOS-KAAS-REALIZATION'> from project to TalosKaasMemberRealization;
    dependency <'HL-PROJECT-KUBERNETES-WORKLOADS'> from project to KubernetesWorkloadArchitecture;
    dependency <'HL-PROJECT-CONTROL-KUBERNETES-WORKLOADS'> from project to ControlWorkloadArchitecture;
    dependency <'HL-PROJECT-SERVICES-KUBERNETES-WORKLOADS'> from project to ServicesWorkloadArchitecture;
    dependency <'HL-PROJECT-CONTROL-PRODUCT'> from project to ControlServicesProductArchitecture;
    dependency <'HL-PROJECT-VAULT-SERVER-PROFILES'> from project to VaultServerDeploymentProfiles;
    dependency <'HL-PROJECT-PLACEMENT-VIEW'> from project to HomelabPlacementViews;
    dependency <'HL-PROJECT-CONFIGURATION'> from project to PlatformConfiguration;
    dependency <'HL-PROJECT-BASELINE'> from project to ThreeHostBaseline;
    dependency <'HL-PROJECT-RECOVERY'> from project to HomelabRecoveryRequirements;
    dependency <'HL-PROJECT-RECOVERY-CASES'> from project to HomelabRecoveryVerificationCases;
    dependency <'HL-PROJECT-INTAKE-SPEC'> from project to SoftwareIntakeRequirements;
    dependency <'HL-PROJECT-INTAKE-SCENARIOS'> from project to SoftwareIntakeUseCases;
    dependency <'HL-PROJECT-INTAKE-CASES'> from project to SoftwareIntakeVerificationCases;
    dependency <'HL-PROJECT-CHANGE-SCENARIOS'> from project to HomelabChangeUseCases;
    dependency <'HL-PROJECT-TIER-OWNERSHIP'> from project to HomelabTierOwnership;
    dependency <'HL-PROJECT-CHANGE-FUNCTIONS'> from project to HomelabChangeFunctionalArchitecture;
    dependency <'HL-PROJECT-CHANGE-CASES'> from project to HomelabChangeVerification;
    dependency <'HL-PROJECT-TRUST-EVIDENCE'> from project to HomelabTrustAndEvidenceContracts;
    dependency <'HL-PROJECT-TRUST-EVIDENCE-CASES'> from project to HomelabTrustAndEvidenceVerification;
    dependency <'HL-PROJECT-SERVICE-ACCESS'> from project to HomelabServiceAccess;
    dependency <'HL-PROJECT-ARTIFACT-SUPPLY'> from project to HomelabArtifactSupply;
    dependency <'HL-PROJECT-WRITE-COVERAGE'> from project to HomelabControlWriteCoverage;
    dependency <'HL-PROJECT-LAB-ENVIRONMENT'> from project to HomelabLabEnvironmentSpecification;
    dependency <'HL-PROJECT-NETWORK-POLICY'> from project to HomelabNetworkPolicy;
    dependency <'HL-PROJECT-DELIVERY-INTEGRATION'> from project to HomelabDeliveryIntegration;
    dependency <'HL-PROJECT-CERTIFICATE-ENROLLMENT'> from project to HomelabCertificateEnrollment;
    dependency <'HL-PROJECT-HSM-ACCESS'> from project to HomelabHsmAccess;
    dependency <'HL-PROJECT-USB-HSM'> from project to HomelabUsbHsm;
    dependency <'HL-PROJECT-OPENBAO-SIGNING-REFERENCE'> from project to OpenBaoSigningReference;
    dependency <'HL-PROJECT-OFFLINE-CA'> from project to HomelabOfflineCertificateAuthority;
    dependency <'HL-PROJECT-CEREMONY-ENVIRONMENT'> from project to CeremonyEnvironmentReference;
    dependency <'HL-PROJECT-RUNTIME-TRUST'> from project to HomelabRuntimeTrust;
    dependency <'HL-PROJECT-SECRET-ACCESS'> from project to HomelabSecretAccess;
    dependency <'HL-PROJECT-IDENTITY-SCENARIOS'> from project to IdentityUseCases;
    dependency <'HL-PROJECT-IDENTITY-SPEC'> from project to IdentityRequirements;
    dependency <'HL-PROJECT-IDENTITY-FUNCTIONS'> from project to IdentityFunctionalArchitecture;
    dependency <'HL-PROJECT-IDENTITY-LOGICAL'> from project to IdentityLogicalArchitecture;
    dependency <'HL-PROJECT-IDENTITY-PRODUCT-ARCHITECTURE'> from project to IdentityProductArchitecture;
    dependency <'HL-PROJECT-IDENTITY-CASES'> from project to IdentityVerificationCases;
    dependency <'HL-PROJECT-PRIVATE-API-ENDPOINT'> from project to HomelabPrivateApiEndpoint;
    dependency <'HL-PROJECT-ACCESS-PRODUCT-ARCHITECTURE'> from project to HomelabAccessProductArchitecture;
    dependency <'HL-PROJECT-DELIVERY-REFERENCE-BEHAVIOR'> from project to HomelabDeliveryReferenceBehavior;
    dependency <'HL-PROJECT-DELIVERY-REFERENCE-CONFIGURATIONS'> from project to HomelabDeliveryReferenceConfigurations;
    dependency <'HL-PROJECT-CONTROL-APPLICATIONS-REFERENCE'> from project to ControlApplicationsReference;
    dependency <'HL-PROJECT-RECOVERY-ACCESS-ARCHITECTURE'> from project to RecoveryAccessArchitecture;
    dependency <'HL-PROJECT-GITLAB-DATA-BACKUP'> from project to GitLabDataBackupRealization;
    dependency <'HL-PROJECT-INDEPENDENT-OPERATIONS-PRODUCT-ARCHITECTURE'> from project to IndependentOperationsProductArchitecture;
    dependency <'HL-PROJECT-PL-SCENARIOS'> from project to ProtectedLoggingUseCases;
    dependency <'HL-PROJECT-PL-SPEC'> from project to ProtectedLoggingRequirements;
    dependency <'HL-PROJECT-PL-FUNCTIONS'> from project to ProtectedLoggingFunctionalArchitecture;
    dependency <'HL-PROJECT-PL-LOGICAL'> from project to ProtectedLoggingLogicalArchitecture;
    dependency <'HL-PROJECT-PL-PRODUCT'> from project to ProtectedLoggingProductArchitecture;
    dependency <'HL-PROJECT-PL-CASES'> from project to ProtectedLoggingVerificationCases;
    dependency <'HL-PROJECT-OBS-SCENARIOS'> from project to ObservabilityUseCases;
    dependency <'HL-PROJECT-OBS-SPEC'> from project to ObservabilityRequirements;
    dependency <'HL-PROJECT-OBS-FUNCTIONS'> from project to ObservabilityFunctionalArchitecture;
    dependency <'HL-PROJECT-OBS-LOGICAL'> from project to ObservabilityLogicalArchitecture;
    dependency <'HL-PROJECT-OBS-CASES'> from project to ObservabilityVerificationCases;
    dependency <'HL-PROJECT-OBSERVABILITY-PRODUCT-ARCHITECTURE'> from project to ObservabilityProductArchitecture;

    dependency <'HL-PROJECT-OBSERVABILITY-VM-REALIZATION'> from project to ObservabilityVmRealization;

    dependency <'HL-PROJECT-OBSERVABILITY-DEPLOYMENT-PROFILES'> from project to ObservabilityDeploymentProfiles;
    dependency <'HL-PROJECT-NETWORK-COMMISSIONING'> from project to FoundationNetworkCommissioning;
    dependency <'HL-PROJECT-VMID-CUTOVER'> from project to HomelabVmidCutoverReference;
    dependency <'HL-PROJECT-GITLAB-STANDALONE'> from project to GitLabStandaloneVmRealization;

    dependency <'HL-PROJECT-PODMAN-RUNNER-VM'> from project to PodmanRunnerVmRealization;
    dependency <'HL-PROJECT-PROXMOX-HA-BEHAVIOR'> from project to ProxmoxHaBehavior;

    dependency <'HL-PROJECT-GUEST-PROVISIONING-INPUTS'> from project to GuestProvisioningInputs;

    dependency <'HL-PROJECT-ARGO-CD-ALTERNATIVE'> from project to ArgoCdApplicationRealization;
    dependency <'HL-PROJECT-PROTECTED-LOG-PRODUCERS'> from project to ProtectedLogProducerRealization;

    dependency <'HL-PROJECT-NETWORK-HSM-ISSUER-ALTERNATIVE'> from project to NetworkHsmIssuerRealization;
    dependency <'HL-PROJECT-VAULT-TRANSIT-ALTERNATIVE'> from project to VaultTransitUnsealRealization;

    dependency <'HL-PROJECT-WINDOWS-IDENTITY-COMPATIBILITY'> from project to WindowsIdentityCompatibilityReference;
    dependency <'HL-PROJECT-PUBLISHED-TLS-QUALIFICATION'> from project to PublishedTlsQualification;
    dependency <'HL-PROJECT-PROTECTED-LOGGING-JOB-HEALTH'> from project to ProtectedLoggingJobHealth;
    dependency <'HL-PROJECT-KUBERNETES-DIAGNOSTICS'> from project to KubernetesDiagnosticRealization;

    dependency <'HL-PROJECT-VMID-ALLOCATION'> from project to HomelabVmidAllocationReference;
    dependency <'HL-PROJECT-PLATFORM-AVAILABILITY-SCENARIOS'> from project to PlatformAvailabilityScenarios;

    dependency <'HL-PROJECT-SOFTWARE-ISSUER-KEY-CUSTODY'> from project to SoftwareIssuerKeyRealization;

    dependency <'HL-PROJECT-OBS-VM-INITIAL-PLACEMENT'> from project to ObservabilityInitialPlacementReference;

    dependency <'HL-PROJECT-PLATFORM-RECOVERY-CUTOVER'> from project to PlatformRecoveryCutover;

    dependency <'HL-PROJECT-PROXMOX-HOST-MGMT'> from project to ProxmoxHostManagementReference;

    dependency <'HL-PROJECT-LOCAL-USB-ISSUER'> from project to LocalUsbIssuerRealization;
}
