package PlatformGuestTemplates {
    private import PlatformProductArchitecture::ApprovedLinuxGuestTemplate;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::ApprovedLinuxBootImage;
    private import PlatformProductArchitecture::ApprovedLinuxOsImageContent;
    private import PlatformProductArchitecture::LinuxCloneDeviceDefaults;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::QemuGuestAgentPackage;

    doc /* Tier 0 owns this reusable managed Linux profile. It is the common design behind
        the two Software Intake selections. The catalog resolves the actual approved revision,
        VMID and source node for each deployment. Different approved revisions can coexist.
        Other OS families and profiles require their own qualification. */
    item def <'HL-MANAGED-LINUX-TEMPLATE'> ManagedLinuxTemplate specializes LinuxScsiTemplate {
        item <'HL-MANAGED-LINUX-IMAGE'> 'Approved boot image' : ApprovedLinuxBootImage
            :>> ApprovedLinuxGuestTemplate::bootImage {
            item <'HL-MANAGED-LINUX-CONTENTS'> 'Linux OS contents' : ApprovedLinuxOsImageContent
                :>> ApprovedLinuxBootImage::osContent {
                item <'HL-MANAGED-LINUX-PACKAGE'> 'QEMU guest-agent package' : QemuGuestAgentPackage;
            }
        }
        part <'HL-MANAGED-LINUX-SOURCE-DISK'> 'Template scsi0' : VirtualGuestDisk :>> LinuxScsiTemplate::sourceDisk;
        item <'HL-MANAGED-LINUX-DEFAULTS'> 'Initial NIC and CloudInit defaults' : LinuxCloneDeviceDefaults
            :>> ApprovedLinuxGuestTemplate::deviceDefaults;
        dependency <'HL-MANAGED-LINUX-IMPORT'> 'Image import' from 'Template scsi0' to 'Approved boot image';
        doc /* The stopped source contains the approved OS and installed integration package.
            Verify image digest, required protected settings and device defaults. Exclude guest
            identities, populated TPM state, credentials, site addresses and workload state.
            Deployment chooses storage, NIC attachment and per-machine initialization.
            Sources: tier-0/terraform/modules/proxmox_templates/main.tf and
            tier-0/ansible/roles/template_refresh/tasks/main.yml. */
    }

    item <'HL-PLATFORM-MANAGED-LINUX'> 'Approved managed Linux template' : ManagedLinuxTemplate;
    dependency <'HL-MANAGED-LINUX-PUBLICATION'> 'Published by Tier 0'
        from 'Approved managed Linux template' to HomelabChangeFunctionalArchitecture::publishPlatformBaseline;
    dependency <'HL-MANAGED-LINUX-REUSE'> 'Selected profile'
        from ManagedLinuxTemplate to HomelabSystemSpecification::reusableGuestTemplates;

    part def <'HL-MANAGED-LINUX-OS'> ManagedLinuxGuestOperatingSystem specializes ProxmoxLinuxGuestOperatingSystem {
        part <'HL-MANAGED-LINUX-AGENT'> 'QEMU guest agent'[1] : QemuGuestAgent
            :>> ProxmoxLinuxGuestOperatingSystem::'QEMU guest agent';
        doc /* Every guest owns a separate running agent in its own OS. The template supplies
            the installed package. A separately enabled VM channel and a successful response
            are required to qualify management. The generic Proxmox OS keeps its optional agent. */
    }
    dependency <'HL-MANAGED-LINUX-INSTALL'> 'Installed from image'
        from ManagedLinuxGuestOperatingSystem::'QEMU guest agent'
        to ManagedLinuxTemplate::'Approved boot image'::'Linux OS contents'::'QEMU guest-agent package';
    part def <'HL-MANAGED-LINUX-VM'> ManagedLinuxGuest specializes PlatformProductArchitecture::TemplateDerivedLinuxGuest {
        ref item :>> sourceTemplate = 'Approved managed Linux template';
        part <'HL-MANAGED-LINUX-GUEST-OS'> linux : ManagedLinuxGuestOperatingSystem
            :>> PlatformProductArchitecture::LinuxVirtualGuest::linux;
        part <'HL-MANAGED-LINUX-CHANNEL'> 'Proxmox QEMU channel' : PlatformProductArchitecture::ProxmoxQemuAgentChannel {
            attribute :>> enabled = true;
        }
        dependency <'HL-MANAGED-LINUX-CHANNEL-USE'> 'Needs an enabled channel'
            from linux::'QEMU guest agent' to 'Proxmox QEMU channel';
    }
    dependency <'HL-MANAGED-LINUX-PROVISION'> 'Full clone'
        from ManagedLinuxGuest to 'Approved managed Linux template';
}
