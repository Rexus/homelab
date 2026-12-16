package HomelabLogicalArchitecture {
    doc /* To-be logical foundation, accepted direction from the 2026-12-05 task.
        Capability roles are not deployed instances. Native tier attributes classify intended
        ownership; graphical frames place them without granting network access or hosting.
        Recovered legacy roles are source-backed intent or repository observations, not live
        inventory. Focused capability files preserve their provenance and unresolved coverage. */

    enum def TierKind { enum tier0; enum tier1; enum tier2; }
    item def SoftwareSupply;
    port def SoftwareSupplyPort { inout item supply : SoftwareSupply; }
    part def SoftwareIntake specializes SoftwareIntakeLogicalArchitecture::IntakeService {
        doc /* Controlled acquisition and distribution. The existing Squid path admits HTTP
            requests and tunnels HTTPS; this does not assert malware scanning or approval. */
        port supply : HomelabLogicalArchitecture::SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::IntakeService::supply;
    }
    port def ClusterApiPort;
    item def ClusterControlState;
    item def ClusterAdministrativeCredentials;
    part def ClusterControlPlaneMember {
        doc /* One VM-hosted control-plane/etcd member. Local control-state replication is
            independent of application persistent volumes; product allocations select its host. */
    }
    part def ClusterWorkerMember;
    part def KubernetesService {
        doc /* Recovered authority contract: each contextual KaaS owns an independent API,
            control state and administrative credentials. Sharing a definition or VM provider
            does not share a cluster authority. The repository selects etcd/Talos. Counts and
            physical-host voter placement are selected by a configuration, independently of
            total host count. The three-member choice belongs to ThreeHostBaseline.
            Source: docs/reference/capabilities/04-hosting/03-kubernetes.md. */
        port <'HL-KAAS-API'> api : ClusterApiPort;
        item <'HL-KAAS-STATE'> 'Control state' : ClusterControlState;
        item <'HL-KAAS-CREDENTIALS'> 'Administrative credentials' : ClusterAdministrativeCredentials;
        ref part configuration : PlatformConfiguration::KaasConfiguration;
        attribute controlPlaneMemberCount : ScalarValues::Integer = configuration.controlPlaneMemberCount;
        attribute workerCount : ScalarValues::Integer = configuration.workerCount;
        part <'HL-KAAS-CONTROL-MEMBERS'> controlPlaneMembers[controlPlaneMemberCount]
            : ClusterControlPlaneMember;
        part <'HL-KAAS-WORKERS'> workers[workerCount] : ClusterWorkerMember;
        attribute quorum : ScalarValues::Integer = configuration.quorum;
        doc DegradedOperation /* The selected placement must retain a voter majority after
            any one physical host is lost. Workers do not add votes. Each cluster retains its own
            API, etcd history and credentials. Hosted applications need separate availability
            contracts; loss of Lab must not prevent commissioned Control operation or recovery. */
    }
    part def IdentityService specializes HomelabCapabilityArchitecture::IdentityServices {
        port software : SoftwareSupplyPort;
    }
    part def TrustService specializes HomelabCapabilityArchitecture::TrustServices {
        // Same inherited interface; explicit refinement also supports single-file publication.
        port offlinePublicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectInput
            :>> HomelabCapabilityArchitecture::TrustServices::offlinePublicObjects;
    }
    part def DeliveryService specializes HomelabCapabilityArchitecture::SoftwareDelivery {
        port software : SoftwareSupplyPort;
    }
    part def OperationsService specializes HomelabCapabilityArchitecture::OperationsAndRecovery;
    part def SharedPlatformService specializes PlatformLogicalArchitecture::PlatformServices;
    part def ApplicationService;
    part def PublicEdgeService;
    part def RecoveryCustody {
        port signedPublicObjects : HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
        doc /* Independently controlled root signing and retained recovery inputs. Authorized
            signing/transfer ceremonies cross this boundary without creating a routed online
            root service. Root keys and recovery copies have their own protection/acceptance.
            Sources: stage-02-trust and foundation/bootstrap deployment procedures. */
    }
    part def HardwarePlatform specializes PlatformLogicalArchitecture::EquipmentPlatform;
    part def ExternalClients;
    part def Administrator;
    part def ServiceOwner specializes Administrator {
        doc /* Administers an authorized workload scope. A capacity request conveys no
            ownership of the hosting fabric, trust roots or another team's state. */
    }
    part def ExternalProvider {
        doc /* Optional integration outside the organization. Selection requires agreed
            data custody, access, recovery, loss behavior and exit responsibilities. */
    }
    part def SoftwarePublisher;
    part def ExternalNetwork {
        doc /* Transport outside the operated system. A network is neither a human actor nor
            the internal gateway's policy zone. Selecting a path grants no access. */
    }
    part def ManagementComputer specializes PlatformLogicalArchitecture::BootstrapExecutionHost;

    part def <'HL-SYSTEM-TYPE'> Homelab {
        ref part configuration : PlatformConfiguration::PlatformConfiguration;
        part <'HL-INTAKE'> 'Software Intake' : SoftwareIntake {
            attribute tier : TierKind = TierKind::tier2;
            doc /* [Connected model review](docs/engineering/connected-architecture.md) follows
                controlled retrieval through the selected guest and its resource providers. */
        }
        part <'HL-KAAS-LAB'> 'Lab KaaS' : KubernetesService {
            attribute tier : TierKind = TierKind::tier2;
            ref part :>> configuration = Homelab::configuration.lab;
        }
        part <'HL-APPLICATIONS'> Applications : ApplicationService {
            attribute tier : TierKind = TierKind::tier2;
            doc /* Legacy intended application/lab workloads; current tier-2/workloads and
                environments supply starters, not an inventory of commissioned applications. */
        }
        part <'HL-LAB-LOCAL-CA-OPTION'> 'Lab-local CA'[0..*] : HomelabCapabilityArchitecture::ScopedCertificateAuthority {
            attribute tier : TierKind = TierKind::tier2;
            doc /* Optional lab-local authority, scoped to approved consumers of its own
                lab. Each accepted lab selects its trust store, permitted names, key
                custody and recovery separately. Lab KaaS placement alone grants no
                trust, and there is no automatic delegation from the infrastructure CA. */
        }
        part <'HL-EDGE'> 'Public edge' : PublicEdgeService {
            attribute tier : TierKind = TierKind::tier2;
            doc /* Legacy intended public-entry responsibility. Actual listener, authorization
                and network enforcement are site choices; no universal ingress is inferred. */
        }
        part <'HL-DELIVERY'> 'Software Delivery' : DeliveryService {
            attribute tier : TierKind = TierKind::tier1;
        }
        part <'HL-KAAS-SERVICES'> 'Services KaaS' : KubernetesService {
            attribute tier : TierKind = TierKind::tier1;
            ref part :>> configuration = Homelab::configuration.services;
        }
        part <'HL-SHARED-APPLICATION-CA-OPTION'> 'Shared application CA'[0..*] : HomelabCapabilityArchitecture::ScopedCertificateAuthority {
            attribute tier : TierKind = TierKind::tier1;
            doc /* Optional shared authority for explicitly approved application consumers
                and their own trust stores. It does not become an infrastructure issuer
                or inherit a universal trust path; each selected application scope
                retains its own names, signing key and recovery boundary. */
        }
        part <'HL-IDENTITY'> Identity : IdentityService {
            attribute tier : TierKind = TierKind::tier0;
        }
        part <'HL-TRUST'> Trust : TrustService {
            attribute tier : TierKind = TierKind::tier0;
            doc /* [Connected model review](docs/engineering/connected-architecture.md) follows
                boot integrity, offline signing authority, issuance and client verification. */
        }
        part <'HL-KAAS-CONTROL'> 'Control KaaS' : KubernetesService {
            attribute tier : TierKind = TierKind::tier0;
            ref part :>> configuration = Homelab::configuration.control;
        }
        part <'HL-PLATFORM'> 'Shared platform' : SharedPlatformService {
            attribute tier : TierKind = TierKind::tier0;
            doc /* Tier 0 owns infrastructure control; consuming virtual resources does not
                grant fabric administration. This is separate from the tangible Hardware. */
        }
        part <'HL-OPERATIONS'> 'Operations and recovery' : OperationsService {
            doc /* Cross-tier responsibility aggregate. Its child roles retain their own tier
                classifications; the aggregate is not an extra deployment or shared authority. */
        }
        ref part <'HL-DATA-ACCESS'> 'Data access services'[0..*] :
            HomelabCapabilityArchitecture::DataAccessServices;
        part <'HL-HARDWARE'> Hardware : HardwarePlatform {
            ref part :>> configuration = Homelab::configuration;
        }
        ref part <'HL-CUSTODY'> 'Offline custody' : RecoveryCustody {
            doc /* Independently controlled recovery/root custody; not hosted by inference on Hardware. */
        }
        connection <'HL-SUPPLY-TIER0'> 'Controlled Tier 0 supply'
            connect 'Software Intake'.supply to Identity.software;
        connection <'HL-SUPPLY-TIER1'> 'Controlled Tier 1 supply'
            connect 'Software Intake'.supply to 'Software Delivery'.software;
        dependency <'HL-TRUST-USE'> 'Trust services' from Identity to Trust;
        dependency <'HL-INTAKE-RESOURCES'> 'Execution / storage / network'
            from 'Software Intake' to 'Shared platform';
        dependency <'HL-DELIVERY-IDENTITY'> 'Identity services' from 'Software Delivery' to Identity;
        dependency <'HL-DELIVERY-TRUST'> 'Artifact trust / credentials'
            from 'Software Delivery' to Trust;
        dependency <'HL-KAAS-LAB-RESOURCES'> 'Lab runtime resources'
            from 'Lab KaaS' to 'Shared platform';
        dependency <'HL-KAAS-SERVICES-RESOURCES'> 'Services runtime resources'
            from 'Services KaaS' to 'Shared platform';
        dependency <'HL-KAAS-CONTROL-RESOURCES'> 'Control runtime resources'
            from 'Control KaaS' to 'Shared platform';
        dependency <'HL-OPERATIONS-RESOURCES'> 'Managed resources'
            from 'Operations and recovery' to 'Shared platform';
        dependency <'HL-PLATFORM-LOGGING'> 'Selected platform evidence'
            from 'Shared platform' to 'Operations and recovery'::'Protected logging';
        dependency <'HL-PLATFORM-HEALTH'> 'Independent infrastructure checks'
            from 'Operations and recovery'::'Independent health' to 'Shared platform';
        doc OperationalScope /* Selected platform journal/audit producers and read-only
            virtualization checks are separate paths. Sources: stage-03-logging/procedures/
            sources.md and infrastructure_monitoring tasks. Commissioned streams/targets and
            their credentials remain site inputs. These relations neither configure every host
            nor establish hardware-sensor coverage or independent physical failure domains. */
        dependency <'HL-PLATFORM-BACKING'> 'Equipment backing' from 'Shared platform' to Hardware;
        dependency <'HL-FABRIC-EQUIPMENT'> 'Logical transport backing'
            from 'Shared platform'::'Logical fabric' to Hardware::'Network equipment';
        dependency <'HL-TRUST-CUSTODY'> 'Offline signing handoff'
            from Trust to 'Offline custody';
        flow <'HL-CUSTODY-PUBLIC-OBJECTS'> 'Authorized manual public-object transfer'
            from 'Offline custody'.signedPublicObjects.objects to Trust.offlinePublicObjects.objects;
        doc /* The typed public-object handoff is an authorized offline ceremony. It transfers
            accepted signed CA certificates/CRLs, never private signing keys, online root access
            or a routed service. Public retrieval is a separate publication responsibility. */
        dependency <'HL-RECOVERY-CUSTODY'> 'Independent recovery inputs'
            from 'Operations and recovery' to 'Offline custody';
        dependency <'HL-APPLICATION-RUNTIME'> 'Execution platform' from Applications to 'Lab KaaS';
        dependency <'HL-EDGE-PUBLISH'> 'Publishes selected services' from 'Public edge' to Applications;
        doc /* Supply interfaces support planned update windows. They do not model an always-on
            Tier 0 operational dependency on Tier 2. Enforcement and retained recovery supply
            need separate design and site evidence; no blanket tier connectivity is specified.
            KaaS resource dependencies describe execution/storage/attachment consumption, not
            permission to administer Tier 0 or a common Kubernetes failure domain. Custody
            dependencies describe authorized offline procedures, never online reachability. */
    }
    part <'HL-CONTEXT'> context {
        part <'HL-SYSTEM'> homelab : ThreeHostBaseline::System;
        ref part <'HL-CLIENTS'> Clients : ExternalClients;
        ref part <'HL-SERVICE-OWNERS'> 'Service owners' : ServiceOwner;
        ref part <'HL-OPTIONAL-PROVIDER'> 'Optional external provider'[0..*] : ExternalProvider;
        ref part <'HL-EXTERNAL-NETWORKS'> 'Internet and external networks'[0..*] : ExternalNetwork;
        ref part <'HL-ADMIN'> Administrators : Administrator;
        ref part <'HL-PUBLISHER'> 'Software publishers' : SoftwarePublisher;
        ref part <'HL-MANAGEMENT'> 'Management computer' : ManagementComputer;
        dependency <'HL-CLIENT-USE'> 'Consumes services' from Clients to homelab;
        dependency <'HL-SCOPED-CAPACITY'> 'Requests capacity' from 'Service owners' to homelab;
        dependency <'HL-EXTERNAL-CONTRACT'> 'Selected contract' from homelab to 'Optional external provider';
        dependency <'HL-EXTERNAL-TRANSPORT'> 'Selected external path'
            from homelab to 'Internet and external networks';
        dependency <'HL-ADMIN-USE'> 'Administers' from Administrators to homelab;
        dependency <'HL-SOURCE-USE'> 'Acquires software from'
            from homelab to 'Software publishers';
        dependency <'HL-BOOTSTRAP-USE'> 'Commissioning and recovery'
            from 'Management computer' to homelab;
        dependency <'HL-BOOTSTRAP-DNS'> 'Independent bootstrap resolution'
            from 'Management computer' to 'Management computer'::'Name resolution';
        dependency <'HL-BOOTSTRAP-TIME'> 'Independent bootstrap time'
            from 'Management computer' to 'Management computer'::'Time source';
        dependency <'HL-BOOTSTRAP-INPUTS'> 'Retained bootstrap / recovery inputs'
            from 'Management computer' to 'Management computer'::'Retained recovery inputs';
    }
}
