package VaultServerDeploymentProfiles {
    private import HomelabCapabilityArchitecture::BackupRecovery;
    private import HomelabCapabilityArchitecture::ProtectedLogging;
    private import HomelabCapabilityArchitecture::ProtectedServiceState;
    private import HomelabCapabilityArchitecture::SecretService;
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabRuntimeTrust::ClientTlsIdentity;
    private import HomelabRuntimeTrust::ServiceTlsIdentity;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import ThreeHostBaseline::VaultTopology;

    part def VaultServerProfile;
    part def StageSixSecretServiceDeployment;

    item def NativeVaultSealRequest;
    item def NativeVaultSealResult;
    port def NativeVaultSealClient {
        out item request : NativeVaultSealRequest;
        in item result : NativeVaultSealResult;
    }
    port def NativeVaultSealProviderEndpoint {
        in item request : NativeVaultSealRequest;
        out item result : NativeVaultSealResult;
    }
    part def VaultNativeSealModule {
        port operations : NativeVaultSealClient;
        doc /* The selected Vault Enterprise runtime uses its compatible native PKCS#11
            module and protected provider login. The provider handles seal operations
            and retains its original objects. The interface grants no issuer or shared
            signing authority and carries no modeled key or credential values. */
    }
    part def VaultNativeSealProvider specializes HomelabCapabilityArchitecture::KeyProtection {
        port operations : NativeVaultSealProviderEndpoint;
        doc /* An independently qualified, recoverable provider for the exact original
            Vault seal objects and required mechanisms. Retain the configured encryption
            and any required HMAC objects, separate from issuer and OpenBao signing keys.
            A local device or a reachable provider is a site choice, not a supplied
            transport. Restore the original usable provider before dependent recovery. */
    }
    item def QualifiedEnterpriseVaultArtifact {
        doc /* The selected licensed runtime, native module and its supported provider
            libraries. The cluster branch uses an approved digest-pinned image. The
            VM branch installs an approved Enterprise package and provider packages.
            A selected package or image does not establish a license or qualified access. */
    }
    item def NativeVaultSealLogin {
        doc /* Protected seal credential reference. IaC leaves the seal HCL free of
            the PIN or token. The authorized existing Secret owner supplies the cluster
            PIN; an authorized controller supplies the VM's protected service environment.
            The model holds no location-specific configuration value or credential. */
    }
    part def VaultEnterprisePkcs11SealAlternative;

    part def VaultTlsListener {
        port peerIdentity : ServiceTlsIdentity;
        doc /* Serves authorized client and operator calls over the configured HTTPS
            listener. Approved TLS establishes endpoint trust before scoped authentication. */
    }
    part def VaultServerSoftware {
        part api : VaultTlsListener;
        doc /* The default HashiCorp Vault Linux installation owns the authenticated
            secret service and its integrated Raft state. Its listener uses approved TLS
            assets supplied to the role. The installer does not grant bootstrap authority. */
    }
    part def VaultGuestOperatingSystem specializes ProxmoxLinuxGuestOperatingSystem {
        part vault : VaultServerSoftware;
    }
    part def VaultStarterSystemDisk specializes VirtualGuestDisk {
        item raftData : ProtectedServiceState;
        doc /* The starter defines only scsi0. The Vault data directory configured by the
            role remains on the guest OS filesystem backed by this disk in the starter.
            Actual device, datastore, mount and effective Vault path require readback. */
    }
    part def DedicatedVaultVm specializes TemplateDerivedLinuxGuest;

    part <'HL-VAULT-SERVER-KAAS-PROFILE'> 'Control KaaS Vault' : VaultServerProfile {
        ref part <'HL-VAULT-SERVER-KAAS-PRODUCT'> 'Existing Control Vault topology' : VaultTopology =
            ControlServicesProductArchitecture::secretService;
        doc /* The selected three-host Control design and its own durability verification
            stay in ControlServicesProductArchitecture and HomelabRecoveryVerificationCases. */
    }

    part <'HL-VAULT-SERVER-VM-PROFILE'> 'Dedicated Vault VM' : VaultServerProfile {
        attribute tier : TierKind = TierKind::tier0;
        ref part <'HL-VAULT-SERVER-VM-NETWORK'> 'Cryptographic services network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-VAULT-SERVER-VM-PROXMOX'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-VAULT-SERVER-VM-LOCAL-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        item <'HL-VAULT-SERVER-VM-TEMPLATE'> 'Approved Red Hat-family clone source' : LinuxScsiTemplate;
        ref part <'HL-VAULT-SERVER-VM-OPERATOR'> 'Authorized operators' : Administrator =
            HomelabLogicalArchitecture::context.Administrators {
            port peerIdentity : ClientTlsIdentity;
        }
        ref part <'HL-VAULT-SERVER-VM-BACKUP'> 'Independent recovery copy' : BackupRecovery =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy';
        ref part <'HL-VAULT-SERVER-VM-CUSTODY'> 'Independent unseal custody' : RecoveryCustody =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody' {
            doc /* Applies the shared custody boundary to this profile's manual Shamir
                shares. Custodian assignments and dedicated share media are site choices. */
        }
        ref part <'HL-VAULT-SERVER-VM-PROTECTED-LOGGING'> 'Independent protected logging' : ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';

        part <'HL-VAULT-SERVER-VM-GUEST'> 'vault-1' : DedicatedVaultVm {
            ref item :>> sourceTemplate = 'Dedicated Vault VM'.'Approved Red Hat-family clone source';
            part <'HL-VAULT-SERVER-VM-OS'> 'Linux guest OS' : VaultGuestOperatingSystem :>> LinuxVirtualGuest::linux {
                part <'HL-VAULT-SERVER-VM-PRODUCT'> 'HashiCorp Vault' : VaultServerSoftware
                    :>> VaultGuestOperatingSystem::vault {
                    part <'HL-VAULT-SERVER-VM-TLS-API'> 'Vault TLS API' : VaultTlsListener :>> VaultServerSoftware::api;
                }
            }
            part <'HL-VAULT-SERVER-VM-DISK'> 'scsi0 system disk' : VaultStarterSystemDisk :>> LinuxVirtualGuest::bootDisk {
                item <'HL-VAULT-SERVER-VM-RAFT'> 'Local integrated Raft data' : ProtectedServiceState
                    :>> VaultStarterSystemDisk::raftData;
            }
            part <'HL-VAULT-SERVER-VM-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
        }
        connection <'HL-VAULT-SERVER-VM-ATTACHMENT'> 'Guest network attachment'
            connect 'vault-1'.'VirtIO NIC'.attachment to 'Cryptographic services network'.guests;
        allocation <'HL-VAULT-SERVER-VM-PLACEMENT'> allocate 'vault-1' to 'Proxmox virtual execution';
        dependency <'HL-VAULT-SERVER-VM-CLONE'> 'Clones from selected approved source'
            from 'vault-1' to 'Approved Red Hat-family clone source';
        dependency <'HL-VAULT-SERVER-VM-BOOT'> 'Boots from its own system disk'
            from 'vault-1'::'Linux guest OS' to 'vault-1'::'scsi0 system disk';
        dependency <'HL-VAULT-SERVER-VM-DISK-BACKING'> 'Uses local guest disk provider'
            from 'vault-1'::'scsi0 system disk' to 'Proxmox local guest disks';
        dependency <'HL-VAULT-SERVER-VM-RAFT-BACKING'> 'Persists local Raft state'
            from 'vault-1'::'Linux guest OS'::'HashiCorp Vault' to 'vault-1'::'scsi0 system disk'::'Local integrated Raft data';
        dependency <'HL-VAULT-SERVER-VM-BOOTSTRAP'> 'Authorized TLS bootstrap and manual unseal'
            from 'Authorized operators' to 'vault-1'::'Linux guest OS'::'HashiCorp Vault'::'Vault TLS API';
        flow <'HL-VAULT-SERVER-VM-TLS-IDENTITY'> 'Present Vault TLS identity'
            from 'vault-1'.'Linux guest OS'.'HashiCorp Vault'.'Vault TLS API'.peerIdentity.evidence
            to 'Authorized operators'.peerIdentity.evidence;
        dependency <'HL-VAULT-SERVER-VM-RESTORE'> 'Requires independent recovery'
            from 'vault-1'::'Linux guest OS'::'HashiCorp Vault' to 'Independent recovery copy';
        dependency <'HL-VAULT-SERVER-VM-UNSEAL-CUSTODY'> 'Manual unseal requires custodied shares'
            from 'Authorized operators' to 'Independent unseal custody';
        dependency <'HL-VAULT-SERVER-VM-AUDIT'> 'Requires independent audit delivery for acceptance'
            from 'vault-1'::'Linux guest OS'::'HashiCorp Vault' to 'Independent protected logging';
        allocation <'HL-VAULT-SERVER-VM-REALIZATION'> allocate
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets to 'vault-1'.'Linux guest OS'.'HashiCorp Vault';

        doc Implementation /* Step 1b in docs/deployment/stage-06-secrets and the Tier 0
            terraform/deployments/vault example and VM modules own host, template, disk,
            capacity and NIC values. The effective node uses the guest override or Tier 0
            default. The shared network definition and site overlay own its attachment mode,
            bridge or VNet, VLAN and address. The Control network zone is independent of Tier 0
            deployment ownership and does not establish a firewall grant. The modeled starter
            is one member on one guest; optional multi-node expansion requires its own design
            and verification. Proxmox hosting alone does not qualify host or local-disk loss. */
        doc Operation /* The vault-vm playbook prepares and installs the guest runtime.
            Initialize only a fresh uninitialized service after approved TLS and authorization
            checks. Keep manual Shamir shares in independent custody. Restore an initialized
            service's original identity and state through the owner's recovery route.
            The vault-configure playbook selects local audit outputs and bounded access;
            an independently received record requires its forwarding acceptance. Action 9
            owns independent snapshots and restore acceptance. No Transit provider, synchronous
            audit receipt, one-host survival or zero-loss claim follows from this starter. */
    }

    part <'HL-VAULT-SERVER-DEPLOYMENT'> 'Stage 06 secret service deployment' : StageSixSecretServiceDeployment {
        ref part <'HL-VAULT-SERVER-LOGICAL'> 'Existing Secrets responsibility' : SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        variation part <'HL-VAULT-SERVER-PROFILE-CHOICE'> 'Server runtime'[1] : VaultServerProfile {
            variant 'Control KaaS Vault';
            variant 'Dedicated Vault VM';
        }
        part <'HL-VAULT-S3-SEAL'> 'S3 native Enterprise PKCS11 seal'[0..1] : VaultEnterprisePkcs11SealAlternative {
            ref part <'HL-VAULT-S3-DEPLOYMENT-ROUTE'> 'Selected eligible runtime profile'[0..1] : VaultServerProfile;
            item <'HL-VAULT-S3-ARTIFACT'> 'Qualified Enterprise runtime and module' : QualifiedEnterpriseVaultArtifact;
            item <'HL-VAULT-S3-LOGIN'> 'Protected provider login' : NativeVaultSealLogin;
            part <'HL-VAULT-S3-MODULE'> 'Vault native PKCS11 seal module' : VaultNativeSealModule;
            ref part <'HL-VAULT-S3-PROVIDER'> 'Qualified original seal provider'[0..1] : VaultNativeSealProvider;
            ref part <'HL-VAULT-S3-SEAL-CUSTODY'> 'Independent seal recovery custody' : RecoveryCustody =
                RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody';
            ref part <'HL-VAULT-S3-DATA-RECOVERY'> 'Independent original Vault data backup' : BackupRecovery =
                RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy';

            dependency <'HL-VAULT-S3-MODULE-ARTIFACT'> 'Requires eligible Enterprise artifact'
                from 'Vault native PKCS11 seal module' to 'Qualified Enterprise runtime and module';
            dependency <'HL-VAULT-S3-MODULE-PLACEMENT'> 'Uses one qualified server runtime'
                from 'Vault native PKCS11 seal module' to 'Selected eligible runtime profile';
            dependency <'HL-VAULT-S3-MODULE-LOGIN'> 'Requires protected provider login'
                from 'Vault native PKCS11 seal module' to 'Protected provider login';
            connection <'HL-VAULT-S3-NATIVE-OPERATION'> 'Native seal operations'
                connect 'Vault native PKCS11 seal module'.operations to 'Qualified original seal provider'.operations;
            dependency <'HL-VAULT-S3-ORIGINAL-PROVIDER-CUSTODY'> 'Requires independently recoverable original seal objects'
                from 'Qualified original seal provider' to 'Independent seal recovery custody';
            dependency <'HL-VAULT-S3-RESTORE-DATA'> 'Requires independent original service data'
                from 'Selected eligible runtime profile' to 'Independent original Vault data backup';
            doc /* Optional source-backed Step 1c S3 alternative for the adopted Kubernetes
                or VM runtime. It is not selected in the Shamir reference. Use one seal for
                the adopted scope. This alternative does not install or commission its own
                provider, and it remains separate from the independent Transit and OpenBao
                signing realizations. A VM can consume an explicitly approved local USB
                mapping with qualified host affinity. A pod needs its own qualified provider
                access; the chart does not attach a device. All actual members require
                readback. A repeat apply is not a seal migration or key-generation operation. */
        }
        doc /* For a deployment scope, choose the Stage 6 Kubernetes route or Step 1b
            and rejoin at Action 9. The documented VM alternative leaves the selected
            Kubernetes baseline unchanged. Deployment choice and evidence are site scoped.
            The server runtime choice is separate from the seal mechanism choice. */
    }

    verification def <'HL-VC-VAULT-SERVER-VM-ACCEPTANCE'> assessDedicatedVaultVm {
        subject secrets : SecretService = HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        ref part profile : VaultServerProfile = 'Dedicated Vault VM';
        objective {
            verify HomelabSecretAccess::scopedSecretBoundary;
            doc /* Apply the shared scoped access checks to the separately adopted VM profile. */
        }
        doc Method /* Planned. Check selected Tier 0 guest and allowed network, read back
            the actual host, local disk, Vault mount and approved TLS assets, confirm the
            expected Raft membership and test bounded allow/refusal and independent audit
            delivery. Use Stage 6 Action 9 and the recovery guide to restore an isolated
            original identity from the accepted independent backup. Document independent
            custody without retaining share, key, credential or secret payloads as evidence.
            Keep the Control durability and receipt tests outside this acceptance path. */
    }

    verification def <'HL-VC-VAULT-S3-QUALIFICATION'> assessVaultNativePkcs11Seal {
        subject seal : VaultEnterprisePkcs11SealAlternative;
        objective { doc /* Qualify native Enterprise seal integration and separation of the
            provider's original recovery inputs from the selected Vault service state. */ }
        doc Method /* Planned only for a separately adopted S3 scope. Inspect the selected
            eligible Enterprise artifact, entitlement and native module, provider mechanism
            support and access under every actual Vault service identity. Read back the
            intended original seal objects and required permissions. Inspect protected PIN
            delivery and credential-free rendered settings. Exercise startup with the accepted
            path, wrong or lost provider, and scoped provider and credential recovery in an
            isolated rehearsal. Check runtime loss separately where seal wrapping needs the
            provider after startup. Do not initialize over original state. */
        doc Acceptance /* Restore the original provider and compatible original Vault data
            separately, then observe recovery on a clean target. Recovery shares do not
            replace the seal objects. An initialized service changes seal only after the
            supported, authorized migration and retained input checks. IaC permission to
            apply a changed configuration proves no migration. The existing Shamir-only
            unattended recovery adapter is outside this case. No license, deployed provider,
            host-loss tolerance, seal HA or recovery outcome is asserted. */
    }
    dependency <'HL-VAULT-S3-QUALIFICATION-OPTION'> 'Qualifies the separately adopted S3 alternative'
        from assessVaultNativePkcs11Seal to 'Stage 06 secret service deployment'::'S3 native Enterprise PKCS11 seal';
    dependency <'HL-VAULT-S3-QUALIFICATION-RECOVERY'> 'Uses compatible recovery-set criteria'
        from assessVaultNativePkcs11Seal to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;

    dependency <'HL-VAULT-SERVER-SCOPED-ACCESS-CONTRACT'> 'Uses shared scoped-secret contract'
        from 'Stage 06 secret service deployment' to HomelabSecretAccess::scopedSecretBoundary;
    dependency <'HL-VAULT-SERVER-VM-SCOPED-ACCESS-CASE'> 'Applies shared secret-access method'
        from assessDedicatedVaultVm to HomelabSecretAccess::assessScopedSecretAccess;
    dependency <'HL-VAULT-SERVER-VM-TIER0-RECOVERY-CASE'> 'Includes the VM when commissioned'
        from HomelabRecoveryVerificationCases::assessTier0Recovery to assessDedicatedVaultVm;
}
