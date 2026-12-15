package FoundationHandoffProbe {
    private import FoundationRequirements::FoundationHandoffAllowed;

    doc /* Synthetic commissioning findings. The two IDs compare the tested catalog
        candidate with the Shared selection. The earlier boot-1 source is independent. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, true, true) ? 1 else 0) +
            (if FoundationHandoffAllowed(true, true, true, true, false, true, true, 9202, 9202, true, true) ? 2 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, false, true, true, 9101, 9101, true, true) ? 4 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, true, true, false, true, 9101, 9101, true, true) ? 8 else 0) +
            (if not FoundationHandoffAllowed(false, true, true, false, true, false, true, 9101, 9101, true, true) ? 16 else 0) +
            (if not FoundationHandoffAllowed(true, false, true, false, true, false, true, 9101, 9101, true, true) ? 32 else 0) +
            (if not FoundationHandoffAllowed(true, true, false, false, true, false, true, 9101, 9101, true, true) ? 64 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, false, 9101, 9101, true, true) ? 128 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9102, true, true) ? 256 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 0, 0, true, true) ? 512 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, false, true) ? 1024 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, true, false) ? 2048 else 0);
    }
}
