package ServiceLifecycleProbe {
    private import HomelabVerificationCases::ServiceLifecycleCovered;
    private import HomelabLogicalArchitecture::TierKind;

    doc /* Control and shared services, unsupported scope, direct or transitive higher-tier
        dependency, unknown provider, missing or different service and baseline, then each
        missing phase or recovery result. These are decision examples only. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, true, true, true, true, true) ? 1 else 0) +
            (if ServiceLifecycleCovered(TierKind::tier1, "shared", "shared", "r1", "r1", true, true, false, true, true, true, true, true, true) ? 2 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier2, "control", "control", "r1", "r1", true, false, false, true, true, true, true, true, true) ? 4 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, true, false, true, true, true, true, true, true) ? 8 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier1, "control", "control", "r1", "r1", true, false, true, true, true, true, true, true, true) ? 16 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", false, false, false, true, true, true, true, true, true) ? 32 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "", "", "r1", "r1", true, false, false, true, true, true, true, true, true) ? 64 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "other", "r1", "r1", true, false, false, true, true, true, true, true, true) ? 128 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "", "", true, false, false, true, true, true, true, true, true) ? 256 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r2", true, false, false, true, true, true, true, true, true) ? 512 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, false, true, true, true, true, true) ? 1024 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, false, true, true, true, true) ? 2048 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, true, false, true, true, true) ? 4096 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, true, true, false, true, true) ? 8192 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, true, true, true, false, true) ? 16384 else 0) +
            (if not ServiceLifecycleCovered(TierKind::tier0, "control", "control", "r1", "r1", true, false, false, true, true, true, true, true, false) ? 32768 else 0);
    }
}
