package ControlKaasTalosReference {
    private import ScalarValues::String;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformBootIntegrity::GuestFirmwareState;
    private import PlatformBootIntegrity::GuestBootBoundary;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformBootIntegrity::SignedBootComponents;
    private import PlatformBootIntegrity::EnrolledFirmwareTrust;

    doc /* Selected signed Talos reference branch in tier-0/terraform/deployments/kubernetes.
        This models the configured VM equipment and inputs. It does not record an installed site,
        an image digest, storage technology, exact host devices, a running cluster, or recovery. */

    item def SignedTalosNoCloudInputs specializes SignedBootComponents {
        attribute mediaDatastore : String;
        doc /* Approved signed NoCloud ISO and matching signed installer for the same selected
            Talos release and schematic with the QEMU agent. The repository reference leaves
            exact version and SHA-256 to acceptance. Retained template adoption is another branch. */
    }
    part def ProxmoxControlDatastore {
        attribute datastoreId : String;
        doc /* Named infrastructure reference supplied to the VM resource. A datastore ID
            does not specify a storage backend, independent disks, replication or recovery. */
    }
    part def TalosSystemVolume;
    part def TalosControlSystemDisk specializes VirtualGuestDisk {
        part 'STATE · machine configuration' : TalosSystemVolume {
            doc /* Reference selects LUKS2 with the VM's enrolled TPM policy. */
        }
        part 'EPHEMERAL · /var and etcd' : TalosSystemVolume {
            doc /* The selected Talos 1.13 profile stores etcd in its usual /var path.
                Repository encryption configuration selects this partition and STATE. */
        }
    }
    part def EtcdMemberRuntime;
    part def OvmfGuestFirmware;
    item def TalosControlGuestBootBoundary specializes GuestBootBoundary {
        ref part firmwareState : GuestFirmwareState;
    }
    part def TalosControlOperatingSystem {
        part 'etcd voting member' : EtcdMemberRuntime;
        part 'QEMU guest agent' : QemuGuestAgent;
    }

    part def <'HL-TALOS-SIGNED-CONTROL-VM-TYPE'> SignedTalosControlPlaneVm
        specializes TalosKaasMemberRealization::TalosVirtualMachine {
        part <'HL-TALOS-VM-OS'> 'Talos OS' : TalosControlOperatingSystem {
            part <'HL-TALOS-VM-ETCD'> 'etcd voting member' : EtcdMemberRuntime
                :>> TalosControlOperatingSystem::'etcd voting member';
            part <'HL-TALOS-VM-QEMU'> 'QEMU guest agent' : QemuGuestAgent
                :>> TalosControlOperatingSystem::'QEMU guest agent';
        }
        part <'HL-TALOS-VM-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic {
            port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
        }
        part <'HL-TALOS-VM-SCSI0'> 'scsi0 · system disk' : TalosControlSystemDisk {
            part <'HL-TALOS-VM-STATE'> 'STATE · machine configuration' : TalosSystemVolume
                :>> TalosControlSystemDisk::'STATE · machine configuration';
            part <'HL-TALOS-VM-EPHEMERAL'> 'EPHEMERAL · /var and etcd' : TalosSystemVolume
                :>> TalosControlSystemDisk::'EPHEMERAL · /var and etcd';
        }
        part <'HL-TALOS-VM-NOCLOUD'> 'ide2 · NoCloud seed' : VirtualGuestDisk {
            doc /* Carries node networking; protected Talos machine configuration uses its
                API rather than this disk. The selected branch supplies a static network input. */
        }
        part <'HL-TALOS-VM-FIRMWARE'> 'OVMF firmware · Q35' : OvmfGuestFirmware;
        part <'HL-TALOS-VM-EFI'> 'EFI variables disk · 4 MiB' : GuestFirmwareState {
            doc /* Per-guest setup-mode EFI disk, with pre_enrolled_keys = false.
                Acceptance needs real trust enrollment followed by enforced cold boot. */
        }
        part <'HL-TALOS-VM-TPM'> 'vTPM 2.0' : VirtualTpm {
            ref item :>> machine = SignedTalosControlPlaneVm::bootBoundary;
        }
        part <'HL-TALOS-VM-TPM-STATE'> 'vTPM state disk' : VirtualGuestDisk;
        item <'HL-TALOS-VM-TRUST'> 'Guest firmware trust' : EnrolledFirmwareTrust {
            ref item :>> machine = SignedTalosControlPlaneVm::bootBoundary;
        }
        item <'HL-TALOS-VM-BOOT-BOUNDARY'> bootBoundary : TalosControlGuestBootBoundary {
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            ref part :>> firmwareState = SignedTalosControlPlaneVm::'EFI variables disk · 4 MiB';
        }
        ref part <'HL-TALOS-VM-NETWORK'> 'Control cluster network' : GuestNetworkSegment {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-TALOS-VM-DATASTORE'> 'Live datastore · shared' : ProxmoxControlDatastore;
        ref item <'HL-TALOS-VM-MEDIA'> 'Approved Talos ISO and installer' : SignedTalosNoCloudInputs;

        connection <'HL-TALOS-VM-NETWORK-ATTACHMENT'> 'Control network attachment'
            connect 'VirtIO NIC'.attachment to 'Control cluster network'.guests;
        dependency <'HL-TALOS-VM-INSTALL'> 'Signed installation input'
            from 'OVMF firmware · Q35' to 'Approved Talos ISO and installer';
        dependency <'HL-TALOS-VM-FIRMWARE-KEYS'> 'Enforces enrolled trust'
            from 'OVMF firmware · Q35' to 'Guest firmware trust';
        dependency <'HL-TALOS-VM-EFI-BACKING'> 'Persists guest variables'
            from 'OVMF firmware · Q35' to 'EFI variables disk · 4 MiB';
        dependency <'HL-TALOS-VM-TPM-BACKING'> 'Persists unique TPM state'
            from 'vTPM 2.0' to 'vTPM state disk';
        dependency <'HL-TALOS-VM-BOOT-DISK'> 'Boots from installed disk'
            from 'Talos OS' to 'scsi0 · system disk';
        dependency <'HL-TALOS-VM-ETCD-BACKING'> 'Stores this member’s etcd data'
            from 'Talos OS'::'etcd voting member' to 'scsi0 · system disk'::'EPHEMERAL · /var and etcd';
        dependency <'HL-TALOS-VM-UNLOCK'> 'Unlocks under enrolled policy'
            from 'scsi0 · system disk' to 'vTPM 2.0';
        dependency <'HL-TALOS-VM-SEED'> 'Static networking only'
            from 'VirtIO NIC' to 'ide2 · NoCloud seed';
        dependency <'HL-TALOS-VM-DISK-STORE'> 'System disk backing'
            from 'scsi0 · system disk' to 'Live datastore · shared';
        dependency <'HL-TALOS-VM-TPM-STORE'> 'TPM state backing'
            from 'vTPM state disk' to 'Live datastore · shared';
        dependency <'HL-TALOS-VM-EFI-STORE'> 'EFI disk backing'
            from 'EFI variables disk · 4 MiB' to 'Live datastore · shared';
        dependency <'HL-TALOS-VM-SEED-STORE'> 'NoCloud drive backing'
            from 'ide2 · NoCloud seed' to 'Live datastore · shared';
    }

    item <'HL-TALOS-SIGNED-BOOT-INPUTS'> signedInstallInputs : SignedTalosNoCloudInputs {
        attribute :>> mediaDatastore = "local";
    }
    part <'HL-TALOS-REFERENCE-SHARED-STORE'> 'Starter Proxmox datastore' : ProxmoxControlDatastore {
        attribute :>> datastoreId = "shared";
        doc /* Explicit starter value passed as datastore_id, independent of the Shared
            repository's Linux storage class map and the proposed Ceph CSI/RBD service. */
    }
    dependency <'HL-TALOS-DATASTORE-PHYSICAL-BACKING'> 'Requires qualified storage backing'
        from 'Starter Proxmox datastore'
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';
    dependency <'HL-TALOS-CONTROL-NETWORK-PROVIDER'> 'Uses Proxmox guest attachment'
        from PlatformNetworkArchitecture::'Platform network plan'::'Control'::'Control cluster'
        to PlatformProductArchitecture::virtualization::'Guest attachment';

    part def StarterSignedTalosVm specializes SignedTalosControlPlaneVm {
        attribute exampleProxmoxNodeName : String;
        ref part :>> 'Control cluster network' = PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Control cluster';
        ref part :>> 'Live datastore · shared' = 'Starter Proxmox datastore';
        ref item :>> 'Approved Talos ISO and installer' = signedInstallInputs;
    }
    part <'HL-TALOS-CONTROL-STARTER'> 'Signed Control starter example' {
        ref part <'HL-CONTROL-VOTER-HA-RULE'> voterSeparation : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = HomelabLogicalArchitecture::context.homelab.'Control KaaS'.controlPlaneMemberCount;
            ref part :>> resources = ('k8ctl-1', 'k8ctl-2', 'k8ctl-3');
        }
        part <'HL-TALOS-CONTROL-VM-A'> 'k8ctl-1' : StarterSignedTalosVm {
            attribute :>> exampleProxmoxNodeName = "pve01";
        }
        part <'HL-TALOS-CONTROL-VM-B'> 'k8ctl-2' : StarterSignedTalosVm {
            attribute :>> exampleProxmoxNodeName = "pve02";
        }
        part <'HL-TALOS-CONTROL-VM-C'> 'k8ctl-3' : StarterSignedTalosVm {
            attribute :>> exampleProxmoxNodeName = "pve03";
        }
    }

    part def StarterSignedControlMember specializes HomelabLogicalArchitecture::ClusterControlPlaneMember {
        ref part signedStarterExample : StarterSignedTalosVm;
        doc /* One refinement of the existing Control control-plane role. The logical member
            remains the sole subject of its existing Proxmox and physical host allocation.
            The reference illustrates one repository implementation without selecting how a
            site's accepted topology boots or which datastore its actual members use. */
    }
    part def StarterSignedControlMemberA specializes StarterSignedControlMember {
        ref part :>> signedStarterExample = 'Signed Control starter example'.'k8ctl-1';
    }
    part def StarterSignedControlMemberB specializes StarterSignedControlMember {
        ref part :>> signedStarterExample = 'Signed Control starter example'.'k8ctl-2';
    }
    part def StarterSignedControlMemberC specializes StarterSignedControlMember {
        ref part :>> signedStarterExample = 'Signed Control starter example'.'k8ctl-3';
    }

    dependency <'HL-TALOS-VM-BOOT-OBLIGATION'> 'Design addresses signed guest boot and unlock'
        from SignedTalosControlPlaneVm to PlatformBootIntegrity::bootIntegrity;
    dependency <'HL-TALOS-VM-BOOT-ASSESSMENT'> 'Boot and unlock require native guest checks'
        from SignedTalosControlPlaneVm to PlatformBootIntegrity::assessBootIntegrity;
    dependency <'HL-TALOS-VM-QUORUM-ASSESSMENT'> 'Control member survival requires host-loss evidence'
        from StarterSignedControlMember to HomelabRecoveryVerificationCases::assessKaasHostLoss;
}
