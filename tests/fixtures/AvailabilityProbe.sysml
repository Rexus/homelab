package AvailabilityProbe {
    private import SoftwareIntakeProductArchitecture::CacheService;
    private import SoftwareIntakeProductArchitecture::VirtualCacheGuest;
    private import HomelabRecoveryRequirements::VmDeploymentAllowed;
    private import SoftwareIntakeProductArchitecture::referenceExample;
    private import HomelabRecoveryRequirements::RedundantPopulation;
    private import HomelabRecoveryRequirements::HighAvailabilityPopulation;
    private import HomelabRecoveryRequirements::CanLoseOneUnit;
    private import HomelabRecoveryRequirements::RestorationSla;
    private import HomelabRecoveryRequirements::MeetsRestorationSla;
    part standalone : CacheService {
        attribute :>> memberCount = 1;
        attribute :>> requireVmRedundancy = false;
        part guestA : VirtualCacheGuest subsets members;
        part :>> members = guestA;
    }
    part expanded : SoftwareIntakeProductArchitecture::HostSeparatedCacheService {
        attribute :>> memberCount = 3;
        attribute :>> requireVmRedundancy = true;
        part guestA : VirtualCacheGuest subsets members;
        part guestB : VirtualCacheGuest subsets members;
        part guestC : VirtualCacheGuest subsets members;
        part :>> members = (guestA, guestB, guestC);
    }
    item exampleSla : RestorationSla {
        attribute :>> revision = "test only";
        attribute :>> startEvent = "synthetic fault";
        attribute :>> serviceDeadlineSeconds = 30;
        attribute :>> protectionDeadlineSeconds = 300;
    }
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if not VmDeploymentAllowed(0, false) ? 1 else 0) +
            (if VmDeploymentAllowed(standalone.memberCount, standalone.requireVmRedundancy) ? 2 else 0) +
            (if not VmDeploymentAllowed(1, true) ? 4 else 0) +
            (if VmDeploymentAllowed(referenceExample.memberCount, referenceExample.requireVmRedundancy) ? 8 else 0) +
            (if VmDeploymentAllowed(expanded.memberCount, expanded.requireVmRedundancy) ? 16 else 0) +
            (if SequenceFunctions::size(standalone.members) == 1 ? 32 else 0) +
            (if SequenceFunctions::size(referenceExample.members) == 2 ? 64 else 0) +
            (if SequenceFunctions::size(expanded.members) == 3 ? 128 else 0) +
            (if RedundantPopulation(2) ? 256 else 0) +
            (if not RedundantPopulation(1) ? 512 else 0) +
            (if HighAvailabilityPopulation(3) ? 1024 else 0) +
            (if not HighAvailabilityPopulation(2) ? 2048 else 0) +
            (if CanLoseOneUnit(2, 1, true) ? 4096 else 0) +
            (if not CanLoseOneUnit(2, 2, true) ? 8192 else 0) +
            (if CanLoseOneUnit(3, 2, true) ? 16384 else 0) +
            (if not CanLoseOneUnit(3, 2, false) ? 32768 else 0) +
            (if MeetsRestorationSla(true, true, true, 30, 300, exampleSla) ? 65536 else 0) +
            (if not MeetsRestorationSla(false, true, true, 0, 0, exampleSla) ? 131072 else 0) +
            (if not MeetsRestorationSla(true, true, true, 0, 0, null) ? 262144 else 0) +
            (if not MeetsRestorationSla(true, true, true, 31, 300, exampleSla) ? 524288 else 0) +
            (if not MeetsRestorationSla(true, true, true, 0, 301, exampleSla) ? 1048576 else 0) +
            (if not MeetsRestorationSla(true, true, false, 1, 200, exampleSla) ? 2097152 else 0) +
            (if not MeetsRestorationSla(true, false, true, 0, 5, exampleSla) ? 4194304 else 0) +
            (if not MeetsRestorationSla(true, true, true, -1, 1, exampleSla) ? 8388608 else 0) +
            (if ProxmoxHaBehavior::SeparateGroupFits(expanded.memberCount, 3) ? 16777216 else 0) +
            (if not ProxmoxHaBehavior::SeparateGroupFits(expanded.memberCount, 2) ? 33554432 else 0) +
            (if not ProxmoxHaBehavior::SeparateGroupFits(standalone.memberCount, 3) ? 67108864 else 0) +
            (if ProxmoxHaBehavior::resourceRulePlacementQualified(true,
                referenceExample.'Keep Separate'.affinity, true, false, true) ? 134217728 else 0) +
            (if not ProxmoxHaBehavior::resourceRulePlacementQualified(true,
                referenceExample.'Keep Separate'.affinity, true, true, false) ? 268435456 else 0) +
            (if PlatformConfiguration::OneHostQuorumPlacement(3, 5, 3, (2, 2, 1)) and
                not PlatformConfiguration::SeparateVmPlacement(3, 5, (2, 2, 1)) ? 536870912 else 0) +
            (if PlatformConfiguration::SeparateVmPlacement(5, 5, (1, 1, 1, 1, 1)) and
                not PlatformConfiguration::SeparateVmPlacement(5, 5, (2, 1, 1, 1, 0)) ? 1073741824 else 0);
    }
}
