package HomelabCapabilityArchitecture {
    doc /* Missing responsibilities recovered from the pre-foundation architecture and checked
        against repository owners on 2026-12-05. These are logical roles and intended authority
        boundaries, not discovered running services. Existing root identities specialize these
        types; no second Identity, Trust, Delivery or Hardware instance is created. */

    part def DirectoryAuthority {
        ref part <'HL-DIRECTORY-EXECUTION'> execution :
            HomelabTrustAndEvidenceContracts::DedicatedAuthorityVmExecution;
        doc /* Maintains users, groups and enrolled host identities, providing directory,
            scoped DNS and Kerberos services to accepted consumers. Hosts consume directory
            services directly; an identity provider federates authentication, while each
            consuming service retains its own authorization. The directory's persistence,
            enrollment scope and recovery remain distinct from the identity-provider runtime.
            Source: docs/reference/capabilities/09-identity/README.md, authority and supplied
            interface contracts. Existing approved authorities remain an allowed variation;
            no installed population, product selection or working failover is asserted. */
    }
    part def IdentityProvider {
        part <'HL-IDP-DATABASE'> database : ControlRelationalService;
    }
    part def WindowsClientCompatibility {
        ref part primaryDirectory : DirectoryAuthority;
        doc /* Optional interoperability after the primary directory, DNS and trust foundation.
            It owns the chosen client behavior and its recovery. The primary namespace and
            independent Control startup retain their existing owners. Verify actual clients,
            services and identity mapping before accepting a mode. */
    }
    part def KerberosServiceCompatibility specializes WindowsClientCompatibility {
        doc /* Access to selected Kerberos-backed services. A successful service access path
            does not establish domain join, domain logon or Group Policy. */
    }
    part def WindowsDomainExtension specializes WindowsClientCompatibility {
        doc /* Optional AD-compatible domain for explicitly required domain behavior. The
            Samba reference is project integration. Identity alignment, privileges, recovery
            and exact supported clients remain open. No installer or domain is selected. */
    }
    part def IdentityServices {
        part <'HL-DIRECTORY'> Directory : DirectoryAuthority;
        part <'HL-IDP'> 'Identity provider' : IdentityProvider;
        variation part <'HL-IDENTITY-WINDOWS-CHOICES'> 'Windows compatibility'[0..1] : WindowsClientCompatibility {
            variant part serviceInteroperability : KerberosServiceCompatibility;
            variant part domainExtension : WindowsDomainExtension;
        }
        bind 'Windows compatibility'.primaryDirectory = Directory;
        dependency <'HL-IDP-DIRECTORY'> 'Directory federation' from 'Identity provider' to Directory;
        doc Provenance /* Legacy docs/reference/capabilities/09-identity and tier-0/ansible/roles/
            control_applications/tasks/main.yml: directory authority and the selected federating
            identity provider are distinct. Application authorization remains with each service;
            successful authentication is not an authorization grant. Site failover is unverified. */
    }

    part def CertificateIssuance {
        ref part <'HL-ISSUER-EXECUTION'> execution :
            HomelabTrustAndEvidenceContracts::DedicatedAuthorityVmExecution;
        port publicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
        doc /* Selected infrastructure and directory-identity issuer scopes are sibling
            authorities with their own signing identities, issuance/revocation history and
            recovery contracts. Shared root trust or directory replication does not merge
            their administration. Routine infrastructure issuance and recovery use their
            accepted local state, independent access and key provider without requiring the
            directory, identity provider, secret service, cluster ingress or higher tiers.
            Retain the original issuer identity and current state across environment replacement;
            a missing identity is a recovery failure, not permission to initialize a new CA.
            Source: docs/reference/capabilities/08-cryptography/01-certificate-authority.md,
            issuer responsibility, startup and custody/recovery contracts. These are intended
            boundaries of the selected reference, not evidence that recovery was exercised. */
        doc ExecutionScope /* This execution/public-object contract describes the independent
            infrastructure issuer. Directory identity issuance stays with DirectoryAuthority's
            dedicated runtime and authority; it is not moved into this issuer or Control KaaS.
            The current reference can colocate infrastructure publication with its issuer;
            publication and signing remain separate responsibilities and privileges. */
    }
    part def ScopedCertificateConsumerScope {
        ref part approvedConsumers[0..*] : Parts::Part;
        ref part approvedStores[0..*] : ScopedConsumerTrustStore;
        doc /* One accepted application or lab trust boundary. Select its intended
            consumers and their trust stores explicitly. A deployed app, cluster or
            tier label alone does not enroll all its members or peers in that scope. */
    }
    part def ScopedConsumerTrustStore {
        ref part relyingPartyScope : ScopedCertificateConsumerScope;
        ref item acceptedAnchors[0..*] : HomelabTrustAndEvidenceContracts::PublicCaCertificate;
        doc /* Consumer-owned acceptance of exact, approved trust anchors for this
            scope. Trust anchors are public. Installing one does not confer CA signing,
            administration or access to another scope's private keys or recovery. */
    }
    item def ScopedCertificateNamePolicy {
        attribute approvedNameScopes[0..*] : ScalarValues::String;
        doc /* Accepted names and usages for the identified consumer scope. The owning
            site supplies the exact namespaces, name forms and certificate profiles. An
            unfilled reference declares no approved name or certificate profile. */
    }
    part def ScopedCertificateAuthority {
        ref part scope : ScopedCertificateConsumerScope;
        item namePolicy : ScopedCertificateNamePolicy;
        ref part keyCustody : KeyProtection;
        ref part recovery : BackupRecovery;
        port publicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
        doc /* Optional application- or lab-scoped authority. The selected issuer's key,
            issuance/revocation history and recovery stay within its admitted scope. This
            reuses the public-object, custody and recovery contracts without binding the
            Tier 0 infrastructure issuer, its signer, or its public endpoint. No chain,
            trust store, signer product or deployment is selected by this definition. */
    }
    enum def ScopedDelegationKind {
        enum crossSigning;
        enum subordinateDelegation;
    }
    item def ScopedCertificateDelegationProposal {
        ref part authority : ScopedCertificateAuthority;
        attribute counterpartAuthorityIdentity : ScalarValues::String;
        attribute operation : ScopedDelegationKind;
        doc /* A specific proposed delegation for this authority and counterpart.
            No parent CA is supplied by the existence of this proposal. */
    }
    item def ScopedCertificateDelegationReview {
        ref item reviewedProposal : ScopedCertificateDelegationProposal;
        attribute explicitPolicyApproval : ScalarValues::Boolean;
        attribute acceptedPathAndNameConstraints : ScalarValues::Boolean;
        attribute acceptedTrustStoresAndConsumerScope : ScalarValues::Boolean;
        doc /* Accountable review of the proposed path and exact permitted trust scope,
            including restrictions that must hold at relying parties. */
    }
    action def <'HL-ACT-SCOPED-CA-DELEGATION-REVIEW'> ReviewScopedCertificateDelegation {
        in item proposal[0..1] : ScopedCertificateDelegationProposal;
        in item review[0..1] : ScopedCertificateDelegationReview;
        out item approvedForSeparateDelegation[0..1] : ScopedCertificateDelegationProposal =
            if proposal === null or review === null ? null else (
                if review.reviewedProposal === proposal and review.explicitPolicyApproval
                    and review.acceptedPathAndNameConstraints and review.acceptedTrustStoresAndConsumerScope
                ? proposal else null
            );
        doc /* Explicit policy and constraints acceptance allows the exact proposal to
            enter its separately authorized delegation procedure. This review does not
            sign or install a certificate, widen a trust store or select a delegating CA. */
    }

    item def ProtectedServiceState;
    part def PersistentServiceMember {
        item 'Persistent state' : ProtectedServiceState;
        doc /* This member's persistent state. Its private volume and physical placement
            are selected in the product design; multiple writers never share a data directory. */
    }
    part def SecretService {
        attribute memberCount : ScalarValues::Integer;
        part members[memberCount] : PersistentServiceMember;
        assert constraint { memberCount >= 1 }
        doc /* Configurable secret-service population with its own replicated state,
            independent of the relational database. Durable acknowledgment, quorum authority,
            audit retention and independently recoverable seal material are separate concerns. */
    }
    part def KeyProtection {
        doc /* Signing-provider custody, application state and recovery authorization are
            separate responsibilities. An issuer key, a secret-service seal/wrapping key and
            offline-root custody retain their own identities, permissions and recovery inputs.
            Replacing a provider or execution environment preserves the accepted original key
            and the issuer's latest history; additional devices do not replicate issuer state.
            Source: docs/reference/capabilities/08-cryptography/04-usb-hsm.md, authority and
            failure/recovery contracts, and docs/operations/03-cryptography/certificate-authority.md.
            No hardware selection, shared-key assumption or successful restoration is asserted. */
    }
    part def TrustServices {
        part <'HL-CERTIFICATES'> 'Certificate issuance' : CertificateIssuance;
        part <'HL-SECRETS'> Secrets : SecretService;
        part <'HL-KEY-PROTECTION'> 'Key protection' : KeyProtection;
        part <'HL-TRUST-PUBLICATION'> 'Trust-object publication' :
            HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication;
        port offlinePublicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectInput;
        flow <'HL-ISSUER-PUBLIC-OBJECTS'> 'Issued public trust objects'
            from 'Certificate issuance'.publicObjects.objects
            to 'Trust-object publication'.submission.objects;
        flow <'HL-OFFLINE-PUBLIC-OBJECTS'> 'Authorized manual public-object import'
            from offlinePublicObjects.objects to 'Trust-object publication'.submission.objects;
        dependency <'HL-ISSUER-KEYS'> 'Issuer key custody'
            from 'Certificate issuance' to 'Key protection';
        doc Provenance /* Legacy docs/reference/capabilities/08-cryptography and tier-0/ansible/roles/
            openxpki and vault distinguish issuance, secrets and key protection. Root signing
            remains in the existing external Offline custody role. Software PKCS11, USB hardware
            and remote provider pools are qualified alternatives, not universal hardware choices.
            A secrets seal, issuer backup and independent root recovery are different contracts. */
        doc OfflineHandoff /* offlinePublicObjects admits only the public CA certificates and
            signed CRLs transferred by an authorized offline ceremony. This is a material/data
            handoff, not a network route, online root service or transfer of a signing key.
            Publication cannot create fresh root objects while the offline signer is unavailable. */
    }

    part def SourceReview;
    part def BuildService;
    part def SoftwarePublication;
    part def ReleaseOrchestration;
    part def DesiredStateReconciliation;
    part def FileDataAccess {
        doc /* Named files/directories with explicit permissions and locking; not an object API. */
    }
    part def ObjectDataAccess {
        doc /* Buckets/keys through the selected object API; not implied by a file share. */
    }
    part def RelationalDataAccess {
        doc /* A service's selected database access and consistency contract; not a shared
            database for every application or a substitute for its backing volumes. */
    }
    part def ControlRelationalService specializes RelationalDataAccess {
        attribute memberCount : ScalarValues::Integer;
        part members[memberCount] : PersistentServiceMember;
        assert constraint { memberCount >= 1 }
        doc /* One protected database cluster per consuming service, not a global shared
            Control database. Primary authority is dynamic. Commit acknowledgment requires
            durable primary state plus at least one host-separated synchronous standby;
            safe promotion preserves those commits and excludes a competing former writer. */
    }
    part def DataAccessServices {
        ref part <'HL-DATA-FILE'> files[0..*] : FileDataAccess;
        ref part <'HL-DATA-OBJECT'> objects[0..*] : ObjectDataAccess;
        ref part <'HL-DATA-RELATIONAL'> relational[0..*] : RelationalDataAccess;
        doc Provenance /* Recovered docs/reference/capabilities/06-data/README.md distinction
            between block, file, object and service-native data contracts. Block guest storage
            remains the existing platform role. Dataset authority/state retain the actual
            consuming tier; providers may be local, shared or external, so these are optional
            references without a universal tier, installed server or global database claim.
            tier-1/ansible/roles/development_data provides a selected tenant PostgreSQL path,
            file-backup destinations and existing S3-endpoint qualification/bucket provisioning.
            It does not commission an S3 server or qualify every API/retention/failure contract. */
    }
    part def SoftwareDelivery {
        part <'HL-SOURCE-REVIEW'> Source : SourceReview;
        part <'HL-BUILD'> Build : BuildService;
        part <'HL-PUBLICATION'> Publication : SoftwarePublication;
        part <'HL-ARTIFACT-REGISTRY'> Registry : HomelabArtifactSupply::ArtifactRegistry;
        part <'HL-RELEASE'> Release : ReleaseOrchestration;
        part <'HL-RECONCILIATION'> Reconciliation : DesiredStateReconciliation;
        dependency <'HL-BUILD-SOURCE'> 'Reviewed source' from Build to Source;
        dependency <'HL-RELEASE-PUBLICATION'> 'Accepted artifacts' from Release to Publication;
        dependency <'HL-RELEASE-REGISTRY'> 'Retained immutable artifact identity' from Release to Registry;
        dependency <'HL-RECONCILE-RELEASE'> 'Authorized desired state' from Reconciliation to Release;
        doc Provenance /* Legacy docs/reference/capabilities/10-delivery, tier-1/ansible/roles/
            delivery_platform and development_platform distinguish source review, builds,
            verified publication, release authorization and continuous reconciliation.
            A target has one authorized ongoing writer. General CI does not inherit Tier 0
            execution authority; source control is not the sole recovery input. These intended
            boundaries do not assert every alternative product is deployed or fully bound. */
    }

    part def ProtectedLogging specializes HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive {
        ref part <'HL-LOGGING-EXECUTION'> execution :
            HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution;
    }
    part def OperationalTelemetry {
        port approvedEvidence : HomelabTrustAndEvidenceContracts::EvidenceProjectionInput;
        part <'HL-TELEMETRY-INGEST'> Ingestion : CentralTelemetryIngest;
        part <'HL-TELEMETRY-ANALYSIS'> Analysis : CentralTelemetryAnalysis;
        ref part <'HL-TELEMETRY-COLLECTORS'> collectors[0..*] : TierLocalTelemetryCollection;
        flow <'HL-TELEMETRY-CENTRAL-EVIDENCE'> 'Approved evidence for central ingestion'
            from approvedEvidence.copies to Ingestion.approvedEvidence.copies;
        dependency <'HL-TELEMETRY-ANALYSIS-INPUT'> 'Selected collected signals'
            from Analysis to Ingestion;
        doc /* Operates selected query copies/metrics/traces. Analytics administration and
            application-reader access do not grant protected-original or retention authority.
            Stage 08's normal reference allocates central ingestion and analysis to Services
            KaaS. Its optional dedicated VM profile binds the same responsibilities. Collection
            stays with each source-owning tier; these references do not commission collectors or
            grant Tier 1 access to Tier 0 management APIs/raw diagnostics. */
    }
    part def TierLocalTelemetryCollection {
        doc /* Source-tier collection/export responsibility. The source owner selects permitted
            signals, filters and scoped credentials; approved exports do not transfer the
            source's infrastructure administration or protected-original custody. */
    }
    part def CentralTelemetryIngest {
        port approvedEvidence : HomelabTrustAndEvidenceContracts::EvidenceProjectionInput;
        doc /* Tier 1 gateways and selected metrics/log/trace ingestion. Protected evidence
            arrives only through its separately authorized projection contract. */
    }
    part def CentralTelemetryAnalysis {
        doc /* Tier 1 signal storage/query, dashboards and ordinary application alerts, with
            independently managed workload/state lifecycles. This is neither protected-original
            retention authority nor the independent Tier 0 critical-health path. */
    }
    item def DetectorHeartbeat {
        attribute detectorIdentity : ScalarValues::String;
        doc /* A scoped positive liveness signal after the local detector check. It conveys
            no raw records, administrative authority or proof about every observed target. */
    }
    item def InfrastructureHealthNotice {
        doc /* Scoped operator notice of an unhealthy target or missing detector heartbeat.
            A missing heartbeat may indicate detector or delivery-path failure and needs
            investigation. An alert grants no source, archive or infrastructure access. */
    }
    port def DetectorHeartbeatOutput { out item pulses[0..*] : DetectorHeartbeat; }
    port def DetectorHeartbeatInput { in item pulses[0..*] : DetectorHeartbeat; }
    port def InfrastructureHealthNoticeOutput { out item notices[0..*] : InfrastructureHealthNotice; }
    part def IndependentHeartbeatObserver {
        port intake : DetectorHeartbeatInput;
        port notifications : InfrastructureHealthNoticeOutput;
        doc /* Detect missing detector heartbeats outside the detector's own runtime and
            monitored dependencies. Use an independently authorized notification path and
            record the operator responsible for acknowledgment. The deadline, transport,
            provider and actual failure domains remain commissioning inputs. */
    }
    part def IndependentHealth {
        ref part <'HL-HEALTH-EXECUTION'> execution :
            HomelabTrustAndEvidenceContracts::IndependentOperationsVmExecution;
        port heartbeat : DetectorHeartbeatOutput;
        port notifications : InfrastructureHealthNoticeOutput;
        ref part <'HL-HEALTH-HEARTBEAT-OBSERVER'> 'Heartbeat observer'[0..1] : IndependentHeartbeatObserver;
        flow <'HL-HEALTH-HEARTBEAT'> from heartbeat.pulses to 'Heartbeat observer'.intake.pulses;
        doc /* Critical infrastructure/authority health checks and their access remain usable
            when the observed Control KaaS, Tier 1 telemetry or ordinary SSO is unavailable.
            A read-only check grants no infrastructure administration. Shared Proxmox/storage
            remains a possible physical failure dependency; this is runtime independence.
            The reference deployment guide and infrastructure_monitoring heartbeat role
            call for scoped target alerts and a separate missing-heartbeat observer. Bind and
            qualify that observer for the reference profile. A heartbeat emitted only while
            the detector passes its local check cannot detect the detector's own loss alone. */
    }
    part def BackupRecovery specializes HomelabTrustAndEvidenceContracts::CompatibleRecoveryService;
    part def InventoryManagement {
        part <'HL-INVENTORY-DATABASE'> database : ControlRelationalService;
        doc /* Records approved infrastructure, network and address allocations for operators.
            Inventory documentation consumes tier-owned records; it neither discovers an
            accepted live topology by inference nor replaces the inputs/state needed to
            bootstrap its own platform. Querying inventory grants no infrastructure authority.
            Source: docs/reference/capabilities/11-operations/README.md, operator interfaces;
            docs/reference/capabilities/03-reference-platform.md, placement/ownership; tier-0/ansible/
            roles/control_applications/tasks/main.yml. The selected reference is Tier 0-owned.
            Installed records, reconciliation and access/recovery acceptance remain unverified. */
    }
    part def <'HL-OPERATIONS-AND-RECOVERY-TYPE'> OperationsAndRecovery {
        part <'HL-INVENTORY'> Inventory : InventoryManagement {
            attribute tier : HomelabLogicalArchitecture::TierKind =
                HomelabLogicalArchitecture::TierKind::tier0;
        }
        part <'HL-PROTECTED-LOGGING'> 'Protected logging' : ProtectedLogging {
            attribute tier : HomelabLogicalArchitecture::TierKind =
                HomelabLogicalArchitecture::TierKind::tier0;
        }
        part <'HL-TELEMETRY'> 'Operational telemetry' : OperationalTelemetry {
            attribute tier : HomelabLogicalArchitecture::TierKind =
                HomelabLogicalArchitecture::TierKind::tier1;
        }
        part <'HL-INDEPENDENT-HEALTH'> 'Independent health' : IndependentHealth {
            attribute tier : HomelabLogicalArchitecture::TierKind =
                HomelabLogicalArchitecture::TierKind::tier0;
        }
        part <'HL-RECOVERY'> Recovery : BackupRecovery {
            attribute tier : HomelabLogicalArchitecture::TierKind =
                HomelabLogicalArchitecture::TierKind::tier0;
        }
        dependency <'HL-TELEMETRY-COPIES'> 'Approved query copies'
            from 'Operational telemetry' to 'Protected logging';
        dependency <'HL-RECOVERY-EVIDENCE'> 'Independent protected copy'
            from Recovery to 'Protected logging';
        flow <'HL-EVIDENCE-PROJECTION-HANDOFF'> 'Approved evidence projections'
            from 'Protected logging'.approvedCopies.copies
            to 'Operational telemetry'.approvedEvidence.copies;
        flow <'HL-EVIDENCE-CHECKPOINT-HANDOFF'> 'Protected checkpoint recovery copy'
            from 'Protected logging'.acceptedCheckpoints.checkpoints
            to Recovery.checkpoints.checkpoints;
        doc Provenance /* Legacy docs/reference/capabilities/11-operations, tier-0/ansible/roles/
            syslog_ng, infrastructure_monitoring and logging_backup provide the source owners.
            Producers may submit evidence without administering originals; analytics consumes
            approved copies. Independent detection and recovery must remain available when the
            observed Tier 1 cluster or normal SSO is unavailable. The roles exist in source;
            deployed retention, failure independence and clean-target recovery remain unverified.
            Offline root/recovery custody remains the existing external role, not a child here. */
    }

    allocation <'HL-ALLOC-IDP-CONTROL-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider'
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    allocation <'HL-ALLOC-INVENTORY-CONTROL-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    allocation <'HL-ALLOC-SECRETS-CONTROL-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.Trust.Secrets
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    allocation <'HL-ALLOC-DIRECTORY-VM-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.Identity.Directory
        to HomelabLogicalArchitecture::context.homelab.Identity.Directory.execution;
    allocation <'HL-ALLOC-ISSUER-VM-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance'
        to HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance'.execution;
    allocation <'HL-ALLOC-LOGGING-INDEPENDENT-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging'
        to HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging'.execution;
    allocation <'HL-ALLOC-HEALTH-INDEPENDENT-RUNTIME'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health'
        to HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health'.execution;
    doc RuntimeSelection /* Source-backed selected responsibility/placement from docs/reference/
        capabilities/03-reference-platform.md and its hosting/identity/cryptography/operations
        owners. Only IdP, Inventory and Secrets above are allocated to Control KaaS. Directory
        and infrastructure issuer retain dedicated VM execution, and logging/health remain
        outside the observed cluster. Allocation to typed execution references is intended
        runtime placement, not commissioned guests, selected counts, actual host allocations
        or physical failure independence. Existing per-member product/data placements remain
        authoritative; no entire Identity/Trust aggregate is placed in Control KaaS.
        ObservabilityDeploymentProfiles owns central Tier 1 ingestion and analysis placement
        across the Stage 08 normal Services KaaS reference and the dedicated VM alternative.
        Tier-local collection, Tier 0 originals and independent diagnostics remain outside
        both placement options. Runtime acceptance, retention and failure results remain site evidence. */
}

