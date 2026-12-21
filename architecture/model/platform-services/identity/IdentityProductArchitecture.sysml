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

    part def OwnerTerminalJournal {
        ref item retained[0..*] : HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
        doc /* One original per committed owner effect. Keep its immutable content,
            scope and operation identity through later operations and recovery. */
    }
    part def <'HL-WD-JOURNAL'> WithdrawalJournal specializes OwnerTerminalJournal;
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
            part <'HL-WD-REALM-OUTBOX'> 'Withdrawal outbox' : WithdrawalJournal {
                doc /* Selected PostgreSQL triggers couple the approved mutation and
                    outbox row. A separate owner controls schema and privileges.
                    Persistent online sessions and attributable logout are required. */
            }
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

    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabFoundationReference::SshClient;
    private import HomelabFoundationReference::SshEndpoint;
    private import ProtectedLoggingRequirements::ProtectedEventScope;
    private import ProtectedLogProducerRealization::JournalCapture;
    private import ProtectedLogProducerRealization::JournalStream;
    private import ProtectedLogProducerRealization::ControlTalosLogCollection;
    private import ProtectedLogProducerRealization::NodeFluentBitCollector;
    private import ProtectedLogProducerRealization::'Control protected node collection reference';
    private import ProtectedLoggingProductArchitecture::'Protected logging solution';
    private import ProtectedLoggingProductArchitecture::'Independent receipt authority';
    private import HomelabTrustAndEvidenceContracts::EvidenceProducerContract;
    private import IndependentOperationsProductArchitecture::SyslogNgReceiver;
    private import IndependentOperationsProductArchitecture::ProtectedLogDataDisk;

    part def FidoCredential {
        doc /* One device-bound registration for one relying party and one account.
            Enroll each spare separately. Credential identifiers are public references.
            No PIN, private key or site account value belongs in the model. */
    }
    part def YubiKey {
        part 'Linux sign-in' : FidoCredential;
        part 'Ordinary WebAuthn' : FidoCredential;
        part 'Admin WebAuthn'[0..1] : FidoCredential;
        doc /* Selected PIN-capable FIDO2 profile with user presence. The credentials
            share a device and its activation PIN. Remove all at loss of that device. */
    }
    part def SignInRegistrations {
        ref part personal : FidoCredential;
        ref part backup : FidoCredential;
        doc /* One named person at one verifier. Only public registration data is
            retained. Verify each physical key independently during supervised binding. */
    }
    part def WorkstationTpm specializes PlatformBootIntegrity::MachineTpm {
        doc /* Physical client boundary. Verify the selected workstation's hardware
            identity independently. Never infer it from a guest's virtual TPM. */
    }
    part def WorkstationKey {
        ref part hardware : WorkstationTpm;
        doc /* One non-exportable ECDSA P-256 key for a named user on this workstation.
            Enroll the public reference and provenance under independent review. */
    }
    part def SshSigningAgent {
        doc /* Local signing interface. Client, issuer and decision authority have independent
            agents, key custody and operating identities. No socket crosses a jump. */
    }
    part def HostCertificateClient {
        ref part agent : SshSigningAgent;
        doc /* Validate the request context, prove possession and check the returned
            user certificates for the selected listeners before installing the set.
            Owner: shared/ansible/roles/workstation_ssh. */
    }
    part def HostCredentialRegistry {
        item bindings[0..*] : IdentityFunctionalArchitecture::WorkstationBinding;
        doc /* Retain independent device approvals, grant references, consumed challenge
            state and issuance history. Never restore an earlier authorization by
            rolling back this state. Keep the signing private key elsewhere. */
    }
    part def HostCredentialPolicy {
        attribute challengeLimitSeconds : ScalarValues::Integer;
        attribute certificateLimitSeconds : ScalarValues::Integer;
        doc /* Maximum windows. A site may shorten either window. Reject stale proof
            at the challenge boundary and limit each credential by all active leases. */
    }
    part def SshUserAuthority {
        doc /* OpenSSH user certificates only. Keep the signer separate from X.509
            and host keys. Each listener requires the approved trust anchor and
            current revocation state for its audience. */
    }
    part def SshRelay {
        attribute tier : TierKind;
        port listener : SshEndpoint;
        port onward : SshClient;
        part linux {
            part 'OpenSSH jump service' {
                port incoming : SshEndpoint;
                port destination : SshClient;
            }
        }
        connection connect listener to linux.'OpenSSH jump service'.incoming;
        connection connect onward to linux.'OpenSSH jump service'.destination;
        doc /* ProxyJump only. No shell, agent, privileged identity or general forwarding.
            The destination independently authenticates the original workstation. */
    }
    part def AdministratorVerifier {
        part 'Decision signing agent' : SshSigningAgent;
        doc /* The Tier 0 broker verifies an assertion from the distinct administrator
            registration. Bind the challenge to one authenticated target request.
            Require the exact relying party and HTTPS origin, user verification and
            presence. Confirm PIN and hardware policy at supervised enrollment.
            The workstation retains custody of the authenticator. Use a dedicated
            decision signing key and agent separate from the SSH user CA.
            Owner: tier-0/ansible/roles/admin_approval/files/admin_approval.py and admin_webauthn.py. */
    }
    part def ProtectedSessionState {
        part 'Target outbox' : OwnerTerminalJournal {
            doc /* Commit the one-use decision or the first verified closure with
                its terminal in elevation.db. Reserve and freeze before logind.
                Never treat a reservation as a completed external action. */
        }
        doc /* Protected local state identifies the admitted ordinary session, device,
            destination, current paired identity and consumed approvals. Never infer
            a switched session from a UID suffix or caller-supplied environment.
            Owner: shared/ansible/roles/host_elevation/files/elevation_state.py. */
    }
    part def DestinationAuthorization {
        ref part admitted : ProtectedSessionState;
        doc /* Check the owner's effective policy and session before each transition.
            Match an approved diagnostic ID to one complete executable and argument
            vector. Verify one decision against the dedicated public pin and consume
            the grant once. This profile assesses a separate unrestricted request
            without enabling a root shell. Live PAM, sudo and transport integration
            require independent qualification.
            Owner: shared/ansible/roles/host_elevation/files/linux_elevation.py and elevation_commands.py. */
    }
    part def TargetLinux {
        part 'Host capture' : JournalCapture;
        dependency from 'Target authorization' to 'Host capture';
        dependency from 'systemd-logind' to 'Host capture';
        dependency from 'sshd · uid only' to 'Host capture';
        part 'sshd · uid only' { port incoming : SshEndpoint; }
        part 'systemd-logind' {
            doc /* Terminate the identified login session. Verify process and tunnel
                closure separately from elevation state retirement.
                Owner: shared/ansible/roles/host_elevation/files/terminate_session.py. */
        }
        part 'PAM · paired su' { port challenge : IdentityEndpoint; }
        part 'sudo · exact command';
        part 'Separate shell grant'[0..1];
        part 'Protected session state' : ProtectedSessionState;
        part 'Target receipt client' : EvidenceProducerContract {
            doc /* One client per audited target. Send only the original terminal.
                Keep witness lookup outside the owner transaction. Owner:
                shared/ansible/roles/host_elevation/files/target_receipt.py. */
        }
        bind 'Target receipt client'.pending = 'Protected session state'.'Target outbox'.retained;
        part 'Session closure verifier' {
            doc /* Freeze first. Verify the approved boot and login, scope, process
                inventory and absence after logind. Check again on recovery without
                repeating termination. Keep the original deadline and observation. */
        }
        dependency from 'Session closure verifier' to 'systemd-logind';
        dependency from 'Session closure verifier' to 'Protected session state';
        dependency from 'Session closure verifier' to 'Target receipt client';
        dependency from 'Target authorization' to 'Target receipt client';
        part 'Target authorization' : DestinationAuthorization {
            ref part :>> admitted = 'Protected session state';
        }
        dependency from 'Target authorization' to ProtectedLoggingLogicalArchitecture::archive;
        dependency from 'sudo · exact command' to 'PAM · paired su';
        dependency 'Unrestricted requests only' from 'sudo · exact command' to 'Separate shell grant';
        dependency 'Fresh shell approval' from 'Separate shell grant' to 'PAM · paired su';
        doc /* Lock root login. Mediate all account-switch paths. Require fresh approval
            for the privileged account and a distinct audited decision for sudo -i.
            Shell-equivalent operations require the same unrestricted grant. */
    }
    part def ManagedTarget {
        attribute tier : TierKind;
        port listener : SshEndpoint;
        port approval : IdentityEndpoint;
        part 'Target Linux OS' : TargetLinux;
        connection connect listener to 'Target Linux OS'.'sshd · uid only'.incoming;
        connection connect approval to 'Target Linux OS'.'PAM · paired su'.challenge;
    }
    part def WithdrawalCoordinator {
        part 'Approved scope and SLA' {
            item windows[1..*] : IdentityFunctionalArchitecture::WithdrawalWindow;
            ref item plans[0..*] : HomelabRecoveryRequirements::FailureRestorationPlan;
        }
        part 'Path evidence'[1..*] {
            item finding : IdentityFunctionalArchitecture::WithdrawalFinding;
        }
        doc /* Tier 0 coordinates owner actions and reviews evidence locally. Each
            owner supplies an independent scope and window. Every affected service
            in a loss scenario needs its own approved restoration plan. Retain the
            original decision and observations across retries. Live inventory coverage,
            consumer integration and service restoration remain unqualified.
            Owners: tier-0/ansible/roles/identity_withdrawal/files,
            shared/scripts/check_identity_withdrawal.py and docs/operations/identity-withdrawal.md. */
    }
    part <'HL-PW-ACCESS'> 'Passwordless host access' {
        part <'HL-PW-WITHDRAW'> 'Withdrawal coordinator' : WithdrawalCoordinator {
            ref part <'HL-PW-REVIEW-CAPTURE'> 'Controller journal' : JournalCapture;
            part <'HL-PW-REALM-CHECK'> 'Keycloak withdrawal check';
            part <'HL-PW-REALM-CLIENT'> 'Realm receipt client' : EvidenceProducerContract;
            dependency <'HL-WD-RESULT'> 'Require proof' from 'Keycloak withdrawal check' to 'Realm receipt client';
            dependency <'HL-PW-REVIEW-EVENT'> 'Verification result' from 'Keycloak withdrawal check' to 'Controller journal';
            part <'HL-PW-PLAN'> 'Approved scope and SLA' :>> WithdrawalCoordinator::'Approved scope and SLA';
            part <'HL-PW-EVIDENCE'> 'Path evidence'[1..*] :>> WithdrawalCoordinator::'Path evidence';
            dependency <'HL-PW-CLOSE-PLAN'> 'Owner window' from 'Path evidence' to 'Approved scope and SLA';
        }
        part <'HL-PW-KEY'> 'Personal YubiKey' : YubiKey {
            part <'HL-PW-LOCAL'> 'Linux sign-in' : FidoCredential :>> YubiKey::'Linux sign-in';
            part <'HL-PW-USER'> 'Ordinary WebAuthn' : FidoCredential :>> YubiKey::'Ordinary WebAuthn';
            part <'HL-PW-ADMIN'> 'Admin WebAuthn'[0..1] : FidoCredential :>> YubiKey::'Admin WebAuthn';
        }
        part <'HL-PW-SPARE'> 'Independent spare' : YubiKey {
            part <'HL-PW-SPARE-LOCAL'> 'Linux sign-in' : FidoCredential :>> YubiKey::'Linux sign-in';
            part <'HL-PW-SPARE-USER'> 'Ordinary WebAuthn' : FidoCredential :>> YubiKey::'Ordinary WebAuthn';
        }
        part <'HL-PW-CLIENT'> 'Enrolled Tier 2 client' {
            part <'HL-PW-TPM'> 'Workstation TPM' : WorkstationTpm;
            part <'HL-PW-DEVICE'> 'TPM SSH key' : WorkstationKey {
                ref part :>> hardware = 'Workstation TPM';
            }
            dependency <'HL-PW-KEY-CUSTODY'> 'Bound key' from 'TPM SSH key' to 'Workstation TPM';
            part <'HL-PW-DESKTOP'> 'Linux workstation OS' {
                part <'HL-PW-MAP-CLIENT'> 'Workstation receipt client' : EvidenceProducerContract;
                part <'HL-PW-LOCAL-CAPTURE'> 'Workstation journal' : JournalCapture;
                dependency <'HL-PW-LOCAL-EVENT'> 'Mapping and sign-in' from 'Local PAM · pam_u2f' to 'Workstation journal';
                part <'HL-PW-PAM'> 'Local PAM · pam_u2f' {
                    part <'HL-PW-MAP'> 'Protected UID mapping' : SignInRegistrations {
                        part <'HL-PW-MAP-STATE'> 'Selected generation' : WithdrawalJournal {
                            doc /* One atomic selection exposes the reduced mapping and
                                its original together. Keep prior generations for recovery.
                                Both PAM services read through the same selection. */
                        }
                        ref part :>> personal = 'Passwordless host access'.'Personal YubiKey'.'Linux sign-in';
                        ref part :>> backup = 'Passwordless host access'.'Independent spare'.'Linux sign-in';
                    }
                    part <'HL-PW-AUTH'> 'PIN and presence policy';
                    part <'HL-PW-LOGIN-STACK'> 'Console login';
                    part <'HL-PW-UNLOCK-STACK'> 'GDM login and unlock';
                    dependency <'HL-PW-PAM-READ'> 'Reads' from 'PIN and presence policy' to 'Protected UID mapping';
                    dependency <'HL-PW-PAM-LOGIN'> 'Console check' from 'Console login' to 'PIN and presence policy';
                    dependency <'HL-PW-PAM-UNLOCK'> 'GDM check' from 'GDM login and unlock' to 'PIN and presence policy';
                    doc /* The selected EL workstation uses one protected mapping and
                        host-bound origin. Stage both keys and exercise an isolated PAM
                        service before changing login and gdm-password. Check alternate
                        local entry paths separately. No remote authentication changes.
                        Owner: shared/ansible/roles/workstation_fido2. */
                }
                part <'HL-PW-BROWSER'> 'WebAuthn client';
                part <'HL-PW-AGENT'> 'Local SSH agent' : SshSigningAgent;
                part <'HL-PW-REQUESTER'> 'Certificate client' : HostCertificateClient {
                    ref part :>> agent = 'Local SSH agent';
                }
                part <'HL-PW-SSH'> 'OpenSSH client' {
                    port initiate : SshClient;
                }
                dependency from 'OpenSSH client' to 'TPM SSH key';
                dependency <'HL-PW-USE-DEVICE'> 'Local signing' from 'Local SSH agent' to 'TPM SSH key';
                dependency <'HL-PW-PROOF'> 'Possession proof' from 'Certificate client' to 'Local SSH agent';
                dependency <'HL-PW-LOAD'> 'User certificate' from 'OpenSSH client' to 'Certificate client';
                dependency from 'OpenSSH client' to 'Local SSH agent';
            }
            port ordinary : SshClient;
            port approval : IdentityEndpoint;
            connection connect ordinary to 'Linux workstation OS'.'OpenSSH client'.initiate;
        }
        ref part <'HL-PW-DIRECTORY'> 'FreeIPA directory' : DirectoryAuthority =
            'Identity deployment reference'.'Directory authority' {
            part <'HL-PW-ACCOUNTS'> 'Personal accounts' {
                part <'HL-PW-UID'> 'uid';
                part <'HL-PW-ADM'> 'uid_adm'[0..1];
                doc /* Directory entries of one person. Reserve the administrator suffix.
                    Bind by immutable account IDs. Only the ordinary entry is SSH eligible. */
            }
        }
        ref part <'HL-PW-IDP'> 'Keycloak · user MFA' : IdentityProvider =
            'Identity deployment reference'.Keycloak {
            part <'HL-PW-REALM-EVENTS'> 'Realm event listener' {
                doc /* Keycloak realm user and admin events use jboss-logging. Check the
                    effective event filters, log levels and pod output for each outcome.
                    Exclude admin representations. Confirm the node at the time of emission. */
            }
            dependency <'HL-PW-IDP-WITHDRAW-EVENT'> 'Changes and logout' from 'Credential and session withdrawal' to 'Realm event listener';
            dependency <'HL-PW-IDP-LOGIN-EVENT'> 'Authentication' from 'Required passwordless flow' to 'Realm event listener';
            part <'HL-PW-WEB-REG'> 'Ordinary registrations' : SignInRegistrations {
                ref part :>> personal = 'Passwordless host access'.'Personal YubiKey'.'Ordinary WebAuthn';
                ref part :>> backup = 'Passwordless host access'.'Independent spare'.'Ordinary WebAuthn';
            }
            part <'HL-PW-WEB-POLICY'> 'Realm WebAuthn policy';
            part <'HL-PW-WEB-FLOW'> 'Required passwordless flow';
            part <'HL-PW-WEB-CLIENT'> 'Selected OIDC client';
            part <'HL-PW-IDP-CLOSE'> 'Credential and session withdrawal';
            dependency from 'Credential and session withdrawal' to 'Ordinary registrations';
            dependency <'HL-PW-WEB-LOOKUP'> 'Verifies' from 'Required passwordless flow' to 'Ordinary registrations';
            dependency <'HL-PW-WEB-USES'> 'Requires' from 'Required passwordless flow' to 'Realm WebAuthn policy';
            dependency <'HL-PW-WEB-BIND'> 'Browser override' from 'Selected OIDC client' to 'Required passwordless flow';
            doc /* Check the realm relying party, approved origin, user verification,
                discoverable hardware credentials and ordinary audience first. Activate
                only the scoped client override. Check the effective flow and consumer
                authorization separately. Owner: tier-0/ansible/roles/keycloak_passwordless. */
        }
        part <'HL-PW-BROKER'> 'Host access broker' {
            ref part <'HL-PW-ISSUE-CAPTURE'> 'Issuer host journal' : JournalCapture;
            ref part <'HL-PW-ADMIN-CAPTURE'> 'Verifier host journal' : JournalCapture;
            dependency <'HL-PW-ISSUE-EVENT'> 'Device and SSH' from 'Issuance decision' to 'Issuer host journal';
            dependency <'HL-PW-ADMIN-EVENT'> 'Approval' from 'Admin WebAuthn RP' to 'Verifier host journal';
            port client : IdentityEndpoint;
            port verifier : IdentityEndpoint;
            part <'HL-PW-ISSUE'> 'Issuance decision' : HostCredentialPolicy {
                part <'HL-OP-SSH-CLIENT'> 'SSH receipt client'[0..1] : EvidenceProducerContract {
                    doc /* One client serves enrollment, issuance and withdrawal.
                        Retain the event with the registry mutation and release
                        neither certificates nor new privileges on reconciliation. */
                }
                attribute :>> challengeLimitSeconds = 120;
                attribute :>> certificateLimitSeconds = 300;
                doc /* Selected ceilings in seconds. Check a current Keycloak MFA
                    session for the approved client and audience, device enrollment
                    and owner grant against a fresh challenge. Consume it once.
                    Owner: tier-0/ansible/roles/ssh_issuer. */
            }
            part <'HL-PW-CERT'> 'SSH user CA' : SshUserAuthority {
                part <'HL-PW-SIGN'> 'CA signing agent' : SshSigningAgent;
            }
            part <'HL-PW-APPROVAL'> 'Admin WebAuthn RP' : AdministratorVerifier {
                part <'HL-RC-RETIRE'> 'Audited retirement'[0..1] {
                    part <'HL-RC-REGISTRY'> 'Broker registry' {
                        part <'HL-RC-STATE'> 'Retired credential';
                        part <'HL-RC-OUTBOX'> 'Terminal outbox' {
                            ref item retained[0..*] : HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
                        }
                        doc /* The protected v2 registry pins the audit profile. The reviewed
                            case, request binding, original result, terminal bytes and retirement
                            commit together. Retry that case without repeating the mutation. */
                    }
                    part <'HL-RC-CLIENT'> 'Receipt client' : EvidenceProducerContract {
                        part <'HL-RC-TRUST'> 'Pinned intake CA and scope';
                    }
                    ref item <'HL-RC-WITNESS'> 'Independent state evidence' {
                        doc /* A separate custodian signs a current qualification over the
                            exact operation, event, content, policy, authority and store.
                            Confirm host-loss survival, degraded writes, exclusive authority,
                            coverage of direct paths and effective protected storage.
                            A local database transaction supplies none of those guarantees. */
                    }
                    part <'HL-RC-RESULT'> 'Success decision';
                    bind 'Receipt client'.pending = 'Broker registry'.'Terminal outbox'.retained;
                    dependency <'HL-RC-RETRY'> 'Same event' from 'Receipt client' to 'Broker registry'::'Terminal outbox';
                    dependency <'HL-RC-VERIFY'> 'Current proof' from 'Receipt client' to 'Independent state evidence';
                    dependency <'HL-RC-OUTCOME'> 'Durable change' from 'Success decision' to 'Broker registry'::'Retired credential';
                    dependency <'HL-RC-REPLY'> 'Verified reply' from 'Success decision' to 'Receipt client';
                    dependency <'HL-RC-INTAKE'> 'Live mTLS' from 'Receipt client' to 'Independent receipt authority';
                    dependency from 'Success decision' to HomelabRecoveryRequirements::AuditRequiredControlSuccess;
                    doc /* Selected by the original admin_approval.py policy at initialization.
                        Keep removal in effect during a missing or uncertain acknowledgment.
                        Continue denial and independent withdrawal actions. Resolve from the
                        original registry, never by starting a replacement operation.
                        This is distinct from the ordinary best-effort journal marker. */
                }
            }
            part <'HL-PW-GRANT'> 'Device and grant registry' : HostCredentialRegistry {
                part <'HL-PW-STATE'> 'SQLite records';
            }
            dependency <'HL-PW-RECORD'> 'Grant and nonce' from 'Issuance decision' to 'Device and grant registry';
            dependency <'HL-PW-APPROVED'> 'Approved scope' from 'Issuance decision' to 'SSH user CA';
            dependency from 'SSH user CA' to 'Device and grant registry';
            dependency <'HL-PW-ADMIN-SCOPE'> 'Current grant' from 'Admin WebAuthn RP' to 'Device and grant registry';
            doc /* Proposed Tier 0 service. Authenticate both endpoints. Bind each ordinary
                certificate to one admitted device key, account, audience, destination and
                expiry. Authorize the paired switch with a distinct fresh admin challenge
                bound to the exact host, tier, session, identities, action and one-use nonce.
                Only the workstation talks to the physical key. */
        }
        part <'HL-PW-T2'> 'Lab target' : ManagedTarget { attribute :>> tier = TierKind::tier2; }
        part <'HL-PW-J1'> 'Services jump' : SshRelay { attribute :>> tier = TierKind::tier1; }
        part <'HL-PW-T1'> 'Services target' : ManagedTarget { attribute :>> tier = TierKind::tier1; }
        part <'HL-PW-J0'> 'Control jump' : SshRelay { attribute :>> tier = TierKind::tier0; }
        part <'HL-PW-T0'> 'Control target' : ManagedTarget {
            attribute :>> tier = TierKind::tier0;
            part <'HL-PW-OS'> 'Target Linux OS' : TargetLinux :>> ManagedTarget::'Target Linux OS' {
                part <'HL-PW-TARGET-CAPTURE'> 'Host capture' : JournalCapture :>> TargetLinux::'Host capture';
                dependency <'HL-PW-GATE-EVENT'> 'Switch and sudo' from 'Target authorization' to 'Host capture';
                dependency <'HL-PW-CLOSE-EVENT'> 'Closure check' from 'systemd-logind' to 'Host capture';
                part <'HL-PW-SSHD'> 'sshd · uid only' :>> TargetLinux::'sshd · uid only';
                part <'HL-PW-LOGIND'> 'systemd-logind' :>> TargetLinux::'systemd-logind';
                part <'HL-PW-SU'> 'PAM · paired su' :>> TargetLinux::'PAM · paired su';
                part <'HL-PW-SUDO'> 'sudo · exact command' :>> TargetLinux::'sudo · exact command';
                part <'HL-PW-SHELL'> 'Separate shell grant'[0..1] :>> TargetLinux::'Separate shell grant';
                part <'HL-PW-SESSION'> 'Protected session state' : ProtectedSessionState
                    :>> TargetLinux::'Protected session state' {
                    part <'HL-PW-TARGET-OUTBOX'> 'Target outbox' : OwnerTerminalJournal
                        :>> ProtectedSessionState::'Target outbox';
                }
                part <'HL-PW-TARGET-CLIENT'> 'Target receipt client' : EvidenceProducerContract
                    :>> TargetLinux::'Target receipt client';
                part <'HL-PW-CLOSURE'> 'Session closure verifier' :>> TargetLinux::'Session closure verifier';
                dependency <'HL-PW-TARGET-READ'> 'Original event' from 'Target receipt client'
                    to 'Protected session state'::'Target outbox';
                dependency <'HL-PW-TARGET-ALLOW'> 'Before release' from 'Target authorization' to 'Target receipt client';
                dependency <'HL-PW-TARGET-CONFIRM'> 'Before confirmation' from 'Session closure verifier' to 'Target receipt client';
                dependency <'HL-PW-TARGET-CLOSED'> 'Freeze and record' from 'Session closure verifier' to 'Protected session state';
                dependency <'HL-PW-TARGET-OBSERVE'> 'Verify absence' from 'Session closure verifier' to 'systemd-logind';
                part <'HL-PW-GATE'> 'Target authorization' : DestinationAuthorization
                    :>> TargetLinux::'Target authorization';
                dependency <'HL-PW-SESSION-ENTRY'> 'Ordinary admission'
                    from 'Protected session state' to 'sshd · uid only';
                dependency <'HL-PW-SESSION-CHECK'> 'Current session'
                    from 'Target authorization' to 'Protected session state';
                dependency <'HL-PW-SWITCH-GATE'> 'Paired switch' from 'PAM · paired su' to 'Target authorization';
                dependency <'HL-PW-COMMAND-GATE'> 'Exact arguments' from 'sudo · exact command' to 'Target authorization';
                dependency <'HL-PW-ROOT-GATE'> 'Separate approval'
                    from 'Separate shell grant' to 'Target authorization';
            }
        }
        dependency <'HL-PW-CLOSE-LOCAL'> 'Mapping' from 'Withdrawal coordinator'
            to 'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping';
        dependency <'HL-PW-CLOSE-SSH'> 'Device and serials' from 'Withdrawal coordinator'
            to 'Host access broker'::'Issuance decision';
        dependency <'HL-PW-CLOSE-ADMIN'> 'Approvals' from 'Withdrawal coordinator'
            to 'Host access broker'::'Admin WebAuthn RP';
        dependency <'HL-PW-CLOSE-IDP'> 'Federation' from 'Withdrawal coordinator'
            to 'Keycloak · user MFA'::'Credential and session withdrawal';
        dependency <'HL-PW-CLOSE-STATE'> 'Permits' from 'Withdrawal coordinator'
            to 'Control target'::'Target Linux OS'::'Protected session state';
        dependency <'HL-PW-CLOSE-LIVE'> 'Active sessions' from 'Withdrawal coordinator'
            to 'Control target'::'Target Linux OS'::'systemd-logind';
        dependency from 'Withdrawal coordinator' to 'FreeIPA directory';
        dependency from 'Withdrawal coordinator' to HomelabServiceAccess::serviceAccessBoundary;
        dependency from 'Withdrawal coordinator' to ProtectedLoggingLogicalArchitecture::archive;
        dependency from 'Withdrawal coordinator' to RecoveryAccessArchitecture::'Authorized recovery path';
        dependency <'HL-PW-PRESENT'> 'PIN and touch' from 'Enrolled Tier 2 client' to 'Personal YubiKey';
        dependency <'HL-PW-LOGIN'> 'User sign-in' from 'Enrolled Tier 2 client' to 'Keycloak · user MFA';
        dependency <'HL-PW-LOOKUP'> 'Account status' from 'Keycloak · user MFA' to 'FreeIPA directory';
        dependency <'HL-PW-ISSUER'> 'User session' from 'Host access broker' to 'Keycloak · user MFA';
        dependency <'HL-PW-PAIR'> 'Pairing and scope' from 'Host access broker' to 'FreeIPA directory';
        dependency <'HL-PW-LOCAL-REGISTRATION'> from 'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'
            to 'Personal YubiKey'::'Linux sign-in';
        dependency <'HL-PW-USER-REGISTRATION'> from 'Keycloak · user MFA'
            to 'Personal YubiKey'::'Ordinary WebAuthn';
        dependency <'HL-PW-ADMIN-REGISTRATION'> 'Admin registration' from 'Host access broker'::'Admin WebAuthn RP'
            to 'Personal YubiKey'::'Admin WebAuthn';
        dependency <'HL-PW-STEP-UP'> 'Bound challenge'
            from 'Control target'::'Target Linux OS'::'Target authorization' to 'Host access broker'::'Admin WebAuthn RP';
        dependency <'HL-PW-MAP-PRIMARY'> 'Local registration' from 'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping'
            to 'Personal YubiKey'::'Linux sign-in';
        dependency <'HL-PW-MAP-SPARE'> 'Local spare' from 'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping'
            to 'Independent spare'::'Linux sign-in';
        dependency <'HL-PW-WEB-PRIMARY'> 'Web registration' from 'Keycloak · user MFA'::'Ordinary registrations'
            to 'Personal YubiKey'::'Ordinary WebAuthn';
        dependency <'HL-PW-WEB-SPARE'> 'Web spare' from 'Keycloak · user MFA'::'Ordinary registrations'
            to 'Independent spare'::'Ordinary WebAuthn';
        dependency from 'Keycloak · user MFA'::'Ordinary registrations' to 'FreeIPA directory'::'Personal accounts'::'uid';
        dependency from 'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping'
            to 'FreeIPA directory'::'Personal accounts'::'uid';
        dependency <'HL-PW-ORDINARY-ACCOUNT'> from 'Personal YubiKey'::'Ordinary WebAuthn'
            to 'FreeIPA directory'::'Personal accounts'::'uid';
        dependency <'HL-PW-ADMIN-ACCOUNT'> from 'Personal YubiKey'::'Admin WebAuthn'
            to 'FreeIPA directory'::'Personal accounts'::'uid_adm';
        dependency <'HL-PW-DEVICE-REGISTRATION'> 'Enrolled key' from 'Host access broker'::'Device and grant registry'
            to 'Enrolled Tier 2 client'::'TPM SSH key';
        dependency <'HL-PW-OBTAIN'> 'Bound request' from 'Enrolled Tier 2 client'::'Linux workstation OS'::'Certificate client'
            to 'Host access broker'::'Issuance decision';
        dependency <'HL-PW-MFA'> 'Session check' from 'Host access broker'::'Issuance decision' to 'Keycloak · user MFA';
        dependency from 'Lab target' to 'Host access broker'::'SSH user CA';
        dependency from 'Services jump' to 'Host access broker'::'SSH user CA';
        dependency from 'Services target' to 'Host access broker'::'SSH user CA';
        dependency from 'Control jump' to 'Host access broker'::'SSH user CA';
        dependency from 'Control target' to 'Host access broker'::'SSH user CA';
        doc Listeners /* Select one ordinary principal per listener as generated by
            shared/ansible/roles/human_ssh. Constrain direct and relay entry to the
            workstation /32. For a relayed target require the relay /32. Permit only
            the relay's constrained forwarding or the target's terminal as applicable.
            A signed credential does not establish current listener admission. */
        connection <'HL-PW-REQUEST'> 'Certificate or approval'
            connect 'Enrolled Tier 2 client'.approval to 'Host access broker'.client;
        connection <'HL-PW-DIRECT'> 'Ordinary SSH'
            connect 'Enrolled Tier 2 client'.ordinary to 'Lab target'.listener;
        connection <'HL-PW-SERVICES'> 'Tier 1 entry'
            connect 'Enrolled Tier 2 client'.ordinary to 'Services jump'.listener;
        connection <'HL-PW-CONTROL'> 'Tier 0 entry'
            connect 'Enrolled Tier 2 client'.ordinary to 'Control jump'.listener;
        connection <'HL-PW-SERVICES-HOP'> 'Services route'
            connect 'Services jump'.onward to 'Services target'.listener;
        connection <'HL-PW-CONTROL-HOP'> 'Control route'
            connect 'Control jump'.onward to 'Control target'.listener;
        connection connect 'Lab target'.approval to 'Host access broker'.verifier;
        connection connect 'Services target'.approval to 'Host access broker'.verifier;
        connection <'HL-PW-CHECK'> 'Fresh approval'
            connect 'Control target'.approval to 'Host access broker'.verifier;
        dependency from 'Enrolled Tier 2 client' to 'Identity deployment reference'::'Authorized sign-in clients';
        dependency from 'Host access broker' to HomelabRuntimeTrust::runtimeTrust;
        dependency from 'Host access broker' to ProtectedLoggingLogicalArchitecture::archive;
        dependency from 'Independent spare' to IdentityLogicalArchitecture::hostAccess::credentialCustody;
        doc Scope /* Selected human access pattern per operator and destination class.
            These are endpoint roles, not an inventory or newly provisioned guests.
            Site placement, hardware support, SSH issuer and KRL distribution, policy
            service, remote account switching, revocation and active session termination remain
            unqualified. Keep pre-IAM bootstrap and independent recovery separate.
            See docs/reference/capabilities/09-identity/02-passwordless-access.md. */
    }
    item def LinuxDecisionScope specializes ProtectedEventScope {
        ref part capture : JournalCapture;
        ref part :>> stream = capture.reader;
    }
    item def DestinationDecisions specializes LinuxDecisionScope {
        ref part target : ManagedTarget;
        ref part :>> capture = target.'Target Linux OS'.'Host capture';
        attribute :>> eventKinds = ("sshd.admit", "target-authorization.accept",
            "target-authorization.switch", "target-authorization.sudo",
            "session-termination.terminate", "session-termination.check");
        doc /* One per selected destination. Distinguish SSH admission, the policy
            decision and actual logind closure. Authorization alone proves no execution. */
    }
    item def RealmDecisions specializes ProtectedEventScope {
        ref part node : ControlTalosLogCollection;
        assert constraint { SequenceFunctions::includes('Control protected node collection reference'.nodes, node) }
        ref part :>> stream = node.collector;
        attribute :>> eventKinds = ("keycloak.authenticate", "keycloak.credential", "keycloak.logout");
        doc /* Evaluate per pod placement interval. Re-evaluate the selected collector
            after rescheduling. A node certificate identifies only the node producer. */
    }
    part <'HL-PW-EVENTS'> 'Access lifecycle evidence' {
        item scopes[1..*] : ProtectedEventScope =
            (workstation, issuance, approval, controller, destinations, realm);
        item workstation : LinuxDecisionScope subsets scopes {
            ref part :>> capture = 'Passwordless host access'.'Enrolled Tier 2 client'.'Linux workstation OS'.'Workstation journal';
            attribute :>> eventKinds = ("workstation-fido2.enroll", "workstation-fido2.withdraw",
                "pam.authenticate", "pam.unlock");
        }
        item issuance : LinuxDecisionScope subsets scopes {
            ref part :>> capture = 'Passwordless host access'.'Host access broker'.'Issuer host journal';
            attribute :>> eventKinds = ("ssh-issuer.challenge", "ssh-issuer.complete", "ssh-issuer.withdraw");
        }
        item approval : LinuxDecisionScope subsets scopes {
            ref part :>> capture = 'Passwordless host access'.'Host access broker'.'Verifier host journal';
            attribute :>> eventKinds = ("admin-approval.begin", "admin-approval.complete", "admin-approval.retire");
        }
        item controller : LinuxDecisionScope subsets scopes {
            ref part :>> capture = 'Passwordless host access'.'Withdrawal coordinator'.'Controller journal';
            attribute :>> eventKinds = ("keycloak-withdrawal.apply");
        }
        item destinations[1..*] : DestinationDecisions subsets scopes = (lab, services, control);
        item lab : DestinationDecisions subsets destinations {
            ref part :>> target = 'Passwordless host access'.'Lab target';
        }
        item services : DestinationDecisions subsets destinations {
            ref part :>> target = 'Passwordless host access'.'Services target';
        }
        item control : DestinationDecisions subsets destinations {
            ref part :>> target = 'Passwordless host access'.'Control target';
        }
        item realm[1..*] : RealmDecisions subsets scopes;
        ref part <'HL-PW-JOURNALS'> 'Enrolled host readers'[0..*] : JournalStream =
            (workstation.capture.reader, issuance.capture.reader, approval.capture.reader,
             controller.capture.reader, destinations.capture.reader);
        ref part <'HL-PW-NODE-READERS'> 'Hosting node collectors'[1..*] : NodeFluentBitCollector = realm.node.collector;
        ref part <'HL-PW-INTAKE'> 'log-1 · syslog-ng TLS' : SyslogNgReceiver = 'Protected logging solution'.'syslog-ng';
        ref part <'HL-PW-ORIGINALS'> 'Protected originals' : ProtectedLogDataDisk =
            'Protected logging solution'.'scsi1 · originals and queue';
        connection <'HL-PW-JOURNAL-TLS'> connect 'Enrolled host readers'.submitted to 'log-1 · syslog-ng TLS'.enrolledEvidenceIn;
        flow <'HL-PW-JOURNAL-PAYLOAD'> from 'Enrolled host readers'.submitted.payload to 'log-1 · syslog-ng TLS'.enrolledEvidenceIn.payload;
        dependency <'HL-PW-DESKTOP-READ'> 'Workstation input' from 'Enrolled host readers'
            to 'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Workstation journal';
        dependency <'HL-PW-ISSUER-READ'> 'Issuer input' from 'Enrolled host readers'
            to 'Passwordless host access'::'Host access broker'::'Issuer host journal';
        dependency <'HL-PW-VERIFIER-READ'> 'Verifier input' from 'Enrolled host readers'
            to 'Passwordless host access'::'Host access broker'::'Verifier host journal';
        dependency <'HL-PW-COORDINATOR-READ'> 'Controller input' from 'Enrolled host readers'
            to 'Passwordless host access'::'Withdrawal coordinator'::'Controller journal';
        dependency <'HL-PW-HOST-READ'> 'Target input' from 'Enrolled host readers'
            to 'Passwordless host access'::'Control target'::'Target Linux OS'::'Host capture';
        dependency <'HL-PW-NODE-READ'> 'Pod output' from 'Hosting node collectors'
            to 'Passwordless host access'::'Keycloak · user MFA'::'Realm event listener';
        dependency <'HL-PW-JOURNAL-PEER'> 'Host mTLS' from 'Enrolled host readers' to 'log-1 · syslog-ng TLS';
        dependency <'HL-PW-REALM-PEER'> 'Node mTLS' from 'Hosting node collectors' to 'log-1 · syslog-ng TLS';
        dependency <'HL-PW-ORIGINAL-DISK'> 'Retain' from 'log-1 · syslog-ng TLS' to 'Protected originals';
        dependency from 'Enrolled host readers' to 'Protected logging solution'::'logs · one target';
        dependency from 'Hosting node collectors' to 'Control protected node collection reference';
        doc /* Host readers belong to the actual operating systems. Bind co-located
            roles to one existing journal and its enrolled reader. The controller's
            withdrawal result cannot replace the realm's own record. Reuse the node
            collectors' existing TLS flows. Keep host assignment, authorization, pod
            placement and protected coverage open until evidenced for the interval. */
    }
    private import ProtectedLoggingRequirements::SensitiveOperation;
    dependency <'HL-WD-SWITCH'> 'Read active selection'
        from 'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Workstation receipt client'
        to 'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping'::'Selected generation';
    dependency <'HL-WD-COMMIT'> 'Same transaction'
        from 'Passwordless host access'::'Keycloak · user MFA'::'Credential and session withdrawal'
        to 'Identity deployment reference'::'Keycloak PostgreSQL state'::'Withdrawal outbox';
    dependency <'HL-WD-READ'> 'Exact effect'
        from 'Passwordless host access'::'Withdrawal coordinator'::'Realm receipt client'
        to 'Identity deployment reference'::'Keycloak PostgreSQL state'::'Withdrawal outbox';
    dependency <'HL-WD-LOCAL-LIVE'> 'Workstation receipt'
        from 'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Workstation receipt client'
        to 'Independent receipt authority';
    dependency <'HL-WD-REALM-LIVE'> 'Realm receipt'
        from 'Passwordless host access'::'Withdrawal coordinator'::'Realm receipt client'
        to 'Independent receipt authority';
    dependency <'HL-PW-TARGET-LIVE'> 'Live receipt'
        from 'Passwordless host access'::'Control target'::'Target Linux OS'::'Target receipt client'
        to 'Independent receipt authority';
    part <'HL-OP-ACCESS'> accessOperations {
        item <'HL-OP-ENROLL'> 'Enroll workstation key' : SensitiveOperation {
            attribute :>> producer = "ssh-issuer";
            attribute :>> kind = "ssh-issuer.enroll";
            attribute :>> decision = "enrolled";
            attribute :>> withdrawal = false;
            attribute :>> ingressPaths = "enroll";
        }
        dependency <'HL-OP-ENROLL-OWNER'> from 'Enroll workstation key' to 'Passwordless host access'::'Host access broker'::'Issuance decision';
        item <'HL-OP-SSH'> 'Issue SSH credentials' : SensitiveOperation {
            attribute :>> producer = "ssh-issuer";
            attribute :>> kind = "ssh-issuer.issue";
            attribute :>> decision = "issued";
            attribute :>> withdrawal = false;
            attribute :>> ingressPaths = ("direct", "jump-and-target");
        }
        dependency <'HL-OP-SSH-OWNER'> from 'Issue SSH credentials' to 'Passwordless host access'::'Host access broker'::'Issuance decision';
        item <'HL-OP-DEVICE'> 'Withdraw workstation key' : SensitiveOperation {
            attribute :>> producer = "ssh-issuer";
            attribute :>> kind = "ssh-issuer.withdraw";
            attribute :>> decision = "withdrawn";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = "withdraw";
        }
        dependency <'HL-OP-DEVICE-OWNER'> from 'Withdraw workstation key' to 'Passwordless host access'::'Host access broker'::'Device and grant registry';
        item <'HL-OP-SWITCH'> 'Approve account switch' : SensitiveOperation {
            attribute :>> producer = "admin-broker";
            attribute :>> kind = "admin-approval.switch";
            attribute :>> decision = "approved";
            attribute :>> withdrawal = false;
            attribute :>> ingressPaths = "switch";
        }
        dependency <'HL-OP-SWITCH-OWNER'> from 'Approve account switch' to 'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP';
        item <'HL-OP-ROOT'> 'Approve root request' : SensitiveOperation {
            attribute :>> producer = "admin-broker";
            attribute :>> kind = "admin-approval.root-shell";
            attribute :>> decision = "approved";
            attribute :>> withdrawal = false;
            attribute :>> ingressPaths = "root-shell";
        }
        dependency <'HL-OP-ROOT-OWNER'> from 'Approve root request' to 'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP';
        item <'HL-OP-RETIRE'> 'Retire administrator key' : SensitiveOperation {
            attribute :>> producer = "admin-broker";
            attribute :>> kind = "admin-approval.retire";
            attribute :>> decision = "retired";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = "retire";
        }
        dependency <'HL-OP-RETIRE-OWNER'> from 'Retire administrator key' to 'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP'::'Audited retirement';
        item <'HL-OP-REALM'> 'Remove realm access' : SensitiveOperation {
            attribute :>> producer = "realm";
            attribute :>> kind = "keycloak.withdraw";
            attribute :>> decision = "withdrawn";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = ("credential-removal", "disable-user", "logout");
        }
        dependency <'HL-OP-REALM-OWNER'> from 'Remove realm access' to 'Passwordless host access'::'Keycloak · user MFA'::'Credential and session withdrawal';
        item <'HL-OP-PAM'> 'Remove local sign-in' : SensitiveOperation {
            attribute :>> producer = "workstation";
            attribute :>> kind = "workstation.withdraw";
            attribute :>> decision = "withdrawn";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = "mapping-activation";
        }
        dependency <'HL-OP-PAM-OWNER'> from 'Remove local sign-in' to 'Passwordless host access'::'Enrolled Tier 2 client'::'Linux workstation OS'::'Local PAM · pam_u2f'::'Protected UID mapping';
        item <'HL-OP-END'> 'Terminate active session' : SensitiveOperation {
            attribute :>> producer = "target";
            attribute :>> kind = "session.terminate";
            attribute :>> decision = "terminated";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = "logind";
        }
        dependency <'HL-OP-END-OWNER'> from 'Terminate active session' to 'Passwordless host access'::'Control target'::'Target Linux OS'::'systemd-logind';
        item <'HL-OP-PERMIT'> 'Authorize target command' : SensitiveOperation {
            attribute :>> producer = "target";
            attribute :>> kind = "target.authorize";
            attribute :>> decision = "authorized";
            attribute :>> withdrawal = false;
            attribute :>> requiredBlockedPaths = "root-shell";
            attribute :>> ingressPaths = ("switch", "command", "root-shell");
        }
        dependency <'HL-OP-PERMIT-OWNER'> from 'Authorize target command' to 'Passwordless host access'::'Control target'::'Target Linux OS'::'Target authorization';
        ref item operations : SensitiveOperation[1..*] ordered nonunique = (
            'Enroll workstation key',
            'Issue SSH credentials',
            'Withdraw workstation key',
            'Approve account switch',
            'Approve root request',
            'Retire administrator key',
            'Remove realm access',
            'Remove local sign-in',
            'Terminate active session',
            'Authorize target command');
        perform action review : ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOperations {
            in item :>> selected = accessOperations.operations;
        }
        doc /* The SSH registry and administrator verifier each own their transaction
            and their receipt client. The target makes a separate authorization decision.
            Resource names here identify producer roles. Check every selected instance,
            tier and enabled path, including dormant alternatives before enabling them.
            A staged workstation mapping, realm API result or logind report is not a
            durable withdrawal acknowledgment. Continue containment independently. */
    }
    dependency <'HL-OP-ACCESS-CONTRACT'> from accessOperations
        to IdentityRequirements::accessReceipts;
    dependency <'HL-OP-ACCESS-AUTHORITY'> 'Independent receipt' from accessOperations
        to ProtectedLoggingProductArchitecture::'Independent receipt authority';
    dependency <'HL-OP-ACCESS-REVIEW'> from accessOperations::review
        to ProtectedLoggingFunctionalArchitecture::reviewReceipt;
    ref part targetProducer : EvidenceProducerContract =
        'Passwordless host access'.'Control target'.'Target Linux OS'.'Target receipt client';
    allocation <'HL-PW-TARGET-GATE'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService to targetProducer;
    dependency from accessOperations::'Authorize target command' to targetProducer;
    dependency from accessOperations::'Terminate active session' to targetProducer;
    dependency from accessOperations::'Terminate active session'
        to 'Passwordless host access'::'Control target'::'Target Linux OS'::'Session closure verifier';
    dependency from accessOperations::review to IdentityFunctionalArchitecture::TargetRelease;
    dependency from accessOperations::review to IdentityFunctionalArchitecture::ClosureConfirmed;
    flow <'HL-PW-TARGET-SEND'> from targetProducer.submissions.records
        to 'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-PW-TARGET-REPLY'> from 'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to targetProducer.receipts.receipts;
    ref part realmProducer : EvidenceProducerContract =
        'Passwordless host access'.'Withdrawal coordinator'.'Realm receipt client';
    ref part mappingProducer : EvidenceProducerContract =
        'Passwordless host access'.'Enrolled Tier 2 client'.'Linux workstation OS'.'Workstation receipt client';
    bind realmProducer.pending = 'Identity deployment reference'.'Keycloak PostgreSQL state'.'Withdrawal outbox'.retained;
    bind mappingProducer.pending = 'Passwordless host access'.'Enrolled Tier 2 client'.'Linux workstation OS'.'Local PAM · pam_u2f'.'Protected UID mapping'.'Selected generation'.retained;
    allocation <'HL-WD-REALM-GATE'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService to realmProducer;
    allocation <'HL-WD-MAP-GATE'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService to mappingProducer;
    dependency from accessOperations::'Remove realm access' to realmProducer;
    dependency from accessOperations::'Remove local sign-in' to mappingProducer;
    dependency from accessOperations::review to IdentityFunctionalArchitecture::WithdrawalAcknowledged;
    flow <'HL-WD-REALM-SEND'> from realmProducer.submissions.records
        to 'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-WD-REALM-REPLY'> from 'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to realmProducer.receipts.receipts;
    flow <'HL-WD-MAP-SEND'> from mappingProducer.submissions.records
        to 'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-WD-MAP-REPLY'> from 'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to mappingProducer.receipts.receipts;
    ref part sshProducer[0..1] : EvidenceProducerContract =
        'Passwordless host access'.'Host access broker'.'Issuance decision'.'SSH receipt client';
    allocation <'HL-OP-SSH-GATE'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService
        to sshProducer;
    flow <'HL-OP-SSH-SEND'> from sshProducer.submissions.records
        to 'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-OP-SSH-REPLY'> from 'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to sshProducer.receipts.receipts;
    dependency from accessOperations::review to sshProducer;
    dependency from accessOperations::review to retirementProducer;
    dependency from accessOperations::'Approve account switch' to retirementProducer;
    dependency from accessOperations::'Approve root request' to retirementProducer;
    dependency from IdentityVerificationCases::assessAccessReceipts to accessOperations::review;

    ref part <'HL-RC-ADAPTER'> retirementProducer[0..1] : EvidenceProducerContract =
        'Passwordless host access'.'Host access broker'.'Admin WebAuthn RP'.'Audited retirement'.'Receipt client';
    doc /* The full audit profile reuses the broker's existing client for switch and
        root decisions. Retirement-only registries cannot qualify those decisions.
        Keycloak, mapping, target authorization and session owners require their own
        qualified transactions. Their ordinary event streams remain distinct. */
    allocation <'HL-RC-APPLICATION'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService
        to retirementProducer;
    flow <'HL-RC-SEND'> from retirementProducer.submissions.records
        to 'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-RC-RETURN'> from 'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to retirementProducer.receipts.receipts;
    dependency <'HL-RC-RETIREMENT-CASE'> from 'Passwordless host access'::'Host access broker'::'Admin WebAuthn RP'::'Audited retirement'
        to IdentityRequirements::boundedWithdrawal;
    dependency <'HL-RC-RETIREMENT-VERIFY'> from IdentityVerificationCases::assessWithdrawal
        to ProtectedLoggingVerificationCases::assessReceiptRecovery;
    dependency <'HL-RC-DECISION'> from retirementProducer to ProtectedLoggingFunctionalArchitecture::reviewReceipt;
    dependency <'HL-PW-COVERAGE'> from 'Access lifecycle evidence' to IdentityRequirements::accessEvents;
    dependency from 'Passwordless host access'::'Withdrawal coordinator'::'Keycloak withdrawal check'
        to 'Passwordless host access'::'Keycloak · user MFA'::'Credential and session withdrawal';
    satisfy IdentityRequirements::accessEvents by HomelabLogicalArchitecture::context.homelab {
        doc /* Intended end-to-end allocation across enforcement owners and the
            independent receiver. Assess every required source and refusal separately. */
    }
    dependency <'HL-PW-ROLES'> from 'Passwordless host access' to IdentityLogicalArchitecture::hostAccess;
    allocation <'HL-PW-WITHDRAW-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.withdrawalControl
        to 'Passwordless host access'.'Withdrawal coordinator';
    dependency <'HL-PW-WITHDRAW-POLICY'> from 'Passwordless host access'::'Withdrawal coordinator'
        to IdentityRequirements::boundedWithdrawal;
    allocation <'HL-PW-ENROLL-LOCAL'> allocate IdentityLogicalArchitecture::hostAccess.enrollmentControl
        to 'Passwordless host access'.'Enrolled Tier 2 client'.'Linux workstation OS'.'Local PAM · pam_u2f';
    allocation <'HL-PW-ENROLL-WEB'> allocate IdentityLogicalArchitecture::hostAccess.enrollmentControl
        to 'Passwordless host access'.'Keycloak · user MFA';
    dependency <'HL-PW-SSO'> from controlHumanAccess to IdentityRequirements::passwordlessHumanAccess;
    dependency <'HL-PW-ENTRY-POLICY'> from 'Passwordless host access' to IdentityRequirements::controlledHostAdministration;
    dependency <'HL-PW-BOOTSTRAP'> from IdentityLogicalArchitecture::hostAccess::commissioningControl
        to IdentityRequirements::temporaryLocalAccess;
    allocation <'HL-PW-POLICY-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.scopedAuthority
        to 'Passwordless host access'.'Host access broker';
    allocation <'HL-PW-ADMIN-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.scopedAuthority.administratorVerification
        to 'Passwordless host access'.'Host access broker'.'Admin WebAuthn RP';
    allocation <'HL-PW-SESSION-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.destinationControl.sessionCustody
        to 'Passwordless host access'.'Control target'.'Target Linux OS'.'Protected session state';
    allocation <'HL-PW-GATE-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.destinationControl.operationAuthorization
        to 'Passwordless host access'.'Control target'.'Target Linux OS'.'Target authorization';
    allocation <'HL-PW-DEVICE-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.deviceAdmission
        to 'Passwordless host access'.'Host access broker';
    allocation <'HL-PW-ISSUE-OWNER'> allocate IdentityLogicalArchitecture::hostAccess.hostCredentialIssuance
        to 'Passwordless host access'.'Host access broker'.'Issuance decision';
    dependency <'HL-PW-ISSUE-POLICY'> from 'Passwordless host access'::'Host access broker'::'Issuance decision'
        to IdentityRequirements::deviceBoundHostCredentials;
    allocation <'HL-PW-TARGET-OWNER-T2'> allocate IdentityLogicalArchitecture::hostAccess.destinationControl
        to 'Passwordless host access'.'Lab target'.'Target Linux OS';
    allocation <'HL-PW-TARGET-OWNER-T1'> allocate IdentityLogicalArchitecture::hostAccess.destinationControl
        to 'Passwordless host access'.'Services target'.'Target Linux OS';
    allocation <'HL-PW-TARGET-OWNER-T0'> allocate IdentityLogicalArchitecture::hostAccess.destinationControl
        to 'Passwordless host access'.'Control target'.'Target Linux OS';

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
