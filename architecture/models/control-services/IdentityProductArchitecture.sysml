package IdentityProductArchitecture {
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabCapabilityArchitecture::IdentityProvider;
    private import HomelabCapabilityArchitecture::ControlRelationalService;

    item def ProtectedIdentityExchange;

    port def IdentityEndpoint {
        inout item exchange : ProtectedIdentityExchange;
    }

    part def FreeIpaMember {
        port ldaps : IdentityEndpoint;
        port replication : IdentityEndpoint;
    }

    part <'HL-IDENTITY-REFERENCE'> 'Identity deployment reference' {
        ref part <'HL-IDENTITY-REFERENCE-CLIENT'> 'Authorized sign-in clients'
            : ExternalClients = HomelabLogicalArchitecture::context.Clients {
            port https : IdentityEndpoint;
        }
        part <'HL-IDENTITY-REFERENCE-INGRESS'> 'Traefik HTTPS ingress' {
            port websecure : IdentityEndpoint;
            port backend : IdentityEndpoint;
        }
        ref part <'HL-IDENTITY-REFERENCE-IDP'> Keycloak : IdentityProvider =
            HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider' {
            port service : IdentityEndpoint;
            port directory : IdentityEndpoint;
            port databaseClient : IdentityEndpoint;
        }
        ref part <'HL-IDENTITY-REFERENCE-DB'> 'Keycloak PostgreSQL state'
            : ControlRelationalService =
                HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider'.database {
            port writer : IdentityEndpoint;
            doc /* Reference writer: keycloak-db-rw with verified TLS. */
        }
        part <'HL-IDENTITY-REFERENCE-PRIMARY'> 'idm-1 · FreeIPA primary' : FreeIpaMember {
            port ldaps : IdentityEndpoint :>> FreeIpaMember::ldaps;
            port replication : IdentityEndpoint :>> FreeIpaMember::replication;
        }
        part <'HL-IDENTITY-REFERENCE-REPLICA'> 'idm-2 · FreeIPA CA replica' : FreeIpaMember {
            port ldaps : IdentityEndpoint :>> FreeIpaMember::ldaps;
            port replication : IdentityEndpoint :>> FreeIpaMember::replication;
        }
        connection <'HL-IDENTITY-REFERENCE-SIGN-IN'> 'HTTPS sign-in'
            connect 'Authorized sign-in clients'.https to 'Traefik HTTPS ingress'.websecure;
        connection <'HL-IDENTITY-REFERENCE-BACKEND'> 'HTTPS backend'
            connect 'Traefik HTTPS ingress'.backend to Keycloak.service;
        connection <'HL-IDENTITY-REFERENCE-DATA'> 'PostgreSQL verified TLS'
            connect Keycloak.databaseClient to 'Keycloak PostgreSQL state'.writer;
        connection <'HL-IDENTITY-REFERENCE-LDAP-PRIMARY'> 'Read-only LDAPS primary'
            connect Keycloak.directory to 'idm-1 · FreeIPA primary'.ldaps;
        connection <'HL-IDENTITY-REFERENCE-LDAP-REPLICA'> 'LDAPS connection fallback'
            connect Keycloak.directory to 'idm-2 · FreeIPA CA replica'.ldaps;
        connection <'HL-IDENTITY-REFERENCE-REPLICATION'> 'Directory and CA replication'
            connect 'idm-1 · FreeIPA primary'.replication to 'idm-2 · FreeIPA CA replica'.replication;
        doc /* Stage 5 selects these repository examples. The FreeIPA VMs share the existing
            directory and identity CA authority outside Kubernetes. Keycloak runs in the
            keycloak namespace of Control KaaS. The connection policy orders the
            restricted read-only LDAPS member URLs; fallback applies on connection failure.
            HTTPS authentication remains separate from operation authorization.
            An accepted alternate directory keeps its own identity and owner.
            No site placement, complete routing, runtime availability or tested outcome is claimed.
            Sources: docs/03-deployment/stage-05-identity/README.md,
            tier-0/terraform/deployments/foundation/terraform.tfvars.example and
            tier-0/ansible/roles/control_applications/templates/{ingress,keycloak-values}.yml.j2. */
    }
    allocation <'HL-IDENTITY-REFERENCE-PRIMARY-AUTHORITY'> allocate
        'Identity deployment reference'.'idm-1 · FreeIPA primary'
        to HomelabLogicalArchitecture::context.homelab.Identity.Directory;
    allocation <'HL-IDENTITY-REFERENCE-REPLICA-AUTHORITY'> allocate
        'Identity deployment reference'.'idm-2 · FreeIPA CA replica'
        to HomelabLogicalArchitecture::context.homelab.Identity.Directory;
    dependency <'HL-IDENTITY-REFERENCE-APPLICATION-AUTHORIZATION'>
        from 'Identity deployment reference' to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-IDENTITY-REFERENCE-RECOVERY'>
        from 'Identity deployment reference' to HomelabRecoveryRequirements::controlWriteDurability;
}
