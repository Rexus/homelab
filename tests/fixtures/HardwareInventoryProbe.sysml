package HardwareInventoryProbe {
    private import PlatformConfiguration::HostCapacityMatches;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if HostCapacityMatches(8, 8, 61440, 61440) ? 1 else 0) +
            (if HostCapacityMatches(24, 24, 120000, 128000) ? 2 else 0) +
            (if not HostCapacityMatches(8, 16, 61440, 61440) ? 4 else 0) +
            (if not HostCapacityMatches(8, 8, 61440, 61439) ? 8 else 0) +
            (if not HostCapacityMatches(0, 0, 1, 1) ? 16 else 0) +
            (if not HostCapacityMatches(8, 8, 0, 61440) ? 32 else 0);
    }
}
