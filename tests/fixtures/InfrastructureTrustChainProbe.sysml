package InfrastructureTrustChainProbe {
    private import ScalarValues::Integer;
    private import HomelabInfrastructureTrustChain::infrastructureEvidenceMatches;
    private import CryptographicTrustRequirements::IssuerActivationAllowed;
    private import CryptographicTrustRequirements::LeafTransitionAllowed;
    private import CryptographicTrustRequirements::LeafUsable;
    private import CryptographicTrustRequirements::RevocationConfirmed;

    calc def Prove {
        return scenarioMask : Integer =
            (if infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", true, true) ? 1 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-b", "issuer-a", "issuer-a", "issuer-a", true, true) ? 2 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "sibling-ca", "issuer-a", true, true) ? 4 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", true, false) ? 8 else 0) +
            (if not infrastructureEvidenceMatches("", "", "", "", "", "", true, true) ? 16 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "untrusted-root", "root-a", "issuer-a", "issuer-a", "issuer-a", true, true) ? 32 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "wrong-publication", true, true) ? 64 else 0) +
            (if not infrastructureEvidenceMatches("root-a", "root-a", "root-a", "issuer-a", "issuer-a", "issuer-a", false, true) ? 128 else 0) +
            (if IssuerActivationAllowed("key-a", "key-a", true, true, true) ? 256 else 0) +
            (if IssuerActivationAllowed("key-b", "key-b", true, true, true) ? 512 else 0) +
            (if not IssuerActivationAllowed("", "", true, true, true) ? 1024 else 0) +
            (if not IssuerActivationAllowed("key-a", "key-b", true, true, true) ? 2048 else 0) +
            (if not IssuerActivationAllowed("key-a", "key-a", false, true, true) ? 4096 else 0) +
            (if not IssuerActivationAllowed("key-a", "key-a", true, false, true) ? 8192 else 0) +
            (if not IssuerActivationAllowed("key-a", "key-a", true, true, false) ? 16384 else 0) +
            (if LeafTransitionAllowed(true, "a", "", "", "op1", "") ? 32768 else 0) +
            (if LeafTransitionAllowed(true, "b", "a", "a", "op2", "op1") ? 65536 else 0) +
            (if not LeafTransitionAllowed(false, "b", "a", "a", "op2", "op1") ? 131072 else 0) +
            (if not LeafTransitionAllowed(true, "b", "a", "z", "op2", "op1") ? 262144 else 0) +
            (if not LeafTransitionAllowed(true, "b", "a", "a", "op1", "op1") ? 524288 else 0) +
            (if not LeafTransitionAllowed(true, "a", "a", "a", "op2", "op1") ? 1048576 else 0) +
            (if LeafUsable(true, true, false, false) ? 2097152 else 0) +
            (if not LeafUsable(true, false, false, false) ? 4194304 else 0) +
            (if not LeafUsable(true, true, true, false) ? 8388608 else 0) +
            (if not LeafUsable(true, true, false, true) ? 16777216 else 0) +
            (if RevocationConfirmed("ca:42", "ca:42", true, true, true) ? 33554432 else 0) +
            (if not RevocationConfirmed("ca:42", "ca:42", true, false, true) ? 67108864 else 0) +
            (if not RevocationConfirmed("ca:42", "ca:43", true, true, true) ? 134217728 else 0) +
            (if not RevocationConfirmed("ca:42", "ca:42", true, true, false) ? 268435456 else 0);
    }
}
