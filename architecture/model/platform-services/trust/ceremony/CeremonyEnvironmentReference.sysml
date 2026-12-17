package CeremonyEnvironmentReference {
    private import Parts::Part;
    private import BootstrapProductArchitecture::ManualBootstrapVm;
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabUsbHsm::UsbAttachment;
    private import HomelabUsbHsm::UsbHsm;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::ProxmoxVirtualization;

    item def PublicCeremonyImage {
        doc /* Versioned public Debian image, accepted public ORCA kit and selected device
            tools. Its separately reviewed artifacts are the ISO digest, package inventory
            and build receipt. Original CA state, HSM state, passwords and recovery secrets
            remain outside its build, acceptance and handoff. */
    }
    port def PublicCeremonyImageOutput { out item image[0..1] : PublicCeremonyImage; }
    port def PublicCeremonyImageInput { in item image[0..1] : PublicCeremonyImage; }

    part def ConnectedCeremonyBuilder specializes TemplateDerivedLinuxGuest {
        port buildResult : PublicCeremonyImageOutput;
    }
    part def PublicCeremonyImageHandoff {
        port candidate : PublicCeremonyImageInput;
        port accepted : PublicCeremonyImageOutput;
        doc /* Retrieve reviewed inputs from the builder and accept the exact compatible ISO
            only after receipt, digest and disposable-media rehearsal checks. This pattern
            supplies approved tools to separate local consoles. It is not a network route to
            either console, an input of custody media, or a commissioning result. */
    }
    part def LocalCeremonyLiveRole {
        port tools : PublicCeremonyImageInput;
        doc /* The accepted ISO supplies the OS and tools. Starting a disposable RAM session
            gives neither HSM nor root-signing permission. The selected local console uses
            its own custody inputs. Shutting down discards the writable overlay only. */
    }
    part def HsmAdministrationRole specializes LocalCeremonyLiveRole {
        port usb : UsbAttachment;
    }
    part def OfflineRootCeremonyRole specializes LocalCeremonyLiveRole;

    part def CeremonyConsoleProfile {
        ref part administration : HsmAdministrationRole = 'Ceremony environment reference'.'HSM administration session';
        ref part rootCeremony : OfflineRootCeremonyRole = 'Ceremony environment reference'.'Separate offline ORCA session';
    }
    part def PhysicalConsoleProfile specializes CeremonyConsoleProfile {
        doc /* Preferred custody route. Use qualified separate hardware and local media.
            Existing boot-1 fallback applies only to restricted online-issuer device
            commissioning, never to the offline root role. */
    }
    part def ProxmoxConsoleProfile specializes CeremonyConsoleProfile {
        ref part host : ProxmoxVirtualization = PlatformProductArchitecture::virtualization;
        part 'cadm-1' : Part {
            doc /* Administration VM as a separate, optional console-only ISO session.
                Explicitly accept hypervisor and administrator trust and the site's actual
                USB mapping. No guest NIC, persistent guest OS disk, cloud-init or agent. */
        }
        ref part 'orca-1'[0..1] : Part = HomelabOfflineCertificateAuthority::'ORCA original-state custody'.'Optional orca-1 ISO session';
        allocation <'HL-CEREMONY-ENV-PROFILE-ADMIN'> allocate administration to 'cadm-1';
        allocation <'HL-CEREMONY-ENV-PROFILE-ORCA'> allocate rootCeremony to 'orca-1';
        doc /* Optional and independently authorized. Keep the two separate sessions stopped
            during provisioning. Hardware assignments and acceptance belong to the owning IaC
            and reviewed procedure. This reference sets no node, disk, device or credentials. */
    }

    part <'HL-CEREMONY-ENVIRONMENT'> 'Ceremony environment reference' {
        ref part <'HL-CEREMONY-ENV-BOOTSTRAP'> 'boot-1 · approved bootstrap'[0..1] : ManualBootstrapVm =
            BootstrapProductArchitecture::'Bootstrap execution host realization'.'boot-1 · manual full clone';
        ref part <'HL-CEREMONY-ENV-MGMT-NET'> 'Host management network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        part <'HL-CEREMONY-ENV-BUILDER'> 'cbuild-1 · public image builder' : ConnectedCeremonyBuilder {
            attribute tier : TierKind = TierKind::tier0;
            doc /* Tier 0 reference uses the approved Debian template and a managed guest on
                the management attachment. An approved external Debian builder is also
                supported. Exact VM, network and tool inputs remain in the builder configuration. */
        }
        part <'HL-CEREMONY-ENV-ACCEPT-IMAGE'> 'Public ISO review and handoff' : PublicCeremonyImageHandoff;
        part <'HL-CEREMONY-ENV-ADMIN'> 'HSM administration session' : HsmAdministrationRole;
        part <'HL-CEREMONY-ENV-ORCA'> 'Separate offline ORCA session' : OfflineRootCeremonyRole;
        ref part <'HL-CEREMONY-ENV-USB-TOKEN'> 'Selected USB HSM' : UsbHsm {
            doc /* The authorized device identity remains open until commissioning and
                readback. Its device contract governs issuer/application key custody
                separately from the ORCA root signing key. */
        }
        ref part <'HL-CEREMONY-ENV-DEVICE-CUSTODY'> 'Independent device recovery custody' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody' {
            doc /* The applicable device-native backup and separate recovery authority.
                Backup method depends on selected provider and key purpose. This reference
                does not identify it with the original root's age archive or access authority. */
        }
        ref part <'HL-CEREMONY-ENV-WORKING'> 'Encrypted root work volume' : Part =
            HomelabOfflineCertificateAuthority::'ORCA original-state custody'.'Encrypted working volume';
        ref part <'HL-CEREMONY-ENV-ROOT-BACKUP'> 'Independent encrypted CA backup' : Part =
            HomelabOfflineCertificateAuthority::'ORCA original-state custody'.'Independent backup media';
        part <'HL-CEREMONY-ENV-TRANSFER'> 'Separate public transfer media' {
            doc /* Approved CSR, signed certificates, CRLs or approved public tools only.
                Verify the physical work, transfer and backup devices are separate. */
        }

        variation part <'HL-CEREMONY-ENV-PROFILE'> 'Local execution profile'[0..1] : CeremonyConsoleProfile {
            variant part <'HL-CEREMONY-ENV-PHYSICAL'> 'Preferred physical consoles' : PhysicalConsoleProfile;
            variant part <'HL-CEREMONY-ENV-VM'> 'Optional Proxmox consoles' : ProxmoxConsoleProfile;
        }

        dependency <'HL-CEREMONY-ENV-PROVISION'> 'Requires controlled bootstrap provisioning'
            from 'cbuild-1 · public image builder' to 'boot-1 · approved bootstrap';
        connection <'HL-CEREMONY-ENV-ATTACHMENT'> 'Connected builder network'
            connect 'cbuild-1 · public image builder'.nic.attachment to 'Host management network'.guests;
        flow <'HL-CEREMONY-ENV-REVIEW'> 'Public ISO and build receipt'
            from 'cbuild-1 · public image builder'.buildResult.image to 'Public ISO review and handoff'.candidate.image;
        flow <'HL-CEREMONY-ENV-ADMIN-IMAGE'> 'Accepted public ISO for administration'
            from 'Public ISO review and handoff'.accepted.image to 'HSM administration session'.tools.image;
        flow <'HL-CEREMONY-ENV-ORCA-IMAGE'> 'Accepted public ISO by local media'
            from 'Public ISO review and handoff'.accepted.image to 'Separate offline ORCA session'.tools.image;
        connection <'HL-CEREMONY-ENV-HSM-ATTACHMENT'> 'Authorized local USB attachment'
            connect 'HSM administration session'.usb to 'Selected USB HSM'.usb;
        dependency <'HL-CEREMONY-ENV-USB-PROVIDER-CONTRACT'> 'Uses the USB provider device contract'
            from 'Selected USB HSM' to HomelabUsbHsm::'Pinned provider member'::'Local USB HSM';
        dependency <'HL-CEREMONY-ENV-HSM-RECOVERY'> 'Uses independent device recovery'
            from 'Selected USB HSM' to 'Independent device recovery custody';
        dependency <'HL-CEREMONY-ENV-ORCA-WORKING'> 'Opens original root state'
            from 'Separate offline ORCA session' to 'Encrypted root work volume';
        dependency <'HL-CEREMONY-ENV-ORCA-TRANSFER'> 'Uses separate public transfer medium'
            from 'Separate offline ORCA session' to 'Separate public transfer media';
        dependency <'HL-CEREMONY-ENV-ORCA-BACKUP'> 'Retains compatible encrypted archive'
            from 'Separate offline ORCA session' to 'Independent encrypted CA backup';

        doc Provenance /* See Stage 02 ceremony-environment Actions 2–8 and 10 and Tier 0
            terraform/deployments/{ceremony-build,ceremony}, ansible/roles/ceremony_image
            and ansible/roles/ceremony_power. The example uses separate named VM sessions.
            Profile, media, mappings, exact digests and accepted site state remain outside
            the reference. Reusing an image preserves the original signing/backup roles. */
    }

    verification def <'HL-VC-CEREMONY-ENVIRONMENT'> assessCeremonyEnvironment {
        subject environment : Part = 'Ceremony environment reference';
        objective { doc /* Check public-only image custody and compatibility, separate local
            roles, and the same original state after a disposable session closes. */ }
        doc Method /* Planned. Check the reviewed public build receipt, ISO digest and
            disposable rehearsals. Verify physical separation, approved device scope and
            lack of a routed ORCA network. If the optional VM profile is used, inspect its
            accepted host, VM devices and media mappings and reject a persistent OS disk,
            NIC or confused media role. Compare original root identity and retained history
            across shutdown and a later compatible image. Observe independently retained
            root and device recovery material without capturing its payload. */
    }

    dependency <'HL-CEREMONY-ENV-ORCA-CASE'> 'Uses original-state recovery boundaries'
        from assessCeremonyEnvironment to HomelabOfflineCertificateAuthority::assessOrcaOriginalStateRecovery;
    dependency <'HL-CEREMONY-ENV-SIGNING-CASE'> 'Uses existing root ceremony boundary criteria'
        from assessCeremonyEnvironment to HomelabOfflineCertificateAuthority::assessSubordinateCeremony;
}
