package ControlApplicationsReference {
    doc /* Repository reference profile for named Control applications and their product
        dependencies. ControlServicesProductArchitecture owns the proposed stronger persistence and
        failure constraints. No role, count or placement in this reference is a site commissioning
        statement. */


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
            doc /* Inventory application. Shared RWX media is separately backed up. */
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
        dependency <'HL-CTRL-APPS-R8'> 'Raft data and audit PVCs'
            from 'Vault' to 'Vault Raft and audit storage';
        dependency <'HL-CTRL-APPS-R9'> 'Via cluster-security logging'
            from 'Vault' to 'log-1 (syslog-ng)';
    }
}
