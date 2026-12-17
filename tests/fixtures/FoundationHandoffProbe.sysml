package FoundationHandoffProbe {
    private import FoundationRequirements::FoundationHandoffAllowed;

    doc /* Synthetic commissioning findings. The two IDs compare the tested catalog
        candidate with the Shared selection. Compare the tested and current approvals
        even when the VMID stays the same. The earlier boot-1 source is independent. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "r1", "r1", true, true, true) ? 1 else 0) +
            (if FoundationHandoffAllowed(true, true, true, true, false, true, true, 9202, 9202, "r2", "r2", true, true, true) ? 2 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, false, true, true, 9101, 9101, "r1", "r1", true, true, true) ? 4 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, true, true, false, true, 9101, 9101, "r1", "r1", true, true, true) ? 8 else 0) +
            (if not FoundationHandoffAllowed(false, true, true, false, true, false, true, 9101, 9101, "r1", "r1", true, true, true) ? 16 else 0) +
            (if not FoundationHandoffAllowed(true, false, true, false, true, false, true, 9101, 9101, "r1", "r1", true, true, true) ? 32 else 0) +
            (if not FoundationHandoffAllowed(true, true, false, false, true, false, true, 9101, 9101, "r1", "r1", true, true, true) ? 64 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, false, 9101, 9101, "r1", "r1", true, true, true) ? 128 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9102, "r1", "r1", true, true, true) ? 256 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 0, 0, "r1", "r1", true, true, true) ? 512 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "r1", "r1", true, false, true) ? 1024 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "r1", "r1", true, true, false) ? 2048 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "r1", "r2", true, true, true) ? 4096 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "", "", true, true, true) ? 8192 else 0) +
            (if not FoundationHandoffAllowed(true, true, true, false, true, false, true, 9101, 9101, "r1", "r1", false, true, true) ? 16384 else 0);
    }
}
