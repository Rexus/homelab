package HomelabFoundationReference {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::ManagementComputer;
    private import PlatformLogicalArchitecture::RetainedRecoveryInputs;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;

    item def AuthorizedSshSessionRequest;
    item def ScopedProxmoxApiRequest;
    item def LocalExecutionWorkspace {
        doc /* Repositories, approved artifacts, local inputs and current state used by the
            execution host. A local working copy is distinct from an independently usable
            backup, and the original state retains its owning tier and single writer. */
    }
    port def SshClient {
        out item request : AuthorizedSshSessionRequest;
    }
    port def SshEndpoint {
        in item request : AuthorizedSshSessionRequest;
    }
    port def ProxmoxApiClient {
        out item request : ScopedProxmoxApiRequest;
    }
    port def ProxmoxApiEndpoint {
        in item request : ScopedProxmoxApiRequest;
    }

    part <'HL-FOUNDATION-REFERENCE'> 'Foundation bootstrap reference' {
        ref part <'HL-FOUNDATION-OPERATOR'> 'Privileged workstation · console / recovery'
            : Administrator = FoundationLogicalArchitecture::commissioning.administrator {
            port ssh : SshClient;
        }
        ref part <'HL-FOUNDATION-EXECUTOR'> 'Git / Terraform · Ansible / SSH'
            : ManagementComputer = FoundationLogicalArchitecture::commissioning.executionHost {
            port ssh : SshEndpoint;
            port api : ProxmoxApiClient;
            item <'HL-FOUNDATION-WORKSPACE'> 'Repositories / artifacts · local inputs / state'
                : LocalExecutionWorkspace;
        }
        ref part <'HL-FOUNDATION-PROXMOX'> 'Proxmox API · VM storage · approved templates'
            : ProxmoxVirtualization = PlatformProductArchitecture::virtualization {
            port api : ProxmoxApiEndpoint;
            doc /* Logical control surface for the selected Proxmox platform, VM storage and
                approved template catalog. This reference neither selects additional hosts
                nor commissions a datastore or grants its clients access to another tier. */
        }
        ref item <'HL-FOUNDATION-RECOVERY'> 'Independent recovery inputs · Bootstrap backup / state / keys'
            : RetainedRecoveryInputs =
                FoundationLogicalArchitecture::commissioning.recoveryInputs {
            doc /* Separately retained and qualified for use when the execution host or target
                is unavailable. The preparation path does not install a backup service. */
        }

        flow <'HL-FOUNDATION-AUTHORIZED-SSH'> 'Authorized SSH'
            from 'Privileged workstation · console / recovery'.ssh.request
            to 'Git / Terraform · Ansible / SSH'.ssh.request;
        flow <'HL-FOUNDATION-SCOPED-API'> 'Verified HTTPS · scoped API access'
            from 'Git / Terraform · Ansible / SSH'.api.request
            to 'Proxmox API · VM storage · approved templates'.api.request;

        doc /* Foundation preparation reference sourced from docs/03-deployment/foundation/README.md
            and docs/03-deployment/foundation/bootstrap/README.md. Tier 0 owns the reference
            execution and Proxmox control path and retains recovery inputs independently of the
            connected execution environment. An accepted external Linux execution host instead
            needs its approved route to the same API. The execution role may be boot-1 or an
            accepted existing host. The flows show only the initiators and authorized interfaces.
            Approved template publication follows preparation by the authorized owner. */
    }
    item def BootstrapInputProvenance specializes HomelabChangeFunctionalArchitecture::ArtifactReference {
        attribute revision : ScalarValues::String;
        attribute verifiedDigest[0..1] : ScalarValues::String;
        doc /* Record the actual OS/tool, repository revision or image input and its source
            acceptance. The template catalog hashes unpacked image bytes. An offline bundle
            carries a verified manifest and matching target/runtime metadata. */
    }

    abstract part def BootstrapExecutionPlacement {
        ref part executionRole : ManagementComputer;
    }
    abstract part def BootstrapWorkspaceLayout {
        ref item workspace : LocalExecutionWorkspace;
    }
    part def BootstrapSeparateFilesystem specializes BootstrapWorkspaceLayout {
        ref part disk : PlatformProductArchitecture::VirtualGuestDisk;
        doc /* Reference layout: the scsi1 workspace filesystem is mounted by its accepted UUID
            at /srv/tier0 before writing repositories, IaC state or artifact/upload staging. */
    }
    part def BootstrapExpandedLvmRoot specializes BootstrapWorkspaceLayout {
        ref part osDisk : PlatformProductArchitecture::VirtualGuestDisk;
        ref part addedPhysicalVolume[0..1] : PlatformProductArchitecture::VirtualGuestDisk;
        doc /* /srv/tier0 resides on the expanded root filesystem. Expand scsi0 or extend the
            volume group with a qualified additional disk. That disk is not a separate mount. */
    }
    part def BootstrapGuestLinux specializes PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem {
        ref part tools : ManagementComputer;
        doc /* Approved Linux execution OS, with Git, Terraform, Ansible and SSH at accepted
            revisions. Connected acquisition and a verified offline bundle remain available. */
    }
    part def ManualBootstrapVm specializes BootstrapExecutionPlacement, TemplateDerivedLinuxGuest {
        part linux : BootstrapGuestLinux :>> PlatformProductArchitecture::LinuxVirtualGuest::linux;
        part secondaryDisk[0..1] : PlatformProductArchitecture::VirtualGuestDisk;
        ref part managementNetwork : PlatformNetworkArchitecture::GuestNetworkSegment {
            port guests : PlatformNetworkArchitecture::GuestNetworkLink :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
        }
        item bootBoundary : PlatformBootIntegrity::GuestBootBoundary {
            ref part :>> PlatformBootIntegrity::GuestBootBoundary::execution =
                HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
        }
        part 'Fresh guest vTPM 2.0' : PlatformBootIntegrity::VirtualTpm {
            ref item :>> PlatformBootIntegrity::VirtualTpm::machine = ManualBootstrapVm::bootBoundary;
            doc /* Fresh clone-specific state on the VM-image storage. Retain the accepted
                vendor-signed firmware trust and the compatible EFI/vTPM recovery inputs. */
        }
        variation part workspaceLayout[0..1] : BootstrapWorkspaceLayout {
            variant part separate : BootstrapSeparateFilesystem;
            variant part expandedRoot : BootstrapExpandedLvmRoot;
        }
        connection <'HL-BOOT1-MGMT-CONNECTION'> 'Typed management attachment'
            connect nic.attachment to managementNetwork.guests;
        doc /* Tier 0 manually full-clones a tested Linux template. No linked base-disk or
            Terraform ownership is introduced. Actual host, image version, datastore, guest
            identity and accepted network parameters remain operator inputs. */
    }
    part def ApprovedExistingBootstrapHost specializes BootstrapExecutionPlacement {
        doc /* Protected existing Linux host with accepted workspace, administration, local
            recovery and the approved Proxmox API route. Retain its own deployment owner.
            It can supply the execution role without needing a Proxmox guest. */
    }

    part <'HL-BOOT1-REALIZATION'> 'Bootstrap execution host realization' {
        doc /* Design reference for the Foundation bootstrap guide. The separate filesystem is
            the illustrated manual boot-1 layout. Existing-host and expanded-root choices remain
            available. The compatible recovery set remains independently accessible. */
        variation part placement[0..1] : BootstrapExecutionPlacement {
            variant part manualVm : ManualBootstrapVm;
            variant part existingLinux : ApprovedExistingBootstrapHost;
        }
        ref part <'HL-BOOT1-VM'> 'boot-1 · manual full clone'[0..1] : ManualBootstrapVm subsets placement {
            ref item :>> sourceTemplate = 'Bootstrap execution host realization'.'Approved manual Linux template';
            ref part :>> BootstrapExecutionPlacement::executionRole = 'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH';
            part <'HL-BOOT1-OS'> 'Approved Linux execution OS' : BootstrapGuestLinux :>> ManualBootstrapVm::linux {
                ref part <'HL-BOOT1-TOOLS'> 'Git / Terraform · Ansible / SSH' : ManagementComputer :>> BootstrapGuestLinux::tools =
                    'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH';
            }
            part <'HL-BOOT1-NIC'> 'Management NIC' : PlatformProductArchitecture::ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic;
            part <'HL-BOOT1-BOOT-DISK'> 'scsi0 · OS disk' : PlatformProductArchitecture::VirtualGuestDisk
                :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk {
                doc /* This VM owns the full copy. After cloning, its installed OS starts from
                    this disk independently of the source template and its disk. */
            }
            part <'HL-BOOT1-WORKSPACE-DISK'> 'scsi1 · workspace, state and artifacts'[0..1] : PlatformProductArchitecture::VirtualGuestDisk
                :>> ManualBootstrapVm::secondaryDisk {
                doc /* The separate-filesystem path adds this data disk on the selected live
                    datastore if absent, or retains an accepted attachment and mount. On the
                    expanded LVM root path, a second disk is needed only for the selected volume
                    group extension. This attachment is independent of the template disk clone. */
            }
            ref part :>> ManualBootstrapVm::managementNetwork = PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
            ref part separateWorkspace[0..1] : BootstrapSeparateFilesystem subsets ManualBootstrapVm::workspaceLayout {
                ref part :>> BootstrapSeparateFilesystem::disk = 'scsi1 · workspace, state and artifacts';
                ref item :>> BootstrapWorkspaceLayout::workspace =
                    'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH'.'Repositories / artifacts · local inputs / state';
            }
            ref part expandedRootWorkspace[0..1] : BootstrapExpandedLvmRoot subsets ManualBootstrapVm::workspaceLayout {
                ref part :>> BootstrapExpandedLvmRoot::osDisk = 'scsi0 · OS disk';
                ref part :>> BootstrapExpandedLvmRoot::addedPhysicalVolume = 'scsi1 · workspace, state and artifacts';
                ref item :>> BootstrapWorkspaceLayout::workspace =
                    'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH'.'Repositories / artifacts · local inputs / state';
            }
        }
        ref part <'HL-BOOT1-EXISTING'> 'Approved existing Linux host'[0..1] : ApprovedExistingBootstrapHost subsets placement {
            ref part :>> BootstrapExecutionPlacement::executionRole = 'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH';
        }
        ref part <'HL-BOOT1-MGMT'> 'Host management · management' : PlatformNetworkArchitecture::GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
        ref part <'HL-BOOT1-STORAGE'> 'Qualified live VM storage' : PlatformLogicalArchitecture::GuestStorageProvider =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage';
        item <'HL-BOOT1-TEMPLATE'> 'Approved manual Linux template' : LinuxScsiTemplate {
            part <'HL-BOOT1-TEMPLATE-SCSI0'> 'Template scsi0' : VirtualGuestDisk :>> LinuxScsiTemplate::sourceDisk;
            item <'HL-BOOT1-TEMPLATE-BOOT-IMAGE'> 'Approved boot image' : PlatformProductArchitecture::ApprovedLinuxBootImage
                :>> PlatformProductArchitecture::ApprovedLinuxGuestTemplate::bootImage;
        }
        item <'HL-BOOT1-PROVENANCE'> 'Versioned tool and image provenance'[0..*] : BootstrapInputProvenance;

        dependency <'HL-BOOT1-SSH-BINDING'> 'SSH to bootstrap tools'
            from 'Foundation bootstrap reference'::'Privileged workstation · console / recovery'
            to 'boot-1 · manual full clone'::'Approved Linux execution OS'::'Git / Terraform · Ansible / SSH';
        dependency <'HL-BOOT1-API-BINDING'> 'Verified API TLS'
            from 'boot-1 · manual full clone'::'Approved Linux execution OS'::'Git / Terraform · Ansible / SSH'
            to 'Foundation bootstrap reference'::'Proxmox API · VM storage · approved templates';
        dependency <'HL-BOOT1-MGMT-ATTACHMENT'> 'Selected management attachment'
            from 'boot-1 · manual full clone'::'Management NIC' to 'Host management · management';
        dependency <'HL-BOOT1-FULL-CLONE'> 'Full-clone source'
            from 'boot-1 · manual full clone' to 'Approved manual Linux template';
        dependency <'HL-BOOT1-GUEST-BOOT'> 'Boots from the guest disk'
            from 'boot-1 · manual full clone'::'Approved Linux execution OS' to 'boot-1 · manual full clone'::'scsi0 · OS disk';
        dependency <'HL-BOOT1-GUEST-DISK-COPY'> 'Full copy of template scsi0'
            from 'boot-1 · manual full clone'::'scsi0 · OS disk' to 'Approved manual Linux template'::'Template scsi0';
        dependency <'HL-BOOT1-TEMPLATE-DISK-IMPORT'> 'Imports approved Linux image'
            from 'Approved manual Linux template'::'Template scsi0' to 'Approved manual Linux template'::'Approved boot image';
        dependency <'HL-BOOT1-OS-BACKING'> 'OS disk backing'
            from 'boot-1 · manual full clone'::'scsi0 · OS disk' to 'Qualified live VM storage';
        dependency <'HL-BOOT1-DATA-BACKING'> 'Separate attachment · add or retain'
            from 'boot-1 · manual full clone'::'scsi1 · workspace, state and artifacts' to 'Qualified live VM storage';
        dependency <'HL-BOOT1-ARTIFACT-PROVENANCE'> 'Requires approved source and revision'
            from 'Approved manual Linux template' to 'Versioned tool and image provenance';
        dependency <'HL-BOOT1-RECOVERY-PATH'> 'Independent recovery stays available'
            from 'Foundation bootstrap reference'::'Privileged workstation · console / recovery'
            to 'Foundation bootstrap reference'::'Independent recovery inputs · Bootstrap backup / state / keys';
    }

    satisfy PlatformRequirements::independentTemplateClone
        by 'Bootstrap execution host realization'.'boot-1 · manual full clone';
    verification <'HL-VC-BOOT1-CLONE'> checkBootstrapClone : PlatformVerificationCases::assessIndependentTemplateClone {
        subject guest : ManualBootstrapVm = 'Bootstrap execution host realization'.'boot-1 · manual full clone';
        doc /* Manual VM path only. Record the approved image, source VMID and disk, operator
            full-copy task, resulting disk and backing chain. Reject an unknown or linked base.
            A later catalog adoption or replacement preserves the existing boot and workspace
            disks. The existing Linux host path has no clone to assess. */
    }
    dependency <'HL-BOOT1-VERIFY-CLONE'> 'Qualify the manual VM when selected'
        from FoundationVerificationCases::assessFoundationBootstrap to checkBootstrapClone;

    verification <'HL-VC-BOOTSTRAP-RETURN'> checkBootstrapRestoration :
        HomelabRecoveryVerificationCases::assessFailureRestoration {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref item recovery : RetainedRecoveryInputs =
            'Foundation bootstrap reference'.'Independent recovery inputs · Bootstrap backup / state / keys';
        doc /* On loss of the selected execution host, restore control from independent inputs
            on the approved replacement. Check API trust, SSH and original workspace bindings
            with a single authorized writer. Check fresh independent recoverability separately.
            Apply the plan's two SLA deadlines even if all existing guest services stayed up. */
    }
    dependency <'HL-BOOTSTRAP-VERIFY-RESTORATION'>
        from FoundationVerificationCases::assessFoundationBootstrap to checkBootstrapRestoration;

    dependency <'HL-BOOT1-FOUNDATION-DETAIL'> 'Realizes either approved Foundation execution path'
        from 'Foundation bootstrap reference' to 'Bootstrap execution host realization';
    dependency <'HL-BOOT1-VERIFY-FOUNDATION'> 'Assess selected host, workspace and retained inputs'
        from FoundationVerificationCases::assessFoundationBootstrap to 'Bootstrap execution host realization';
    dependency <'HL-BOOT1-VERIFY-BOOT'> 'Assess compatible guest boot and recovery'
        from 'Bootstrap execution host realization' to PlatformBootIntegrity::assessBootIntegrity;

    dependency <'HL-FOUNDATION-REFERENCE-SCENARIO'>
        from 'Foundation bootstrap reference' to FoundationUseCases::commissionFoundation;
    dependency <'HL-FOUNDATION-REFERENCE-POLICY'>
        from 'Foundation bootstrap reference' to HomelabNetworkPolicy::networkAdmission;
}
