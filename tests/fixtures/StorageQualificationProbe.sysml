package StorageQualificationProbe {
    private import PlatformConfiguration::StorageHeadroom;
    private import PlatformConfiguration::ReplicatedCapacity;
    private import PlatformConfiguration::RebuildCapacity;
    private import PlatformConfiguration::RebuildAtMilestone;
    private import PlatformConfiguration::ManagerPlacement;
    private import PlatformConfiguration::ManagerRetained;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if StorageHeadroom(32, 32, 0) ? 1 else 0) +
            (if StorageHeadroom(910, 300, 600) ? 2 else 0) +
            (if StorageHeadroom(900, 300, 600) ? 4 else 0) +
            (if not StorageHeadroom(899, 300, 600) ? 8 else 0) +
            (if not StorageHeadroom(10, -1, 0) ? 16 else 0) +
            (if not StorageHeadroom(10, 0, -1) ? 32 else 0) +
            (if not ReplicatedCapacity(FourHostMaintenance::configuration.ceph.poolReplicaCount,
                FourHostMaintenance::configuration.ceph.minimumReplicasForIO,
                FourHostMaintenance::configuration.ceph.storageHostCount, 2, 858, 1440) ? 64 else 0) +
            (if not ReplicatedCapacity(3, 2, 5, 2, 858, 1440) ? 128 else 0) +
            (if not ReplicatedCapacity(3, 2, 6, 2, 858, 1440) ? 256 else 0) +
            (if ReplicatedCapacity(4, 2, 4, 2, 858, 1440) and
                not RebuildCapacity(4, 2, 858, 1440) ? 512 else 0) +
            (if ReplicatedCapacity(4, 2, 5, 2, 858, 1440) and
                not RebuildCapacity(4, 3, 858, 1440) ? 1024 else 0) +
            (if ReplicatedCapacity(4, 2, 6, 2, 858, 1440) and
                RebuildCapacity(4, 4, 858, 1440) ? 2048 else 0) +
            (if RebuildCapacity(4, 4, 858, 858) ? 4096 else 0) +
            (if not RebuildCapacity(4, 4, 858, 857) ? 8192 else 0) +
            (if not RebuildCapacity(4, 3, 0, 0) ? 16384 else 0) +
            (if not RebuildCapacity(4, 4, -1, 858) ? 32768 else 0) +
            (if ManagerPlacement(5, 3, (1, 1, 1, 0, 0)) ? 65536 else 0) +
            (if not ManagerPlacement(5, 3, (2, 1, 0, 0, 0)) ? 131072 else 0) +
            (if ManagerRetained(3, 1) ? 262144 else 0) +
            (if not ManagerRetained(FourHostMaintenance::configuration.ceph.managerCount, 0) ? 524288 else 0) +
            (if not ManagerRetained(2, 3) ? 1048576 else 0) +
            (if RebuildAtMilestone(4, 3, 1, false, 858, 858) ? 2097152 else 0) +
            (if not RebuildAtMilestone(4, 3, 0, false, 858, 858) ? 4194304 else 0) +
            (if not RebuildAtMilestone(4, 3, 1, true, 858, 858) ? 8388608 else 0) +
            (if not RebuildAtMilestone(4, 2, 2, false, 858, 858) ? 16777216 else 0) +
            (if not RebuildAtMilestone(4, 3, 1, false, 858, 857) ? 33554432 else 0) +
            (if RebuildAtMilestone(4, 4, 0, true, 858, 858) ? 67108864 else 0);
    }
}
