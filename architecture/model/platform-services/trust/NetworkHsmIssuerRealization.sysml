package NetworkHsmIssuerRealization {
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabCertificateEnrollment::CertificateRequest;
    private import HomelabCertificateEnrollment::SigningResult;
    private import HomelabIssuerProductArchitecture::IssuerGuestOperatingSystem;
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::RecoveryCustody;

    port def IssuerKeyOperation {
        inout item permittedRequest : CertificateRequest;
        inout item outcome : SigningResult;
        doc /* The issuer admits the request and selects its accepted original signing key.
            The client uses its own permitted provider session. Only the result returns. */
    }

    port def EnrolledVendorPartitionSession {
        inout item permittedRequest : CertificateRequest;
        inout item outcome : SigningResult;
        doc /* The accepted vendor client uses its enrolled identity and authenticated
            transport for the selected token/partition. Partition policy authorizes the
            original key and operation. Neither the issuer role nor a permitted route alone
            grants an operation or administration. Transport and mechanism choices remain
            site-selected. Private key material does not return over this interface. */
    }

    part def VendorPkcs11Client {
        port issuer : IssuerKeyOperation;
        port appliance : EnrolledVendorPartitionSession;
        doc /* Approved native client and OpenSSL PKCS#11 engine on the existing issuer OS.
            The package and exact library, native trust/configuration, enrolled client
            files and independently recorded token serial remain deployment inputs. */
    }

    part def RestrictedIssuerPartition specializes KeyProtection {
        port enrolledClient : EnrolledVendorPartitionSession;
        doc /* Controls the original issuer key under its independently enrolled partition.
            An authenticated client only gets approved operations. Key provenance and
            approved public identity are assessed separately from token discovery. */
    }

    part def PrivateNetworkHsmAppliance {
        part partition : RestrictedIssuerPartition;
        doc /* An independently commissioned hardware provider with vendor-specific partition
            and management policy. Management plane, hardware placement and transport
            endpoints remain site inputs and do not follow from the issuer's guest network. */
    }

    part def VendorHaCandidate {
        doc /* An optional compatible member or compatible partition under the selected
            vendor mechanism. Enable and accept it only after verifying product support,
            synchronization, exact key identity, failure domains and surviving operation. */
    }

    part <'HL-NETWORK-HSM-REFERENCE'> 'Network HSM issuer alternative' {
        ref part <'HL-NETWORK-HSM-ISSUER'> 'ca-1 · OpenXPKI' : OpenXPKIIssuer =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI' {
            port keyOperations : IssuerKeyOperation;
        }
        ref part <'HL-NETWORK-HSM-RUNTIME'> 'Existing Debian issuer OS' : IssuerGuestOperatingSystem =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS';
        ref part <'HL-NETWORK-HSM-KEY-ROLE'> 'Accepted issuer key provider' : KeyProtection =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'Accepted issuer key provider';
        part <'HL-NETWORK-HSM-CLIENT'> 'Vendor PKCS#11 client' : VendorPkcs11Client {
            port issuer : IssuerKeyOperation :>> VendorPkcs11Client::issuer;
            port appliance : EnrolledVendorPartitionSession :>> VendorPkcs11Client::appliance;
        }
        part <'HL-NETWORK-HSM-APPLIANCE'> 'Private HSM appliance' : PrivateNetworkHsmAppliance {
            part <'HL-NETWORK-HSM-PARTITION'> 'Authorized issuer partition' : RestrictedIssuerPartition
                :>> PrivateNetworkHsmAppliance::partition {
                port enrolledClient : EnrolledVendorPartitionSession :>> RestrictedIssuerPartition::enrolledClient;
            }
        }
        part <'HL-NETWORK-HSM-HA-OPTION'> 'Optional vendor HA members'[0..*] : VendorHaCandidate;
        ref part <'HL-NETWORK-HSM-ADMIN'> 'Separate appliance administration' : Administrator {
            doc /* Tier 0 governance for platform keys. Vendor-qualified appliance and partition
                enrollment and administration use separate authority from routine invocation.
                The option requires no new online access to the root ceremony. */
        }
        ref part <'HL-NETWORK-HSM-CUSTODY'> 'Independent offline recovery' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody';

        connection <'HL-NETWORK-HSM-ISSUER-SESSION'> 'Key operation and result'
            connect 'ca-1 · OpenXPKI'.keyOperations to 'Vendor PKCS#11 client'.issuer;
        connection <'HL-NETWORK-HSM-PARTITION-SESSION'> 'Authenticated vendor transport'
            connect 'Vendor PKCS#11 client'.appliance to 'Private HSM appliance'.'Authorized issuer partition'.enrolledClient;
        allocation <'HL-NETWORK-HSM-CLIENT-PLACEMENT'> 'Installed on the existing runtime' allocate
            'Vendor PKCS#11 client' to 'Existing Debian issuer OS';
        allocation <'HL-NETWORK-HSM-PROVIDER-OPTION'> 'Conditional provider realization' allocate
            'Accepted issuer key provider' to 'Private HSM appliance'.'Authorized issuer partition';
        dependency <'HL-NETWORK-HSM-ENROLLMENT'> 'Independent enrollment and policy'
            from 'Private HSM appliance' to 'Separate appliance administration';
        dependency <'HL-NETWORK-HSM-ORIGINAL-RECOVERY'> 'Retained original-key recovery'
            from 'Private HSM appliance'::'Authorized issuer partition' to 'Independent offline recovery';

        doc /* Optional Stage 2 alternative. The guide and IaC cover native client setup
            and inactive-issuer binding. Appliance provisioning, partition creation,
            entitlement, vendor enrollment, vendor HA and original-key restore still
            require separate qualification. The runtime keeps its original issuer and
            database state. Independent recovery custody retains supported wrapping/backup
            and domain material without an online path to the root or private key export.
            No site product, key, credential, port, membership or qualification is selected here. */
    }

    verification def <'HL-VC-NETWORK-HSM-ISSUER'> assessNetworkHsmIssuer {
        subject realization = 'Network HSM issuer alternative';
        objective { doc /* Qualify the provider option before it supplies an issuer key. */ }
        doc Method /* Planned. Record the approved product, firmware/client release, exact
            mechanisms, independently recorded partition and approved original public key.
            Use the repository client/serial and inactive-issuer checks. Verify disposable
            sign/verify and refusal for wrong partition, key, client or permitted operation.
            Confirm issuer startup/issuance and independent restoration of both authority
            state and original provider key. For selected HA, check actual member loss,
            client reconnect, surviving original-key identity and recovery. Public serial
            discovery or multiple compatible members alone establishes none of these. */
    }
    dependency <'HL-NETWORK-HSM-ISSUER-ENROLLMENT-VERIFICATION'> 'Uses existing issuance verification criteria'
        from assessNetworkHsmIssuer to HomelabCertificateEnrollment::assessCertificateEnrollment;
}
