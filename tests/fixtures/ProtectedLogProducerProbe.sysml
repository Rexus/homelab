package ProtectedLogProducerProbe {
    private import ProtectedLoggingRequirements::StreamSetCovered;
    private import ProtectedLoggingRequirements::StreamReconciled;
    private import ProtectedLoggingProductArchitecture::'Issuer evidence path';
    private import ProtectedLogProducerRealization::LinuxLogForwarder;

    ref part issuer[0..1] : LinuxLogForwarder = 'Issuer evidence path'.'Log forwarder';
    ref part journalOnly : LinuxLogForwarder =
        IndependentOperationsProductArchitecture::'Protected logging reference path'.'log-1'
            .'EL10 guest OS'.'Receiver host forwarder';
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if SequenceFunctions::size(issuer.stream) == 2 and
                StreamSetCovered(issuer.streamCount, issuer.stream.enrollment.streamName,
                    ("ca-1-audit", "ca-1-os")) ? 1 else 0) +
            (if SequenceFunctions::size(journalOnly.stream) == 1 and
                StreamSetCovered(journalOnly.streamCount, journalOnly.stream.enrollment.streamName,
                    "log-1-os") ? 2 else 0) +
            (if not StreamSetCovered(0, null, null) ? 4 else 0) +
            (if not StreamSetCovered(2, ("os", "audit"), "os") ? 8 else 0) +
            (if not StreamSetCovered(2, ("os", "audit"), ("os", "os")) ? 16 else 0) +
            (if not StreamSetCovered(2, ("os", "os"), ("os", "os")) ? 32 else 0) +
            (if StreamReconciled(true, true, true, true, "m", "m", true, true, true) ? 64 else 0) +
            (if not StreamReconciled(false, true, true, true, "m", "m", true, true, true) ? 128 else 0) +
            (if not StreamReconciled(true, false, true, true, "m", "m", true, true, true) ? 256 else 0) +
            (if not StreamReconciled(true, true, false, true, "m", "m", true, true, true) ? 512 else 0) +
            (if not StreamReconciled(true, true, true, false, "m", "m", true, true, true) ? 1024 else 0) +
            (if not StreamReconciled(true, true, true, true, "", "", true, true, true) ? 2048 else 0) +
            (if not StreamReconciled(true, true, true, true, "m", "x", true, true, true) ? 4096 else 0) +
            (if not StreamReconciled(true, true, true, true, "m", "m", false, true, true) ? 8192 else 0) +
            (if not StreamReconciled(true, true, true, true, "m", "m", true, false, true) ? 16384 else 0) +
            (if not StreamReconciled(true, true, true, true, "m", "m", true, true, false) ? 32768 else 0);
    }
}
