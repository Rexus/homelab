package IntakeContinuityProbe {
    private import HomelabSystemSpecification::IndependentLowerTierInputs;
    private import HomelabLogicalArchitecture::TierKind;
    private import SoftwareIntakeFunctionalArchitecture::EligibleRecoverySoftware;

    item retained : SoftwareIntakeLogicalArchitecture::RetainedSoftware {
        attribute :>> targetScope = "service-a";
        attribute :>> revision = "r1";
        attribute :>> contentDigest = "digest-a";
    }

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if IndependentLowerTierInputs(TierKind::tier0, true, false, false) ? 1 else 0) +
            (if not IndependentLowerTierInputs(TierKind::tier0, true, true, false) ? 2 else 0) +
            (if not IndependentLowerTierInputs(TierKind::tier0, true, false, true) ? 4 else 0) +
            (if IndependentLowerTierInputs(TierKind::tier1, true, true, false) ? 8 else 0) +
            (if not IndependentLowerTierInputs(TierKind::tier1, true, false, true) ? 16 else 0) +
            (if not IndependentLowerTierInputs(TierKind::tier1, false, false, false) ? 32 else 0) +
            (if not IndependentLowerTierInputs(TierKind::tier2, true, false, false) ? 64 else 0) +
            (if EligibleRecoverySoftware(TierKind::tier0, "service-a", "r1", "digest-a",
                    retained, true, true, false, false) ? 128 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-a", "r1", "digest-a",
                    null, true, true, false, false) ? 256 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-b", "r1", "digest-a",
                    retained, true, true, false, false) ? 512 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-a", "r2", "digest-a",
                    retained, true, true, false, false) ? 1024 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-a", "r1", "digest-b",
                    retained, true, true, false, false) ? 2048 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-a", "r1", "digest-a",
                    retained, false, true, false, false) ? 4096 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier0, "service-a", "r1", "digest-a",
                    retained, true, true, true, false) ? 8192 else 0) +
            (if not EligibleRecoverySoftware(TierKind::tier1, "service-a", "r1", "digest-a",
                    retained, true, true, false, true) ? 16384 else 0) +
            (if EligibleRecoverySoftware(TierKind::tier1, "service-a", "r1", "digest-a",
                    retained, true, true, true, false) ? 32768 else 0);
    }
}
