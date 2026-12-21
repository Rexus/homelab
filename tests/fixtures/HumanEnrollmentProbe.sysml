package HumanEnrollmentProbe {
    private import IdentityFunctionalArchitecture::EnrolledPairAccepted;
    private import IdentityFunctionalArchitecture::HumanEnrollmentAccepted;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, true, true, true, true, true) ? 1 else 0) +
            (if not EnrolledPairAccepted(
                "", "local", "personal", "spare", true, true, true, true, true, true, true) ? 2 else 0) +
            (if not EnrolledPairAccepted(
                "person", "", "personal", "spare", true, true, true, true, true, true, true) ? 4 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "", "spare", true, true, true, true, true, true, true) ? 8 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "", true, true, true, true, true, true, true) ? 16 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "personal", true, true, true, true, true, true, true) ? 32 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", false, true, true, true, true, true, true) ? 64 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, false, true, true, true, true, true) ? 128 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, false, true, true, true, true) ? 256 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, true, false, true, true, true) ? 512 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, true, true, false, true, true) ? 1024 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, true, true, true, false, true) ? 2048 else 0) +
            (if not EnrolledPairAccepted(
                "person", "local", "personal", "spare", true, true, true, true, true, true, false) ? 4096 else 0) +
            (if HumanEnrollmentAccepted(
                "person", "person", "local", "web", true, true, true, true) ? 8192 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "other", "local", "web", true, true, true, true) ? 16384 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "", "web", true, true, true, true) ? 32768 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "", true, true, true, true) ? 65536 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "local", true, true, true, true) ? 131072 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "web", false, true, true, true) ? 262144 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "web", true, false, true, true) ? 524288 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "web", true, true, false, true) ? 1048576 else 0) +
            (if not HumanEnrollmentAccepted(
                "person", "person", "local", "web", true, true, true, false) ? 2097152 else 0);
    }
}
