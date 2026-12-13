package ProxmoxHaBoundaryProbe {
    private import ProxmoxHaBehavior::*;
    private import ScalarValues::Integer;

    calc def Prove {
        return scenarioMask : Integer =
            (if automaticStartInScope(true, RequestedGuestState::started, ObservedProtectionState::armed, true) ? 1 else 0) +
            (if not automaticStartInScope(true, RequestedGuestState::stopped, ObservedProtectionState::armed, true) ? 2 else 0) +
            (if not automaticStartInScope(true, RequestedGuestState::disabled, ObservedProtectionState::armed, true) ? 4 else 0) +
            (if not automaticStartInScope(true, RequestedGuestState::ignored, ObservedProtectionState::armed, true) ? 8 else 0) +
            (if not automaticStartInScope(true, RequestedGuestState::started, ObservedProtectionState::disarmed, true) ? 16 else 0) +
            (if not automaticStartInScope(true, RequestedGuestState::started, ObservedProtectionState::armed, false) ? 32 else 0) +
            (if localFailedStartRetryPermitted(true, true, true, 1) ? 64 else 0) +
            (if not localFailedStartRetryPermitted(true, true, true, 0) ? 128 else 0) +
            (if not localFailedStartRetryPermitted(true, true, false, 1) ? 256 else 0) +
            (if originalGuestRestartElsewherePermitted(true, AlternateRestartCause::sourceHostUnreachable,
                true, false, 0, 0, true, true) ? 512 else 0) +
            (if not originalGuestRestartElsewherePermitted(true, AlternateRestartCause::sourceHostUnreachable,
                false, true, 0, 1, true, true) ? 1024 else 0) +
            (if not originalGuestRestartElsewherePermitted(true, AlternateRestartCause::sourceHostUnreachable,
                true, false, 0, 1, false, true) ? 2048 else 0) +
            (if not originalGuestRestartElsewherePermitted(true, AlternateRestartCause::sourceHostUnreachable,
                true, false, 0, 1, true, false) ? 4096 else 0) +
            (if originalGuestRestartElsewherePermitted(true, AlternateRestartCause::failedStartOnReachableHost,
                false, true, 0, 1, true, true) ? 8192 else 0) +
            (if not originalGuestRestartElsewherePermitted(true, AlternateRestartCause::failedStartOnReachableHost,
                false, true, 1, 1, true, true) ? 16384 else 0) +
            (if not originalGuestRestartElsewherePermitted(true, AlternateRestartCause::failedStartOnReachableHost,
                false, false, 0, 1, true, true) ? 32768 else 0) +
            (if failedStartAttemptsExhausted(true, 0, 0) and not failedStartAttemptsExhausted(true, 0, 1) ? 65536 else 0) +
            (if not clusterMaintenanceWindowPermitted(ObservedProtectionState::disarming, true, true, true) ? 131072 else 0) +
            (if not clusterMaintenanceWindowPermitted(ObservedProtectionState::disarmed, true, true, false) ? 262144 else 0) +
            (if clusterMaintenanceWindowPermitted(ObservedProtectionState::disarmed, true, true, true) ? 524288 else 0) +
            (if not rearmPrerequisitesMet(true, true, false) ? 1048576 else 0) +
            (if not restoredProtectionQualified(true, ObservedProtectionState::armed, false) ? 2097152 else 0) +
            (if restoredProtectionQualified(rearmPrerequisitesMet(true, true, true),
                ObservedProtectionState::armed, true) ? 4194304 else 0) +
            (if not originalGuestRestartElsewherePermitted(
                automaticStartInScope(true, RequestedGuestState::started, ObservedProtectionState::disarmed, true),
                AlternateRestartCause::sourceHostUnreachable, true, false, 0, 0, true, true) ? 8388608 else 0) +
            (if not localFailedStartRetryPermitted(
                automaticStartInScope(false, RequestedGuestState::started, ObservedProtectionState::armed, true),
                true, true, 1) ? 16777216 else 0) +
            (if originalGuestRestartElsewherePermitted(
                automaticStartInScope(true, RequestedGuestState::started, ObservedProtectionState::armed, true),
                AlternateRestartCause::sourceHostUnreachable, true, false, 0, 0, true, true) ? 33554432 else 0);
    }
}
