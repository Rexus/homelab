package PlatformLifecycleProbe {
    private import HomelabLogicalArchitecture::TierKind;
    private import PlatformRequirements::TemplateQualified;
    private import PlatformRequirements::TemplateSourceAllowed;
    private import PlatformRequirements::DelegatedWriteAllowed;

    doc /* Synthetic predicate checks. Withdraw each trial finding. A superseded
        revision remains valid provenance only for its original guest. Exercise the
        two delegated scopes, refuse Tier 0, wrong or absent state bindings and a
        missing policy, plan, writer, lock or fresh execution finding. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if TemplateQualified("r2", "r2", true, true, true, true, true) ? 1 else 0) +
            (if not TemplateQualified("", "", true, true, true, true, true) ? 2 else 0) +
            (if not TemplateQualified("r2", "r1", true, true, true, true, true) ? 4 else 0) +
            (if not TemplateQualified("r2", "r2", false, true, true, true, true) ? 8 else 0) +
            (if not TemplateQualified("r2", "r2", true, false, true, true, true) ? 16 else 0) +
            (if not TemplateQualified("r2", "r2", true, true, false, true, true) ? 32 else 0) +
            (if not TemplateQualified("r2", "r2", true, true, true, false, true) ? 64 else 0) +
            (if not TemplateQualified("r2", "r2", true, true, true, true, false) ? 128 else 0) +

            (if TemplateSourceAllowed(true, "r2", "r2", true) ? 256 else 0) +
            (if not TemplateSourceAllowed(true, "r1", "r1", false) ? 512 else 0) +
            (if TemplateSourceAllowed(false, "r1", "r1", false) ? 1024 else 0) +
            (if not TemplateSourceAllowed(false, "r2", "r1", true) ? 2048 else 0) +
            (if not TemplateSourceAllowed(false, "", "", false) ? 4096 else 0) +

            (if DelegatedWriteAllowed(TierKind::tier1, TierKind::tier1, "intake", "intake", true, true, true, true, true) ? 8192 else 0) +
            (if DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", true, true, true, true, true) ? 16384 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier0, TierKind::tier0, "hosts", "hosts", true, true, true, true, true) ? 32768 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier1, TierKind::tier2, "cache", "cache", true, true, true, true, true) ? 65536 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "", "", true, true, true, true, true) ? 131072 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "other", "cache", true, true, true, true, true) ? 262144 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", false, true, true, true, true) ? 524288 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", true, false, true, true, true) ? 1048576 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", true, true, false, true, true) ? 2097152 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", true, true, true, false, true) ? 4194304 else 0) +
            (if not DelegatedWriteAllowed(TierKind::tier2, TierKind::tier2, "cache", "cache", true, true, true, true, false) ? 8388608 else 0);
    }
}
