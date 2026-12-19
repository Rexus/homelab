package HardwareInventoryProbe {
    private import PlatformConfiguration::HostCapacityMatches;
    private import ProxmoxHostNetworkRealization::SwitchedLinkMatches;
    private import ProxmoxHostNetworkRealization::CorosyncBondRedundancy;
    doc /* Synthetic hardware inventory. Exercise management, storage, secondary quorum
        on a jumbo path and a different eligible member count and MTU. Reject a missing
        member, drift at every layer, an oversized VLAN and two wrong route selections. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if HostCapacityMatches(8, 8, 61440, 61440) ? 1 else 0) +
            (if HostCapacityMatches(24, 24, 120000, 128000) ? 2 else 0) +
            (if not HostCapacityMatches(8, 16, 61440, 61440) ? 4 else 0) +
            (if not HostCapacityMatches(8, 8, 61440, 61439) ? 8 else 0) +
            (if not HostCapacityMatches(0, 0, 1, 1) ? 16 else 0) +
            (if not HostCapacityMatches(8, 8, 0, 61440) ? 32 else 0) +
            (if SwitchedLinkMatches(2, 2, 1500, 1500, 1500, 1500, 1500, 1500, true, true) ? 64 else 0) +
            (if SwitchedLinkMatches(2, 2, 9000, 9000, 9000, 9000, 9000, 9000, false, false) ? 128 else 0) +
            (if SwitchedLinkMatches(2, 2, 9000, 9000, 9000, 9000, 1500, 1500, false, false) ? 256 else 0) +
            (if SwitchedLinkMatches(4, 4, 8000, 8000, 8000, 8000, 8000, 8000, false, false) ? 512 else 0) +
            (if not SwitchedLinkMatches(2, 1, 1500, 1500, 1500, 1500, 1500, 1500, true, true) ? 1024 else 0) +
            (if not SwitchedLinkMatches(2, 2, 9000, 1500, 9000, 9000, 9000, 9000, false, false) ? 2048 else 0) +
            (if not SwitchedLinkMatches(2, 2, 9000, 9000, 1500, 9000, 9000, 9000, false, false) ? 4096 else 0) +
            (if not SwitchedLinkMatches(2, 2, 9000, 9000, 9000, 1500, 9000, 9000, false, false) ? 8192 else 0) +
            (if not SwitchedLinkMatches(2, 2, 9000, 9000, 9000, 9000, 1500, 9000, false, false) ? 16384 else 0) +
            (if not SwitchedLinkMatches(2, 2, 1500, 1500, 1500, 1500, 9000, 9000, false, false) ? 32768 else 0) +
            (if not SwitchedLinkMatches(2, 2, 1500, 1500, 1500, 1500, 1500, 1500, true, false) ? 65536 else 0) +
            (if not SwitchedLinkMatches(2, 2, 9000, 9000, 9000, 9000, 9000, 9000, false, true) ? 131072 else 0) +
            (if CorosyncBondRedundancy(2, true, true, true) ? 262144 else 0) +
            (if not CorosyncBondRedundancy(1, true, true, true) ? 524288 else 0) +
            (if not CorosyncBondRedundancy(2, false, true, true) ? 1048576 else 0) +
            (if not CorosyncBondRedundancy(2, true, false, true) ? 2097152 else 0) +
            (if not CorosyncBondRedundancy(2, true, true, false) ? 4194304 else 0);
    }
}
