package PlatformGuestTemplates {
    private import PlatformProductArchitecture::ApprovedLinuxGuestTemplate;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::ApprovedLinuxBootImage;
    private import PlatformProductArchitecture::ApprovedLinuxOsImageContent;
    private import PlatformProductArchitecture::LinuxCloneDeviceDefaults;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformProductArchitecture::CephFsImportStore;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::QemuGuestAgentPackage;
    private import PlatformLogicalArchitecture::TemplateRevision;
    private import PlatformFunctionalArchitecture::QualifyTemplate;
    private import PlatformFunctionalArchitecture::QualifiedTemplatePublication;
    private import PlatformFunctionalArchitecture::TemplateGuestProvisioning;
    private import HomelabChangeFunctionalArchitecture::RefuseChange;
    private import HomelabChangeFunctionalArchitecture::CandidateArtifact;

    doc /* Tier 0 owns this reusable managed Linux profile for independent full clones.
        The catalog resolves the actual approved revision,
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
            :>> ApprovedLinuxGuestTemplate::deviceDefaults {
            ref part initialNetwork : PlatformProductArchitecture::ProxmoxSdnVNet =
                PlatformProductArchitecture::'Aligned guest SDN'.Control.'VM administration VNet';
            doc /* Tier 0 prepares the template NIC on admin. Each full clone selects
                its own network independently before its first start. */
        }
        dependency <'HL-MANAGED-LINUX-IMPORT'> 'Image import' from 'Template scsi0' to 'Approved boot image';
        doc /* The stopped source contains the approved OS and installed integration package.
            Verify image digest, required protected settings and device defaults. Exclude guest
            identities, populated TPM state, credentials, site addresses and workload state.
            Deployment chooses storage, NIC attachment and per-machine initialization.
            Sources: tier-0/terraform/modules/proxmox_templates/main.tf and
            tier-0/ansible/roles/template_refresh/tasks/main.yml. */
    }

    item <'HL-PLATFORM-MANAGED-LINUX'> 'Approved managed Linux template' : ManagedLinuxTemplate;
    ref part <'HL-TEMPLATE-IMAGE-STORE'> 'Template imports' : CephFsImportStore;
    bind 'Template imports' = FourHostMaintenance::templateImports;
    dependency <'HL-TEMPLATE-IMPORT-STORE'> 'Stage image' from
        ManagedLinuxTemplate::'Approved boot image' to 'Template imports';
    dependency <'HL-TEMPLATE-DISK-STORE'> 'Template disk class' from
        ManagedLinuxTemplate::'Template scsi0' to PlatformProductArchitecture::defaultVmDisks;
    doc TemplateStorage /* Tier 0 stages the approved image as Import content before building
        scsi0. The starter selects the shared class for the template disk. Review explicit
        build overrides separately. A full clone has its own disk and does not read the
        staging file during operation. The local Import fallback is a publication choice. */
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

    item <'HL-LINUX-CANDIDATE'> 'Applied template candidate' : CandidateArtifact {
        doc /* tier-0/scripts/proxmox-templates.sh prepares a stopped candidate. Bind
            the actual image digest, applied plan, VMID and profile. A shared catalog
            entry is discovery metadata and conveys no production permission. */
    }
    action <'HL-LINUX-QUALIFY'> 'Qualify independent clone' : QualifyTemplate {
        in item :>> candidate = 'Applied template candidate';
    }
    action <'HL-LINUX-RELEASE'> 'Publish approved revision' : QualifiedTemplatePublication {
        ref action :>> trial = 'Qualify independent clone';
        doc /* Tier 0 records an immutable revision and active approval in the protected
            registry through tier-0/scripts/lib/template_baseline.py. Prefer a new source ID
            for a successor. Replacing a source disk requires a separate authorized operation
            and invalidation before mutation. Keep the prior records for existing guests. */
    }
    ref action <'HL-LINUX-REFUSE'> 'Withhold publication' : RefuseChange =
        'Publish approved revision'.refuse;
    ref item <'HL-LINUX-ACTIVE'> 'Active revision'[0..1] : TemplateRevision =
        'Publish approved revision'.published;
    ref action <'HL-LINUX-SELECT'> 'Select for new VM' : TemplateGuestProvisioning =
        PlatformFunctionalArchitecture::provisionTemplateGuest;
    ref part <'HL-LINUX-RETAIN'> 'Existing full clone' : ManagedLinuxGuest {
        doc /* Bind this role to the guest under review. Its own birth revision stays
            available when Tier 0 publishes a successor for later guests. */
    }
    ref item <'HL-LINUX-HISTORY'> 'Retained provenance' : TemplateRevision =
        'Existing full clone'.birthRevision;
    dependency <'HL-LINUX-TRIAL'> 'Exact inputs' from 'Qualify independent clone' to 'Applied template candidate';
    dependency <'HL-LINUX-ACCEPT'> 'Qualified' from 'Publish approved revision' to 'Qualify independent clone';
    dependency <'HL-LINUX-DENY'> 'Failed check' from 'Withhold publication' to 'Qualify independent clone';
    dependency <'HL-LINUX-ACTIVATE'> 'Committed' from 'Active revision' to 'Publish approved revision';
    dependency <'HL-LINUX-CONSUME'> 'Match approval' from 'Select for new VM' to 'Active revision';
    dependency <'HL-LINUX-RECORD'> 'Version record' from 'Retained provenance' to 'Publish approved revision' {
        doc /* The publication that supplied this guest can predate today's active selection.
            A successor never rebinds the guest or replaces its copy of scsi0. */
    }
    dependency <'HL-LINUX-ORIGIN'> 'Origin only' from 'Existing full clone' to 'Retained provenance';
    dependency <'HL-LINUX-PROFILE'> from 'Applied template candidate' to ManagedLinuxTemplate;
    dependency <'HL-LINUX-PUBLICATION-SCOPE'> from 'Publish approved revision'
        to HomelabChangeUseCases::publishPlatformBaseline;
    allocation <'HL-LINUX-QUALIFIER'> allocate 'Qualify independent clone'
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-LINUX-PUBLISHER'> allocate 'Publish approved revision'
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
}
