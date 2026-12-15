package HomelabVmidCutoverReference {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformBootIntegrity::BootStateRecoverySet;

    doc /* Manual, same-host QEMU VMID change using a stopped full clone and copied attached
        disks, from docs/05-operations/01-hosting/change-vmid.md. Original-volume reassignment
        and fresh IaC recreation are separate choices. This reference assigns no site VM,
        host, VMID, writer, or verification result. */

    item def RecordedGuestNetworkConfiguration {
        doc /* Complete original netN interface settings, including model, MAC, bridge,
            VLAN and options. Preserve NIC configuration on the replacement. Compare VM
            firewall policy separately and account for guest initialization and DHCP identities. */
    }

    part def CutoverQemuGuest {
        attribute vmid : Integer;
        ref part host : ProxmoxHostRuntime;
        part attachedDisks[1..*] : VirtualGuestDisk;
        ref item nicSettings : RecordedGuestNetworkConfiguration;
        doc /* QEMU guest in the manual cutover. Attached disks cover the checks applicable
            to this guest, including EFI, initialization, TPM and data volumes where present.
            No Linux, VirtIO, or fresh guest identity is assumed. */
    }

    item def ReplacementStartupInspection {
        attribute sourceStopped : Boolean;
        attribute replacementStopped : Boolean;
        attribute copiedDisksVerified : Boolean;
        attribute completeNicSettingsVerified : Boolean;
        attribute permitsStartup : Boolean = ReplacementStartupGate(
            sourceStopped, replacementStopped, copiedDisksVerified, completeNicSettingsVerified);
        doc /* Observations from manual checks. This describes the accepted startup decision,
            not an automated Terraform or Proxmox gate or an observed pass. */
    }

    constraint def <'HL-VMID-START-PRECONDITIONS'> ReplacementStartupGate {
        in attribute sourceStopped : Boolean;
        in attribute replacementStopped : Boolean;
        in attribute copiedDisksVerified : Boolean;
        in attribute completeNicSettingsVerified : Boolean;
        sourceStopped and replacementStopped and copiedDisksVerified and completeNicSettingsVerified
    }

    part <'HL-VMID-CUTOVER'> 'Same-host VMID cutover' {
        ref part <'HL-VMID-ORIGINAL-HOST'> 'Selected original Proxmox host' : ProxmoxHostRuntime;
        ref part <'HL-VMID-PHYSICAL-SERVER'> 'Physical server for the selected host'
            : PlatformLogicalArchitecture::ServerEquipment {
            doc /* One site's same-host selection. The server and datastore are
                not identified. Shared or host-local disk backing is a site choice. */
        }
        ref item <'HL-VMID-PREBOOT-CHECKS'> 'Pre-start inspection evidence' : ReplacementStartupInspection {
            doc /* Both VMs stopped, expected copied disks verified, and complete NIC settings match. */
        }
        ref item <'HL-VMID-RECORDED-NICS'> 'Recorded original NIC settings' : RecordedGuestNetworkConfiguration;
        ref item <'HL-VMID-BOOT-STATE'> 'Original TPM-bound boot state'[0..1] : BootStateRecoverySet {
            doc /* When enrolled, preserve the original TPM/EFI state with the compatible
                OS and relevant data disks. Never start both instances of the same
                machine identity. Validate trusted boot and enrolled unlock after cutover. */
        }
        ref part <'HL-VMID-ORIGINAL-VM'> 'Stopped original VM' : CutoverQemuGuest {
            ref part :>> host = 'Same-host VMID cutover'::'Selected original Proxmox host';
            ref item :>> nicSettings = 'Same-host VMID cutover'::'Recorded original NIC settings';
            part <'HL-VMID-ORIGINAL-DISKS'> 'Current attached disks'[1..*] : VirtualGuestDisk
                :>> CutoverQemuGuest::attachedDisks;
            doc /* Quiesce service and scheduled writers, retain backups and configuration,
                then stop the original VM. Keep it stopped and available for controlled rollback. */
        }
        part <'HL-VMID-REPLACEMENT-VM'> 'Replacement VM' : CutoverQemuGuest {
            ref part :>> host = 'Same-host VMID cutover'::'Selected original Proxmox host';
            ref item :>> nicSettings = 'Same-host VMID cutover'::'Recorded original NIC settings';
            part <'HL-VMID-COPIED-DISKS'> 'Independent copied disks'[1..*] : VirtualGuestDisk
                :>> CutoverQemuGuest::attachedDisks;
            doc /* Use the approved free VMID, remain stopped with automatic boot disabled
                until the original is stopped and copied disks plus complete NIC settings
                are checked. Snapshot history and detached volumes are outside this full
                clone. Restored NIC settings preserve the network identity of this guest. */
        }
        part <'HL-VMID-OWNER-HANDOFF'> 'Owning tier acceptance and handoff' {
            doc /* Verify boot, identity, data and service before resuming the approved tier writer. For a
                Terraform-managed VM, rebind the same logical resource in the original state
                root to the already-created replacement. Review a fresh plan for unintended
                creation, destruction or disk replacement. Manual ownership updates records
                without importing a VM resource. Before rollback, stop the replacement and
                restore the old binding.
                Review any writes made on the replacement before returning to retained disks. */
        }
        assert constraint <'HL-VMID-DISTINCT-IDENTIFIERS'> {
            'Stopped original VM'.vmid != 'Replacement VM'.vmid
        }
        dependency <'HL-VMID-COPY-DISKS'> 'Full-clone copy while source is stopped'
            from 'Replacement VM'::'Independent copied disks' to 'Stopped original VM'::'Current attached disks';
        dependency <'HL-VMID-REAPPLY-NICS'> 'Restores complete NIC settings before boot'
            from 'Replacement VM' to 'Recorded original NIC settings';
        dependency <'HL-VMID-PRESERVE-BOOT'> 'Preserves required TPM and EFI state'
            from 'Replacement VM' to 'Original TPM-bound boot state';
        dependency <'HL-VMID-VERIFY-REPLACEMENT'> 'Accepts the verified replacement'
            from 'Owning tier acceptance and handoff' to 'Replacement VM';
        dependency <'HL-VMID-USES-START-GATE'> 'Startup requires accepted inspection'
            from 'Replacement VM' to 'Pre-start inspection evidence';
        dependency <'HL-VMID-PREBOOT-CRITERIA'> 'Uses stopped-source startup gate'
            from 'Pre-start inspection evidence' to ReplacementStartupGate;
        dependency <'HL-VMID-RECORD-ORIGINAL-NICS'> 'Records original NIC settings'
            from 'Recorded original NIC settings' to 'Stopped original VM';
        dependency <'HL-VMID-ORIGINAL-HOSTING'> 'Uses the selected Proxmox host'
            from 'Stopped original VM' to 'Selected original Proxmox host';
        dependency <'HL-VMID-REPLACEMENT-HOSTING'> 'Uses the same Proxmox host'
            from 'Replacement VM' to 'Selected original Proxmox host';
        allocation <'HL-VMID-HOST-PHYSICAL-BACKING'> allocate 'Selected original Proxmox host'
            to 'Physical server for the selected host';
    }

    dependency <'HL-VMID-USES-CHANGE-AUTHORITY'> 'Uses existing protected change authority'
        from 'Same-host VMID cutover' to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-VMID-RELATES-DELEGATED-LIFECYCLE'> 'Manual Tier 0 VM lifecycle reference'
        from 'Same-host VMID cutover' to PlatformLogicalArchitecture::'Delegated provisioning';
    dependency <'HL-VMID-USES-STATE-CUSTODY'> 'Uses existing state owner and scoped writer'
        from 'Same-host VMID cutover'::'Owning tier acceptance and handoff'
        to HomelabSystemSpecification::changeStateCustody;

    verification def <'HL-VC-VMID-CUTOVER'> assessVmidCutover {
        subject cutover = 'Same-host VMID cutover';
        objective { doc /* Planned isolated assessment of a single-identity full-clone cutover. */ }
        doc /* Verify the original and selected unused VMID, stopped source, independent copies
            of all expected attached disks, unchanged complete NIC settings and conditional
            original TPM/EFI identity with accepted boot and unlock. Check restored service
            and state before any writer resumes. For a managed fixture verify the same address
            and original owner state plus a fresh plan with no unplanned replacement.
            Try a running source or unequal NIC record, then withhold startup; rehearse rollback
            with the replacement stopped and original writer scope restored. Original data,
            physical assignment, site downtime and acceptance require observed evidence. */
    }
    dependency <'HL-VMID-VERIFY-STATE-CUSTODY'> 'Uses change-state verification criteria'
        from assessVmidCutover to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-VMID-VERIFY-BOOT-CONTINUITY'> 'Uses boot-integrity verification where applicable'
        from assessVmidCutover to PlatformBootIntegrity::assessBootIntegrity;
}
