package IdentityProductArchitecture {
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabCapabilityArchitecture::IdentityProvider;
    private import HomelabCapabilityArchitecture::ControlRelationalService;

    private import HomelabCapabilityArchitecture::DirectoryAuthority;
    private import HomelabTrustAndEvidenceContracts::DedicatedAuthorityVmExecution;
    private import PlatformBootIntegrity::GuestBootBoundary;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxGuestAttachment;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def ProtectedIdentityExchange;

    port def IdentityEndpoint {
        inout item exchange : ProtectedIdentityExchange;
    }

    part def FreeIpaDirectoryRuntime {
        port ldaps : IdentityEndpoint;
        port replication : IdentityEndpoint;
        doc /* Dedicated FreeIPA directory and identity CA. The starter also configures
            integrated DNS on both members. DNS scope and CA mode retain explicit site inputs. */
    }

    part def DirectoryGuestOperatingSystem specializes ProxmoxLinuxGuestOperatingSystem {
        part freeipa : FreeIpaDirectoryRuntime;
    }

    part def FreeIpaMember specializes TemplateDerivedLinuxGuest {
        part linux : DirectoryGuestOperatingSystem :>> LinuxVirtualGuest::linux;
        port ldaps : IdentityEndpoint;
        port replication : IdentityEndpoint;
        connection connect ldaps to linux.freeipa.ldaps;
        connection connect replication to linux.freeipa.replication;
    }

    item def DirectoryGuestBootBoundary specializes GuestBootBoundary {
        ref part guest : LinuxVirtualGuest;
        ref part guestTpm[0..1] : VirtualTpm;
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
            ref item :>> sourceTemplate = 'Identity deployment reference'.'Approved Enterprise Linux clone source';
            port ldaps : IdentityEndpoint :>> FreeIpaMember::ldaps;
            port replication : IdentityEndpoint :>> FreeIpaMember::replication;
            part <'HL-IDM-1-OS'> 'EL guest OS' : DirectoryGuestOperatingSystem :>> FreeIpaMember::linux {
                part <'HL-IDM-1-FREEIPA'> FreeIPA : FreeIpaDirectoryRuntime
                    :>> DirectoryGuestOperatingSystem::freeipa;
                part <'HL-IDM-1-GUEST-AGENT'> 'QEMU guest agent'[1] : QemuGuestAgent
                    :>> ProxmoxLinuxGuestOperatingSystem::'QEMU guest agent';
            }
            part <'HL-IDM-1-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-IDM-1-DISK'> 'scsi0 · OS and directory state' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-IDM-1-VTPM'> 'Guest vTPM state' : VirtualTpm {
                ref item :>> machine = 'Identity deployment reference'::'Boot boundary for idm-1';
            }
        }
        item <'HL-IDM-1-BOOT-BOUNDARY'> 'Boot boundary for idm-1' : DirectoryGuestBootBoundary {
            ref part :>> guest = 'Identity deployment reference'::'idm-1 · FreeIPA primary';
            ref part :>> guestTpm = 'Identity deployment reference'::'idm-1 · FreeIPA primary'.'Guest vTPM state';
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            doc /* Fresh starter specializes the guest TPM only. Boot enforcement or volume
                unlock needs an independently accepted policy and site evidence. */
        }
        part <'HL-IDENTITY-REFERENCE-REPLICA'> 'idm-2 · FreeIPA CA replica' : FreeIpaMember {
            ref item :>> sourceTemplate = 'Identity deployment reference'.'Approved Enterprise Linux clone source';
            port ldaps : IdentityEndpoint :>> FreeIpaMember::ldaps;
            port replication : IdentityEndpoint :>> FreeIpaMember::replication;
            part <'HL-IDM-2-OS'> 'EL guest OS' : DirectoryGuestOperatingSystem :>> FreeIpaMember::linux {
                part <'HL-IDM-2-FREEIPA'> FreeIPA : FreeIpaDirectoryRuntime
                    :>> DirectoryGuestOperatingSystem::freeipa;
                part <'HL-IDM-2-GUEST-AGENT'> 'QEMU guest agent'[1] : QemuGuestAgent
                    :>> ProxmoxLinuxGuestOperatingSystem::'QEMU guest agent';
            }
            part <'HL-IDM-2-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-IDM-2-DISK'> 'scsi0 · OS and directory state' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-IDM-2-VTPM'> 'Guest vTPM state' : VirtualTpm {
                ref item :>> machine = 'Identity deployment reference'::'Boot boundary for idm-2';
            }
        }
        item <'HL-IDM-2-BOOT-BOUNDARY'> 'Boot boundary for idm-2' : DirectoryGuestBootBoundary {
            ref part :>> guest = 'Identity deployment reference'::'idm-2 · FreeIPA CA replica';
            ref part :>> guestTpm = 'Identity deployment reference'::'idm-2 · FreeIPA CA replica'.'Guest vTPM state';
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            doc /* Fresh starter specializes the guest TPM only. Boot enforcement or volume
                unlock needs an independently accepted policy and site evidence. */
        }
        item <'HL-IDM-EL-TEMPLATE'> 'Approved Enterprise Linux clone source' : LinuxScsiTemplate {
            doc /* The starter requires a FreeIPA-qualified, TPM-free clone source. Use the
                accepted Tier 0 catalog and image, with per-guest override if needed. */
        }
        ref part <'HL-IDM-IDENTITY-NETWORK'> 'Directory authority network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Directory authority' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-IDM-VIRTUALIZATION'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-IDM-HA-RULE'> 'Directory separation' : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 2;
            ref part :>> resources = ('idm-1 · FreeIPA primary', 'idm-2 · FreeIPA CA replica');
            doc /* The redundant directory design requires Platform to separate these guests.
                Verify enrollment, disk access and directory and CA replication independently. */
        }
        ref part <'HL-IDM-LOCAL-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-IDM-GUEST-ATTACHMENT'> 'Proxmox guest attachment' : ProxmoxGuestAttachment =
            PlatformProductArchitecture::virtualization.'Guest attachment';
        ref part <'HL-IDM-DIRECTORY-AUTHORITY'> 'Directory authority' : DirectoryAuthority =
            HomelabLogicalArchitecture::context.homelab.Identity.Directory;
        ref part <'HL-IDM-DIRECTORY-EXECUTION'> 'Dedicated directory execution' : DedicatedAuthorityVmExecution =
            HomelabLogicalArchitecture::context.homelab.Identity.Directory.execution;

        connection <'HL-IDM-1-NETWORK-ATTACHMENT'> 'idm-1 attaches to Directory authority'
            connect 'idm-1 · FreeIPA primary'.'VirtIO NIC'.attachment to 'Directory authority network'.guests;
        connection <'HL-IDM-2-NETWORK-ATTACHMENT'> 'idm-2 attaches to Directory authority'
            connect 'idm-2 · FreeIPA CA replica'.'VirtIO NIC'.attachment to 'Directory authority network'.guests;
        dependency <'HL-IDM-VNET-PROVIDER'> 'Uses Proxmox guest attachment'
            from 'Directory authority network' to 'Proxmox guest attachment';
        dependency <'HL-IDM-1-CLONE'> 'Primary uses approved EL image'
            from 'idm-1 · FreeIPA primary'::'EL guest OS' to 'Approved Enterprise Linux clone source';
        dependency <'HL-IDM-2-CLONE'> 'Replica uses approved EL image'
            from 'idm-2 · FreeIPA CA replica'::'EL guest OS' to 'Approved Enterprise Linux clone source';
        dependency <'HL-IDM-1-VIRTUAL-EXECUTION'> 'Primary uses Proxmox'
            from 'idm-1 · FreeIPA primary' to 'Proxmox virtual execution';
        dependency <'HL-IDM-2-VIRTUAL-EXECUTION'> 'Replica uses Proxmox'
            from 'idm-2 · FreeIPA CA replica' to 'Proxmox virtual execution';
        dependency <'HL-IDM-1-DISK-BACKING'> 'Primary uses local disk'
            from 'idm-1 · FreeIPA primary'::'scsi0 · OS and directory state' to 'Proxmox local guest disks';
        dependency <'HL-IDM-2-DISK-BACKING'> 'Replica uses local disk'
            from 'idm-2 · FreeIPA CA replica'::'scsi0 · OS and directory state' to 'Proxmox local guest disks';
        dependency <'HL-IDM-1-ORIGINAL-STATE'> 'Stores primary state'
            from 'idm-1 · FreeIPA primary'::'EL guest OS'::FreeIPA to 'idm-1 · FreeIPA primary'::'scsi0 · OS and directory state';
        dependency <'HL-IDM-2-ORIGINAL-STATE'> 'Stores replica state'
            from 'idm-2 · FreeIPA CA replica'::'EL guest OS'::FreeIPA to 'idm-2 · FreeIPA CA replica'::'scsi0 · OS and directory state';
        allocation <'HL-IDM-1-EXECUTION-ALLOCATION'> allocate 'Dedicated directory execution' to 'idm-1 · FreeIPA primary';
        allocation <'HL-IDM-2-EXECUTION-ALLOCATION'> allocate 'Dedicated directory execution' to 'idm-2 · FreeIPA CA replica';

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
            Sources: docs/deployment/stage-05-identity/README.md,
            tier-0/terraform/deployments/foundation/terraform.tfvars.example and
            tier-0/ansible/roles/control_applications/templates/{ingress,keycloak-values}.yml.j2. */
    }
    part <'HL-IDENTITY-CONTROL-HUMAN-ACCESS'> controlHumanAccess : IdentityLogicalArchitecture::FederatedAccess {
        ref part :>> directoryAuthority = 'Identity deployment reference'.'Directory authority';
        ref part :>> federation = 'Identity deployment reference'.Keycloak;
        ref part :>> clients = 'Identity deployment reference'.'Authorized sign-in clients';
        ref part :>> operator = HomelabLogicalArchitecture::context.Administrators;
        ref part apiScope : KubernetesWorkloadArchitecture::KubernetesClusterScope =
            ControlWorkloadArchitecture::'Control Kubernetes cluster';
        ref part approvedNamespaces[1..*] : KubernetesWorkloadArchitecture::KubernetesNamespaceScope {
            part <'HL-IDENTITY-CLI-VIEW'> 'oidc-cli-viewers RoleBinding' {
                doc /* Bind the selected group to the view ClusterRole within this
                    namespace. Review other grants and retired bindings independently. */
            }
        }
        dependency <'HL-IDENTITY-API-FEDERATION'> from apiScope to federation;
        dependency <'HL-IDENTITY-API-SCOPE'> from approvedNamespaces to apiScope;
        doc /* Scoped Stage 5 CLI selection under Control. Resolve each existing namespace
            against this cluster and its owning API inventory. No namespace is provisioned
            by this path. The API validates the issuer and claims and applies local RBAC.
            Retain independent X509 access. Removing a namespace from the desired list does
            not prune its existing binding. Sources at 0d56d44 under tier-0/ansible/roles/
            control_applications include tasks/keycloak.yml, tasks/sso-human-apply.yml and
            templates/sso-human-rbac.yml.j2. The effective site selection remains open. */
    }
    dependency <'HL-IDENTITY-API-NORMAL'> from controlHumanAccess
        to HomelabPrivateApiEndpoint::'Private Control API reference';
    dependency <'HL-IDENTITY-API-ASSESS'> from controlHumanAccess to IdentityFunctionalArchitecture::checkIdentityAccess;
    dependency <'HL-IDENTITY-API-RECOVER'> from controlHumanAccess to IdentityFunctionalArchitecture::checkIdentityRecovery;

    allocation <'HL-IDENTITY-REFERENCE-PRIMARY-AUTHORITY'> 'Primary authority role' allocate
        'Identity deployment reference'.'idm-1 · FreeIPA primary'
        to 'Identity deployment reference'.'Directory authority';
    allocation <'HL-IDENTITY-REFERENCE-REPLICA-AUTHORITY'> 'Replica authority role' allocate
        'Identity deployment reference'.'idm-2 · FreeIPA CA replica'
        to 'Identity deployment reference'.'Directory authority';
    dependency <'HL-IDENTITY-REFERENCE-APPLICATION-AUTHORIZATION'>
        from 'Identity deployment reference' to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-IDENTITY-REFERENCE-RECOVERY'>
        from 'Identity deployment reference' to HomelabRecoveryRequirements::controlWriteDurability;
    dependency <'HL-IDM-SIGN-IN-SCENARIO'> 'Directory supports federated service access'
        from 'Identity deployment reference' to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-IDM-SIGN-IN-ASSESSMENT'> 'Service access assessment'
        from 'Identity deployment reference' to HomelabServiceAccess::assessPublishedServiceAccess;
    dependency <'HL-IDM-STARTUP-ASSESSMENT'> 'Independent startup assessment'
        from 'Identity deployment reference' to HomelabTrustAndEvidenceVerification::assessAuthorityRuntimeSeparation;
    dependency <'HL-IDM-FOUNDATION-PROVISIONING'> 'Retains the Tier 0 provisioning authority'
        from 'Identity deployment reference' to HomelabFoundationReference::'Foundation bootstrap reference';
    dependency <'HL-IDM-EXTERNAL-CA-PATH'> 'Only for the externally rooted identity branch'
        from 'Identity deployment reference' to HomelabOfflineCertificateAuthority::ceremony::'FreeIPA directory authority';
    doc DirectoryRealization /* Stage 5 selects guest placement independently of the approved EL image
        and local datastore provider. The reference uses 40 GB per guest without a second data disk.
        No site node/datastore, effective enforcement or successful guest-agent operation is
        established. Preserve the existing Tier 0 foundation state and ca-1. Commission the primary
        before the replica, and for external mode finish the offline public-chain return first.
        Internal CA mode and an accepted existing authority are separate supported deployment choices.
        A running member or passing daemon check does not establish directory/DNS/CA replication,
        tolerated member loss, backup restore, or rejoin to the same authority.
        Source: tier-0/terraform/deployments/foundation/terraform.tfvars.example,
        tier-0/terraform/modules/vm/main.tf, tier-0/ansible/playbooks/deployment/identity-freeipa.yml
        and docs/deployment/stage-05-identity/README.md. */
}
