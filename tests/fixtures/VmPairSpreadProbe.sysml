package VmPairSpreadProbe {
    private import PlatformConfiguration::BalancedPairLoad;
    private import PlatformConfiguration::SeparateVmPlacement;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if BalancedPairLoad(3, 3, 2, (2, 2, 2)) ? 1 else 0) +
            (if not BalancedPairLoad(2, 3, 2, (3, 3)) ? 2 else 0) +
            (if BalancedPairLoad(2, 3, 3, (3, 3)) ? 4 else 0) +
            (if BalancedPairLoad(5, 3, 2, (2, 1, 1, 1, 1)) ? 8 else 0) +
            (if not BalancedPairLoad(3, 3, 3, (1, 2, 3)) ? 16 else 0) +
            (if not BalancedPairLoad(3, 3, 3, (2, 2, 1)) ? 32 else 0) +
            (if SeparateVmPlacement(3, 2, (1, 1, 0)) and
                SeparateVmPlacement(3, 2, (1, 0, 1)) and
                SeparateVmPlacement(3, 2, (0, 1, 1)) ? 64 else 0) +
            (if not SeparateVmPlacement(3, 2, (2, 0, 0)) ? 128 else 0) +
            (if SeparateVmPlacement(2, 2, (1, 1)) ? 256 else 0) +
            (if not BalancedPairLoad(1, 1, 2, (2)) ? 512 else 0);
    }
}
