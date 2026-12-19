package TrustLoggingProbe {
    private import HomelabCertificateEnrollment::LoggingWorkflowMatches;
    private import HomelabCertificateEnrollment::LoggingIssuanceReady;
    private import HomelabCertificateEnrollment::LoggingProducerAccepted;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if LoggingWorkflowMatches("g1", "g1", "csr", "csr", "w1", "w1", "", "", true) ? 1 else 0) +
            (if not LoggingWorkflowMatches("g1", "g1", "other", "csr", "w1", "w1", "", "", true) ? 2 else 0) +
            (if not LoggingWorkflowMatches("g1", "g1", "csr", "csr", "w1", "other", "", "", true) ? 4 else 0) +
            (if not LoggingWorkflowMatches("g1", "g1", "csr", "csr", "w1", "w1", "", "", false) ? 8 else 0) +
            (if LoggingWorkflowMatches("g2", "g2", "next", "next", "w2", "w2", "g1", "w1", true) ? 16 else 0) +
            (if not LoggingWorkflowMatches("g2", "g2", "next", "next", "w1", "w1", "g1", "w1", true) ? 32 else 0) +
            (if not LoggingWorkflowMatches("g2", "g1", "next", "next", "w2", "w2", "g1", "w1", true) ? 64 else 0) +
            (if LoggingIssuanceReady(true, true, true, true) ? 128 else 0) +
            (if not LoggingIssuanceReady(true, false, true, true) ? 256 else 0) +
            (if not LoggingIssuanceReady(true, true, false, true) ? 512 else 0) +
            (if not LoggingIssuanceReady(true, true, true, false) ? 1024 else 0) +
            (if LoggingProducerAccepted("leaf", "leaf", "leaf", "os", "os", true, true, true, true) ? 2048 else 0) +
            (if not LoggingProducerAccepted("leaf", "old", "leaf", "os", "os", true, true, true, true) ? 4096 else 0) +
            (if not LoggingProducerAccepted("leaf", "leaf", "other", "os", "os", true, true, true, true) ? 8192 else 0) +
            (if not LoggingProducerAccepted("leaf", "leaf", "leaf", "os", "other", true, true, true, true) ? 16384 else 0) +
            (if not LoggingProducerAccepted("leaf", "leaf", "leaf", "os", "os", true, true, true, false) ? 32768 else 0);
    }
}
