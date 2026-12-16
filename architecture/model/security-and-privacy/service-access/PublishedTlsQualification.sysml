package PublishedTlsQualification {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabAccessProductArchitecture::ReferenceEdgeMember;
    private import HomelabAccessProductArchitecture::EdgeListenerVip;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::ExternalClients;

    item def TlsHopQualification {
        attribute negotiatedGroup : String;
        attribute tlsVersion : String;
        attribute fallbackPolicyAccepted : Boolean;
        attribute clientIdentity : String;
        attribute serverIdentity : String;
        attribute runtimeProfileAccepted : Boolean;
        doc /* One endpoint pair and one tested implementation set. Record the negotiated
            group from the actual connection and retain evidence of client, server,
            linked TLS libraries, policy, selected service and data confidentiality period. */
    }

    item def CertificateSignatureQualification {
        attribute chainProfileAccepted : Boolean;
        attribute chainIdentity : String;
        attribute leafIdentity : String;
        attribute issuerAndVerifierCompatibilityAccepted : Boolean;
        attribute lifecycleRecoveryAccepted : Boolean;
        doc /* Qualification covers the original public chain and its actual certificate
            signatures, provider and verifier capabilities, applicable trust stores,
            revocation, key custody and rollback. This evidence is separate from the
            connection's negotiated key establishment. */
    }

    part def PublishedTlsMigrationReference;
    part <'HL-TLS-MIGRATION-REFERENCE'> 'Published TLS qualification scope' : PublishedTlsMigrationReference {
        ref part <'HL-TLS-MIGRATION-CLIENT'> 'Published service client' : ExternalClients =
            HomelabAccessProductArchitecture::'Public edge reference'.'Approved clients';
        ref part <'HL-TLS-MIGRATION-LISTENER'> 'Public listener VIP' : EdgeListenerVip =
            HomelabAccessProductArchitecture::'Public edge reference'.'Configured listener VIP';
        ref part <'HL-TLS-MIGRATION-EDGE'> 'Selected edge member' : ReferenceEdgeMember;
        ref part <'HL-TLS-MIGRATION-ORIGIN'> 'Approved origin'[0..1] : ApplicationService =
            HomelabAccessProductArchitecture::'Public edge reference'.'Approved origin';
        item <'HL-TLS-MIGRATION-FRONTEND'> 'Hop A · client to edge' : TlsHopQualification;
        item <'HL-TLS-MIGRATION-BACKEND'> 'Hop B · edge to origin' : TlsHopQualification;
        item <'HL-TLS-MIGRATION-EDGE-CHAIN'> 'Public listener certificate chain' : CertificateSignatureQualification;
        item <'HL-TLS-MIGRATION-ORIGIN-CHAIN'> 'Origin certificate chain' : CertificateSignatureQualification;

        dependency <'HL-TLS-MIGRATION-FRONTEND-CLIENT'> 'Observe exact client'
            from 'Hop A · client to edge' to 'Published service client';
        dependency <'HL-TLS-MIGRATION-FRONTEND-LISTENER'> 'Observe the selected listener path'
            from 'Hop A · client to edge' to 'Public listener VIP';
        dependency <'HL-TLS-MIGRATION-BACKEND-CLIENT'> 'Observe active member'
            from 'Hop B · edge to origin' to 'Selected edge member';
        dependency <'HL-TLS-MIGRATION-BACKEND-SERVER'> 'Observe the approved origin'
            from 'Hop B · edge to origin' to 'Approved origin';
        dependency <'HL-TLS-MIGRATION-FRONTEND-AUTH'> 'Qualify the listener chain separately'
            from 'Public listener certificate chain' to 'Public listener VIP';
        dependency <'HL-TLS-MIGRATION-BACKEND-AUTH'> 'Qualify the origin chain separately'
            from 'Origin certificate chain' to 'Approved origin';

        doc Choice /* The actual approved origin, active member, protocol choices and
            fallback policy belong to the owning route configuration and qualification.
            No new listener, cryptographic profile, algorithm or site state is selected. */
    }

    verification def <'HL-VC-TLS-MIGRATION-SCOPE'> assessPublishedTlsMigration {
        subject reference : PublishedTlsMigrationReference = 'Published TLS qualification scope';
        objective { doc /* Qualify public transport and signature migration independently on each hop. */ }
        doc Method /* Planned. Select a published route and actual allowed TLS profile.
            Observe each eligible listener member and client/origin implementation separately.
            Exercise one qualified hop with the other unsupported, a fallback rejected by policy,
            and approved transport with an unsupported or untrusted signature path. Require
            exact case, route, endpoint, libraries, timing and negotiation evidence. */
        doc Acceptance /* Record allowed, refused and unknown outcomes on each hop. Each
            confidentiality claim names its actual negotiated result. Each signature claim
            identifies the exact validated chain and issuer/verifier/recovery scope. Claims
            remain scoped when only a subset of the route is qualified. */
        doc Sources /* RFC 8446 sections 4.2.3 and 4.2.8 distinguish signature algorithms and
            key shares. Site choices and support evidence remain in the owning deployment record. */
    }
    dependency <'HL-TLS-MIGRATION-TRACE-PUBLIC-LISTENER'> 'Covers the existing public listener connection'
        from 'Published TLS qualification scope'::'Hop A · client to edge'
        to HomelabAccessProductArchitecture::'Public edge reference'::'Selected HTTPS listener';
    dependency <'HL-TLS-MIGRATION-TRACE-ORIGIN-1'> 'Covers the existing origin path when lb-1 owns the listener'
        from 'Published TLS qualification scope'::'Hop B · edge to origin'
        to HomelabAccessProductArchitecture::'Public edge reference'::'Verify origin TLS via lb-1';
    dependency <'HL-TLS-MIGRATION-TRACE-ORIGIN-2'> 'Covers the existing origin path when lb-2 owns the listener'
        from 'Published TLS qualification scope'::'Hop B · edge to origin'
        to HomelabAccessProductArchitecture::'Public edge reference'::'Verify origin TLS via lb-2';
    dependency <'HL-TLS-MIGRATION-TRACE-ORIGIN-3'> 'Covers the existing origin path when lb-3 owns the listener'
        from 'Published TLS qualification scope'::'Hop B · edge to origin'
        to HomelabAccessProductArchitecture::'Public edge reference'::'Verify origin TLS via lb-3';
    dependency <'HL-TLS-MIGRATION-PEER-CASE'> 'Uses existing verified peer and enrollment criteria'
        from assessPublishedTlsMigration to HomelabRuntimeTrust::assessRuntimePeerIdentity;
    dependency <'HL-TLS-MIGRATION-CHAIN-CASE'> 'Uses original trust-chain qualification'
        from assessPublishedTlsMigration to HomelabInfrastructureTrustChain::assessInfrastructureTrustPath;
}
