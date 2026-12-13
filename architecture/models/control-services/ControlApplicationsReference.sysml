package ControlApplicationsReference {
    private import ControlPlatformProductArchitecture::QualifiedBlockStorageClass;

    doc /* Repository reference profile for named Control applications and their product
        dependencies. ControlServicesProductArchitecture owns the proposed stronger persistence and
        failure constraints. No role, count or placement in this reference is a site commissioning
        statement. */


    part def NetBoxSharedMediaClaim {
        doc /* Persistent ReadWriteMany media mount used by NetBox web and worker. Live DB
            volumes, this media claim and retained backups have distinct responsibilities. */
    }

    part def QualifiedNetBoxRwxStorageClass {
        doc /* One accepted ReadWriteMany StorageClass. Retain the actual class and provisioner
            configuration in infrastructure inputs. Choose a site-qualified provider. */
    }

    part <'HL-CTRL-APPS'> 'Control application reference placement' {
        doc /* Sources: stage-06-secrets control-applications procedure and control_applications
            defaults and templates. Control KaaS hosts this application set. Directory VMs and
            protected logging are separate Tier 0 runtime paths; ingress, storage and backup
            acceptance are deployment inputs. */
        part <'HL-CTRL-APPS-HEAD'> 'Headlamp' {
            doc /* Separate accepted native Talos API OIDC and X509 recovery. Scoped group and
                namespace access. */
        }
        ref part <'HL-CTRL-APPS-API'> 'Talos Kubernetes API' : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS' {
            doc /* OIDC-audience and role bindings are qualified before Headlamp install. */
        }
        ref part <'HL-CTRL-APPS-KEYCLOAK'> 'Keycloak' : HomelabCapabilityArchitecture::IdentityProvider =
            HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider' {
            doc /* Two replica reference default. Federation and an independent application DB. */
        }
        ref part <'HL-CTRL-APPS-DIRECTORY'> 'idm-1 / idm-2' : HomelabCapabilityArchitecture::DirectoryAuthority =
            HomelabLogicalArchitecture::context.homelab.Identity.Directory {
            doc /* FreeIPA directory VMs retain independent Tier 0 directory ownership. */
        }
        ref part <'HL-CTRL-APPS-NETBOX'> 'NetBox web and worker' : HomelabCapabilityArchitecture::InventoryManagement =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory {
            doc /* Inventory application. Optional media capture participates in paired recovery. */
        }
        part <'HL-CTRL-APPS-NETMEDIA'> 'NetBox shared RWX media' : NetBoxSharedMediaClaim {
            doc /* The NetBox chart sets ReadWriteMany. Fresh files-mode preflight requires an
                explicitly commissioned media class distinct from the DB block class. IaC owns
                both values. Actual CSI access, backing and recovery require site qualification. */
        }
        part <'HL-CTRL-APPS-CACHE'> 'netbox-cache (Valkey)' {
            doc /* NetBox uses a dedicated cache and worker state separate from its relational
                database. */
        }
        ref part <'HL-CTRL-APPS-KEYDB'> 'keycloak-db (PostgreSQL)' : ThreeHostBaseline::PostgreSQLTopology =
            ControlServicesProductArchitecture::identityDatabase {
            doc /* CloudNativePG reference default uses three instances with distinct block PVCs. */
        }
        ref part <'HL-CTRL-APPS-NETDB'> 'netbox-db (PostgreSQL)' : ThreeHostBaseline::PostgreSQLTopology =
            ControlServicesProductArchitecture::inventoryDatabase {
            doc /* Separate CloudNativePG cluster and dataset, with its own backup and restore. */
        }
        ref part <'HL-CTRL-APPS-VAULT'> 'Vault' : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets {
            doc /* Three integrated Raft members by reference, distinct data and audit PVCs. */
        }
        ref part <'HL-CTRL-APPS-RAFT'> 'Vault Raft and audit storage' : ThreeHostBaseline::VaultTopology =
            ControlServicesProductArchitecture::secretService {
            doc /* Separate data and audit PVCs; independent share custody is required. */
        }
        part <'HL-CTRL-APPS-LOG-FLUENT'> 'Fluent Bit / cluster-security' {
            doc /* Reference forwarding path from shared/ansible/roles/cluster_security_logging.
                Collects the selected Vault container stdout audit stream. The Vault audit PVC
                has no reader in this path. Forwarding acceptance is a separate site check. */
        }
        ref part <'HL-CTRL-APPS-LOG'> 'log-1 (syslog-ng)' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            doc /* Independent protected collection of selected workload evidence. */
        }
        ref part <'HL-CTRL-APPS-ISSUER'> 'ca-1 (OpenXPKI)' : HomelabCapabilityArchitecture::CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance' {
            doc /* Separately hosted online infrastructure issuer. Issued service identities are
                configured through the accepted trust procedure. */
        }
        dependency <'HL-CTRL-APPS-R1'> 'Scoped API access'
            from 'Headlamp' to 'Talos Kubernetes API';
        dependency <'HL-CTRL-APPS-R2'> 'Accepted OIDC issuer'
            from 'Talos Kubernetes API' to 'Keycloak';
        dependency <'HL-CTRL-APPS-R3'> 'Directory federation'
            from 'Keycloak' to 'idm-1 / idm-2';
        dependency <'HL-CTRL-APPS-R4'> 'Keycloak SQL / TLS'
            from 'Keycloak' to 'keycloak-db (PostgreSQL)';
        dependency <'HL-CTRL-APPS-R5'> 'Issued service identity'
            from 'Keycloak' to 'ca-1 (OpenXPKI)';
        dependency <'HL-CTRL-APPS-R6'> 'Dedicated cache'
            from 'NetBox web and worker' to 'netbox-cache (Valkey)';
        dependency <'HL-CTRL-APPS-R7'> 'NetBox SQL / TLS'
            from 'NetBox web and worker' to 'netbox-db (PostgreSQL)';
        dependency <'HL-NETBOX-MEDIA-USE'> 'Shares the qualified RWX media mount'
            from 'NetBox web and worker' to 'NetBox shared RWX media';
        dependency <'HL-CTRL-APPS-R8'> 'Raft data and audit PVCs'
            from 'Vault' to 'Vault Raft and audit storage';
        dependency <'HL-CTRL-APPS-R9'> 'Via cluster-security logging'
            from 'Vault' to 'log-1 (syslog-ng)';
        dependency <'HL-CTRL-APPS-VAULT-STDOUT'> 'Container stdout audit'
            from 'Vault' to 'Fluent Bit / cluster-security';
        dependency <'HL-CTRL-APPS-VAULT-FORWARD'> 'Forwards over mTLS'
            from 'Fluent Bit / cluster-security' to 'log-1 (syslog-ng)';
    }

    item def PostgreSqlPhysicalFileSet {
        doc /* Physical database files with the WAL needed for the captured backup endpoint.
            The backup does not carry application or certificate Secrets. */
    }
    item def VerifiedPostgreSqlPhysicalFileSet specializes PostgreSqlPhysicalFileSet {
        doc /* A completed set binds source identity, database system identifier, approved image,
            capture metadata and manifest verification. It is eligible for a separately
            qualified restore. This path supports scheduled backup endpoints. */
    }
    item def PostgreSqlPhysicalBackupRequest;
    port def PostgreSqlFilesClient {
        out item request : PostgreSqlPhysicalBackupRequest;
        in item backupFiles : PostgreSqlPhysicalFileSet;
    }
    port def PostgreSqlFilesServer {
        in item request : PostgreSqlPhysicalBackupRequest;
        out item backupFiles : PostgreSqlPhysicalFileSet;
    }
    port def VerifiedFileSetsOut {
        out item sets : VerifiedPostgreSqlPhysicalFileSet;
    }
    port def VerifiedFileSetsIn {
        in item sets : VerifiedPostgreSqlPhysicalFileSet;
    }
    part def PostgreSqlNasBackupArea {
        item pendingSets[0..*] : PostgreSqlPhysicalFileSet;
        item completedSets[0..*] : VerifiedPostgreSqlPhysicalFileSet;
        doc /* Selected private NAS export, independently commissioned and retained. The source,
            system identifier and custodian marker qualify identity. Only verified sets promoted
            from pending are eligible for recovery. */
    }

    part <'HL-KEYCLOAK-FILES'> 'Keycloak database file-mode backup'[0..1] {
        doc /* Keycloak's opt-in files-mode procedure after database-only preparation and
            separate NAS qualification. The role also offers object-mode backup. File mode
            provides scheduled recovery points from completed physical sets and supplies no
            continuous WAL archive or point-in-time recovery. Binding owners: Tier 0
            control_applications database template and database-files task, Shared
            postgresql_file_backup role, and the PostgreSQL backup and recovery guides. */
        ref part 'Existing PostgreSQL backup endpoint' : ThreeHostBaseline::PostgreSQLTopology =
            'Control application reference placement'.'keycloak-db (PostgreSQL)' {
            port physicalBackup : PostgreSqlFilesServer;
            doc /* Existing Keycloak database primary service. In files mode, the accepted
                backup client certificate has the scoped PostgreSQL replication mapping. */
        }
        ref part <'HL-KEYCLOAK-FILES-LIVE-BLOCK'> 'Selected live block StorageClass'
            : QualifiedBlockStorageClass =
                ControlPlatformProductArchitecture::'Basic Control platform reference'.'Control platform add-ons'.'Selected block StorageClass' {
            doc /* The database template uses the database-specific storage input first
                and otherwise uses the Control application block input. Actual CSI class
                and backend require commissioning. */
        }
        part <'HL-KEYCLOAK-FILES-JOB'> 'PostgreSQL backup Jobs' {
            port source : PostgreSqlFilesClient;
            port verifiedFiles : VerifiedFileSetsOut;
            doc /* A reviewable job spec supplies both scheduled and initial verification
                Jobs. The job validates the primary's TLS peer and uses a scoped client
                certificate for replication access. It runs pg_basebackup with streamed WAL,
                verifies the manifest and source identity, then promotes the complete set
                from pending to completed on the qualified NAS filesystem. */
        }
        ref part <'HL-KEYCLOAK-FILES-BACKUP-CLAIM'> 'Backup-only NFS PVC' {
            port verifiedFiles : VerifiedFileSetsIn;
            doc /* Existing independently qualified claim for the selected NAS export. The
                supported runtime mounts it in backup Jobs. PostgreSQL uses live block claims. */
        }
        ref part <'HL-KEYCLOAK-FILES-NAS'> 'Independent NAS backup file area' : PostgreSqlNasBackupArea;
        connection <'HL-KEYCLOAK-FILES-MTLS'> 'Scoped mTLS replication'
            connect 'PostgreSQL backup Jobs'.source to 'Existing PostgreSQL backup endpoint'.physicalBackup;
        flow <'HL-KEYCLOAK-FILES-COMPLETE-SET'> 'Publishes verified complete file set'
            from 'PostgreSQL backup Jobs'.verifiedFiles.sets to 'Backup-only NFS PVC'.verifiedFiles.sets;
        dependency <'HL-KEYCLOAK-FILES-NAS-BACKING'> 'Uses commissioned NAS export'
            from 'Backup-only NFS PVC' to 'Independent NAS backup file area';
    }
    dependency <'HL-KEYCLOAK-FILES-BACKUP-SOURCE'> 'Requests a physical base backup over mTLS'
        from 'Keycloak database file-mode backup'::'PostgreSQL backup Jobs'
        to 'Control application reference placement'::'keycloak-db (PostgreSQL)';
    dependency <'HL-KEYCLOAK-FILES-LIVE-DISK'> 'Live database claims use qualified block storage'
        from 'Control application reference placement'::'keycloak-db (PostgreSQL)'
        to 'Keycloak database file-mode backup'::'Selected live block StorageClass';

    part <'HL-KEYCLOAK-FILES-RECOVERY'> 'Isolated Keycloak backup endpoint recovery'[0..1] {
        doc /* Separate recovery context and authorized owner activate this path only for
            a selected completed set. The restored endpoint is the selected backup point.
            Normal application access and reconciliation wait for recovery acceptance. */
        ref part <'HL-KEYCLOAK-RECOVERY-NAS'> 'Original NAS backup file area' : PostgreSqlNasBackupArea =
            'Keycloak database file-mode backup'.'Independent NAS backup file area';
        ref item <'HL-KEYCLOAK-RECOVERY-SELECTED-SET'> 'Operator-selected completed set'[1]
            : VerifiedPostgreSqlPhysicalFileSet subsets 'Original NAS backup file area'.completedSets {
            doc /* The authorized operator chooses one completed set via the recovery set input.
                Before launch, the recovery job checks the expected source identity,
                database system identifier, image and backup manifest on the read-only import. */
        }
        ref part <'HL-KEYCLOAK-RECOVERY-READ-ONLY'> 'Read-only recovery NAS claim' {
            doc /* Separately commissioned import of the original file area. Custody and
                source identity are verified before recovery. The backup set stays unchanged. */
        }
        ref part <'HL-KEYCLOAK-RECOVERY-BLOCK'> 'Qualified recovery block StorageClass'
            : QualifiedBlockStorageClass {
            doc /* The accepted isolated target provides fresh staging and database block
                claims from its chosen compatible class. */
        }
        ref item <'HL-KEYCLOAK-RECOVERY-SECRETS'> 'Independently retained application and TLS inputs'
            : HomelabTrustAndEvidenceContracts::RecoveryMaterial {
            doc /* Independently initialize the selected original database owner and
                application identity plus accepted client/server trust material. Preserve
                custody outside the completed PostgreSQL file set. */
        }
        part <'HL-KEYCLOAK-RECOVERY-STAGE'> 'Fresh staging block claim';
        part <'HL-KEYCLOAK-RECOVERY-SOURCE'> 'Temporary PostgreSQL Job' {
            port recoverySource : PostgreSqlFilesServer;
            doc /* Verifies the independently identified complete set, original database
                identity, compatible image and backup manifest. Copies to fresh block
                staging and verifies that copy before starting a private PostgreSQL source.
                Source TLS and scoped replication authentication are required for restore. */
        }
        part <'HL-KEYCLOAK-RECOVERY-TARGET'> 'Fresh isolated CloudNativePG cluster' {
            port bootstrapSource : PostgreSqlFilesClient;
            doc /* Bootstraps through pg_basebackup from the temporary source onto its own
                fresh block claims. Application owner, representative authenticated queries
                and clean-cluster readiness are observed before staging is released.
                Application reconnect and any writer transition require separate acceptance. */
        }
        dependency <'HL-KEYCLOAK-RECOVERY-NAS-IMPORT'> 'Imports accepted file area read-only'
            from 'Read-only recovery NAS claim' to 'Original NAS backup file area';
        dependency <'HL-KEYCLOAK-RECOVERY-SET-READ'> 'Verifies and copies the selected complete set'
            from 'Temporary PostgreSQL Job' to 'Read-only recovery NAS claim';
        dependency <'HL-KEYCLOAK-RECOVERY-VERIFY-SET'> 'Verifies the operator-selected file set'
            from 'Temporary PostgreSQL Job' to 'Operator-selected completed set';
        dependency <'HL-KEYCLOAK-RECOVERY-STAGING'> 'Starts only from new block staging'
            from 'Temporary PostgreSQL Job' to 'Fresh staging block claim';
        dependency <'HL-KEYCLOAK-RECOVERY-STAGE-BLOCK'> 'Uses clean recovery block storage'
            from 'Fresh staging block claim' to 'Qualified recovery block StorageClass';
        dependency <'HL-KEYCLOAK-RECOVERY-TARGET-BLOCK'> 'Uses new database block claims'
            from 'Fresh isolated CloudNativePG cluster' to 'Qualified recovery block StorageClass';
        dependency <'HL-KEYCLOAK-RECOVERY-TRUST'> 'Uses independently retained identity and trust'
            from 'Fresh isolated CloudNativePG cluster' to 'Independently retained application and TLS inputs';
        connection <'HL-KEYCLOAK-RECOVERY-CLONE'> 'Private verified PostgreSQL bootstrap'
            connect 'Fresh isolated CloudNativePG cluster'.bootstrapSource to 'Temporary PostgreSQL Job'.recoverySource;
    }
    dependency <'HL-KEYCLOAK-RECOVERY-CUSTODY'> 'Uses authorized recovery access contract'
        from 'Isolated Keycloak backup endpoint recovery' to RecoveryAccessArchitecture::'Authorized recovery path';

    verification def <'HL-VC-KEYCLOAK-FILES-RECOVERY'> assessKeycloakFileRecovery {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { doc /* Assess accepted backup-endpoint recovery for the Keycloak database
            under the existing Tier 0 compatible retained-state obligations. */ }
        doc Method /* Planned controlled restore rehearsal, scoped to this file-mode profile. */
        doc Acceptance /* Record accepted export, source marker and system identifier, selected
            completed set, exact compatible image, manifest results for retained and staged
            files, isolated target and fresh block claims, TLS and replication authorization,
            new cluster readiness, original owner/database read checks, actual recovered
            time and any missing datasets before application cutover. Verify that an
            incomplete or unverified set or a mismatched source does not become an active
            database. Observe safe release of the temporary source and any authorized writer
            handoff. A completed backup Job alone supplies no restore verdict. */
    }
    dependency <'HL-KEYCLOAK-FILES-RECOVERY-ASSESSES'> 'Assesses the selected backup endpoint path'
        from assessKeycloakFileRecovery to 'Isolated Keycloak backup endpoint recovery';
    dependency <'HL-KEYCLOAK-FILES-RECOVERY-OBLIGATION'> 'Scoped Tier 0 recovery assessment'
        from assessKeycloakFileRecovery to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-KEYCLOAK-FILES-COMPATIBLE-SET'> 'Uses existing compatible-set criteria'
        from assessKeycloakFileRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;

    item def VerifiedNetBoxMediaRecoveryPoint {
        doc /* An accepted control-backup/restic media snapshot and selected subtree. Record the
            repository and snapshot IDs, manifest with media selected, original source marker,
            known-file SHA-256 and original numeric UID/GID. */
    }
    item def CoordinatedNetBoxRecoveryPair {
        ref item database[1] : VerifiedPostgreSqlPhysicalFileSet;
        ref item media[1] : VerifiedNetBoxMediaRecoveryPoint;
        doc /* Bind the selected database and media identities and capture times to one accepted
            plan. Require a consistent storage snapshot or hold application writes while capturing
            the pair. A read-only client mount does not stop upstream writes. Record the time gap
            and consistency basis. A database-only restore supplies no media recovery verdict. */
    }

    part <'HL-NETBOX-PAIRED-RECOVERY'> 'NetBox paired files recovery'[0..1] {
        doc /* Selected only for the fresh files-mode design with authorized media capture. The
            database uses its existing per-database scheduler and independently qualified NAS export.
            The separately authorized media reader supplies the selected subtree to control-backup
            and restic. The original product can use other accepted profiles; this context does not
            migrate it or require optional media backup for every deployment. */
        ref part <'HL-NETBOX-MEDIA-CLASS'> 'Selected qualified RWX media class' : QualifiedNetBoxRwxStorageClass {
            doc /* Fresh files mode requires its class identity to differ from the selected
                live database block class. Both site selections require qualification. */
        }
        ref part <'HL-NETBOX-DATABASE-CLASS'> 'Selected qualified database block class' : QualifiedBlockStorageClass;
        ref part <'HL-NETBOX-RECOVERY-NAS'> 'Completed NetBox NAS sets' : PostgreSqlNasBackupArea;
        ref part <'HL-NETBOX-RECOVERY-RESTIC'> 'Authorized media recovery repository' {
            item approvedMediaPoints[0..*] : VerifiedNetBoxMediaRecoveryPoint;
            doc /* Existing independently qualified control-backup/restic repository. The scoped
                media reader and transport do not grant database or NetBox writer privileges. */
        }
        item <'HL-NETBOX-RECOVERY-PAIR'> 'Paired recovery record' : CoordinatedNetBoxRecoveryPair {
            ref item :>> CoordinatedNetBoxRecoveryPair::database
                subsets 'Completed NetBox NAS sets'.completedSets;
            ref item :>> CoordinatedNetBoxRecoveryPair::media
                subsets 'Authorized media recovery repository'.approvedMediaPoints;
        }
        dependency <'HL-NETBOX-RECOVERY-DB-SET'> 'Selects a completed database set'
            from 'Paired recovery record' to 'Completed NetBox NAS sets';
        dependency <'HL-NETBOX-RECOVERY-MEDIA-SET'> 'Selects an authorized media snapshot'
            from 'Paired recovery record' to 'Authorized media recovery repository';
        part <'HL-NETBOX-RECOVERY-DB'> 'Isolated netbox-db target' {
            doc /* Recover the separately selected database entry through the CNPG files procedure.
                Use the original NetBox namespace, owner, identity and independently held TLS inputs
                on clean, qualified database block storage. Actual target and backend are site inputs. */
        }
        part <'HL-NETBOX-RECOVERY-MEDIA'> 'Replacement RWX media claim' : NetBoxSharedMediaClaim {
            doc /* Restore only the selected media subtree to the clean PVC, verify the media bytes,
                marker and filesystem identity, and retain the accepted plan/PVC UID binding on retry. */
        }
        part <'HL-NETBOX-RECOVERY-APP'> 'Isolated NetBox application' {
            doc /* Keep application workloads stopped during restore. Reuse the retained Helm/native
                inputs. Validate the paired product at the isolated endpoint before authorized cutover. */
        }
        dependency <'HL-NETBOX-MEDIA-CLASS-USE'> 'Uses the separately selected live RWX class'
            from 'Control application reference placement'::'NetBox shared RWX media'
            to 'Selected qualified RWX media class';
        dependency <'HL-NETBOX-DB-CLASS-USE'> 'Uses the separately selected live database block class'
            from 'Control application reference placement'::'netbox-db (PostgreSQL)'
            to 'Selected qualified database block class';
        dependency <'HL-NETBOX-RECOVERY-R1'> 'Uses accepted database point'
            from 'Isolated netbox-db target' to 'Paired recovery record';
        dependency <'HL-NETBOX-RECOVERY-R2'> 'Uses accepted media point'
            from 'Replacement RWX media claim' to 'Paired recovery record';
        dependency <'HL-NETBOX-RECOVERY-R3'> 'Checks recovered relational state'
            from 'Isolated NetBox application' to 'Isolated netbox-db target';
        dependency <'HL-NETBOX-RECOVERY-R4'> 'Checks recovered media'
            from 'Isolated NetBox application' to 'Replacement RWX media claim';
    }
    dependency <'HL-NETBOX-RECOVERY-DB-SOURCE'> 'Retains identified PostgreSQL recovery sets'
        from 'NetBox paired files recovery'::'Completed NetBox NAS sets'
        to 'Control application reference placement'::'netbox-db (PostgreSQL)';
    dependency <'HL-NETBOX-RECOVERY-MEDIA-SOURCE'> 'Uses authorized consistent source snapshot'
        from 'NetBox paired files recovery'::'Authorized media recovery repository'
        to 'Control application reference placement'::'NetBox shared RWX media';
    dependency <'HL-NETBOX-RECOVERY-AUTHORITY'> 'Uses scoped Tier 0 recovery authorization and custody'
        from 'NetBox paired files recovery' to RecoveryAccessArchitecture::'Authorized recovery path';

    verification def <'HL-VC-NETBOX-PAIRED-RECOVERY'> assessNetBoxPairedRecovery {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabRecoveryRequirements::tier0Recovery; }
        doc Method /* Planned controlled restore rehearsal for the paired files-mode profile. */
        doc Acceptance /* Record both selected sources, times and pairing evidence, supported read-only
            media provenance, distinct selected live classes, clean compatible block and RWX targets,
            database manifest and original identity checks,
            media marker, original ownership, known-file checksum and plan/PVC UID. Before cutover,
            verify restored database data and the authenticated known media file, correct application
            authorization, and the site's actual recovery point and elapsed recovery time. Reject an
            incomplete, unmatched or unqualified pair. No site exercise or result is implied. */
    }
    dependency <'HL-NETBOX-RECOVERY-CASE'> 'Assesses the selected paired restore'
        from assessNetBoxPairedRecovery to 'NetBox paired files recovery';
    dependency <'HL-NETBOX-RECOVERY-COMPATIBILITY'> 'Applies compatible recovery-set criteria'
        from assessNetBoxPairedRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
}
