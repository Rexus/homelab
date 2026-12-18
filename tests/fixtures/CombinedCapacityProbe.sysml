package CombinedCapacityProbe {
    private import PlatformConfiguration::TopologyAllowed;
    private import PlatformConfiguration::ResourceBudgetFits;
    private import PlatformConfiguration::QuorumRetained;
    private import PlatformConfiguration::CombinedPlacementAllowed;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if TopologyAllowed(false, 3, ThreeHostBaseline::configuration.hostCount) ? 1 else 0) +
            (if TopologyAllowed(true, 4, FourHostMaintenance::configuration.hostCount) ? 2 else 0) +
            (if not TopologyAllowed(true, 3, ThreeHostBaseline::configuration.hostCount) ? 4 else 0) +
            (if TopologyAllowed(true, 10, 10) and TopologyAllowed(false, 5, 5) ? 8 else 0) +
            (if not TopologyAllowed(false, 4, 5) and not TopologyAllowed(true, 5, 4) ? 16 else 0) +
            (if not TopologyAllowed(false, 2, 2) ? 32 else 0) +
            (if ResourceBudgetFits(16, 2, (6, 4, 4)) ? 64 else 0) +
            (if not ResourceBudgetFits(16, 3, (6, 4, 4)) ? 128 else 0) +
            (if not ResourceBudgetFits(16, 2, (6, -1, 4)) ? 256 else 0) +
            (if not ResourceBudgetFits(16, -1, (6, 4, 4)) ? 512 else 0) +
            (if QuorumRetained(4, 3, 3) and not QuorumRetained(4, 3, 2) ? 1024 else 0) +
            (if QuorumRetained(5, 3, 3) ? 2048 else 0) +
            (if not QuorumRetained(5, 4, 3) ? 4096 else 0) +
            (if not QuorumRetained(4, 2, 2) ? 8192 else 0) +
            (if not QuorumRetained(3, 2, 4) ? 16384 else 0) +
            (if CombinedPlacementAllowed(true, true, true, true, true, true, true) ? 32768 else 0) +
            (if not CombinedPlacementAllowed(false, true, true, true, true, true, true) ? 65536 else 0) +
            (if not CombinedPlacementAllowed(true, false, true, true, true, true, true) and
                not CombinedPlacementAllowed(true, true, false, true, true, true, true) ? 131072 else 0) +
            (if not CombinedPlacementAllowed(true, true, true, false, true, true, true) and
                not CombinedPlacementAllowed(true, true, true, true, false, true, true) ? 262144 else 0) +
            (if not CombinedPlacementAllowed(true, true, true, true, true, false, true) and
                not CombinedPlacementAllowed(true, true, true, true, true, true, false) ? 524288 else 0);
    }
}
