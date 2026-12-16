package PlatformGuestHandoffProbe {
    private import PlatformRequirements::GuestCreationAllowed;
    private import PlatformRequirements::GuestEvidenceCurrent;
    private import PlatformRequirements::GuestHandoffAllowed;

    doc /* Synthetic decisions only. Each set starts from an eligible case.
        Refuse a denied or unqualified request before creation. Reject stale or
        unrelated observations even between peers in the same request. After
        creation, withdraw one confirmed finding at a time. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if GuestHandoffAllowed(true, true, true, true, true, true) ? 1 else 0) +
            (if not GuestHandoffAllowed(false, true, true, true, true, true) ? 2 else 0) +
            (if not GuestHandoffAllowed(true, false, true, true, true, true) ? 4 else 0) +
            (if not GuestHandoffAllowed(true, true, false, true, true, true) ? 8 else 0) +
            (if not GuestHandoffAllowed(true, true, true, false, true, true) ? 16 else 0) +
            (if not GuestHandoffAllowed(true, true, true, true, false, true) ? 32 else 0) +
            (if not GuestHandoffAllowed(true, true, true, true, true, false) ? 64 else 0) +

            (if GuestCreationAllowed(true, true, true, "base", "base", true) ? 128 else 0) +
            (if not GuestCreationAllowed(false, true, true, "base", "base", true) ? 256 else 0) +
            (if not GuestCreationAllowed(true, false, true, "base", "base", true) ? 512 else 0) +
            (if not GuestCreationAllowed(true, true, false, "base", "base", true) ? 1024 else 0) +
            (if not GuestCreationAllowed(true, true, true, "", "", true) ? 2048 else 0) +
            (if not GuestCreationAllowed(true, true, true, "other", "base", true) ? 4096 else 0) +
            (if not GuestCreationAllowed(true, true, true, "base", "base", false) ? 8192 else 0) +
            (if not GuestCreationAllowed(true, true, true, "base", "base", null) ? 16384 else 0) +

            (if GuestEvidenceCurrent("a", "cache-1", "a", "cache-1", true) ? 32768 else 0) +
            (if not GuestEvidenceCurrent("a", "cache-1", "a", "cache-1", false) ? 65536 else 0) +
            (if not GuestEvidenceCurrent("", "intake-1", "", "intake-1", true) ? 131072 else 0) +
            (if not GuestEvidenceCurrent("a", "", "a", "", true) ? 262144 else 0) +
            (if not GuestEvidenceCurrent("b", "intake-1", "a", "intake-1", true) ? 524288 else 0) +
            (if not GuestEvidenceCurrent("a", "cache-1", "a", "cache-2", true) ? 1048576 else 0);
    }
}
