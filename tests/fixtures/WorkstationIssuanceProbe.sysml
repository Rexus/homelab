package WorkstationIssuanceProbe {
    private import IdentityFunctionalArchitecture::WorkstationApproved;
    private import IdentityFunctionalArchitecture::CredentialWindow;
    private import IdentityFunctionalArchitecture::ListenerCredentialsMatch;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, true, true, 119, 120) ? 1 else 0) +
            (if WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, true, true, 0, 30) ? 2 else 0) +
            (if not WorkstationApproved(
                "root", "root", "person", "person", "device", "device", true, true, true, true, 119, 120) ? 4 else 0) +
            (if not WorkstationApproved(
                "other", "sam", "person", "person", "device", "device", true, true, true, true, 119, 120) ? 8 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "other", "person", "device", "device", true, true, true, true, 119, 120) ? 16 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "", "", "device", "device", true, true, true, true, 119, 120) ? 32 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "other", "device", true, true, true, true, 119, 120) ? 64 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", false, true, true, true, 119, 120) ? 128 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, false, true, true, 119, 120) ? 256 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, false, true, 119, 120) ? 512 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, true, false, 119, 120) ? 1024 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, true, true, 120, 120) ? 2048 else 0) +
            (if not WorkstationApproved(
                "sam", "sam", "person", "person", "device", "device", true, true, true, true, -1, 120) ? 4096 else 0) +
            (if CredentialWindow(
                300, 300, 800, 600, 500) ? 8192 else 0) +
            (if CredentialWindow(
                15, 300, 15, 15, 15) ? 16384 else 0) +
            (if not CredentialWindow(
                301, 300, 800, 600, 500) ? 32768 else 0) +
            (if not CredentialWindow(
                0, 300, 800, 600, 500) ? 65536 else 0) +
            (if not CredentialWindow(
                300, 300, 299, 600, 500) ? 131072 else 0) +
            (if not CredentialWindow(
                300, 300, 800, 299, 500) ? 262144 else 0) +
            (if not CredentialWindow(
                300, 300, 800, 600, 299) ? 524288 else 0) +
            (if not CredentialWindow(
                300, 0, 800, 600, 500) ? 1048576 else 0) +
            (if ListenerCredentialsMatch(
                false, 1, 0, true, true, true) ? 2097152 else 0) +
            (if ListenerCredentialsMatch(
                true, 1, 1, true, true, true) ? 4194304 else 0) +
            (if not ListenerCredentialsMatch(
                true, 1, 0, true, true, true) ? 8388608 else 0) +
            (if not ListenerCredentialsMatch(
                false, 1, 1, true, true, true) ? 16777216 else 0) +
            (if not ListenerCredentialsMatch(
                false, 0, 0, true, true, true) ? 33554432 else 0) +
            (if not ListenerCredentialsMatch(
                false, 2, 0, true, true, true) ? 67108864 else 0) +
            (if not ListenerCredentialsMatch(
                false, 1, 0, false, true, true) ? 134217728 else 0) +
            (if not ListenerCredentialsMatch(
                false, 1, 0, true, false, true) ? 268435456 else 0) +
            (if not ListenerCredentialsMatch(
                false, 1, 0, true, true, false) ? 536870912 else 0);
    }
}
