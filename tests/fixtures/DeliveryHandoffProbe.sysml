package DeliveryHandoffProbe {
    private import HomelabDeliveryIntegration::ReleaseIdentityMatches;
    private import HomelabDeliveryIntegration::ApplicationHandoffAllowed;

    doc /* Synthetic identity comparisons and one refusal per handoff condition.
        Inputs stand for observed identities and findings. No site verdict. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "oci@a", "oci@a", "operator", "operator", "v2", "v2", "v2") ? 1 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Services", "deploy", "deploy", "oci@a", "oci@a", "operator", "operator", "v2", "v2", "v2") ? 2 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "other", "oci@a", "oci@a", "operator", "operator", "v2", "v2", "v2") ? 4 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "oci@a", "oci@old", "operator", "operator", "v2", "v2", "v2") ? 8 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "oci@a", "oci@a", "operator", "reader", "v2", "v2", "v2") ? 16 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "oci@a", "oci@a", "operator", "operator", "v2", "v3", "v2") ? 32 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "oci@a", "oci@a", "operator", "operator", "v2", "v2", "v1") ? 64 else 0) +
            (if not ReleaseIdentityMatches("Lab", "Lab", "deploy", "deploy", "", "", "operator", "operator", "v2", "v2", "v2") ? 128 else 0) +
            (if ApplicationHandoffAllowed(true, true, true, true, true, true, true) ? 256 else 0) +
            (if not ApplicationHandoffAllowed(false, true, true, true, true, true, true) ? 512 else 0) +
            (if not ApplicationHandoffAllowed(true, false, true, true, true, true, true) ? 1024 else 0) +
            (if not ApplicationHandoffAllowed(true, true, false, true, true, true, true) ? 2048 else 0) +
            (if not ApplicationHandoffAllowed(true, true, true, false, true, true, true) ? 4096 else 0) +
            (if not ApplicationHandoffAllowed(true, true, true, true, false, true, true) ? 8192 else 0) +
            (if not ApplicationHandoffAllowed(true, true, true, true, true, false, true) ? 16384 else 0) +
            (if not ApplicationHandoffAllowed(true, true, true, true, true, true, false) ? 32768 else 0);
    }
}
