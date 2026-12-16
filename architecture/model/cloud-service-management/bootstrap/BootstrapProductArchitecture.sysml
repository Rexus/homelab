package BootstrapProductArchitecture {
    private import HomelabLogicalArchitecture::ManagementComputer;
    private import BootstrapLogicalArchitecture::LocalExecutionWorkspace;
    private import PlatformLogicalArchitecture::GuestStorageProvider;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;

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
        part secondaryDisk[0..1] : VirtualGuestDisk;
        ref part managementNetwork : GuestNetworkSegment {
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

    part def BootstrapExecution {
        ref part executionRole : ManagementComputer {
            item workspace : LocalExecutionWorkspace;
        }
    }

    part <'HL-BOOT1-REALIZATION'> 'Bootstrap execution host realization' : BootstrapExecution {
        ref part :>> executionRole = BootstrapLogicalArchitecture::execution.host;
        doc /* Design reference for the Foundation bootstrap guide. The separate filesystem is
            the illustrated manual boot-1 layout. Existing-host and expanded-root choices remain
            available. The compatible recovery set remains independently accessible. */
        variation part placement[0..1] : BootstrapExecutionPlacement {
            variant part manualVm : ManualBootstrapVm;
            variant part existingLinux : ApprovedExistingBootstrapHost;
        }
        ref part <'HL-BOOT1-VM'> 'boot-1 · manual full clone'[0..1] : ManualBootstrapVm subsets placement {
            ref item :>> sourceTemplate = 'Bootstrap execution host realization'.'Approved manual Linux template';
            ref part :>> BootstrapExecutionPlacement::executionRole = 'Bootstrap execution host realization'.executionRole;
            part <'HL-BOOT1-OS'> 'Approved Linux execution OS' : BootstrapGuestLinux :>> ManualBootstrapVm::linux {
                ref part <'HL-BOOT1-TOOLS'> 'Git / Terraform · Ansible / SSH' : ManagementComputer :>> BootstrapGuestLinux::tools =
                    'Bootstrap execution host realization'.executionRole;
            }
            part <'HL-BOOT1-NIC'> 'Management NIC' : ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic;
            part <'HL-BOOT1-BOOT-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk
                :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk {
                doc /* This VM owns the full copy. After cloning, its installed OS starts from
                    this disk independently of the source template and its disk. */
            }
            part <'HL-BOOT1-WORKSPACE-DISK'> 'scsi1 · workspace, state and artifacts'[0..1] : VirtualGuestDisk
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
                    'Bootstrap execution host realization'.executionRole.workspace;
            }
            ref part expandedRootWorkspace[0..1] : BootstrapExpandedLvmRoot subsets ManualBootstrapVm::workspaceLayout {
                ref part :>> BootstrapExpandedLvmRoot::osDisk = 'scsi0 · OS disk';
                ref part :>> BootstrapExpandedLvmRoot::addedPhysicalVolume = 'scsi1 · workspace, state and artifacts';
                ref item :>> BootstrapWorkspaceLayout::workspace =
                    'Bootstrap execution host realization'.executionRole.workspace;
            }
        }
        ref part <'HL-BOOT1-EXISTING'> 'Approved existing Linux host'[0..1] : ApprovedExistingBootstrapHost subsets placement {
            ref part :>> BootstrapExecutionPlacement::executionRole = 'Bootstrap execution host realization'.executionRole;
        }
        ref part <'HL-BOOT1-MGMT'> 'Host management · management' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';
        ref part <'HL-BOOT1-STORAGE'> 'Qualified live VM storage' : GuestStorageProvider =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage';
        item <'HL-BOOT1-TEMPLATE'> 'Approved manual Linux template' : LinuxScsiTemplate {
            part <'HL-BOOT1-TEMPLATE-SCSI0'> 'Template scsi0' : VirtualGuestDisk :>> LinuxScsiTemplate::sourceDisk;
            item <'HL-BOOT1-TEMPLATE-BOOT-IMAGE'> 'Approved boot image' : PlatformProductArchitecture::ApprovedLinuxBootImage
                :>> PlatformProductArchitecture::ApprovedLinuxGuestTemplate::bootImage;
        }
        item <'HL-BOOT1-PROVENANCE'> 'Versioned tool and image provenance'[0..*] : BootstrapInputProvenance;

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
    }

    satisfy PlatformRequirements::independentTemplateClone
        by 'Bootstrap execution host realization'.'boot-1 · manual full clone';
    satisfy BootstrapRequirements::qualifiedBootstrapAccess
        by 'Bootstrap execution host realization'.executionRole;
    dependency <'HL-BOOT1-VERIFY-BOOT'> 'Assess compatible guest boot and recovery'
        from 'Bootstrap execution host realization' to PlatformBootIntegrity::assessBootIntegrity;
}
