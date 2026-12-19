package HardwareSizingProbe {
    private import PlatformConfiguration::*;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if SurvivingPopulation(3, false, 1, 2) ? 1 else 0) +
            (if SurvivingPopulation(4, true, 1, 2) ? 2 else 0) +
            (if SurvivingPopulation(7, true, 2, 4) ? 4 else 0) +
            (if not SurvivingPopulation(3, true, 1, 2) ? 8 else 0) +
            (if not SurvivingPopulation(5, true, 2, 3) ? 16 else 0) +
            (if TotalCommitment(3, (4, 4, 8), 16) ? 32 else 0) +
            (if not TotalCommitment(2, (4, 4, 8), 16) ? 64 else 0) +
            (if not TotalCommitment(3, (4, 4, 8), 12) ? 128 else 0) +
            (if not TotalCommitment(2, (-1, 4), 3) ? 256 else 0) +
            (if UnsharedCapacity(8192, 25, 10240) ? 512 else 0) +
            (if not UnsharedCapacity(8192, 25, 10239) ? 1024 else 0) +
            (if CpuCapacity(16, 25, 10, 40, 80, 200) ? 2048 else 0) +
            (if not CpuCapacity(16, 25, 10, 41, 80, 200) ? 4096 else 0) +
            (if not CpuCapacity(16, 25, 10, 40, 80, 199) ? 8192 else 0) +
            (if not CpuCapacity(16, 0, 15, 100, 100, 200) ? 16384 else 0) +
            (if ReplicatedCapacity(3, 2, 3, 1, 720, 720) ? 32768 else 0) +
            (if ReplicatedCapacity(4, 2, 6, 2, 700, 720) ? 65536 else 0) +
            (if not ReplicatedCapacity(3, 2, 5, 2, 700, 720) ? 131072 else 0) +
            (if not ReplicatedCapacity(3, 2, 3, 1, 721, 720) ? 262144 else 0) +
            (if not ReplicatedCapacity(3, 2, 2, 0, 700, 720) ? 524288 else 0) +
            (if ProtectionRenewed(true, true, true, true, true) ? 1048576 else 0) +
            (if not ProtectionRenewed(false, true, true, true, true) ? 2097152 else 0) +
            (if not ProtectionRenewed(true, false, true, true, true) ? 4194304 else 0) +
            (if not ProtectionRenewed(true, true, false, true, true) ? 8388608 else 0) +
            (if not ProtectionRenewed(true, true, true, false, true) ? 16777216 else 0) +
            (if not ProtectionRenewed(true, true, true, true, false) ? 33554432 else 0) +
            (if ManagerPair(4, 2, (1, 1, 0, 0)) ? 67108864 else 0) +
            (if ManagerPair(5, 2, (0, 1, 0, 0, 1)) ? 134217728 else 0) +
            (if not ManagerPair(4, 2, (2, 0, 0, 0)) ? 268435456 else 0) +
            (if not ManagerPair(4, 2, (1, 1, 1, 0)) and not ManagerPair(4, 1, (1, 0, 0, 0)) ? 536870912 else 0);
    }
}
