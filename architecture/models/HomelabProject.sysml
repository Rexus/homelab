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
    dependency <'HL-PROJECT-CONCEPT'> from project to HomelabConcept;
    dependency <'HL-PROJECT-SPEC'> from project to HomelabSystemSpecification;
    dependency <'HL-PROJECT-LOGICAL'> from project to HomelabLogicalArchitecture;
    dependency <'HL-PROJECT-FUNCTIONAL'> from project to SoftwareIntakeFunctionalArchitecture;
    dependency <'HL-PROJECT-PRODUCT'> from project to SoftwareIntakeProductArchitecture;
    dependency <'HL-PROJECT-VERIFICATION'> from project to HomelabVerificationCases;
    dependency <'HL-PROJECT-CAPABILITIES'> from project to HomelabCapabilityArchitecture;
    dependency <'HL-PROJECT-PLATFORM'> from project to PlatformLogicalArchitecture;
    dependency <'HL-PROJECT-PLATFORM-PRODUCT'> from project to PlatformProductArchitecture;
    dependency <'HL-PROJECT-BOOT-INTEGRITY'> from project to PlatformBootIntegrity;
    dependency <'HL-PROJECT-CONTROL-PRODUCT'> from project to ControlServicesProductArchitecture;
    dependency <'HL-PROJECT-PLACEMENT-VIEW'> from project to HomelabPlacementViews;
    dependency <'HL-PROJECT-CONFIGURATION'> from project to PlatformConfiguration;
    dependency <'HL-PROJECT-BASELINE'> from project to ThreeHostBaseline;
    dependency <'HL-PROJECT-RECOVERY'> from project to HomelabRecoveryRequirements;
    dependency <'HL-PROJECT-RECOVERY-CASES'> from project to HomelabRecoveryVerificationCases;
    dependency <'HL-PROJECT-INTAKE-SPEC'> from project to SoftwareIntakeRequirements;
    dependency <'HL-PROJECT-INTAKE-SCENARIOS'> from project to SoftwareIntakeUseCases;
    dependency <'HL-PROJECT-INTAKE-CASES'> from project to SoftwareIntakeVerificationCases;
    dependency <'HL-PROJECT-CHANGE-SCENARIOS'> from project to HomelabChangeUseCases;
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
    dependency <'HL-PROJECT-OFFLINE-CA'> from project to HomelabOfflineCertificateAuthority;
    dependency <'HL-PROJECT-RUNTIME-TRUST'> from project to HomelabRuntimeTrust;
    dependency <'HL-PROJECT-SECRET-ACCESS'> from project to HomelabSecretAccess;
    dependency <'HL-PROJECT-IDENTITY-PRODUCT-ARCHITECTURE'> from project to IdentityProductArchitecture;
    dependency <'HL-PROJECT-PRIVATE-API-ENDPOINT'> from project to HomelabPrivateApiEndpoint;
    dependency <'HL-PROJECT-ACCESS-PRODUCT-ARCHITECTURE'> from project to HomelabAccessProductArchitecture;
    dependency <'HL-PROJECT-DELIVERY-REFERENCE-BEHAVIOR'> from project to HomelabDeliveryReferenceBehavior;
    dependency <'HL-PROJECT-DELIVERY-REFERENCE-CONFIGURATIONS'> from project to HomelabDeliveryReferenceConfigurations;
    dependency <'HL-PROJECT-CONTROL-APPLICATIONS-REFERENCE'> from project to ControlApplicationsReference;
    dependency <'HL-PROJECT-RECOVERY-ACCESS-ARCHITECTURE'> from project to RecoveryAccessArchitecture;
    dependency <'HL-PROJECT-INDEPENDENT-OPERATIONS-PRODUCT-ARCHITECTURE'> from project to IndependentOperationsProductArchitecture;
    dependency <'HL-PROJECT-OBSERVABILITY-PRODUCT-ARCHITECTURE'> from project to ObservabilityProductArchitecture;
}
