package SecretLifecycleProbe {
    private import HomelabSecretAccess::SecretReadAllowed;
    private import HomelabSecretAccess::ReplacementDistributed;
    private import HomelabSecretAccess::RetirementVerified;
    private import HomelabSecretAccess::RestoredBindingSafe;

    doc /* Synthetic opaque bindings and consumer sets. Test routine overlap and
        incident containment independently, then check stale restore and residual use.
        No credential material or site verdict. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if SecretReadAllowed(true, true, true, true, true) ? 1 else 0) +
            (if not SecretReadAllowed(true, true, false, true, true) ? 2 else 0) +
            (if not SecretReadAllowed(true, true, true, true, false) ? 4 else 0) +
            (if ReplacementDistributed("v1", "v2", "api,worker", "api,worker", true, true) ? 8 else 0) +
            (if not ReplacementDistributed("v1", "v2", "api,worker", "api,reader", true, true) ? 16 else 0) +
            (if not ReplacementDistributed("v1", "v1", "api", "api", true, true) ? 32 else 0) +
            (if not ReplacementDistributed("v1", "v2", "api", "api", true, false) ? 64 else 0) +
            (if RetirementVerified(false, true, false, true, true, true, true) ? 128 else 0) +
            (if RetirementVerified(true, false, true, true, true, true, true) ? 256 else 0) +
            (if not RetirementVerified(true, true, false, true, true, true, true) ? 512 else 0) +
            (if not RetirementVerified(false, true, false, true, false, true, true) ? 1024 else 0) +
            (if not RetirementVerified(false, true, false, true, true, false, true) ? 2048 else 0) +
            (if RestoredBindingSafe("v2", "v2", true, true) ? 4096 else 0) +
            (if not RestoredBindingSafe("v2", "v1", true, true) ? 8192 else 0) +
            (if not RestoredBindingSafe("v2", "v2", false, true) ? 16384 else 0) +
            (if not RestoredBindingSafe("v2", "v2", true, false) ? 32768 else 0);
    }
}
