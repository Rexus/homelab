package HostMaintenanceProbe {
    private import HomelabRecoveryRequirements::HostMaintenancePopulation;
    private import HomelabRecoveryRequirements::HighAvailabilityPopulation;
    private import PlatformRequirements::CapacityQualified;
    private import PlatformRequirements::CapacityScope;
    private import PlatformRequirements::MaintenanceResumeAllowed;
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if HighAvailabilityPopulation(ThreeHostBaseline::configuration.hostCount) ? 1 else 0) +
            (if not HostMaintenancePopulation(ThreeHostBaseline::configuration.hostCount) ? 2 else 0) +
            (if HostMaintenancePopulation(FourHostMaintenance::configuration.hostCount) ? 4 else 0) +
            (if HostMaintenancePopulation(5) ? 8 else 0) +
            (if HostMaintenancePopulation(10) ? 16 else 0) +
            (if HostMaintenancePopulation(100) ? 32 else 0) +
            (if not HostMaintenancePopulation(2) ? 64 else 0) +
            (if not CapacityQualified(CapacityScope::haHosts, 3, 2, 2, true, true, true, true) ? 128 else 0) +
            (if MaintenanceResumeAllowed("pve04", "pve02", "pve02", true,
                CapacityQualified(CapacityScope::haHosts, FourHostMaintenance::configuration.hostCount - 1,
                    3, 3, true, true, true, true), true, true) ? 256 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve02", "pve04", true, true, true, true) ? 512 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve04", "pve04", true, true, true, true) ? 1024 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve02", "pve02", false, true, true, true) ? 2048 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve02", "pve02", true, false, true, true) ? 4096 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve02", "pve02", true, true, false, true) ? 8192 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "pve02", "pve02", true, true, true, false) ? 16384 else 0) +
            (if not CapacityQualified(CapacityScope::haHosts, 4, 3, 3, true, true, true, true) ? 32768 else 0) +
            (if CapacityQualified(CapacityScope::haHosts, 4, 4, 4, true, true, true, true) ? 65536 else 0) +
            (if not MaintenanceResumeAllowed("pve05", "pve01", "pve01", true,
                CapacityQualified(CapacityScope::haHosts, 5 - 1, 3, 3, true, true, true, true), true, true) ? 131072 else 0) +
            (if MaintenanceResumeAllowed("pve05", "pve01", "pve01", true,
                CapacityQualified(CapacityScope::haHosts, 5 - 1, 4, 4, true, true, true, true), true, true) ? 262144 else 0) +
            (if not MaintenanceResumeAllowed("pve04", "", "", true, true, true, true) ? 524288 else 0);
    }
}
