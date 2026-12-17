package ProtectedCapacityProbe {
    private import PlatformRequirements::CapacityScope;
    private import PlatformRequirements::CapacityFits;
    private import PlatformRequirements::CapacityQualified;
    private import PlatformRequirements::RepairAllowed;
    private import PlatformRequirements::SurvivorPath;
    private import SoftwareIntakeProductArchitecture::referenceExample;
    private import ThreeHostBaseline::configuration;

    doc /* Synthetic admission, observed capacity, authority and survivor checks.
        The final cases read the three selected populations from the lifecycle usages. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if CapacityFits(CapacityScope::guest, 1, 1) ? 1 else 0) +
            (if not CapacityFits(CapacityScope::guest, 0, 1) ? 2 else 0) +
            (if not CapacityFits(CapacityScope::guest, 1, 0) ? 4 else 0) +
            (if not CapacityFits(CapacityScope::separatedGroup, 1, 2) ? 8 else 0) +
            (if not CapacityFits(CapacityScope::separatedGroup, 2, 1) ? 16 else 0) +
            (if CapacityFits(CapacityScope::separatedGroup, referenceExample.memberCount, configuration.hostCount) ? 32 else 0) +
            (if CapacityFits(CapacityScope::separatedGroup, 4, 5) ? 64 else 0) +
            (if not CapacityFits(CapacityScope::haHosts, 2, 3) ? 128 else 0) +
            (if CapacityFits(CapacityScope::haHosts, configuration.hostCount, configuration.hostCount) ? 256 else 0) +
            (if CapacityFits(CapacityScope::haHosts, 20, 20) ? 512 else 0) +
            (if CapacityQualified(CapacityScope::guest, 1, 1, 1, true, true, true, true) ? 1024 else 0) +
            (if not CapacityQualified(CapacityScope::guest, 1, 0, 1, true, true, true, true) ? 2048 else 0) +
            (if not CapacityQualified(CapacityScope::separatedGroup, 2, 1, 2, true, true, true, true) ? 4096 else 0) +
            (if not CapacityQualified(CapacityScope::separatedGroup, 2, 2, 2, false, true, true, true) ? 8192 else 0) +
            (if not CapacityQualified(CapacityScope::separatedGroup, 2, 2, 2, true, false, true, true) ? 16384 else 0) +
            (if not CapacityQualified(CapacityScope::separatedGroup, 2, 2, 2, true, true, true, false) ? 32768 else 0) +
            (if CapacityQualified(CapacityScope::separatedGroup, 2, 2, 2, true, true, true, true) ? 65536 else 0) +
            (if not CapacityQualified(CapacityScope::haHosts, 3, 2, 2, true, true, true, true) ? 131072 else 0) +
            (if not CapacityQualified(CapacityScope::haHosts, 3, 3, 3, true, true, false, true) ? 262144 else 0) +
            (if CapacityQualified(CapacityScope::haHosts, 3, 3, 3, true, true, true, true) ? 524288 else 0) +
            (if not RepairAllowed(false, true, true) ? 1048576 else 0) +
            (if not RepairAllowed(true, false, true) ? 2097152 else 0) +
            (if not RepairAllowed(true, true, false) ? 4194304 else 0) +
            (if RepairAllowed(true, true, true) ? 8388608 else 0) +
            (if not SurvivorPath(0, true) ? 16777216 else 0) +
            (if not SurvivorPath(1, false) ? 33554432 else 0) +
            (if SurvivorPath(1, true) ? 67108864 else 0) +
            (if SoftwareIntakeProductArchitecture::recoverPublisher.selectedCount == 1 and
                SoftwareIntakeProductArchitecture::recoverPublisher.recordLoss.remaining == 0 ? 134217728 else 0) +
            (if SoftwareIntakeProductArchitecture::protectCachePair.selectedCount == 2 and
                SoftwareIntakeProductArchitecture::protectCachePair.recordLoss.remaining == 1 ? 268435456 else 0) +
            (if PlatformProductArchitecture::recoverHostCapacity.selectedCount == 3 and
                PlatformProductArchitecture::recoverHostCapacity.recordLoss.remaining == 2 ? 536870912 else 0) +
            (if PlatformRequirements::GroupChangeAllowed(true, true) and
                not PlatformRequirements::GroupChangeAllowed(true, false) and
                not PlatformRequirements::GroupChangeAllowed(false, true) ? 1073741824 else 0);
    }
}
