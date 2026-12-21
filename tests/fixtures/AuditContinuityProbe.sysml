package AuditContinuityProbe {
    private import ProtectedLoggingRequirements::AuditContinuity;
    private import ProtectedLoggingRequirements::AuditRouteVerified;
    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import ProtectedLoggingProductArchitecture::'Independent receipt authority';
    private import IdentityProductArchitecture::accessOperations;

    ref item permit : SensitiveOperation = accessOperations.'Authorize target command';
    ref item withdrawn : SensitiveOperation = accessOperations.'Terminate active session';
    attribute groupSize : ScalarValues::Integer = 'Independent receipt authority'.voterCount;
    attribute majority : ScalarValues::Integer = 'Independent receipt authority'.quorum;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if AuditRouteVerified(permit, "switch", false, true) ? 1 else 0) +
            (if AuditRouteVerified(permit, "command", false, true) ? 2 else 0) +
            (if AuditRouteVerified(permit, "root-shell", true, false) ? 4 else 0) +
            (if not AuditRouteVerified(permit, "root-shell", false, true) ? 8 else 0) +
            (if not AuditRouteVerified(permit, "root-shell", true, true) ? 16 else 0) +
            (if not AuditRouteVerified(permit, "missing", true, false) ? 32 else 0) +
            (if not AuditRouteVerified(permit, "command", true, false) ? 64 else 0) +
            (if not AuditRouteVerified(permit, "switch", false, false) ? 128 else 0) +
            (if AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 256 else 0) +
            (if AuditContinuity(permit, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, false, true, true) ? 512 else 0) +
            (if AuditContinuity(withdrawn, 5, 3, 4, 2, 5,
                    true, true, true, true, 1, false, true, true, true) ? 1024 else 0) +
            (if not AuditContinuity(withdrawn, 2, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 2048 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, 1, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 4096 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 8192 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, 2, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 16384 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, -1, groupSize,
                    true, true, true, true, 1, false, true, true, true) ? 32768 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, 2,
                    true, true, true, true, 1, false, true, true, true) ? 65536 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    false, true, true, true, 1, false, true, true, true) ? 131072 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, false, true, true, 1, false, true, true, true) ? 262144 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, false, true, 1, false, true, true, true) ? 524288 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, false, 1, false, true, true, true) ? 1048576 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 0, false, true, true, true) ? 2097152 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 2, false, true, true, true) ? 4194304 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, true, true, true, true) ? 8388608 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, false, true, true) ? 16777216 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, false, true) ? 33554432 else 0) +
            (if not AuditContinuity(withdrawn, groupSize, majority, groupSize - 1, majority - 1, groupSize,
                    true, true, true, true, 1, false, true, true, false) ? 67108864 else 0);
    }
}
