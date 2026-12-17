package HomelabDeliveryReferenceConfigurations {
    private import HomelabLogicalArchitecture::KubernetesService;
    private import HomelabCapabilityArchitecture::ReleaseOrchestration;
    private import HomelabDeliveryIntegration::ApplicationDefinitionSource;
    private import HomelabDeliveryIntegration::PinnedDefinitionSource;
    private import HomelabCapabilityArchitecture::DesiredStateReconciliation;
    private import ControlPlatformProductArchitecture::PinnedGitRepository;
    private import ControlPlatformProductArchitecture::ControlPlatformAddon;
    private import BootstrapLogicalArchitecture::LocalExecutionWorkspace;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformLogicalArchitecture::RetainedRecoveryInputs;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;

    doc /* Product-reference arrangements for software delivery and development. These views bind
        existing delivery roles and source contracts to named components where a guide or IaC defines
        the arrangement. Each context states its selection or scope. The arrangement does not establish
        the deployment inventory or report verification results. */
    part def IsolatedApplicationPublisher {
        doc /* The restricted release writer for the separate Tier 1 application project. */
    }
    part def SecretlessPromotionClientJob {
        doc /* The selected Spinnaker Run Job account runs the promotion client in its restricted
            namespace. Admission requires its designated service account and disallows Secret
            volume sources and environment imports. The client presents a projected audience-
            bound identity to the authority over verified HTTPS. Application Git and signing
            credentials belong to the separate promotion authority. */
    }
    part def SourceClient {
        doc /* A client with scoped GitLab repository access. */
    }
    part def GitRepositoryStorage {
        doc /* Retained Git repository storage accessed through the scoped Gitaly service. */
    }
    part def GitLabQueueAndCache {
        doc /* The separately hosted queue and cache state for GitLab. */
    }
    part def EphemeralBuildJob {
        doc /* An isolated and disposable general CI job execution. */
    }
    port def ProtectedRunnerCredentialClient {
        out item request : HomelabSecretAccess::SecretAccessRequest;
        in item outcome : HomelabSecretAccess::SecretAccessOutcome;
    }
    port def ProtectedRunnerCredentialEndpoint {
        in item request : HomelabSecretAccess::SecretAccessRequest;
        out item outcome : HomelabSecretAccess::SecretAccessOutcome;
    }
    part def ProtectedInfrastructureRunner {
        port scopedCredentials : ProtectedRunnerCredentialClient;
        doc /* One serialized trusted shell executor on a protected Tier 0 VM. The protected
            project and accepted control-plane administrators supply executable job definitions. */
    }
    part def InfrastructureRunnerLinuxOs specializes PlatformProductArchitecture::LinuxGuestOperatingSystem {
        part runner : ProtectedInfrastructureRunner;
        item workspace : LocalExecutionWorkspace;
    }
    part def InfrastructureRunnerVm specializes PlatformProductArchitecture::TemplateDerivedLinuxGuest,
        PlatformLogicalArchitecture::InfrastructureControl {
        part linux : InfrastructureRunnerLinuxOs :>> PlatformProductArchitecture::LinuxVirtualGuest::linux;
    }
    part def InfrastructureRunnerSystemDisk specializes PlatformProductArchitecture::VirtualGuestDisk {
    }
    item def InfrastructureRunnerBootBoundary specializes PlatformBootIntegrity::GuestBootBoundary {
        ref part guest : InfrastructureRunnerVm;
        ref part guestTpm[0..1] : VirtualTpm;
    }

    part def DeliveryOperatorClient {
        doc /* An approved client of the private delivery application interface. */
    }
    part def DataInitializationJob {
        doc /* The privileged setup action run as an installation Job. */
    }
    part def SpinnakerCacheState {
        doc /* The persisted Redis state used by the reference Spinnaker installation. */
    }
    part def BackupAndVerificationJobs {
        doc /* Scheduled backup export and separate verification execution. */
    }
    part def OciClients {
        doc /* Clients with scoped OCI publication or retrieval access. */
    }
    part def PrivateRegistryIngress {
        doc /* The private TLS routing boundary for registry and web interfaces. */
    }
    part def HarborApplicationServices {
        doc /* Harbor core and portal processes in the standalone chart reference. */
    }
    part def HarborBackgroundServices {
        doc /* Background processing and vulnerability scanning components of the registry service. */
    }
    part def RegistryCache {
        doc /* The Harbor chart-managed Redis instance. */
    }
    item def AcceptedBootcInput {
        doc /* The exact approved bootc image digest consumed by the optional builder. */
    }
    part def BootImageBuilder {
        doc /* A mutable Tier 0 build guest separate from the published bootable template. */
    }
    item def BootImagePublicationBundle {
        doc /* The candidate bootable disk, checksum and publication facts presented for review. */
    }
    item def PublishedBootableTemplate {
        doc /* The registered Proxmox template created under approved publication authority. */
    }

    part def ArgoCdApplicationAlternative specializes HomelabCapabilityArchitecture::DesiredStateReconciliation {
        doc /* Unselected Stage 07 alternative to the D-041 Flux and Spinnaker delivery route for an
            explicitly approved application scope. Argo CD reads an approved Git source and owns only
            the resources permitted by its scoped AppProject and target namespace. It uses private
            HTTPS and OIDC. The default project is not used. Prior runtime ownership must end before
            Argo CD becomes writer for the same resources. Source:
            docs/deployment/stage-07-delivery/step-2a-argocd.md;
            tier-1/ansible/roles/delivery_platform/templates/{argocd-values,argocd-projects}.yml.j2. */
    }

    part <'HL-DELIVERY-REFERENCE-FLUX'> 'Tier 1 delivery authority' {
        doc /* D-041 selects this reference for Tier 1. This describes the accepted ownership and
            source contracts, without asserting deployment or live acceptance. Source:
            docs/reference/tier-1-delivery.md;
            shared/ansible/roles/cluster_platform/templates/{flux,tier1-sources}.yml.j2;
            tier-1/ansible/roles/delivery_promotion; tier-1/scripts/promotion_authority.py. */
        ref item <'HL-DELIVERY-REFERENCE-FLUX-BOOTSTRAP'> 'platform' : HomelabDeliveryIntegration::PinnedDefinitionSource = HomelabDeliveryIntegration::sourceBoundaries.bootstrap {
            doc /* The independently retained bootstrap and recovery source. The accepted immutable
                bootstrap pin can be moved only by its external authority. */
        }
        ref item <'HL-DELIVERY-REFERENCE-FLUX-PLATFORM'> 'tier1-platform' : HomelabDeliveryIntegration::PinnedDefinitionSource = HomelabDeliveryIntegration::sourceBoundaries.platform {
            doc /* The desired platform configuration uses its own exact immutable pin. Authorized
                maintenance advances it externally. Application promotion has no token, deploy key,
                membership or path to advance this pin. */
        }
        ref item <'HL-DELIVERY-REFERENCE-FLUX-APPLICATIONS'> 'tier1-applications' : HomelabDeliveryIntegration::ApplicationDefinitionSource = HomelabDeliveryIntegration::sourceBoundaries.applications {
            doc /* The separate protected Tier 1 application project retains the accepted revision. A
                denied promotion leaves that revision in place. */
        }
        ref part <'HL-DELIVERY-REFERENCE-FLUX-FLUX'> 'Tier 1 Flux' : HomelabCapabilityArchitecture::DesiredStateReconciliation = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation {
            doc /* Runtime writer for the approved Tier 1 scope. Bootstrap, platform and application
                reconciliations use scoped identities; application reconciliation cannot mutate
                platform resources. */
        }
        ref part <'HL-DELIVERY-REFERENCE-FLUX-SPINNAKER'> 'Spinnaker' : HomelabCapabilityArchitecture::ReleaseOrchestration = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release {
            doc /* Coordinates release and observes outcomes. Its judgment supplies no credential for
                privileged change. Tier 1 bootstrap or recovery can proceed from independent inputs
                without Spinnaker. */
        }
        part <'HL-DELIVERY-PROMOTION-CLIENT'> 'Secretless promotion Job' : SecretlessPromotionClientJob;
        part <'HL-DELIVERY-REFERENCE-FLUX-PROMOTION'> 'Promotion authority' : IsolatedApplicationPublisher {
            doc /* A separately credentialed writer accepts an exact authorized application change,
                publishes the protected revision and observes reconciliation. This role has no write
                access to bootstrap, platform or Tier 0. */
        }
        part <'HL-DELIVERY-REFERENCE-FLUX-CONTROL'> 'Tier 0 Flux' : HomelabCapabilityArchitecture::DesiredStateReconciliation {
            doc /* Tier 0 keeps its own reconciliation scope, credentials, bootstrap/recovery inputs
                and approved writer. This reference grants no Tier 1 path to those resources. */
        }
        dependency <'HL-DELIVERY-REFERENCE-FLUX-REL-BOOTSTRAP-SOURCE'> 'Reads retained bootstrap pin' from 'Tier 1 Flux' to 'platform';
        dependency <'HL-DELIVERY-REFERENCE-FLUX-REL-PLATFORM-SOURCE'> 'Reads platform pin' from 'Tier 1 Flux' to 'tier1-platform';
        dependency <'HL-DELIVERY-REFERENCE-FLUX-REL-APPLICATION-SOURCE'> 'Reads accepted revision' from 'Tier 1 Flux' to 'tier1-applications';
        dependency <'HL-DELIVERY-REFERENCE-FLUX-REL-PROPOSAL'> 'Requests promotion' from 'Spinnaker' to 'Promotion authority';
        dependency <'HL-DELIVERY-PROMOTION-CLIENT-JOB'> 'Runs a scoped promotion client Job'
            from 'Spinnaker' to 'Secretless promotion Job';
        dependency <'HL-DELIVERY-PROMOTION-CLIENT-AUTH'> 'Calls the authority over verified HTTPS'
            from 'Secretless promotion Job' to 'Promotion authority';
        dependency <'HL-DELIVERY-REFERENCE-FLUX-REL-ACCEPTED-PUBLICATION'> 'Advances approved application revision' from 'Promotion authority' to 'tier1-applications';
    }

    part <'HL-DELIVERY-CROSS-TIER'> 'Delivery authority across tiers' {
        doc /* The selected Tier 1 reference keeps promotion authority, approved revision
            and application runtime ownership separate. Control reads and reconciles its own
            independently approved source. The Tier 2 runtime is a separate scope. Any
            integration depends on an individually approved scope and a single writer;
            the Tier 1 reference grants no Tier 2 runtime write authority.
            Source: docs/reference/capabilities/10-delivery/02-controllers.md,
            docs/reference/tier-1-delivery.md and the Stage 4 Control platform model. */
        ref part <'HL-DELIVERY-CROSS-TIER-LAB'> 'Lab KaaS'
            : KubernetesService = HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        ref part <'HL-DELIVERY-CROSS-TIER-COORDINATOR'> 'Spinnaker coordinator'
            : ReleaseOrchestration = 'Tier 1 delivery authority'.'Spinnaker';
        ref part <'HL-DELIVERY-CROSS-TIER-PROMOTION'> 'Promotion authority'
            : IsolatedApplicationPublisher = 'Tier 1 delivery authority'.'Promotion authority';
        ref item <'HL-DELIVERY-CROSS-TIER-APPLICATION'> 'Accepted Tier 1 app revision'
            : ApplicationDefinitionSource = 'Tier 1 delivery authority'.'tier1-applications';
        ref item <'HL-DELIVERY-CROSS-TIER-PLATFORM'> 'Approved Tier 1 platform pin'
            : PinnedDefinitionSource = 'Tier 1 delivery authority'.'tier1-platform';
        ref part <'HL-DELIVERY-CROSS-TIER-SERVICES-FLUX'> 'Tier 1 Flux'
            : DesiredStateReconciliation = 'Tier 1 delivery authority'.'Tier 1 Flux';
        ref part <'HL-DELIVERY-CROSS-TIER-SERVICES'> 'Services KaaS'
            : KubernetesService = HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref item <'HL-DELIVERY-CROSS-TIER-CONTROL-SOURCE'> 'Approved Control commit'
            : PinnedGitRepository =
                ControlPlatformProductArchitecture::'Basic Control platform reference'.'Control platform add-ons'.'GitRepository / approved commit';
        ref part <'HL-DELIVERY-CROSS-TIER-CONTROL-FLUX'> 'Independent Control Flux'
            : ControlPlatformAddon =
                ControlPlatformProductArchitecture::'Basic Control platform reference'.'Control platform add-ons'.'Flux controllers';
        ref part <'HL-DELIVERY-CROSS-TIER-CONTROL'> 'Control KaaS'
            : KubernetesService = HomelabLogicalArchitecture::context.homelab.'Control KaaS';

        dependency <'HL-DELIVERY-CROSS-TIER-REQUEST'> 'Requests promotion'
            from 'Spinnaker coordinator' to 'Promotion authority';
        dependency <'HL-DELIVERY-CROSS-TIER-ADVANCE-APP'> 'Advances approved commit'
            from 'Promotion authority' to 'Accepted Tier 1 app revision';
        dependency <'HL-DELIVERY-CROSS-TIER-READ-APP'> 'Reads accepted app revision'
            from 'Tier 1 Flux' to 'Accepted Tier 1 app revision';
        dependency <'HL-DELIVERY-CROSS-TIER-READ-PLATFORM'> 'Reads approved platform pin'
            from 'Tier 1 Flux' to 'Approved Tier 1 platform pin';
        dependency <'HL-DELIVERY-CROSS-TIER-RECONCILE-SERVICES'> 'Reconciles approved Tier 1 scope'
            from 'Tier 1 Flux' to 'Services KaaS';
        dependency <'HL-DELIVERY-CROSS-TIER-READ-CONTROL'> 'Observes the approved Control commit'
            from 'Independent Control Flux' to 'Approved Control commit';
        dependency <'HL-DELIVERY-CROSS-TIER-RECONCILE-CONTROL'> 'Reconciles approved Control scope'
            from 'Independent Control Flux' to 'Control KaaS';
    }

    part <'HL-DELIVERY-REFERENCE-GITLAB'> 'GitLab reference placement' {
        doc /* Stage 09 reference for Tier 1 GitLab CE in Services KaaS or the separately selected
            GitLab CE VM option. IaC:
            tier-1/ansible/roles/development_platform/templates/gitlab-values.yml.j2;
            tier-1/terraform/deployments/development-data/terraform.tfvars.example. Reference sizing
            and deployment choices require site evidence. */
        part <'HL-DELIVERY-REFERENCE-GITLAB-CLIENTS'> 'Approved Git clients' : SourceClient {
            doc /* Approved human, CI and GitOps clients use their separately scoped GitLab access. The
                protected infrastructure runner is optional. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-IDENTITY'> 'Keycloak OIDC' : HomelabCapabilityArchitecture::IdentityProvider {
            doc /* GitLab uses the existing Keycloak identity provider and trusted TLS. Login does not
                grant Git project privileges. */
        }
        ref part <'HL-DELIVERY-REFERENCE-GITLAB-GITLAB'> 'GitLab CE' : HomelabCapabilityArchitecture::SourceReview = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Source {
            doc /* The Services KaaS reference uses webservice/Sidekiq starter replica settings. Its
                bundled container registry is disabled; the independent artifact registry owns OCI
                distribution. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-GITALY'> 'repo-1 / Gitaly' : GitRepositoryStorage {
            doc /* Retains Git repositories. The separate Tier 1 VM endpoint accepts the scoped
                authenticated Gitaly TLS connection. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-POSTGRES'> 'db-1 / PostgreSQL' : HomelabCapabilityArchitecture::RelationalDataAccess {
            doc /* Retains GitLab relational state on a separate Tier 1 data VM. Source control uses a
                scoped TLS connection. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-REDIS'> 'kv-1 / Redis' : GitLabQueueAndCache {
            doc /* Separate Tier 1 data VM serving GitLab queue/cache state over authenticated TLS. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-BUCKETS'> 'Scoped object buckets' : HomelabCapabilityArchitecture::ObjectDataAccess {
            doc /* Existing Tier 1 object service stores scoped GitLab content over HTTPS. Bucket
                credentials and acceptance are separate from GitLab project permissions. */
        }
        part <'HL-DELIVERY-REFERENCE-GITLAB-VM-OPTION'> 'git-1 / Podman option' : HomelabCapabilityArchitecture::SourceReview {
            doc /* Alternative Tier 1 reference selected instead of the Kubernetes profile. Its
                HTTPS/SSH GitLab service holds application data and configuration in the VM dataset.
                Source: docs/deployment/stage-09-development/step-1b-source-control-vm.md. */
        }
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-SOURCE-ACCESS'> 'HTTPS and scoped Git access' from 'Approved Git clients' to 'GitLab CE';
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-OIDC'> 'Existing OIDC' from 'GitLab CE' to 'Keycloak OIDC';
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-CACHE'> 'Authenticated Redis TLS' from 'GitLab CE' to 'kv-1 / Redis';
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-REPOSITORIES'> 'Authenticated Gitaly TLS' from 'GitLab CE' to 'repo-1 / Gitaly';
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-DATABASE'> 'Scoped SQL over TLS' from 'GitLab CE' to 'db-1 / PostgreSQL';
        dependency <'HL-DELIVERY-REFERENCE-GITLAB-REL-OBJECTS'> 'Scoped HTTPS objects' from 'GitLab CE' to 'Scoped object buckets';
    }

    part <'HL-DELIVERY-REFERENCE-CI'> 'Build execution boundaries' {
        doc /* The Kubernetes and Podman VM general-runner profiles are alternatives. The trusted
            infrastructure runner is a separate, optional execution boundary. Its use depends on
            selecting the existing DirectTrustedCiAuthorization profile. Source: Stage 09 reference;
            tier-1/ansible/roles/development_platform/templates/{runner-values,runner-support}.yml.j2;
            tier-0/ansible/roles/infrastructure_runner. */
        ref part <'HL-DELIVERY-REFERENCE-CI-GITLAB'> 'GitLab CE' : HomelabCapabilityArchitecture::SourceReview = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Source {
            doc /* The trusted infrastructure profile, if selected, admits only the approved protected
                project/ref. General runners have separate registrations and cannot access its
                protected execution credentials or retained state. */
        }
        ref part <'HL-DELIVERY-REFERENCE-CI-MANAGER'> 'gitlab-runner manager' : HomelabCapabilityArchitecture::BuildService = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Build {
            doc /* Tier 1 manager polls GitLab over HTTPS and creates bounded job pods with
                namespace-scoped rights. */
        }
        part <'HL-DELIVERY-REFERENCE-CI-JOBS'> 'ci-jobs / job pods' : EphemeralBuildJob {
            doc /* Ephemeral non-root pods run an approved job image, retrieve the selected revision
                and test, and return job results. The jobs do not mount a Kubernetes API token. */
        }
        part <'HL-DELIVERY-REFERENCE-CI-PODMAN'> 'runner-1 / Podman option' : HomelabCapabilityArchitecture::BuildService {
            doc /* Alternative Tier 1 VM in delivery_edge. A separate general-runner registration runs
                bounded Podman job containers and can publish candidates over scoped HTTPS OCI access. */
        }
        part <'HL-DELIVERY-REFERENCE-CI-REGISTRY'> 'Artifact registry' : HomelabArtifactSupply::ArtifactRegistry {
            doc /* Receives OCI candidates over scoped HTTPS. Candidate publication is not target
                release acceptance. */
        }
        part <'HL-DELIVERY-REFERENCE-CI-RUNNER'> 'iac-1 / trusted runner option' : InfrastructureRunnerVm {
            ref item :>> sourceTemplate = 'Build execution boundaries'.'Approved Enterprise Linux clone source';
            part <'HL-IAC-RUNNER-OS'> 'Enterprise Linux guest OS' : InfrastructureRunnerLinuxOs
                :>> InfrastructureRunnerVm::linux {
                part <'HL-IAC-RUNNER-SERVICE'> 'GitLab Runner' : ProtectedInfrastructureRunner
                    :>> InfrastructureRunnerLinuxOs::runner {
                    port scopedCredentials : ProtectedRunnerCredentialClient
                        :>> ProtectedInfrastructureRunner::scopedCredentials;
                }
                item <'HL-IAC-RUNNER-WORKSPACE'> '/srv/iac protected workspace'
                    : LocalExecutionWorkspace :>> InfrastructureRunnerLinuxOs::workspace {
                    doc /* The role creates an empty private workspace on the guest filesystem.
                        A verified stopped-writer handover supplies the original inputs, lineage
                        and resource bindings before authorized activation of the runner. */
                }
            }
            part <'HL-IAC-RUNNER-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink
                    :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-IAC-RUNNER-DISK'> 'scsi0 system and workspace disk' : InfrastructureRunnerSystemDisk
                :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk {
                doc Configuration /* Size comes from vm_instances["iac-1"].disk_size_gb in
                    the Tier 0 infrastructure-runner deployment inputs, in provider GiB. */
            }
            part <'HL-IAC-RUNNER-VTPM'> 'Fresh guest vTPM' : VirtualTpm {
                ref item :>> machine = 'Build execution boundaries'::'Boot boundary for iac-1';
            }
            ref part <'HL-IAC-RUNNER-MANAGEMENT'> 'Host management network'
                : GuestNetworkSegment =
                    PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management' {
                port guests : GuestNetworkLink
                    :>> GuestNetworkSegment::guests;
            }
            connection <'HL-IAC-RUNNER-MANAGEMENT-ATTACHMENT'> 'Attached to host management'
                connect 'VirtIO NIC'.attachment to 'Host management network'.guests;
            doc /* Optional direct trusted CI reference. The Terraform example uses a medium
                local-storage VM with VMID 611 and the management network input. Tier 0 Ansible
                installs the EL packages and starts only the separately accepted runner. The
                project, transitive GitLab administrators and Vault policy require explicit
                acceptance. Placement outside Kubernetes does not remove normal GitLab and Vault
                dependencies. An exact guest image, host, datastore, commissioned network and
                boot enforcement remain subject to site selection and evidence.
                Source: tier-0/terraform/deployments/infrastructure-runner/terraform.tfvars.example,
                tier-0/ansible/roles/infrastructure_runner and Stage 9 infrastructure-runner guide. */
        }
        item <'HL-IAC-RUNNER-BOOT-BOUNDARY'> 'Boot boundary for iac-1' : InfrastructureRunnerBootBoundary {
            ref part :>> guest = 'Build execution boundaries'::'iac-1 / trusted runner option';
            ref part :>> guestTpm = 'Build execution boundaries'::'iac-1 / trusted runner option'.'Fresh guest vTPM';
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            doc /* The fresh reference chooses guest TPM state with an approved TPM-free clone
                source. Boot enforcement or encrypted storage needs its own qualified profile. */
        }
        item <'HL-IAC-RUNNER-TEMPLATE'> 'Approved Enterprise Linux clone source'
            : LinuxScsiTemplate;
        ref part <'HL-IAC-RUNNER-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-IAC-RUNNER-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-DELIVERY-REFERENCE-CI-VAULT'> 'Vault' : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets {
            port runnerCredentials : ProtectedRunnerCredentialEndpoint;
            doc /* The reference scoped JWT policy admits only the accepted protected
                project and verified job scope. The service returns an opaque outcome. */
        }
        part <'HL-DELIVERY-REFERENCE-CI-BOOTSTRAP'> 'Recovery workstation' : PlatformLogicalArchitecture::BootstrapExecutionHost {
            doc /* Independently retained credentials and recovery inputs enable authorized Tier 0
                recovery without GitLab or this optional runner. */
        }
        ref item <'HL-IAC-RUNNER-RETAINED-INPUTS'> 'Independent Tier 0 recovery inputs'
            : RetainedRecoveryInputs =
                HomelabFoundationReference::'Foundation bootstrap reference'.'Independent recovery inputs · Bootstrap backup / state / keys';
        dependency <'HL-IAC-RUNNER-INDEPENDENT-RECOVERY'> 'Uses independently retained inputs'
            from 'Recovery workstation' to 'Independent Tier 0 recovery inputs';
        dependency <'HL-IAC-RUNNER-RECOVERY-CONTRACT'> 'Uses authorized recovery path'
            from 'Recovery workstation' to RecoveryAccessArchitecture::'Authorized recovery path';
        connection <'HL-IAC-RUNNER-VAULT-INTERFACE'> 'Scoped Vault HTTPS'
            connect 'iac-1 / trusted runner option'.'Enterprise Linux guest OS'.'GitLab Runner'.scopedCredentials
                to Vault.runnerCredentials;
        dependency <'HL-IAC-RUNNER-CLONE'> 'Uses approved EL image'
            from 'iac-1 / trusted runner option'::'Enterprise Linux guest OS' to 'Approved Enterprise Linux clone source';
        dependency <'HL-IAC-RUNNER-CLONED-BOOT-DISK'> 'Copies boot contents from the approved template'
            from 'iac-1 / trusted runner option'::'scsi0 system and workspace disk'
            to 'Approved Enterprise Linux clone source';
        dependency <'HL-IAC-RUNNER-VIRTUAL-EXECUTION'> 'Uses Proxmox virtual execution'
            from 'iac-1 / trusted runner option' to 'Proxmox virtual execution';
        dependency <'HL-IAC-RUNNER-BOOT-DISK'> 'Boots from'
            from 'iac-1 / trusted runner option'::'Enterprise Linux guest OS'
            to 'iac-1 / trusted runner option'::'scsi0 system and workspace disk';
        dependency <'HL-IAC-RUNNER-LOCAL-DISK'> 'Uses local disk backing'
            from 'iac-1 / trusted runner option'::'scsi0 system and workspace disk' to 'Proxmox local guest disks';
        dependency <'HL-IAC-RUNNER-WORKSPACE-DISK'> 'Lives on the starter guest filesystem'
            from 'iac-1 / trusted runner option'::'Enterprise Linux guest OS'::'/srv/iac protected workspace'
            to 'iac-1 / trusted runner option'::'scsi0 system and workspace disk';
        dependency <'HL-IAC-RUNNER-ORIGINAL-STATE'> 'Uses accepted original inputs and state'
            from 'iac-1 / trusted runner option'::'Enterprise Linux guest OS'::'GitLab Runner'
            to 'iac-1 / trusted runner option'::'Enterprise Linux guest OS'::'/srv/iac protected workspace';
        dependency <'HL-DELIVERY-REFERENCE-CI-REL-MANAGES-JOBS'> 'Creates bounded job pods' from 'gitlab-runner manager' to 'ci-jobs / job pods';
        dependency <'HL-DELIVERY-REFERENCE-CI-REL-SOURCE-POLL'> 'Polls GitLab over HTTPS' from 'gitlab-runner manager' to 'GitLab CE';
        dependency <'HL-DELIVERY-REFERENCE-CI-REL-REGISTRY-OPTION'> 'Publishes OCI candidates' from 'runner-1 / Podman option' to 'Artifact registry';
        dependency <'HL-DELIVERY-REFERENCE-CI-REL-PROTECTED-SOURCE'> 'Reads approved project/ref' from 'iac-1 / trusted runner option' to 'GitLab CE';
        dependency <'HL-DELIVERY-REFERENCE-CI-REL-TRUSTED-SECRETS'> 'Receives scoped credentials' from 'iac-1 / trusted runner option' to 'Vault';
    }

    part <'HL-DELIVERY-REFERENCE-SPINNAKER'> 'Spinnaker runtime and recovery' {
        doc /* Reference service and backup placement. The eight deployments and seven Envoy sidecars
            describe the Stage 07 starter configuration. This preserves application databases, Redis
            and the file-backup path, without claiming verified restore or runtime availability.
            Source: tier-1/ansible/roles/delivery_platform/tasks/spinnaker-native.yml and
            templates/spinnaker/{persistence,backup}.yml.j2. */
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-CLIENT'> 'Approved clients' : DeliveryOperatorClient {
            doc /* Operators use the private HTTPS application endpoint with protected identity. */
        }
        ref part <'HL-DELIVERY-REFERENCE-SPINNAKER-SPINNAKER'> 'Spinnaker services' : ReleaseOrchestration = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release {
            doc /* Tier 1 application services retain separate runtime and control responsibilities.
                The native starter profile uses eight deployments and seven Envoy sidecars. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-OIDC'> 'Keycloak OIDC' : HomelabCapabilityArchitecture::IdentityProvider {
            doc /* The existing provider supplies the scoped OIDC login; it is not the Spinnaker
                release authority. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-SQL-INIT'> 'SQL provisioning Job' : DataInitializationJob {
            doc /* Initializes the required MySQL databases and scoped identities. It is an
                installation job rather than an application, recovery or release writer. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-MYSQL'> 'MySQL / five schemas' : HomelabCapabilityArchitecture::RelationalDataAccess {
            doc /* Tier 1 MySQL keeps separate application schemas and its persistent volume. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-REDIS'> 'Redis / AOF volume' : SpinnakerCacheState {
            doc /* Tier 1 Redis retains append-only persistence on a distinct volume. The backup
                procedure also exports its RDB state. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-BACKUP'> 'Backup and verify jobs' : BackupAndVerificationJobs {
            doc /* Scheduled file exports and verification use a stage PVC. Preserve the SQL and RDB
                procedures with authenticated TLS and retained data scopes; the optional object path
                has its own procedure. */
        }
        part <'HL-DELIVERY-REFERENCE-SPINNAKER-NAS'> 'NAS / restic repository' : HomelabCapabilityArchitecture::FileDataAccess {
            doc /* The separate file-retention destination stores encrypted restic snapshots through
                the existing NAS/NFS path. Restore checks are separate from export success. */
        }
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-OPERATOR'> 'Private HTTPS' from 'Approved clients' to 'Spinnaker services';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-IDENTITY'> 'OIDC login' from 'Spinnaker services' to 'Keycloak OIDC';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-PROVISION'> 'Initializes database identities' from 'SQL provisioning Job' to 'MySQL / five schemas';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-SQL'> 'Retains application state' from 'Spinnaker services' to 'MySQL / five schemas';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-CACHE'> 'Retains Redis state' from 'Spinnaker services' to 'Redis / AOF volume';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-SQL-EXPORT'> 'Exports SQL' from 'Backup and verify jobs' to 'MySQL / five schemas';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-CACHE-EXPORT'> 'Exports RDB' from 'Backup and verify jobs' to 'Redis / AOF volume';
        dependency <'HL-DELIVERY-REFERENCE-SPINNAKER-REL-FILES'> 'Encrypted restic file backups' from 'Backup and verify jobs' to 'NAS / restic repository';
    }

    part <'HL-DELIVERY-REFERENCE-HARBOR'> 'Harbor registry reference' {
        doc /* Standalone Harbor reference in Tier 1 Services KaaS. This is the single-instance IaC
            profile, which does not establish HA or live service acceptance. Source:
            tier-1/ansible/roles/delivery_platform/tasks/harbor.yml and templates/harbor-values.yml.j2. */
        part <'HL-DELIVERY-REFERENCE-HARBOR-CLIENTS'> 'Approved OCI clients' : OciClients {
            doc /* Publishers and consumers use separately scoped HTTPS push or pull privileges. Exact
                OCI digests identify artifacts; publication and scanning do not authorize deployment. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-INGRESS'> 'Private HTTPS Ingress' : PrivateRegistryIngress {
            doc /* The application-network endpoint routes the registry and core interface under the
                application TLS policy. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-CORE'> 'Harbor core and portal' : HarborApplicationServices {
            doc /* Core and portal serve the authenticated service interfaces. Core owns repository
                access and coordinates the registry component. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-REGISTRY'> 'Harbor registry' : HomelabArtifactSupply::ArtifactRegistry {
            doc /* The independent registry realizes retained authoritative OCI distribution. It has
                separate registry storage; only retained approved immutable references are selected by
                consumers. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-JOBS'> 'Jobservice and Trivy' : HarborBackgroundServices {
            doc /* Background jobs and scanning use separate persistent volumes according to the chart
                reference. Scanner results are inputs to admission, not release authorization. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-POSTGRES'> 'Internal PostgreSQL' : HomelabCapabilityArchitecture::RelationalDataAccess {
            doc /* The chart-managed database has its own persistent volume for registry service
                metadata. */
        }
        part <'HL-DELIVERY-REFERENCE-HARBOR-REDIS'> 'Internal Redis' : RegistryCache {
            doc /* The chart-managed cache/queue uses a distinct persistent volume. */
        }
        dependency <'HL-DELIVERY-REFERENCE-HARBOR-REL-HTTPS'> 'Scoped HTTPS push / pull' from 'Approved OCI clients' to 'Private HTTPS Ingress';
        dependency <'HL-DELIVERY-REFERENCE-HARBOR-REL-CORE-ROUTE'> 'Core and portal routes' from 'Private HTTPS Ingress' to 'Harbor core and portal';
        dependency <'HL-DELIVERY-REFERENCE-HARBOR-REL-REGISTRY-ROUTE'> 'OCI registry route' from 'Private HTTPS Ingress' to 'Harbor registry';
        dependency <'HL-DELIVERY-REFERENCE-HARBOR-REL-METADATA'> 'Persistent metadata' from 'Harbor core and portal' to 'Internal PostgreSQL';
        dependency <'HL-DELIVERY-REFERENCE-HARBOR-REL-BACKGROUND'> 'Background queue' from 'Jobservice and Trivy' to 'Internal Redis';
    }

    part <'HL-DELIVERY-REFERENCE-BOOT-IMAGE'> 'Boot image publication' {
        doc /* Optional Stage 09 image path. A separate publisher may register a new Proxmox template
            after reviewing the controller bundle and exact definition. Source:
            docs/deployment/stage-09-development/step-15b-image-based-linux.md and
            tier-0/ansible/roles/immutable_template. */
        item <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-BASE'> 'Accepted bootc image' : AcceptedBootcInput {
            doc /* The Tier 1 OCI reference names the admitted immutable digest. The permitted builder
                selects this exact digest. */
        }
        part <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-BUILDER'> 'rhel-10-immu-tmpl builder' : BootImageBuilder {
            doc /* The Tier 0 image-build reference is a mutable template/guest and runs pinned
                tooling. Building the disk grants no authority to publish a Tier 0 template. */
        }
        item <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-BUNDLE'> 'qcow2, SHA-256, publication.yml' : BootImagePublicationBundle {
            doc /* The controller receives a disk, checksum and publication facts for review. The
                handoff does not itself approve or import the disk. */
        }
        part <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-PUBLISHER'> 'Protected template publisher' : PlatformLogicalArchitecture::InfrastructureControl {
            doc /* Separately authorized publication reviews the bundle and catalog selection, verifies
                identity and can register an approved new template. */
        }
        item <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-TEMPLATE'> 'Separate Proxmox template' : PublishedBootableTemplate {
            doc /* The approved published guest image is a new template with its own identity. The
                build template remains mutable and under Tier 0 authority. */
        }
        dependency <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-REL-DIGEST'> 'Exact approved bootc digest' from 'rhel-10-immu-tmpl builder' to 'Accepted bootc image';
        dependency <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-REL-OUTPUT'> 'Exports review bundle' from 'rhel-10-immu-tmpl builder' to 'qcow2, SHA-256, publication.yml';
        dependency <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-REL-REVIEW'> 'Reviews disk and catalog' from 'Protected template publisher' to 'qcow2, SHA-256, publication.yml';
        dependency <'HL-DELIVERY-REFERENCE-BOOT-IMAGE-REL-PUBLICATION'> 'Registers approved template' from 'Protected template publisher' to 'Separate Proxmox template';
    }
}
