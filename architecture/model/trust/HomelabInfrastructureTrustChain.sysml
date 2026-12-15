package HomelabInfrastructureTrustChain {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabOfflineCertificateAuthority::PublicCeremonyReturn;
    private import HomelabOfflineCertificateAuthority::SubordinateIssuerRoute;
    private import HomelabCertificateEnrollment::IssuedCertificate;
    private import HomelabRuntimeTrust::TlsPeerFinding;

    doc /* Selected infrastructure issuing profile. The public subordinate accepted after the
        offline ceremony, publication evidence and the exact installed leaf observed by the
        relying party must describe one chain. Existing/public issuers and the sibling FreeIPA
        identity CA have separate paths. Active TLS does not invoke ORCA or the issuer's signing
        provider. No cryptographic probe, commissioned route or site result is asserted. */

    item def ObservedInfrastructureTrustPath {
        ref item observedLeaf : IssuedCertificate;
        ref item observedPeer : TlsPeerFinding;
        attribute independentlyTrustedRootFingerprint : String;
        attribute verifiedTrustAnchorFingerprint : String;
        attribute verifiedLeafIssuerFingerprint : String;
        attribute qualifiedPublishedIssuerFingerprint : String;
        attribute publishedIssuerVerified : Boolean;
        doc /* Independently obtained evidence for this exact peer session. Verify the leaf,
            issuing certificate and root locally. Check identity, signature and freshness of
            accepted public objects under the relying party's policy. A previously retained
            public object can qualify while fresh. Retrieval alone is never trust and does not
            require a connection to the signing authority. No secret material enters this item. */
    }

    calc def <'HL-CALC-INFRASTRUCTURE-PKI-COHERENCE'> infrastructureEvidenceMatches {
        in expectedRoot : String;
        in trustedRoot : String;
        in verifiedRoot : String;
        in expectedIssuer : String;
        in leafIssuer : String;
        in publishedIssuer : String;
        in peerAccepted : Boolean;
        in publicationVerified : Boolean;
        return coherent : Boolean = expectedRoot != "" and expectedIssuer != "" and
            expectedRoot == trustedRoot and expectedRoot == verifiedRoot and
            expectedIssuer == leafIssuer and expectedIssuer == publishedIssuer and
            peerAccepted and publicationVerified;
    }

    action def AssessInfrastructureTrustChain {
        in item approvedReturn[0..1] : PublicCeremonyReturn;
        in item deliveredLeaf[0..1] : IssuedCertificate;
        in item finding[0..1] : TlsPeerFinding;
        in item observation[0..1] : ObservedInfrastructureTrustPath;
        out attribute coherent : Boolean =
            if approvedReturn === null or deliveredLeaf === null or finding === null or observation === null
            ? false else (
                observation.observedLeaf === deliveredLeaf and observation.observedPeer === finding and
                finding.presentation.installation.leafAndChain === deliveredLeaf and
                infrastructureEvidenceMatches(
                    approvedReturn.rootCertificate.fingerprint,
                    observation.independentlyTrustedRootFingerprint,
                    observation.verifiedTrustAnchorFingerprint,
                    approvedReturn.subordinate.fingerprint,
                    observation.verifiedLeafIssuerFingerprint,
                    observation.qualifiedPublishedIssuerFingerprint,
                    finding.accepted,
                    observation.publishedIssuerVerified));
        doc /* The exact supplied peer finding and installed leaf must match before fingerprints
            are evaluated. Existing runtime access rules independently check request identity,
            session scope and authorization. This action collects model verification evidence
            for the selected infrastructure trust chain and does not replace those rules. */
    }

    part <'HL-INFRASTRUCTURE-TRUST-CHAIN'> infrastructureTrustChain {
        ref part <'HL-INFRASTRUCTURE-TRUST-ISSUER'> 'OpenXPKI issuing authority'
            : HomelabCapabilityArchitecture::CertificateIssuance =
                HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        ref part <'HL-INFRASTRUCTURE-TRUST-PUBLICATION'> 'Public trust objects'
            : HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication =
                HomelabLogicalArchitecture::context.homelab.Trust.'Trust-object publication';
        ref part <'HL-INFRASTRUCTURE-TRUST-OFFLINE'> 'Offline root custody'
            : HomelabLogicalArchitecture::RecoveryCustody =
                HomelabLogicalArchitecture::context.homelab.'Offline custody';
        ref part <'HL-INFRASTRUCTURE-TRUST-CLIENT'> 'Relying party'
            : HomelabLogicalArchitecture::ExternalClients = HomelabRuntimeTrust::runtimeTrust.Client;

        ref item <'HL-INFRASTRUCTURE-TRUST-RETURN'> 'Accepted public subordinate and root'[0..1]
            : PublicCeremonyReturn =
                if HomelabOfflineCertificateAuthority::ceremony.selectedIssuer ==
                    SubordinateIssuerRoute::infrastructure ?
                    HomelabOfflineCertificateAuthority::ceremony.acceptReturnedChain.acceptedPublicResult else null;
        ref item <'HL-INFRASTRUCTURE-TRUST-LEAF'> 'Delivered leaf and chain'[0..1]
            : IssuedCertificate = HomelabRuntimeTrust::runtimeTrust.deliveredCertificate;
        ref item <'HL-INFRASTRUCTURE-TRUST-PEER'> 'Exact TLS peer finding'[0..1]
            : TlsPeerFinding = HomelabRuntimeTrust::runtimeTrust.verifyServicePeer.finding;
        ref item <'HL-INFRASTRUCTURE-TRUST-OBS'> 'Independent trust observations'[0..1]
            : ObservedInfrastructureTrustPath;

        dependency <'HL-INFRASTRUCTURE-TRUST-OFFLINE-EVIDENCE'> 'Approved ceremony return'
            from 'Accepted public subordinate and root' to 'Offline root custody';
        dependency <'HL-INFRASTRUCTURE-TRUST-ISSUER-EVIDENCE'> 'Authorized returned chain'
            from 'OpenXPKI issuing authority' to 'Accepted public subordinate and root';
        dependency <'HL-INFRASTRUCTURE-TRUST-EXACT-ISSUANCE'> 'Exact enrollment result'
            from 'Delivered leaf and chain' to 'OpenXPKI issuing authority';
        dependency <'HL-INFRASTRUCTURE-TRUST-EXACT-PEER'> 'Installed leaf for this session'
            from 'Exact TLS peer finding' to 'Delivered leaf and chain';
        dependency <'HL-INFRASTRUCTURE-TRUST-PEER-EVIDENCE'> 'Client verifier'
            from 'Exact TLS peer finding' to 'Relying party';
        dependency <'HL-INFRASTRUCTURE-TRUST-PUBLIC-EVIDENCE'> 'Verify public certificate and status material'
            from 'Independent trust observations' to 'Public trust objects';
        dependency <'HL-INFRASTRUCTURE-TRUST-OBSERVED-PEER'> 'Independently qualified peer evidence'
            from 'Independent trust observations' to 'Exact TLS peer finding';

        action <'HL-FN-INFRASTRUCTURE-TRUST-CHAIN'> assess : AssessInfrastructureTrustChain {
            in item :>> approvedReturn = infrastructureTrustChain::'Accepted public subordinate and root';
            in item :>> deliveredLeaf = infrastructureTrustChain::'Delivered leaf and chain';
            in item :>> finding = infrastructureTrustChain::'Exact TLS peer finding';
            in item :>> observation = infrastructureTrustChain::'Independent trust observations';
        }
        doc /* Dependencies identify evidence provenance within the selected verification scope.
            The offline ceremony owns the manual handoffs. The runtime model owns enrollment
            delivery and peer identity flows. The evidence relationships are not network links. */
    }

    verification def <'HL-VC-INFRASTRUCTURE-TRUST-CHAIN'> assessInfrastructureTrustPath {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabServiceAccess::serviceAccessBoundary; }
        doc Method /* Planned controlled TLS demonstration using synthetic test CA material.
            Use an independent relying-party trust store and a matched issued leaf and endpoint. */
        doc Action /* Compare the accepted infrastructure return, public issuer certificate and
            independently trusted root with the exact installed leaf and actual peer/session.
            Exercise a sibling issuer, wrong root or key, stale/invalid required revocation
            evidence, a different leaf or session, and a valid peer with a forbidden operation.
            Confirm fresh accepted public material can be used without calling the offline root. */
        doc Acceptance /* Record required observations from the selected profile as a single trace.
            Record refusal for absent/mismatched peer, leaf or ceremony evidence and nonqualifying
            publication. A successful peer verification still leaves authorization independent.
            No site verification, cryptographic result or prepared recovery dataset is asserted. */
    }
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-BEHAVIOR'> from assessInfrastructureTrustPath
        to infrastructureTrustChain::assess;
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-CEREMONY'> from assessInfrastructureTrustPath
        to HomelabOfflineCertificateAuthority::assessSubordinateCeremony;
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-PUBLICATION'> from assessInfrastructureTrustPath
        to HomelabTrustAndEvidenceVerification::assessPublicTrustObjects;
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-ENROLLMENT'> from assessInfrastructureTrustPath
        to HomelabCertificateEnrollment::assessCertificateEnrollment;
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-BOOT'> 'Separate execution qualification'
        from assessInfrastructureTrustPath to PlatformBootIntegrity::assessBootIntegrity;
    dependency <'HL-VC-INFRASTRUCTURE-CHAIN-RECOVERY'> 'Separate independent recovery qualification'
        from assessInfrastructureTrustPath to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
}
