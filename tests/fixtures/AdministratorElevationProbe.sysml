package AdministratorElevationProbe {
    private import IdentityFunctionalArchitecture::ApprovalMatches;
    private import IdentityFunctionalArchitecture::CommandMatches;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", true, true, 0, 120) ? 1 else 0) +
            (if ApprovalMatches(
                "s2", "s2", "shell", "shell", "n2", "n1", true, true, 29, 30) ? 2 else 0) +
            (if not ApprovalMatches(
                "", "", "switch", "switch", "n1", "login", true, true, 0, 120) ? 4 else 0) +
            (if not ApprovalMatches(
                "s1", "s2", "switch", "switch", "n1", "login", true, true, 0, 120) ? 8 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "", "", "n1", "login", true, true, 0, 120) ? 16 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "shell", "switch", "n2", "n1", true, true, 0, 120) ? 32 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "", "login", true, true, 0, 120) ? 64 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "shell", "shell", "n2", "", true, true, 0, 120) ? 128 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "shell", "shell", "n1", "n1", true, true, 0, 120) ? 256 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", false, true, 0, 120) ? 512 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", true, false, 0, 120) ? 1024 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", true, true, -1, 120) ? 2048 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", true, true, 120, 120) ? 4096 else 0) +
            (if not ApprovalMatches(
                "s1", "s1", "switch", "switch", "n1", "login", true, true, 0, 0) ? 8192 else 0) +
            (if CommandMatches("uid", "uid", "v1", "v1", true, true) ? 16384 else 0) +
            (if CommandMatches("sshd", "sshd", "v2", "v2", true, true) ? 32768 else 0) +
            (if not CommandMatches("", "", "v1", "v1", true, true) ? 65536 else 0) +
            (if not CommandMatches("uid", "sshd", "v1", "v1", true, true) ? 131072 else 0) +
            (if not CommandMatches("uid", "uid", "", "", true, true) ? 262144 else 0) +
            (if not CommandMatches("sshd", "sshd", "changed", "v2", true, true) ? 524288 else 0) +
            (if not CommandMatches("sshd", "sshd", "v2", "", true, true) ? 1048576 else 0) +
            (if not CommandMatches("uid", "uid", "v1", "v1", false, true) ? 2097152 else 0) +
            (if not CommandMatches("uid", "uid", "v1", "v1", true, false) ? 4194304 else 0) +
            (if not CommandMatches("shell", "uid", "v3", "v1", true, false) ? 8388608 else 0);
    }
}
