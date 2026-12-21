package CryptographicTrustLogicalArchitecture {
    private import HomelabLogicalArchitecture::context;
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectInput;
    private import HomelabCertificateEnrollment::IssuedCertificate;

    ref part <'HL-TRUST-ISSUER'> issuer : CertificateIssuance =
        context.homelab.Trust.'Certificate issuance';
    dependency <'HL-TRUST-EVENT-SUBMISSION'> from issuer to ProtectedLoggingLogicalArchitecture::ordinaryIntake {
        doc /* Applies to forwarding issuer events. Retain the application audit locally
            through startup and interruption. Ordinary intake cannot release an
            audit-required operation or replace issuer history. */
    }
    allocation <'HL-TRUST-EVENT-REVIEWER'> allocate CryptographicTrustFunctionalArchitecture::reviewIssuerEvents
        to ProtectedLoggingLogicalArchitecture::sourceOwner;
    ref part <'HL-TRUST-KEY-PROTECTION'> keyProtection : KeyProtection =
        context.homelab.Trust.'Key protection';
    ref part <'HL-TRUST-OFFLINE-CUSTODY'> offlineCustody : HomelabLogicalArchitecture::RecoveryCustody =
        context.homelab.'Offline custody';
    ref part <'HL-TRUST-PUBLICATION-ROLE'> publication : PublicTrustObjectPublication =
        context.homelab.Trust.'Trust-object publication';
    ref part <'HL-TRUST-RELYING-PARTY'> relyingParty : HomelabLogicalArchitecture::ExternalClients =
        HomelabRuntimeTrust::runtimeTrust.Client {
        port publicMaterial : PublicTrustObjectInput;
    }

    flow <'HL-TRUST-PUBLIC-RETRIEVAL'> 'CA certificates and signed revocation lists'
        from publication.distribution.objects to relyingParty.publicMaterial.objects;
    doc /* TrustServices owns the signing provider dependency and both public submission
        paths. The reader can retrieve public material without enrollment privileges.
        Its verifier checks the expected signer, freshness and identity against independent
        trust inputs. A fresh retained object may serve later sessions. Signing authority,
        private keys and issuer state never travel on this interface. */

    item def LeafReview {
        ref item inspected : IssuedCertificate;
        attribute verified : ScalarValues::Boolean;
        attribute validNow : ScalarValues::Boolean;
        attribute revoked : ScalarValues::Boolean;
        attribute suspect : ScalarValues::Boolean;
        attribute usable : ScalarValues::Boolean = CryptographicTrustRequirements::LeafUsable(
            verified, validNow, revoked, suspect);
        doc /* Review each identity at decision time with an accepted clock. Verify
            endpoint, key, chain and required revocation status for that identity.
            Withhold verified on incomplete evidence, including stale required status. */
    }
    item def RevocationFinding {
        ref item approvedTarget : IssuedCertificate;
        ref item challengedLeaf : IssuedCertificate;
        ref item inspectedList : HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
        ref part client : HomelabLogicalArchitecture::ExternalClients;
        attribute authorizedChangeRecorded : ScalarValues::Boolean;
        attribute listedIdentity : ScalarValues::String;
        attribute issuerSignatureVerified : ScalarValues::Boolean;
        attribute currentList : ScalarValues::Boolean;
        attribute rejectedForRevocation : ScalarValues::Boolean;
        doc /* Compare a retained target and an independent issuer-and-serial readback
            using the same canonical certificate identity. Record approval, reason and
            committed workflow against that target. Require a current signed list with
            no rollback. A connection error or expired leaf cannot prove CRL enforcement. */
    }
}
