package SoftwareIssuerKeyRealization {
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabCertificateEnrollment::CertificateRequest;
    private import HomelabCertificateEnrollment::SigningResult;
    private import HomelabIssuerProductArchitecture::IssuerGuestOperatingSystem;
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import ScalarValues::Boolean;
    private import ScalarValues::String;

    port def LocalIssuerKeyOperation {
        inout item permittedRequest : CertificateRequest;
        inout item outcome : SigningResult;
        doc /* The authorized OpenXPKI runtime invokes the key through the local
            OpenSSL PKCS#11 engine. The configured application PIN enables the
            permitted key operation. Private key material does not return. */
    }

    part def SoftHsm2Provider specializes KeyProtection {
        port issuer : LocalIssuerKeyOperation;
        doc /* Stage 2 step 1a installs the supported native PKCS#11 provider and
            engine in the Debian 12 amd64 issuer guest. The approved signer policy
            selects the exact native library and key URI. This software runs under
            the issuer guest's compromise boundary and provides no hardware isolation. */
    }

    part def OriginalSoftwareToken {
        doc /* Original token directory and signing key, with the public identity record
            and any pending-initialization marker. The approved mount and paths come
            from the issuer role. Default locations are /srv/openxpki/softhsm2/tokens
            and /srv/openxpki/softhsm2/identity.json on the separate issuer data disk.
            A blank token, changed public identity or unresolved partial initialization
            cannot substitute for the original token. */
    }

    part def ExistingEncryptedPemProvider specializes KeyProtection {
        doc /* Separate retained issuer profile. OpenXPKI uses its accepted encrypted PEM
            key file and its original key passphrase. The approved logical issuer backup
            can carry that encrypted key file. Selecting the SoftHSM2 option never
            converts, rotates or supersedes an established PEM issuer. */
    }

    part def IndependentStoppedIssuerBackup {
        doc /* Encrypted off-host custody independent of the source cluster, containing the
            stopped complete VM and all disks, including the original token, record, provider
            configuration, issuer database/history and original policy. Include EFI and TPM
            state as applicable. A logical issuer archive excludes the SoftHSM2 token, even
            when it is a useful additional copy of application state. */
    }

    part def IndependentSoftwareTokenPinCustody {
        doc /* Keep the application PIN for signing and security-officer PIN for token
            administration separately recoverable from the off-host backup. Only authorized
            recovery may obtain the original PINs. The model records no credential values.
            This custody function is outside the runtime and distinct from the offline root. */
    }

    item def SoftwareTokenPublicIdentity {
        attribute serial : String;
        attribute spkiSha256 : String;
        attribute keyUri : String;
        doc /* Record the token serial, SHA-256 of SubjectPublicKeyInfo and the exact
            PKCS#11 URI including its token, serial and key object identity.
            This record carries public attributes only. */
    }

    calc def <'HL-CALC-SOFT-ISSUER-IDENTITY'> matchAcceptedSoftwareToken {
        in expectedSerial : String;
        in expectedSpkiSha256 : String;
        in expectedKeyUri : String;
        in observedSerial : String;
        in observedSpkiSha256 : String;
        in observedKeyUri : String;
        return exactMatch : Boolean =
            expectedSerial != "" and expectedSpkiSha256 != "" and expectedKeyUri != ""
            and expectedSerial == observedSerial
            and expectedSpkiSha256 == observedSpkiSha256
            and expectedKeyUri == observedKeyUri;
        doc /* Compare the complete independently retained public record with an inspection
            of the original restored provider. Identity equality is one acceptance criterion.
            Policy binding and signing with the original key still need observed evidence. */
    }

    item def SoftwareIssuerRecoveryAssessment {
        ref item expectedIdentity : SoftwareTokenPublicIdentity;
        ref item restoredIdentity : SoftwareTokenPublicIdentity;
        attribute independentlyHeldInputsRecovered : Boolean;
        attribute completeIsolatedRestoreObserved : Boolean;
        attribute inactiveProviderBindingVerified : Boolean;
        attribute originalKeyIssuanceDemonstrated : Boolean;
        attribute acceptable : Boolean = matchAcceptedSoftwareToken(
            expectedIdentity.serial, expectedIdentity.spkiSha256, expectedIdentity.keyUri,
            restoredIdentity.serial, restoredIdentity.spkiSha256, restoredIdentity.keyUri)
            and independentlyHeldInputsRecovered and completeIsolatedRestoreObserved
            and inactiveProviderBindingVerified and originalKeyIssuanceDemonstrated;
        doc /* Observations from a controlled restoration of the selected software-token
            profile. This type carries the criteria and establishes no observed result. */
    }

    part <'HL-SOFT-ISSUER-REFERENCE'> 'Software issuer key profiles' {
        ref part <'HL-SOFT-ISSUER-VM'> 'Existing ca-1' : LinuxVirtualGuest =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1';
        ref part <'HL-SOFT-ISSUER-DEBIAN'> 'Debian 12 issuer OS' : IssuerGuestOperatingSystem =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS';
        ref part <'HL-SOFT-ISSUER-OPENXPKI'> 'OpenXPKI issuer' : OpenXPKIIssuer =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI' {
            port softwareKeyOperations : LocalIssuerKeyOperation;
        }
        ref part <'HL-SOFT-ISSUER-DISK'> 'scsi1 · Issuer data disk' : VirtualGuestDisk =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'scsi1 · Issuer data disk';
        ref part <'HL-SOFT-ISSUER-KEY-ROLE'> 'Accepted issuer key provider' : KeyProtection =
            HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'Accepted issuer key provider';

        part <'HL-SOFT-ISSUER-PROVIDER'> 'SoftHSM2 · Local PKCS#11' : SoftHsm2Provider {
            port issuer : LocalIssuerKeyOperation :>> SoftHsm2Provider::issuer;
        }
        part <'HL-SOFT-ISSUER-TOKEN'> 'Original token and signing key' : OriginalSoftwareToken;
        part <'HL-SOFT-ISSUER-PEM'> 'Existing encrypted PEM key' : ExistingEncryptedPemProvider;
        part <'HL-SOFT-ISSUER-BACKUP'> 'Stopped full-VM archive' : IndependentStoppedIssuerBackup;
        part <'HL-SOFT-ISSUER-PINS'> 'Independent PIN custody' : IndependentSoftwareTokenPinCustody;

        variation part <'HL-SOFT-ISSUER-PROFILE'> 'Software signing profile'[1] : KeyProtection {
            variant 'SoftHSM2 · Local PKCS#11';
            variant 'Existing encrypted PEM key';
            doc /* Exclusive choice within this comparison of software profiles. Hardware
                issuer profiles are outside this variation. No site choice is asserted. */
        }

        connection <'HL-SOFT-ISSUER-SIGN'> 'Authorized local key operation'
            connect 'OpenXPKI issuer'.softwareKeyOperations to 'SoftHSM2 · Local PKCS#11'.issuer;
        allocation <'HL-SOFT-ISSUER-PLACEMENT'> 'Installed on existing Debian'
            allocate 'SoftHSM2 · Local PKCS#11' to 'Debian 12 issuer OS';
        allocation <'HL-SOFT-ISSUER-TOKEN-DISK'> 'Original token stored on scsi1'
            allocate 'Original token and signing key' to 'scsi1 · Issuer data disk';
        allocation <'HL-SOFT-ISSUER-SELECT-PROVIDER'> 'Selected software key provider'
            allocate 'Accepted issuer key provider' to 'Software signing profile';
        dependency <'HL-SOFT-ISSUER-USE-TOKEN'> 'Uses original token'
            from 'SoftHSM2 · Local PKCS#11' to 'Original token and signing key';
        dependency <'HL-SOFT-ISSUER-USE-PEM'> 'Uses file key if PEM profile'
            from 'OpenXPKI issuer' to 'Existing encrypted PEM key';
        dependency <'HL-SOFT-ISSUER-RESTORE-VM'> 'Restore VM and every disk'
            from 'Existing ca-1' to 'Stopped full-VM archive';
        dependency <'HL-SOFT-ISSUER-RESTORE-TOKEN'> 'Restore original token files'
            from 'scsi1 · Issuer data disk' to 'Stopped full-VM archive';
        dependency <'HL-SOFT-ISSUER-ORIGINAL-PINS'> 'Original PINs for recovery'
            from 'Original token and signing key' to 'Independent PIN custody';

        doc /* Scoped alternatives for the same key-provider role. An issuer selects one
            accepted signer profile. Fresh automated PEM and optional SoftHSM2 PKCS#11 routes
            remain available, and existing PEM custody is preserved. The SoftHSM2 route
            applies to the selected fresh Stage 2 online issuer and its later like-for-like
            recovery. This reference neither selects it for every deployment nor establishes
            a hardware provider, migration route, or active standby. Restore in isolation
            with issuance stopped. Activate only after original identity and issuance qualify. */
    }

    verification def <'HL-VC-SOFT-ISSUER-IDENTITY'> assessSoftwareIssuerKey {
        subject realization = 'Software issuer key profiles';
        objective { doc /* Demonstrate that the selected SoftHSM2 profile retains its original
            identity, authorized access and signing behavior across the documented recovery. */ }
        doc Method /* Planned. Inspect the supported Debian and mounted issuer disk,
            role bindings and immutable crypto policy. Under the original identity use
            the application PIN privately, verify public sign/verify and record serial,
            SPKI SHA-256 and exact key URI. Restore all disks from independent off-host
            custody into isolation with issuance stopped. Run read-only inspection, use
            matchAcceptedSoftwareToken against the independently retained identity and
            prove the original issuer binding and issuance before recovery can be accepted. */
        doc Refusal /* Exercise a missing or partial token, wrong credential or changed
            serial, SPKI or URI. Refuse binding and issuance, preserve original files and
            recover the accepted identity. An application-only archive cannot pass this
            restore. Qualification of the alternate PEM route and hardware isolation
            remains outside this case. */
    }
    dependency <'HL-SOFT-ISSUER-ISSUANCE-ASSESSMENT'> 'Uses existing issuance verification criteria'
        from assessSoftwareIssuerKey to HomelabCertificateEnrollment::assessCertificateEnrollment;
    dependency <'HL-SOFT-ISSUER-RESTORE-CRITERIA'> 'Uses recorded original identity and accepted restore findings'
        from assessSoftwareIssuerKey to SoftwareIssuerRecoveryAssessment;
}
