package CephHostMediaProbe {
    private import ScalarValues::Integer;
    private import PlatformProductArchitecture::CephPhysicalStorageDevice;
    private import PlatformProductArchitecture::CephBlockExtent;
    private import PlatformProductArchitecture::hostMediaInScope;

    part firstOwned : CephPhysicalStorageDevice;
    part sharedOwned : CephPhysicalStorageDevice;
    part foreign : CephPhysicalStorageDevice;

    part dataOnTwoDevices : CephBlockExtent {
        ref part :>> physicalBacking = (firstOwned, sharedOwned);
    }
    part metadataSharesDevice : CephBlockExtent {
        ref part :>> physicalBacking = sharedOwned;
    }
    part foreignOnly : CephBlockExtent {
        ref part :>> physicalBacking = foreign;
    }
    part partlyForeign : CephBlockExtent {
        ref part :>> physicalBacking = (sharedOwned, foreign);
    }

    calc def Prove {
        return scenarioMask : Integer =
            (if hostMediaInScope((firstOwned, sharedOwned), dataOnTwoDevices) ? 1 else 0) +
            (if hostMediaInScope((firstOwned, sharedOwned), (dataOnTwoDevices, metadataSharesDevice)) ? 2 else 0) +
            (if not hostMediaInScope((firstOwned, sharedOwned), foreignOnly) ? 4 else 0) +
            (if not hostMediaInScope((firstOwned, sharedOwned), (dataOnTwoDevices, partlyForeign)) ? 8 else 0);
    }
}
