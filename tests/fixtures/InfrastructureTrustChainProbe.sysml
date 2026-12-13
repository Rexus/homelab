package InfrastructureTrustChainProbe {
    private import ScalarValues::Integer;
    private import HomelabInfrastructureTrustChain::infrastructureEvidenceMatches;

    calc def Prove {
        return scenarioMask : Integer =
            (if infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", true, true) ? 1 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-b", "issuer-a", "issuer-a", "issuer-a", true, true) ? 2 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "sibling-ca", "issuer-a", true, true) ? 4 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", true, false) ? 8 else 0) +
            (if not infrastructureEvidenceMatches("", "", "", "", "", "", true, true) ? 16 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "untrusted-root", "root-a", "issuer-a", "issuer-a", "issuer-a", true, true) ? 32 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "wrong-publication", true, true) ? 64 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", false, true) ? 128 else 0);
    }
}
