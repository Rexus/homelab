package LocalUsbIssuerRealization {
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabCertificateEnrollment::CertificateRequest;
    private import HomelabCertificateEnrollment::SigningResult;
    private import HomelabIssuerProductArchitecture::IssuerGuestOperatingSystem;
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import HomelabUsbHsm::UsbAttachment;
    private import HomelabUsbHsm::UsbHsm;
    private import PlatformLogicalArchitecture::ServerEquipment;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    port def LocalIssuerSigning {
        inout item permittedRequest : CertificateRequest;
        inout item outcome : SigningResult;
        doc /* The authorized OpenXPKI runtime invokes the original device key
            through the selected local PKCS#11 module. The operation result
            returns to the issuer. The original private key stays in the device. */
    }

    part def UsbIssuerMiddleware;
    part def PicoHsmIssuerMiddleware specializes UsbIssuerMiddleware {
        doc /* PicoHSM uses the accepted CCID/PC/SC reader and approved PKCS#11
            module. The deployment declares the permitted reader/service identity
            and qualifies required mechanisms against the selected firmware. Its
            compatible recovery path uses independently held DKEK material. */
    }
    part def YubiHsmIssuerMiddleware specializes UsbIssuerMiddleware {
        doc /* YubiHSM 2 uses the approved SDK module, loopback-only connector and
            scoped authentication key. Its compatible recovery path uses original
            wrapped objects and wrapping material under a separate authority. */
    }
    part def LocalUsbIssuerProvider {
        port issuer : LocalIssuerSigning;
        port usb : UsbAttachment;
    }
    part def IndependentUsbIssuerRecovery {
        doc /* Independently hold authorized vendor-compatible key-recovery material
            and the accepted public-key identity, together with separately retained
            issuer configuration, data, history and credentials. Establish whether
            the chosen key allows wrapped recovery before relying on same-key
            replacement. PicoHSM and YubiHSM recovery formats are distinct.
            No routine runtime link or offline-root access follows from custody. */
    }

    part <'HL-LOCAL-USB-ISSUER'> 'Single local USB issuer' {
        ref part <'HL-LOCAL-USB-ISSUER-VM'> 'ca-1 issuer VM' : LinuxVirtualGuest =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1';
        ref part <'HL-LOCAL-USB-ISSUER-OS'> 'Debian 12 issuer OS' : IssuerGuestOperatingSystem =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS';
        ref part <'HL-LOCAL-USB-ISSUER-SERVICE'> 'OpenXPKI issuer' : OpenXPKIIssuer =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI' {
            port keyOperations : LocalIssuerSigning;
        }
        ref part <'HL-LOCAL-USB-ISSUER-STATE'> 'scsi1 · Issuer data disk' : VirtualGuestDisk =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'scsi1 · Issuer data disk';
        ref part <'HL-LOCAL-USB-ISSUER-KEY-ROLE'> 'Accepted issuer key provider' : KeyProtection =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'Accepted issuer key provider';
        ref part <'HL-LOCAL-USB-ISSUER-NODE'> 'Selected Proxmox node' : ServerEquipment {
            doc /* The existing foundation guest placement and Proxmox resource
                mapping identify the physical node and approved device. Site values
                are supplied from IaC. The attachment constrains guest mobility. */
        }
        part <'HL-LOCAL-USB-ISSUER-PROVIDER'> 'Local PKCS#11 provider' : LocalUsbIssuerProvider {
            port issuer : LocalIssuerSigning :>> LocalUsbIssuerProvider::issuer;
            port usb : UsbAttachment :>> LocalUsbIssuerProvider::usb;
            variation part supportedDeviceProfile[1] : UsbIssuerMiddleware {
                variant part picoHsm : PicoHsmIssuerMiddleware;
                variant part yubiHsm2 : YubiHsmIssuerMiddleware;
            }
        }
        ref part <'HL-LOCAL-USB-ISSUER-TOKEN'> 'One attached USB HSM' : UsbHsm {
            port usb : UsbAttachment :>> UsbHsm::usb;
        }
        part <'HL-LOCAL-USB-ISSUER-CUSTODY'> 'Independent offline recovery' : IndependentUsbIssuerRecovery;

        connection <'HL-LOCAL-USB-ISSUER-OPERATION'> 'Authorized local key operation'
            connect 'OpenXPKI issuer'.keyOperations to 'Local PKCS#11 provider'.issuer;
        connection <'HL-LOCAL-USB-ISSUER-ATTACHMENT'> 'USB passthrough to the mapped token'
            connect 'Local PKCS#11 provider'.usb to 'One attached USB HSM'.usb;
        allocation <'HL-LOCAL-USB-ISSUER-INSTALL'> 'Installed on existing Debian'
            allocate 'Local PKCS#11 provider' to 'Debian 12 issuer OS';
        allocation <'HL-LOCAL-USB-ISSUER-PLACEMENT'> 'Issuer stays on the selected node'
            allocate 'ca-1 issuer VM' to 'Selected Proxmox node';
        allocation <'HL-LOCAL-USB-ISSUER-KEY-PROVIDER'> 'Local hardware custody option'
            allocate 'Accepted issuer key provider' to 'One attached USB HSM';
        dependency <'HL-LOCAL-USB-ISSUER-MAPPING'> 'Node owns physical USB mapping'
            from 'One attached USB HSM' to 'Selected Proxmox node';
        dependency <'HL-LOCAL-USB-ISSUER-KEY-RESTORE'> 'Original key and wrapping custody'
            from 'One attached USB HSM' to 'Independent offline recovery';
        dependency <'HL-LOCAL-USB-ISSUER-STATE-RESTORE'> 'Restore original issuer state'
            from 'scsi1 · Issuer data disk' to 'Independent offline recovery';
        doc /* Optional Stage 2 step 1d profile. The existing ca-1 stays in the
            foundation root and uses one physically mapped token. Host or device
            loss interrupts signing until authorized recovery. No provider VM,
            automatic failover, key replication or site product selection is implied.
            This hardware-protected key stays outside the issuer VM disks. */
    }

    verification def <'HL-VC-LOCAL-USB-ISSUER'> assessLocalUsbIssuer {
        subject realization = 'Single local USB issuer';
        objective { doc /* Demonstrate the selected local USB binding, authorized
            use and independently recoverable original issuer identity. */ }
        doc Method /* Planned. Check the foundation plan for the original ca-1,
            node, one approved USB mapping and no unintended disk or guest
            replacement. Verify the selected non-root issuer identity can reach
            only the accepted device, and that exact token/key identity and the
            original public fingerprint match the accepted signer policy. Use
            isolated evidence for lost host or token and separately verify role
            authorization, selected recovery mechanism, original issuer state
            and original-key issuance before accepting the replacement path. */
    }
    dependency <'HL-LOCAL-USB-ISSUER-ISSUANCE-ASSESSMENT'> 'Uses existing issuance verification criteria'
        from assessLocalUsbIssuer to HomelabCertificateEnrollment::assessCertificateEnrollment;
}
