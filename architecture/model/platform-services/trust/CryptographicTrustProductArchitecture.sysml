package CryptographicTrustProductArchitecture {
    private import HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
    private import HomelabIssuerProductArchitecture::'Original infrastructure issuer recovery';
    private import HomelabOfflineCertificateAuthority::PublicCeremonyReturn;
    private import HomelabInfrastructureTrustChain::infrastructureTrustChain;
    private import HomelabRuntimeTrust::runtimeTrust;
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabIssuerProductArchitecture::IssuerPublicWebEndpoint;
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import HomelabCertificateEnrollment::CertificateEnrollmentOutcome;
    private import HomelabCertificateEnrollment::IssuedCertificate;
    private import HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
    private import CryptographicTrustLogicalArchitecture::RevocationFinding;
    private import HomelabIssuerProductArchitecture::OriginalIssuerRecoverySet;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;

    doc /* Stage 2 selects the infrastructure authority in the Trust service. The issuer
        product owns the guest, services, ports, allocations and recovery set. The ceremony
        owns the offline transfer. This selection brings those same occurrences together
        for an authorized application. Directory, application-local and lab authorities
        retain their own scopes. See docs/deployment/stage-02-trust/README.md. */

    part <'HL-TRUST-SOLUTION'> 'Certificate authority solution' {
        ref part <'HL-TRUST-APP'> 'Enrolled application' : ApplicationService =
            runtimeTrust.'Service TLS endpoint'.application;
        ref part <'HL-TRUST-CLIENT'> 'Relying party' : ExternalClients =
            CryptographicTrustLogicalArchitecture::relyingParty;
        ref part <'HL-TRUST-CA'> 'OpenXPKI issuer' : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        ref part <'HL-TRUST-APACHE'> 'Apache certificates and CRLs'
            : IssuerPublicWebEndpoint =
                'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'Apache public-object endpoint';
        ref part <'HL-TRUST-CA-VM'> 'ca-1' : TemplateDerivedLinuxGuest =
            'Infrastructure issuer reference'.'ca-1';
        ref part <'HL-TRUST-CRYPTO-NET'> 'Cryptographic services' : GuestNetworkSegment =
            'Infrastructure issuer reference'.'Cryptographic services';
        ref part <'HL-TRUST-LOCAL-DISKS'> 'Local OS and data storage' : LocalGuestDiskService =
            'Infrastructure issuer reference'.'Proxmox local guest disks';
        ref part <'HL-TRUST-PVE'> 'Proxmox execution' : ProxmoxVirtualization =
            'Infrastructure issuer reference'.'Proxmox virtual execution';
        ref part <'HL-TRUST-ORCA'> 'Offline root CA (ORCA)' : RecoveryCustody =
            HomelabOfflineCertificateAuthority::ceremony.'Offline root CA (ORCA)';
        ref item <'HL-TRUST-RETURN'> 'Approved public chain'[0..1] : PublicCeremonyReturn =
            infrastructureTrustChain.'Accepted public subordinate and root';
        ref item <'HL-TRUST-RECOVERY'> 'Original issuer recovery set'
            : OriginalIssuerRecoverySet =
                'Original infrastructure issuer recovery'.'Compatible original issuer recovery inputs';
        ref part <'HL-TRUST-SIGNER'> 'One issuer key provider' : KeyProtection =
            'Infrastructure issuer reference'.'Accepted issuer key provider';

        variation part <'HL-TRUST-SIGNING-CHOICE'> 'Issuer signing path'[1] {
            variant SoftwareIssuerKeyRealization::'Software issuer key profiles'::'Software signing profile';
            variant LocalUsbIssuerRealization::'Single local USB issuer'::'One attached USB HSM';
            variant HomelabHsmAccess::remoteAccessExample;
            variant NetworkHsmIssuerRealization::'Network HSM issuer alternative'::'Private HSM appliance'::'Authorized issuer partition';
            doc /* Step 1 selects one provider path. Software distinguishes a fresh
                SoftHSM2 token from an existing approved encrypted key file. Remote USB
                requires separate qualification of a pinned endpoint for this issuer.
                Neither a second endpoint nor an available device proves key continuity. */
        }
        allocation <'HL-TRUST-KEY-SELECTION'> allocate 'One issuer key provider' to 'Issuer signing path';
        dependency <'HL-TRUST-ACTIVATION-TARGET'> from CryptographicTrustFunctionalArchitecture::assessActivation
            to 'OpenXPKI issuer';
        dependency <'HL-TRUST-ENROLL'> 'Authorized enrollment' from 'Enrolled application' to 'OpenXPKI issuer';
        dependency <'HL-TRUST-PEER'> 'Check installed leaf' from 'Relying party' to 'Enrolled application';
        dependency <'HL-TRUST-READ'> 'Read public objects' from 'Relying party' to 'Apache certificates and CRLs';
        dependency <'HL-TRUST-PUBLISH'> 'Signed public objects' from 'Apache certificates and CRLs' to 'OpenXPKI issuer';
        dependency <'HL-TRUST-CA-CHAIN'> 'Check before activation' from 'OpenXPKI issuer' to 'Approved public chain';
        dependency <'HL-TRUST-CA-ROOT'> 'Offline signature' from 'Approved public chain' to 'Offline root CA (ORCA)';
        dependency <'HL-TRUST-CA-KEY'> 'Original signing key' from 'OpenXPKI issuer' to 'One issuer key provider';
        dependency <'HL-TRUST-CA-RESTORE'> 'Restore issuer state' from 'OpenXPKI issuer' to 'Original issuer recovery set';
        dependency <'HL-TRUST-CA-HOST'> 'Dedicated guest' from 'OpenXPKI issuer' to 'ca-1';
        dependency <'HL-TRUST-CA-NETWORK'> 'Prepared VNet' from 'ca-1' to 'Cryptographic services';
        dependency <'HL-TRUST-CA-STORAGE'> 'Separate disks' from 'ca-1' to 'Local OS and data storage';
        dependency <'HL-TRUST-CA-EXECUTION'> 'Guest runtime' from 'ca-1' to 'Proxmox execution';
        doc /* Dependencies summarize necessary inputs. Enrollment, the signed public
            return, routine CA and CRL publication, and TLS use retain their own typed
            transfers. No online path to ORCA or implied network permission exists.
            The independent recovery set is required for restoration, never for a
            routine signature or TLS connection. */
    }

    part <'HL-CERT-LIFECYCLE'> 'Certificate lifecycle' {
        ref part <'HL-CERT-APP'> 'Service endpoint' : Parts::Part = runtimeTrust.'Service TLS endpoint';
        ref part <'HL-CERT-LOG'> 'Logging producer' : Parts::Part =
            HomelabCertificateEnrollment::'Logging certificate deployment through the infrastructure issuer'.
                'Enrolled logging producer scope';
        ref part <'HL-CERT-ISSUER'> 'OpenXPKI' : OpenXPKIIssuer = 'Certificate authority solution'.'OpenXPKI issuer';
        ref item <'HL-CERT-RESULT'> 'Enrollment outcome' : CertificateEnrollmentOutcome =
            runtimeTrust.enrollmentOutcome;
        ref item <'HL-CERT-LEAF'> 'Issued leaf and chain'[0..1] : IssuedCertificate =
            runtimeTrust.deliveredCertificate;
        ref part <'HL-CERT-CLIENT'> 'Enforcing client' : ExternalClients = 'Certificate authority solution'.'Relying party';
        ref part <'HL-CERT-WEB'> 'Public distribution' : IssuerPublicWebEndpoint =
            'Certificate authority solution'.'Apache certificates and CRLs';
        ref item <'HL-CERT-CRL'> 'Signed issuer CRL'[0..*] : SignedCertificateRevocationList =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI'.issuerCrlSupply.objects;
        ref item <'HL-CERT-STATUS'> 'Revocation evidence'[0..1] : RevocationFinding;

        dependency <'HL-CERT-APP-LEAF'> 'Install or renew' from 'Service endpoint' to 'Issued leaf and chain';
        dependency <'HL-CERT-LEAF-RESULT'> 'Issued only' from 'Issued leaf and chain' to 'Enrollment outcome';
        dependency <'HL-CERT-RESULT-ISSUER'> 'Approved scope' from 'Enrollment outcome' to 'OpenXPKI';
        dependency <'HL-CERT-LOG-ISSUER'> 'Separate workflow' from 'Logging producer' to 'OpenXPKI';
        dependency <'HL-CERT-CLIENT-APP'> 'Verify peer' from 'Enforcing client' to 'Service endpoint';
        dependency <'HL-CERT-CLIENT-WEB'> 'Read trust objects' from 'Enforcing client' to 'Public distribution';
        dependency <'HL-CERT-WEB-CRL'> 'Publish' from 'Public distribution' to 'Signed issuer CRL';
        dependency <'HL-CERT-CRL-ISSUER'> 'Sign issuer CRL' from 'Signed issuer CRL' to 'OpenXPKI';
        dependency <'HL-CERT-CLIENT-STATUS'> 'Reject revoked leaf' from 'Enforcing client' to 'Revocation evidence';
        dependency <'HL-CERT-STATUS-CRL'> 'Check exact serial' from 'Revocation evidence' to 'Signed issuer CRL';

        action <'HL-FN-CERT-REVOKE'> checkRevocation : CryptographicTrustFunctionalArchitecture::AssessRevocation {
            in item :>> finding = 'Certificate lifecycle'::'Revocation evidence';
            in item :>> signedLists = 'Certificate lifecycle'::'Signed issuer CRL';
            in item :>> received = CryptographicTrustLogicalArchitecture::relyingParty.publicMaterial.objects;
            ref part :>> verifier = 'Certificate lifecycle'::'Enforcing client';
        }
        doc /* One service enrollment or renewal and a separate revocation trial. The
            logging producer uses its own client profile, controller and approvals.
            No leaf, workflow or private key is shared between these consumers. */
    }

    private import ProtectedLoggingRequirements::SensitiveOperation;
    part <'HL-OP-ISSUER'> issuerOperations {
        item <'HL-OP-ISSUE'> 'Issue or renew a certificate' : SensitiveOperation {
            attribute :>> producer = "ca-1";
            attribute :>> kind = "issuer.issue";
            attribute :>> decision = "issued";
            attribute :>> withdrawal = false;
            attribute :>> ingressPaths = ("enrollment", "renewal", "administrator");
        }
        dependency <'HL-OP-ISSUE-OWNER'> from 'Issue or renew a certificate' to 'Certificate authority solution'::'OpenXPKI issuer';
        item <'HL-OP-REVOKE'> 'Revoke a certificate' : SensitiveOperation {
            attribute :>> producer = "ca-1";
            attribute :>> kind = "issuer.revoke";
            attribute :>> decision = "revoked";
            attribute :>> withdrawal = true;
            attribute :>> ingressPaths = ("workflow", "administrator");
        }
        dependency <'HL-OP-REVOKE-OWNER'> from 'Revoke a certificate' to 'Certificate authority solution'::'OpenXPKI issuer';
        ref item operations : SensitiveOperation[1..*] ordered nonunique = (
            'Issue or renew a certificate',
            'Revoke a certificate');
        perform action review : ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOperations {
            in item :>> selected = issuerOperations.operations;
        }
        perform action trial : CryptographicTrustFunctionalArchitecture::ReviewIssuerReceipt {
            in item :>> selected = issuerOperations.operations;
        }
        doc /* The issuer workflow owns the terminal serial, generation, disposition
            and original event. Renewals are new issuance operations. A submitted CSR,
            signed leaf on disk, CRL download or client log cannot attest this commit.
            Select the guarded realm and database together. Enrollment, renewal and
            administrator requests share the same workflow check. Alternate writers
            must be disabled or independently qualified. Site evidence remains open. */
    }
    dependency <'HL-OP-ISSUER-CONTRACT'> from issuerOperations
        to CryptographicTrustRequirements::issuerReceipts;
    dependency <'HL-OP-ISSUER-AUTHORITY'> 'Independent receipt' from issuerOperations
        to ProtectedLoggingProductArchitecture::'Independent receipt authority';
    dependency <'HL-OP-ISSUER-REVIEW'> from issuerOperations::review
        to ProtectedLoggingFunctionalArchitecture::reviewReceipt;
    ref part issuerProducer : HomelabTrustAndEvidenceContracts::EvidenceProducerContract =
        'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'Receipt service';
    dependency from issuerOperations::trial to issuerOperations::review;
    dependency from issuerOperations::trial to 'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'OpenXPKI'::'Workflow release check';
    dependency from issuerOperations::trial to issuerProducer;
    allocation <'HL-OP-CA-GATE'> allocate ProtectedLoggingLogicalArchitecture::acknowledgingService
        to issuerProducer;
    flow <'HL-OP-CA-SEND'> from issuerProducer.submissions.records
        to ProtectedLoggingProductArchitecture::'Independent receipt authority'.members.linux.gateway.submitted.records;
    flow <'HL-OP-CA-REPLY'> from ProtectedLoggingProductArchitecture::'Independent receipt authority'.members.linux.gateway.accepted.receipts
        to issuerProducer.receipts.receipts;
    dependency from issuerOperations::review to issuerProducer;
    dependency from CryptographicTrustVerificationCases::assessIssuerReceipts to issuerOperations::review;

    item <'HL-TRUST-EVENTS'> 'Issuer lifecycle evidence' : ProtectedLoggingRequirements::ProtectedEventScope {
        ref part :>> stream = 'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'Log forwarder'.'ca-1-audit';
        attribute :>> eventKinds = ("openxpki.issue", "openxpki.renew", "openxpki.revoke");
        doc /* Correlate each sanitized application audit line to the issuer's private
            workflow outcome. Keep local history through Stage 2 and a receiver outage.
            Confirm the enrolled file and rotation before claiming any protected interval.
            The ca-1 OS journal and the issuer's own TLS enrollment cannot attest issuance. */
    }
    dependency <'HL-TRUST-EVENT-OWNER'> from 'Issuer lifecycle evidence' to 'Certificate authority solution'::'OpenXPKI issuer';
    dependency <'HL-TRUST-EVENT-PATH'> from 'Issuer lifecycle evidence' to ProtectedLoggingProductArchitecture::'Issuer evidence path';
    dependency <'HL-TRUST-EVENT-RULE'> from 'Issuer lifecycle evidence' to CryptographicTrustRequirements::issuerEvents;
    satisfy CryptographicTrustRequirements::issuerEvents by CryptographicTrustLogicalArchitecture::issuer {
        doc /* Design allocation only. Verify each outcome against the installed appender
            and the protected original before accepting coverage. */
    }
    satisfy CryptographicTrustRequirements::independentIssuer by CryptographicTrustLogicalArchitecture::issuer {
        doc /* The dedicated guest retains the original signing binding, database and
            local startup inputs. The ceremony returns only the approved public chain.
            Activation, independent access, retained records and recovery require the
            selected site's evidence. This assertion describes the intended design. */
    }
}
