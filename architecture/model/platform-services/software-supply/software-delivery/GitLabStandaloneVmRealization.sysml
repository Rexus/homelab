package GitLabStandaloneVmRealization {
    private import HomelabCapabilityArchitecture::BackupRecovery;
    private import HomelabCapabilityArchitecture::IdentityProvider;
    private import HomelabCapabilityArchitecture::SourceReview;
    private import HomelabDeliveryReferenceConfigurations::SourceClient;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformLogicalArchitecture::GuestStorageProvider;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::PreparedSdnGuestAttachment;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def ProtectedGitWebExchange;
    port def GitHttpsEndpoint { inout item exchange : ProtectedGitWebExchange; }
    item def ScopedGitSshExchange;
    port def GitSshEndpoint { inout item exchange : ScopedGitSshExchange; }
    item def QualifiedGitLabImage {
        doc /* The owning Tier 1 role validates the approved GitLab CE version reference or
            immutable digest. The repository starter has no selected image reference. */
    }

    part def StandaloneGitLabService specializes SourceReview {
        port web : GitHttpsEndpoint;
        port gitSsh : GitSshEndpoint;
        doc /* GitLab CE Omnibus in the selected container. HTTPS serves the UI and Git over
            HTTPS. Git SSH uses its own published listener and repository authorization.
            It is distinct from SSH used to administer Linux. HTTP may redirect to HTTPS.
            The service retains local repository, bundled database and runtime state. */
    }
    part def GitLabPodmanRuntime {
        part service : StandaloneGitLabService;
        doc /* Linux runs the Podman recipe via gitlab-container.service. The unit waits for
            the selected GitLab mount and binds the live directories into the container.
            Port publication does not create downstream firewall or public proxy access. */
    }
    part def GitLabConfigurationFiles;
    part def GitLabApplicationData;
    part def GitLabLogFiles;
    part def GitLabPersistentFiles {
        part configuration : GitLabConfigurationFiles;
        part applicationData : GitLabApplicationData;
        part logFiles : GitLabLogFiles;
        doc /* The Linux host owns config, data and logs under its canonical service root.
            Podman mounts them separately with SELinux relabeling as owned by the unit.
            Config includes TLS inputs. Data includes repositories, the bundled database,
            uploads and service state. The live tree uses a local guest filesystem on a
            Proxmox virtual disk. A mounted backup NAS is never the live filesystem. */
    }
    part def GitLabLinuxOperatingSystem specializes LinuxGuestOperatingSystem {
        part runtime : GitLabPodmanRuntime;
        part persistentFiles : GitLabPersistentFiles;
        doc /* The accepted Red Hat-family clone source supplies the guest OS. Shared
            baseline and the Tier 1 recipe configure the runtime after guest readiness. */
    }
    part def GitLabVmStoragePlacement;
    part def GitLabVmBootDiskPlacement specializes GitLabVmStoragePlacement {
        doc /* Starter when gitlab_data_device is empty. The OS disk also holds the live
            service tree. Separate container directories do not imply separate disks. */
    }
    part def GitLabVmAttachedDiskPlacement specializes GitLabVmStoragePlacement {
        doc /* Optional new instance with a dedicated scsi1. Align Terraform extra_disks
            and the guest data-device selector. Shared data_volume checks the original
            filesystem identity, canonical mount and free space. Existing populated paths
            require a separate migration or restore decision before changing layout. */
    }
    part def GitLabStandaloneVm specializes TemplateDerivedLinuxGuest {
        port publishedHttps : GitHttpsEndpoint;
        port publishedGitSsh : GitSshEndpoint;
        part dataDisk[0..1] : VirtualGuestDisk;
        part guestTpm[0..1] : VirtualTpm;
    }
    part def GitLabStandaloneReference;

    part <'HL-GITLAB-VM-REFERENCE'> 'Standalone GitLab VM reference' : GitLabStandaloneReference {
        ref part <'HL-GITLAB-VM-OPTION'> 'Standalone source-control option' : SourceReview =
            HomelabDeliveryReferenceConfigurations::'GitLab reference placement'.'git-1 / Podman option';
        ref part <'HL-GITLAB-VM-CLIENTS'> 'Approved Git clients' : SourceClient =
            HomelabDeliveryReferenceConfigurations::'GitLab reference placement'.'Approved Git clients' {
            port web : GitHttpsEndpoint;
            port gitSsh : GitSshEndpoint;
        }
        ref part <'HL-GITLAB-VM-IDENTITY'> 'Existing Keycloak OIDC' : IdentityProvider =
            IdentityProductArchitecture::'Identity deployment reference'.Keycloak;
        ref part <'HL-GITLAB-VM-NETWORK'> 'Application services network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-GITLAB-VM-SDN'> 'Prepared SDN attachment' : PreparedSdnGuestAttachment =
            PlatformProductArchitecture::guestAttachmentProfile.'Prepared SDN VNet';
        ref part <'HL-GITLAB-VM-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-GITLAB-VM-DISK-PROVIDER'> 'Proxmox guest block storage' : GuestStorageProvider =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage' {
            doc /* TF selects the shared storage alias for the starter boot disk and the
                optional example disk. Resolve the effective datastore through the owned
                map and approved site overlay. The alias alone selects neither the physical
                backing nor Ceph and establishes no availability or live migration. */
        }
        item <'HL-GITLAB-VM-TEMPLATE'> 'Approved Red Hat-family clone source' : LinuxScsiTemplate;
        item <'HL-GITLAB-VM-IMAGE'> 'Approved GitLab CE container image' : QualifiedGitLabImage;
        ref part <'HL-GITLAB-VM-BACKUP-CUSTODY'> 'Independent recovery copy' : BackupRecovery =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy';

        part <'HL-GITLAB-VM-GUEST'> 'git-1' : GitLabStandaloneVm {
            ref item :>> sourceTemplate = 'Standalone GitLab VM reference'.'Approved Red Hat-family clone source';
            port publishedHttps : GitHttpsEndpoint :>> GitLabStandaloneVm::publishedHttps;
            port publishedGitSsh : GitSshEndpoint :>> GitLabStandaloneVm::publishedGitSsh;
            part <'HL-GITLAB-VM-OS'> 'Linux guest OS' : GitLabLinuxOperatingSystem :>> LinuxVirtualGuest::linux {
                part <'HL-GITLAB-VM-PODMAN'> Podman : GitLabPodmanRuntime :>> GitLabLinuxOperatingSystem::runtime {
                    part <'HL-GITLAB-VM-SERVICE'> 'GitLab CE' : StandaloneGitLabService
                        :>> GitLabPodmanRuntime::service {
                        port web : GitHttpsEndpoint :>> StandaloneGitLabService::web;
                        port gitSsh : GitSshEndpoint :>> StandaloneGitLabService::gitSsh;
                    }
                }
                part <'HL-GITLAB-VM-FILES'> 'Persistent GitLab directories' : GitLabPersistentFiles
                    :>> GitLabLinuxOperatingSystem::persistentFiles {
                    part <'HL-GITLAB-VM-CONFIG'> 'Configuration and TLS files' : GitLabConfigurationFiles
                        :>> GitLabPersistentFiles::configuration;
                    part <'HL-GITLAB-VM-DATA'> 'Repositories and bundled data' : GitLabApplicationData
                        :>> GitLabPersistentFiles::applicationData;
                    part <'HL-GITLAB-VM-LOGS'> 'Operational log files' : GitLabLogFiles
                        :>> GitLabPersistentFiles::logFiles;
                }
            }
            part <'HL-GITLAB-VM-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-GITLAB-VM-BOOT-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-GITLAB-VM-DATA-DISK'> 'scsi1 · optional data disk'[0..1] : VirtualGuestDisk
                :>> GitLabStandaloneVm::dataDisk;
            part <'HL-GITLAB-VM-VTPM'> 'Fresh guest vTPM for new VM' : VirtualTpm :>> GitLabStandaloneVm::guestTpm {
                doc /* The Terraform starter selects a new TPM state device. It does not show Secure
                    Boot, encryption, or existing site state. Existing VM hardware is preserved. */
            }
            connection <'HL-GITLAB-VM-HTTPS-PUBLISH'> 'Podman HTTPS port publication'
                connect publishedHttps to 'Linux guest OS'.Podman.'GitLab CE'.web;
            connection <'HL-GITLAB-VM-SSH-PUBLISH'> 'Podman Git SSH port publication'
                connect publishedGitSsh to 'Linux guest OS'.Podman.'GitLab CE'.gitSsh;
        }
        variation part <'HL-GITLAB-VM-PLACEMENT'> 'Live directory placement'[0..1] : GitLabVmStoragePlacement {
            variant part <'HL-GITLAB-VM-BOOT-LAYOUT'> 'Starter · on scsi0' : GitLabVmBootDiskPlacement;
            variant part <'HL-GITLAB-VM-DATA-LAYOUT'> 'Optional · on scsi1' : GitLabVmAttachedDiskPlacement;
        }
        allocation <'HL-GITLAB-VM-REALIZES-OPTION'> allocate 'Standalone source-control option'
            to 'git-1'.'Linux guest OS'.Podman.'GitLab CE';
        connection <'HL-GITLAB-VM-CLIENT-HTTPS'> 'Private HTTPS and Git'
            connect 'Approved Git clients'.web to 'git-1'.publishedHttps;
        connection <'HL-GITLAB-VM-CLIENT-SSH'> 'Git over SSH'
            connect 'Approved Git clients'.gitSsh to 'git-1'.publishedGitSsh;
        connection <'HL-GITLAB-VM-NIC-ATTACHMENT'> 'Attached to the application network'
            connect 'git-1'.'VirtIO NIC'.attachment to 'Application services network'.guests;
        dependency <'HL-GITLAB-VM-SDN-BINDING'> 'Uses the prepared VNet'
            from 'Application services network' to 'Prepared SDN attachment';
        dependency <'HL-GITLAB-VM-PROVIDER'> 'Runs on Proxmox'
            from 'git-1' to 'Proxmox virtual execution';
        dependency <'HL-GITLAB-VM-OS-ORIGIN'> 'Cloned from the approved Linux source'
            from 'git-1'::'Linux guest OS' to 'Approved Red Hat-family clone source';
        dependency <'HL-GITLAB-VM-IMAGE-INPUT'> 'Uses approved GitLab image'
            from 'git-1'::'Linux guest OS'::Podman::'GitLab CE' to 'Approved GitLab CE container image';
        dependency <'HL-GITLAB-VM-BOOT-BACKING'> 'Boot disk backing'
            from 'git-1'::'scsi0 · OS disk' to 'Proxmox guest block storage';
        dependency <'HL-GITLAB-VM-DATA-BACKING'> 'Optional data disk backing'
            from 'git-1'::'scsi1 · optional data disk' to 'Proxmox guest block storage';
        dependency <'HL-GITLAB-VM-MOUNTS'> 'Uses the persistent bind mounts'
            from 'git-1'::'Linux guest OS'::Podman::'GitLab CE'
            to 'git-1'::'Linux guest OS'::'Persistent GitLab directories';
        dependency <'HL-GITLAB-VM-FILES-LAYOUT'> 'Uses one qualified guest filesystem'
            from 'git-1'::'Linux guest OS'::'Persistent GitLab directories' to 'Live directory placement';
        dependency <'HL-GITLAB-VM-FILES-BOOT'> 'Default live filesystem on scsi0'
            from 'Live directory placement'::'Starter · on scsi0' to 'git-1'::'scsi0 · OS disk';
        dependency <'HL-GITLAB-VM-FILES-DATA'> 'Optional guarded filesystem on scsi1'
            from 'Live directory placement'::'Optional · on scsi1' to 'git-1'::'scsi1 · optional data disk';
        dependency <'HL-GITLAB-VM-SSO'> 'Uses the accepted OIDC client when enabled'
            from 'git-1'::'Linux guest OS'::Podman::'GitLab CE' to 'Existing Keycloak OIDC';
        dependency <'HL-GITLAB-VM-CUSTODY'> 'Requires independent compatible recovery copy'
            from 'git-1'::'Linux guest OS'::'Persistent GitLab directories' to 'Independent recovery copy';
        doc Binding /* Tier 1 Terraform deployments/development selects git-1 and supplies
            disk_size_gb, storage_class, network_zone_key and optional extra_disks. Resolve
            through environment_guests and the pinned module inputs. The Ansible
            source-control-vm recipe and gitlab_container role own service image, published
            listeners, persistent mount and accepted OIDC consumer. Runners and registry
            are separate roles. The opaque site inputs and observed state stay external. */
    }

    verification def <'HL-VC-GITLAB-STANDALONE-VM'> assessStandaloneGitLab {
        subject reference : GitLabStandaloneReference = 'Standalone GitLab VM reference';
        objective { doc /* Assess the selected disk layout, listener separation, scoped
            client access and an isolated restore of the standalone data set. */ }
        doc Method /* tests/test_tier_gitlab_vm.py covers source wiring, templates, mount guards
            and independent recovery inputs. Inspect an authorized plan and confirm the exact
            disks and qualified filesystems. Exercise HTTPS readiness, approved and denied
            HTTPS/SSH Git, host-versus-Git SSH, SSO where selected, migration refusal and
            matching-image restore using retained inputs in isolation. Record observed evidence
            separately. This model reports no executed site test. */
    }
    dependency <'HL-GITLAB-VM-RECOVERY-ASSESSMENT'> 'Contributes to Tier 1 recovery assessment'
        from assessStandaloneGitLab to HomelabRecoveryVerificationCases::assessTier1Recovery;
}