package HomelabCloudArchitecture {
    private import HomelabLogicalArchitecture::*;
    doc /* Provider responsibilities for the single Homelab system. These groups reference
        the roles in their owning tiers. Their members can support several responsibilities.
        Service classification depends on what the consumer can control at a specific
        interface. See docs/engineering/methodology.md#cloud-reference-architecture. */

    part <'HL-CLOUD-PROVIDER'> 'Provider responsibilities' {
        ref part operatedSystem : Homelab = context.homelab;
        part <'HL-CLOUD-APPLICATIONS'> 'Application services' {
            ref part applications : ApplicationService = operatedSystem.Applications;
            ref part publication : PublicEdgeService = operatedSystem.'Public edge';
        }
        part <'HL-CLOUD-SERVICES'> 'Platform services' {
            part <'HL-CLOUD-SUPPLY'> 'Software supply' {
                ref part intake : SoftwareIntake = operatedSystem.'Software Intake';
                ref part delivery : DeliveryService = operatedSystem.'Software Delivery';
                doc /* Controlled acquisition and publication cross ownership boundaries.
                    Existing commissioned services retain their independent operating paths. */
            }
            ref part identity : IdentityService = operatedSystem.Identity;
            ref part trust : TrustService = operatedSystem.Trust;
            part <'HL-CLOUD-EXECUTION'> 'Workload execution' {
                ref part lab : KubernetesService = operatedSystem.'Lab KaaS';
                ref part services : KubernetesService = operatedSystem.'Services KaaS';
                ref part control : KubernetesService = operatedSystem.'Control KaaS';
                doc /* Three Kubernetes service roles with separate authority. Each consumes
                    virtual execution. A node's container runtime is a narrower product choice. */
            }
        }
        part <'HL-CLOUD-INFRASTRUCTURE'> 'Cloud infrastructure' {
            ref part resources : SharedPlatformService = operatedSystem.'Shared platform';
            ref part equipment : HardwarePlatform = operatedSystem.Hardware;
            doc /* Tier 0 retains control of pooled resources. The equipment supplies physical
                backing. Facilities and provider-specific site assignments remain open. */
        }
        part <'HL-CLOUD-MANAGEMENT'> 'Cloud service management' {
            ref part commissioningHost : ManagementComputer = BootstrapLogicalArchitecture::execution.host;
            ref part infrastructureControl : PlatformLogicalArchitecture::InfrastructureControl =
                operatedSystem.'Shared platform'.Control;
            ref part operations : OperationsService = operatedSystem.'Operations and recovery';
            doc /* Bootstrap enables commissioning and recovery. Configuration, lifecycle
                admission and restoration stay with the accountable owners. Ordinary operation
                does not depend on a live bootstrap workstation. Metering remains unqualified. */
        }
    }

    dependency <'HL-CLOUD-APPLICATION-LAYER'> from 'Provider responsibilities'::'Application services'
        to HomelabCloudReference::'NIST cloud reference'::'Service layer';
    dependency <'HL-CLOUD-PLATFORM-LAYER'> from 'Provider responsibilities'::'Platform services'
        to HomelabCloudReference::'NIST cloud reference'::'Service layer';
    dependency <'HL-CLOUD-RESOURCES'> from 'Provider responsibilities'::'Cloud infrastructure'::resources
        to HomelabCloudReference::'NIST cloud reference'::'Resource abstraction and control layer';
    dependency <'HL-CLOUD-EQUIPMENT'> from 'Provider responsibilities'::'Cloud infrastructure'::equipment
        to HomelabCloudReference::'NIST cloud reference'::'Physical resource layer';
    dependency <'HL-CLOUD-MANAGEMENT-ROLE'> from 'Provider responsibilities'::'Cloud service management'
        to HomelabCloudReference::'NIST cloud reference'::'Cloud service management';
    dependency <'HL-CLOUD-BOOTSTRAP'> from 'Provider responsibilities'::'Cloud service management'
        to BootstrapLogicalArchitecture::execution;
    dependency <'HL-CLOUD-DELEGATION'> from 'Provider responsibilities'::'Cloud service management'
        to PlatformLogicalArchitecture::'Delegated provisioning';
    dependency <'HL-CLOUD-CONFIGURATION'> from 'Provider responsibilities'::'Cloud service management'
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CLOUD-RESTORATION'> from 'Provider responsibilities'::'Cloud service management'
        to HomelabRecoveryRequirements::failureRestoration;

    concern <'HL-CLOUD-SECURITY'> 'Security across tiers' : SYSMOD::ExtendedConcern {
        subject system : Homelab = context.homelab;
        stakeholder operator = HomelabConcept::owner;
        frame HomelabConcept::operationalNeeds;
        doc /* Review attachment, network admission, resource authorization, change authority
            and independently retained recovery inputs throughout the provider. Exercise
            both allowed and denied operations under the relevant owner's control. */
    }
    concern <'HL-CLOUD-PRIVACY'> 'Privacy across tiers' : SYSMOD::ExtendedConcern {
        subject system : Homelab = context.homelab;
        stakeholder operator = HomelabConcept::owner;
        stakeholder user = context.Clients;
        frame HomelabConcept::operationalNeeds;
        doc /* Review the purpose, recipients, access and retention of identity and activity
            data across services, operational records and backups. Protected logging is an
            input to review. Site data scope and stakeholder decisions remain open. */
    }
    dependency <'HL-CLOUD-SECURITY-BASIS'> from 'Security across tiers'
        to HomelabCloudReference::'NIST cloud reference'::Security;
    dependency <'HL-CLOUD-PRIVACY-BASIS'> from 'Privacy across tiers'
        to HomelabCloudReference::'NIST cloud reference'::Privacy;
    dependency <'HL-CLOUD-ACCESS'> from 'Security across tiers' to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-CLOUD-ADMISSION'> from 'Security across tiers' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-CLOUD-CHANGE'> from 'Security across tiers' to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CLOUD-LOGGING'> from 'Privacy across tiers'
        to Homelab::'Operations and recovery'::'Protected logging';
    dependency <'HL-CLOUD-PERSONAL-DATA'> from 'Privacy across tiers' to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-CLOUD-INTAKE-SCENARIO'> 'Update acquisition'
        from Homelab::'Software Intake' to HomelabSystemSpecification::maintainSoftware;
    dependency <'HL-CLOUD-SECURE-BOOTSTRAP'> 'Protected access'
        from BootstrapLogicalArchitecture::execution to 'Security across tiers';
    dependency <'HL-CLOUD-BOOTSTRAP-ACCESS'> from 'Security across tiers'
        to BootstrapRequirements::qualifiedBootstrapAccess;
    dependency <'HL-CLOUD-SECURE-DELEGATION'> 'Scoped authority'
        from PlatformLogicalArchitecture::'Delegated provisioning' to 'Security across tiers';
    dependency <'HL-CLOUD-RECORDS'> 'Activity records'
        from Homelab::'Operations and recovery' to 'Privacy across tiers';
}
