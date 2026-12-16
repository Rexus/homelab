package PlatformGuestHandoffProbe {
    private import PlatformRequirements::GuestHandoffAllowed;

    doc /* Each finding concerns the same authorized guest. Start with a current,
        complete match. Withdraw freshness, identity, placement, disk backing,
        attachment and protected profile in turn. No provider is queried here. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if GuestHandoffAllowed(true, true, true, true, true, true) ? 1 else 0) +
            (if not GuestHandoffAllowed(false, true, true, true, true, true) ? 2 else 0) +
            (if not GuestHandoffAllowed(true, false, true, true, true, true) ? 4 else 0) +
            (if not GuestHandoffAllowed(true, true, false, true, true, true) ? 8 else 0) +
            (if not GuestHandoffAllowed(true, true, true, false, true, true) ? 16 else 0) +
            (if not GuestHandoffAllowed(true, true, true, true, false, true) ? 32 else 0) +
            (if not GuestHandoffAllowed(true, true, true, true, true, false) ? 64 else 0);
    }
}
