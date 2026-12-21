package TargetReceiptProbe {
    private import IdentityFunctionalArchitecture::TargetRelease;
    private import IdentityFunctionalArchitecture::ClosureConfirmed;
    private import IdentityProductArchitecture::accessOperations;
    private import ProtectedLoggingRequirements::SensitiveOperation;

    ref item permit : SensitiveOperation = accessOperations.'Authorize target command';
    ref item endSession : SensitiveOperation = accessOperations.'Terminate active session';
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if TargetRelease(permit, "switch", true, true, true, true, true, true, false) ? 1 else 0) +
            (if TargetRelease(permit, "command", true, true, true, true, true, true, false) ? 2 else 0) +
            (if not TargetRelease(permit, "root-shell", true, true, true, true, true, true, false) ? 4 else 0) +
            (if not TargetRelease(permit, "other", true, true, true, true, true, true, false) ? 8 else 0) +
            (if not TargetRelease(endSession, "switch", true, true, true, true, true, true, false) ? 16 else 0) +
            (if not TargetRelease(permit, "switch", false, true, true, true, true, true, false) ? 32 else 0) +
            (if not TargetRelease(permit, "switch", true, false, true, true, true, true, false) ? 64 else 0) +
            (if not TargetRelease(permit, "switch", true, true, false, true, true, true, false) ? 128 else 0) +
            (if not TargetRelease(permit, "switch", true, true, true, false, true, true, false) ? 256 else 0) +
            (if not TargetRelease(permit, "switch", true, true, true, true, false, true, false) ? 512 else 0) +
            (if not TargetRelease(permit, "switch", true, true, true, true, true, false, false) ? 1024 else 0) +
            (if not TargetRelease(permit, "switch", true, true, true, true, true, true, true) ? 2048 else 0) +
            (if ClosureConfirmed(endSession, true, true, true, true, true, true) ? 4096 else 0) +
            (if not ClosureConfirmed(permit, true, true, true, true, true, true) ? 8192 else 0) +
            (if not ClosureConfirmed(endSession, false, true, true, true, true, true) ? 16384 else 0) +
            (if not ClosureConfirmed(endSession, true, false, true, true, true, true) ? 32768 else 0) +
            (if not ClosureConfirmed(endSession, true, true, false, true, true, true) ? 65536 else 0) +
            (if not ClosureConfirmed(endSession, true, true, true, false, true, true) ? 131072 else 0) +
            (if not ClosureConfirmed(endSession, true, true, true, true, false, true) ? 262144 else 0) +
            (if not ClosureConfirmed(endSession, true, true, true, true, true, false) ? 524288 else 0);
    }
}
