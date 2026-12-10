package HomelabRuntimeTrust {
    private import HomelabCertificateEnrollment::CertificateEnrollmentOutcome;
    private import HomelabCertificateEnrollment::EnrollmentDisposition;
    private import HomelabCertificateEnrollment::IssuedCertificate;
    private import HomelabServiceAccess::PublishedServiceAccess;
    private import HomelabServiceAccess::ServiceRequest;
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabLogicalArchitecture::RecoveryCustody;

    doc /* The service-trust row of docs/08-reference/diagrams/boot-integrity-key-protection.svg.
        This reference connects the existing enrollment result to the serving endpoint and
        client peer checks. It selects no installed service, issuer key provider or TLS termination
        placement. Boot admission, enrolled TPM unlock and independent machine recovery remain
        with PlatformBootIntegrity. They do not authenticate a service peer or authorize access.
        The Service TLS endpoint represents an accepted application listener. When deployment
        terminates TLS at the public edge and opens a separate backend channel, qualify each peer.
        A qualified HSM is one issuer key provider. Ordinary TLS verifies the service's leaf key;
        the routine operation does not require the issuer key provider or the offline root.
        This reference follows an accepted enrollment result into service. Certificate retention
        or recovery after a failed renewal stays with the endpoint and enrollment procedure. */

    item def ServiceCertificateInstallation {
        ref item leafAndChain : IssuedCertificate;
        attribute approvedEndpointMatches : ScalarValues::Boolean;
        attribute localPrivateKeyMatches : ScalarValues::Boolean;
        attribute accepted : ScalarValues::Boolean = approvedEndpointMatches and localPrivateKeyMatches;
        doc /* Install the accepted leaf and chain at the endpoint that actually terminates TLS.
            Keep the leaf private key at its authorized owner. Installation does not issue another
            certificate or move the issuer signing key to the service. */
    }
    item def TlsEndpointSession {
        ref item request : ServiceRequest;
        attribute endpointIdentity : ScalarValues::String;
        attribute sessionIdentity : ScalarValues::String;
        doc /* One named endpoint and one TLS session for the correlated protected request.
            The expected scope comes from the admitted route and initiating client session.
            An observation identifies the endpoint and session actually verified by the client.
            These identities are correlation data and contain no credentials. */
    }
    item def PresentedServiceIdentity {
        ref item installation : ServiceCertificateInstallation;
        ref item session : TlsEndpointSession;
        doc /* The endpoint presents its installed identity and demonstrates possession of the
            corresponding leaf private key. The remote peer observes the TLS identity evidence,
            never the private key or the endpoint's internal installation record. */
    }
    item def TlsPeerFinding {
        ref item presentation : PresentedServiceIdentity;
        attribute requestedNameMatches : ScalarValues::Boolean;
        attribute proofOfPossessionVerified : ScalarValues::Boolean;
        attribute chainAndValidityAccepted : ScalarValues::Boolean;
        attribute requiredRevocationStatusAccepted : ScalarValues::Boolean;
        attribute accepted : ScalarValues::Boolean = requestedNameMatches and
            proofOfPossessionVerified and chainAndValidityAccepted and requiredRevocationStatusAccepted;
        doc /* Apply the client's accepted trust roots, expected service identity and applicable
            revocation policy. With a refused peer do not proceed with protected service use.
            Peer acceptance authorizes neither a logged-in identity nor a service operation. */
    }
    action def AssessLeafInstallation {
        in item delivered[0..1] : IssuedCertificate;
        out item result[0..1] : ServiceCertificateInstallation;
        bind result.leafAndChain = delivered;
        doc /* Qualify the exact enrollment result before it can become the active identity.
            In the absence of an issued leaf, there is no candidate installation result. */
    }
    action def VerifyServicePeer {
        in item presentation[0..1] : PresentedServiceIdentity;
        out item finding[0..1] : TlsPeerFinding;
        bind finding.presentation = presentation;
    }

    port def LeafDelivery { out item certificate[0..1] : IssuedCertificate; }
    port def LeafInstallation { in item certificate[0..1] : IssuedCertificate; }
    port def ServiceTlsIdentity { out item evidence[0..1] : PresentedServiceIdentity; }
    port def ClientTlsIdentity { in item evidence[0..1] : PresentedServiceIdentity; }

    part <'HL-RUNTIME-TRUST'> runtimeTrust {
        ref item accessRequest : ServiceRequest;
        ref item expectedTlsSession[0..1] : TlsEndpointSession {
            doc /* This scope is obtained independently of the observed peer evidence. Its
                absence in the scoped TLS path leaves the operation refused. */
        }
        ref item enrollmentOutcome : CertificateEnrollmentOutcome =
            HomelabCertificateEnrollment::certificateEnrollment.outcome;
        ref item deliveredCertificate[0..1] : IssuedCertificate =
            if enrollmentOutcome.disposition == EnrollmentDisposition::issued ?
                enrollmentOutcome.certificate else null;
        ref part <'HL-RUNTIME-TRUST-CLIENT'> Client : ExternalClients =
            HomelabLogicalArchitecture::context.Clients {
            port peerIdentity : ClientTlsIdentity;
        }
        part <'HL-RUNTIME-TRUST-SERVICE'> 'Service TLS endpoint' {
            ref part application : ApplicationService =
                HomelabLogicalArchitecture::context.homelab.Applications;
            port enrollment : LeafInstallation;
            port peerIdentity : ServiceTlsIdentity;
            action assessInstallation : AssessLeafInstallation;
            bind assessInstallation.delivered = enrollment.certificate;
            ref item activeIdentity[0..1] : ServiceCertificateInstallation =
                if SequenceFunctions::size(assessInstallation.result) == 1 ?
                    (if assessInstallation.result.accepted ? assessInstallation.result else null)
                    else null;
            bind peerIdentity.evidence.installation = activeIdentity;
            doc /* This reference tests installation of the delivered enrollment result.
                A refused or pending renewal supplies no new identity. The endpoint's
                earlier accepted certificate lifecycle remains independently governed. */
        }
        ref part <'HL-RUNTIME-TRUST-ISSUER'> 'PKI issuer' : CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance' {
            port enrollmentResult : LeafDelivery {
                out item certificate[0..1] :>> LeafDelivery::certificate =
                    runtimeTrust::deliveredCertificate;
            }
        }
        ref part <'HL-RUNTIME-TRUST-PROVIDER'> 'Key provider / HSM option' : KeyProtection =
            HomelabLogicalArchitecture::context.homelab.Trust.'Key protection';
        ref part <'HL-RUNTIME-TRUST-CUSTODY'> 'Offline root custody' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody';

        flow <'HL-RUNTIME-TRUST-TLS'> 'TLS peer identity'
            from 'Service TLS endpoint'.peerIdentity.evidence to Client.peerIdentity.evidence;
        flow <'HL-RUNTIME-TRUST-LEAF'> 'Enrollment delivers leaf and chain'
            from 'PKI issuer'.enrollmentResult.certificate to 'Service TLS endpoint'.enrollment.certificate;
        dependency <'HL-RUNTIME-TRUST-SIGNING'> 'Use retained issuer key'
            from 'PKI issuer' to 'Key provider / HSM option';
        dependency <'HL-RUNTIME-TRUST-ROOT'> 'Manual subordinate authorization'
            from 'PKI issuer' to 'Offline root custody';
        action <'HL-FN-TLS-SERVICE-PEER'> verifyServicePeer : VerifyServicePeer;
        bind verifyServicePeer.presentation = Client.peerIdentity.evidence;

        action <'HL-FN-TLS-SCOPED-ACCESS'> scopedServiceAccess : PublishedServiceAccess {
            in item :>> request = runtimeTrust::accessRequest;
            in attribute :>> requireScopedTlsPeer = true;
            in item :>> expectedTlsSession = runtimeTrust::expectedTlsSession;
            in item :>> tlsPeerFinding = runtimeTrust::verifyServicePeer.finding;
        }
    }

    dependency <'HL-RUNTIME-TRUST-ENROLLMENT'> 'Uses the guarded enrollment outcome'
        from runtimeTrust to HomelabCertificateEnrollment::certificateEnrollment;
    dependency <'HL-RUNTIME-TRUST-USB-OPTION'> 'Hardware provider option'
        from runtimeTrust::'Key provider / HSM option' to HomelabUsbHsm::UsbHsm;
    dependency <'HL-RUNTIME-TRUST-CEREMONY'> 'Manual root authorization contract'
        from runtimeTrust::'Offline root custody' to HomelabOfflineCertificateAuthority::ceremony;
    dependency <'HL-RUNTIME-TRUST-ACCESS'> 'Scoped peer verification of published service access'
        from runtimeTrust::scopedServiceAccess to HomelabServiceAccess::accessPublishedService;

    verification def <'HL-VC-TLS-SERVICE-PEER'> assessRuntimePeerIdentity {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabServiceAccess::serviceAccessBoundary; }
        doc Method /* Planned inspection and controlled demonstration at an authorized
            isolated endpoint. This case does not assert an observed commissioning result. */
        doc Setup /* Bind the selected endpoint and scope to the actual request, TLS session,
            expected service name and accepted trust policy. Record the enrollment operation
            and public leaf/key/chain identity. Where audit is mandatory, select the existing
            exact receipt policy and preserve the original issuance operation. */
        doc Action /* Compare the exact qualified issued leaf with installation and the peer
            observation. Exercise refusal/pending enrollment, missing or mismatched receipt,
            wrong endpoint or session, a finding for a different request/service/operation,
            absent scope/evidence, invalid trust and an otherwise allowed operation. Also
            exercise a valid peer with a forbidden operation and the separately qualified
            existing service path outside this scoped peer contract. */
        doc Acceptance /* Pending and refused enrollment supply no new certificate. The exact
            qualified leaf reaches its intended endpoint, and the scoped service path refuses
            absent, mismatched or rejected peer evidence before protected use. Successful TLS
            alone grants no protected response. Independent route, actor and operation checks
            still apply. Record positive, negative and other-profile outcomes separately. */
    }
}
