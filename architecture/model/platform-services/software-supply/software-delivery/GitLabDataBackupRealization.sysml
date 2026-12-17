package GitLabDataBackupRealization {
    private import Parts::Part;
    private import HomelabCapabilityArchitecture::BackupRecovery;
    private import HomelabCapabilityArchitecture::RelationalDataAccess;
    private import HomelabDeliveryReferenceConfigurations::GitLabQueueAndCache;
    private import HomelabDeliveryReferenceConfigurations::GitRepositoryStorage;
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import HomelabTrustAndEvidenceContracts::RecoveryMaterial;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def EncryptedComponentSnapshot specializes RecoveryMaterial {
        doc /* One GitLab data component's restic snapshot. It accounts for the protected
            data and configuration of that component. Alone it cannot populate the complete
            compatible recovery set for GitLab application, versions, objects and secrets. */
    }
    port def ComponentSnapshotOutput { out item payload : EncryptedComponentSnapshot; }
    port def ComponentSnapshotInput { in item payload : EncryptedComponentSnapshot; }

    part def BackupTransport;
    part def NasFilesystemTransport specializes BackupTransport {
        doc /* Optional filesystem selection. The approved mount and repository must refer
            to the same independently identified export/share. Existing NAS administration
            provisions separate access and retention. The Tier 1 role installs the client. */
    }
    part def SftpTransport specializes BackupTransport {
        doc /* Checked-in starter branch. Select the corresponding repository URI, scoped
            identity and separately accepted host keys. This branch mounts no NAS client. */
    }
    variation part <'HL-GITLAB-DATA-BACKUP-TRANSPORT'> transport[0..1] : BackupTransport {
        variant part filesystem : NasFilesystemTransport;
        variant part sftp : SftpTransport;
        doc /* Source binding: tier-1/ansible/group_vars/development_data.yml.example sets
            development_data_backup_transport=sftp. The filesystem branch is an independent
            option. No transport, path, key, credential or mount is asserted commissioned. */
    }

    part def EncryptedResticRepository {
        port writes : ComponentSnapshotInput;
        doc /* Separate configured repository and write scope for one component. Repository
            identity and password are retained independently. A writable backup repository
            and encryption alone do not prove independent retention or guarded deletion. */
    }
    part def CommissionedNasExports {
        doc /* Existing independently administered NAS backup exports. The Tier 1 job cannot
            create the server, export, storage snapshot or independent marker. Its access does
            not grant recovery or retention administration. Physical independence, storage
            targets, retention and restore capability require site evidence. */
    }
    part def ColdComponentBackupJob {
        port output : ComponentSnapshotOutput;
        doc /* The native systemd service uses restic and quiesces just its component. Hold a
            local lock and verify the configured independent destination before stopping it.
            Capture /var/opt/gitlab and /etc/gitlab while that component is stopped, request
            restart, then check the repository. Refuse an absent, unqualified or changed NAS
            target. There is no local fallback or job-driven retention deletion. Failure paths
            request restart but hard NFS I/O can outlast the deadline. Actual source readiness
            and actual recovery need separate observations. */
    }
    part def ComponentBackupTimer {
        doc /* Scheduling is selected in Tier 1 Ansible. A schedule or failure deadline
            does not measure source recovery time or successful recovery points. */
    }
    part def BackupGuestOperatingSystem specializes LinuxGuestOperatingSystem {
        ref part component : Part;
        part 'development-data-backup.service' : ColdComponentBackupJob;
        part 'development-data-backup.timer' : ComponentBackupTimer;
        dependency 'Schedules the cold copy'
            from 'development-data-backup.timer' to 'development-data-backup.service';
        dependency 'Quiesces only this data component'
            from 'development-data-backup.service' to component;
    }
    part def GitLabDataGuestBackup specializes TemplateDerivedLinuxGuest {
        part linux : BackupGuestOperatingSystem :>> LinuxVirtualGuest::linux;
        part 'scsi0 · live source disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
        doc /* Selected Tier 1 Terraform guests use the independent application attachment
            and the shared storage alias. The VM's live disk stays on qualified Proxmox block
            storage. It never uses the NAS backup mount as PGDATA or /var/opt/gitlab. Source:
            tier-1/terraform/deployments/development-data/terraform.tfvars.example. The alias
            alone selects neither a backend or physical host nor independent hardware.
            The native data-services profile needs an independently approved EL9 x86_64 image. */
    }

    part <'HL-GITLAB-NAS-BACKUP-REFERENCE'> 'GitLab data VM filesystem backup reference' {
        ref part 'Selected transport' : NasFilesystemTransport = GitLabDataBackupRealization::transport.filesystem;
        part <'HL-GITLAB-BACKUP-DB'> 'db-1 · PostgreSQL' : GitLabDataGuestBackup {
            part <'HL-GITLAB-BACKUP-DB-OS'> 'Linux guest OS' : BackupGuestOperatingSystem
                :>> GitLabDataGuestBackup::linux {
                ref part :>> component : RelationalDataAccess =
                    HomelabDeliveryReferenceConfigurations::'GitLab reference placement'.'db-1 / PostgreSQL';
                part <'HL-GITLAB-BACKUP-DB-JOB'> 'development-data-backup.service' : ColdComponentBackupJob
                    :>> BackupGuestOperatingSystem::'development-data-backup.service' {
                    port output : ComponentSnapshotOutput :>> ColdComponentBackupJob::output;
                }
            }
            part <'HL-GITLAB-BACKUP-DB-DISK'> 'scsi0 · PostgreSQL data' : VirtualGuestDisk
                :>> GitLabDataGuestBackup::'scsi0 · live source disk';
            dependency <'HL-GITLAB-BACKUP-DB-COPY'> 'Cold copy'
                from 'Linux guest OS'::'development-data-backup.service' to 'scsi0 · PostgreSQL data';
        }
        part <'HL-GITLAB-BACKUP-KV'> 'kv-1 · Redis' : GitLabDataGuestBackup {
            part <'HL-GITLAB-BACKUP-KV-OS'> 'Linux guest OS' : BackupGuestOperatingSystem
                :>> GitLabDataGuestBackup::linux {
                ref part :>> component : GitLabQueueAndCache =
                    HomelabDeliveryReferenceConfigurations::'GitLab reference placement'.'kv-1 / Redis';
                part <'HL-GITLAB-BACKUP-KV-JOB'> 'development-data-backup.service' : ColdComponentBackupJob
                    :>> BackupGuestOperatingSystem::'development-data-backup.service' {
                    port output : ComponentSnapshotOutput :>> ColdComponentBackupJob::output;
                }
            }
            part <'HL-GITLAB-BACKUP-KV-DISK'> 'scsi0 · Redis data' : VirtualGuestDisk
                :>> GitLabDataGuestBackup::'scsi0 · live source disk';
            dependency <'HL-GITLAB-BACKUP-KV-COPY'> 'Cold copy'
                from 'Linux guest OS'::'development-data-backup.service' to 'scsi0 · Redis data';
        }
        part <'HL-GITLAB-BACKUP-REPO'> 'repo-1 · Gitaly' : GitLabDataGuestBackup {
            part <'HL-GITLAB-BACKUP-REPO-OS'> 'Linux guest OS' : BackupGuestOperatingSystem
                :>> GitLabDataGuestBackup::linux {
                ref part :>> component : GitRepositoryStorage =
                    HomelabDeliveryReferenceConfigurations::'GitLab reference placement'.'repo-1 / Gitaly';
                part <'HL-GITLAB-BACKUP-REPO-JOB'> 'development-data-backup.service' : ColdComponentBackupJob
                    :>> BackupGuestOperatingSystem::'development-data-backup.service' {
                    port output : ComponentSnapshotOutput :>> ColdComponentBackupJob::output;
                }
            }
            part <'HL-GITLAB-BACKUP-REPO-DISK'> 'scsi0 · Gitaly data' : VirtualGuestDisk
                :>> GitLabDataGuestBackup::'scsi0 · live source disk';
            dependency <'HL-GITLAB-BACKUP-REPO-COPY'> 'Cold copy'
                from 'Linux guest OS'::'development-data-backup.service' to 'scsi0 · Gitaly data';
        }
        part <'HL-GITLAB-BACKUP-NAS'> 'Independent NAS exports' : CommissionedNasExports {
            part <'HL-GITLAB-BACKUP-DB-STORE'> 'db-1 · restic repository' : EncryptedResticRepository {
                port writes : ComponentSnapshotInput :>> EncryptedResticRepository::writes;
            }
            part <'HL-GITLAB-BACKUP-KV-STORE'> 'kv-1 · restic repository' : EncryptedResticRepository {
                port writes : ComponentSnapshotInput :>> EncryptedResticRepository::writes;
            }
            part <'HL-GITLAB-BACKUP-REPO-STORE'> 'repo-1 · restic repository' : EncryptedResticRepository {
                port writes : ComponentSnapshotInput :>> EncryptedResticRepository::writes;
            }
        }
        ref part <'HL-GITLAB-BACKUP-LIVE-PROVIDER'> 'Proxmox · live disk backing' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-GITLAB-BACKUP-RETENTION'> 'Independent retained-copy role' : BackupRecovery =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy';
        ref part <'HL-GITLAB-BACKUP-CUSTODY'> 'Independent recovery inputs' : RecoveryCustody =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody';
        ref part <'HL-GITLAB-BACKUP-RECOVERY-WRITER'> 'Approved tier recovery writer' : Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Approved tier writer';
        ref part <'HL-GITLAB-BACKUP-RESTORE-TARGET'> 'Isolated restore target' : Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Isolated restore target';

        flow <'HL-GITLAB-BACKUP-DB-SNAPSHOT'> 'Encrypted PostgreSQL snapshot'
            from 'db-1 · PostgreSQL'.'Linux guest OS'.'development-data-backup.service'.output.payload
            to 'Independent NAS exports'.'db-1 · restic repository'.writes.payload;
        flow <'HL-GITLAB-BACKUP-KV-SNAPSHOT'> 'Encrypted Redis snapshot'
            from 'kv-1 · Redis'.'Linux guest OS'.'development-data-backup.service'.output.payload
            to 'Independent NAS exports'.'kv-1 · restic repository'.writes.payload;
        flow <'HL-GITLAB-BACKUP-REPO-SNAPSHOT'> 'Encrypted Gitaly snapshot'
            from 'repo-1 · Gitaly'.'Linux guest OS'.'development-data-backup.service'.output.payload
            to 'Independent NAS exports'.'repo-1 · restic repository'.writes.payload;
        dependency <'HL-GITLAB-BACKUP-DB-LIVE'> 'PostgreSQL disk backing'
            from 'db-1 · PostgreSQL'::'scsi0 · PostgreSQL data' to 'Proxmox · live disk backing';
        dependency <'HL-GITLAB-BACKUP-KV-LIVE'> 'Redis disk backing'
            from 'kv-1 · Redis'::'scsi0 · Redis data' to 'Proxmox · live disk backing';
        dependency <'HL-GITLAB-BACKUP-REPO-LIVE'> 'Gitaly disk backing'
            from 'repo-1 · Gitaly'::'scsi0 · Gitaly data' to 'Proxmox · live disk backing';
        dependency <'HL-GITLAB-BACKUP-QUALIFY-SET'> 'Qualifies a compatible set'
            from 'Independent retained-copy role' to 'Independent NAS exports';
        dependency <'HL-GITLAB-BACKUP-AUTHORIZED-RECOVERY'> 'Selects recorded snapshot'
            from 'Approved tier recovery writer' to 'Independent retained-copy role';
        dependency <'HL-GITLAB-BACKUP-RECOVERY-INPUTS'> 'Retained credentials and tools'
            from 'Approved tier recovery writer' to 'Independent recovery inputs';
        dependency <'HL-GITLAB-BACKUP-ISOLATED-RECOVERY'> 'Validates isolated extraction'
            from 'Approved tier recovery writer' to 'Isolated restore target';
        doc /* Filesystem branch shown in the GitLab data-VM backup guide. The three selected
            service identities are reused from GitLab placement. The component snapshots are
            independent of GitLab Toolbox, Secrets and object storage. Those inputs need an
            explicitly coordinated recovery point before a whole GitLab recovery. The backup
            service cannot activate the approved recovery writer merely by producing a copy. */
    }
    dependency <'HL-GITLAB-BACKUP-SYSTEM-RECOVERY'> 'Uses the whole-system recovery authority and compatibility boundary'
        from 'GitLab data VM filesystem backup reference' to RecoveryAccessArchitecture::'Authorized recovery path';
    verification def <'HL-VC-GITLAB-DATA-BACKUP'> assessGitLabComponentCopy {
        subject reference : Part = 'GitLab data VM filesystem backup reference';
        objective { doc /* Demonstrate guarded cold copies, restart requests and a controlled
            isolated restore of the recorded component snapshot. Whole GitLab recovery needs
            its own complete compatible set and service checks. */ }
        doc Method /* Source: tier-1/ansible/roles/development_data/tasks/backup.yml and
            backup-mount.yml and the templates backup.sh.j2, backup-filesystem.sh.j2, backup.service.j2
            and backup.timer.j2. tests/test_tier_development_data_backup.py covers isolated
            native restic and local mount failure cases. Test site export identity, failure
            isolation, actual source readiness, access, restore and compatibility separately.
            This model records no executed fixture or commissioned test result. */
    }
    dependency <'HL-GITLAB-BACKUP-TIER1-ACCEPTANCE'> 'Component assessment complements tier recovery'
        from assessGitLabComponentCopy to HomelabRecoveryVerificationCases::assessTier1Recovery;
}
