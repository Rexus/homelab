package HostAdministrationProbe {
    private import HomelabLogicalArchitecture::TierKind;
    private import IdentityFunctionalArchitecture::HumanProofAccepted;
    private import IdentityFunctionalArchitecture::HostEntryAllowed;
    private import IdentityFunctionalArchitecture::PairedGrantMatches;
    private import IdentityFunctionalArchitecture::AccountSwitchAllowed;
    private import IdentityFunctionalArchitecture::PrivilegedActionAllowed;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if HumanProofAccepted(true, true, true, true, true) ? 1 else 0) +
            (if not HostEntryAllowed(
                true, true, true, true, TierKind::tier2, true, TierKind::tier2, true) ? 2 else 0) +
            (if not HumanProofAccepted(true, true, false, true, true) ? 4 else 0) +
            (if not HumanProofAccepted(true, true, true, false, true) ? 8 else 0) +
            (if not HumanProofAccepted(true, true, true, true, false) ? 16 else 0) +
            (if HostEntryAllowed(
                true, true, true, true, TierKind::tier0, true, TierKind::tier0, true) ? 32 else 0) +
            (if HostEntryAllowed(
                true, true, true, true, TierKind::tier1, true, TierKind::tier1, true) ? 64 else 0) +
            (if HostEntryAllowed(
                true, true, true, true, TierKind::tier2, false, TierKind::tier2, false) ? 128 else 0) +
            (if not HostEntryAllowed(
                true, true, true, true, TierKind::tier0, false, TierKind::tier0, true) ? 256 else 0) +
            (if not HostEntryAllowed(
                true, true, true, true, TierKind::tier1, false, TierKind::tier1, true) ? 512 else 0) +
            (if not HostEntryAllowed(
                true, true, true, true, TierKind::tier0, true, TierKind::tier1, true) ? 1024 else 0) +
            (if not HostEntryAllowed(
                true, true, false, true, TierKind::tier0, true, TierKind::tier0, true) ? 2048 else 0) +
            (if not HostEntryAllowed(
                false, true, true, true, TierKind::tier0, true, TierKind::tier0, true) ? 4096 else 0) +
            (if PairedGrantMatches("lee", "lee_adm", "lee_adm", "host", "host",
                TierKind::tier1, TierKind::tier1, true, true) ? 8192 else 0) +
            (if not PairedGrantMatches("pat", "lee_adm", "lee_adm", "host", "host",
                TierKind::tier1, TierKind::tier1, true, true) ? 16384 else 0) +
            (if not PairedGrantMatches("lee", "lee_adm", "lee_adm", "host", "host",
                TierKind::tier1, TierKind::tier1, false, true) ? 32768 else 0) +
            (if not PairedGrantMatches("lee", "lee_adm", "lee_adm", "host", "peer",
                TierKind::tier1, TierKind::tier1, true, true) ? 65536 else 0) +
            (if not PairedGrantMatches("lee", "lee_adm", "lee_adm", "host", "host",
                TierKind::tier0, TierKind::tier1, true, true) ? 131072 else 0) +
            (if not PairedGrantMatches("lee", "lee_adm", "lee_adm", "host", "host",
                TierKind::tier1, TierKind::tier1, true, false) ? 262144 else 0) +
            (if AccountSwitchAllowed(true, true, true, true, true, "ordinary", "admin") ? 524288 else 0) +
            (if not AccountSwitchAllowed(true, true, false, true, true, "ordinary", "admin") ? 1048576 else 0) +
            (if not AccountSwitchAllowed(true, true, true, false, true, "ordinary", "admin") ? 2097152 else 0) +
            (if not AccountSwitchAllowed(true, true, true, true, true, "ordinary", "ordinary") ? 4194304 else 0) +
            (if not AccountSwitchAllowed(true, true, true, true, false, "ordinary", "admin") ? 8388608 else 0) +
            (if PrivilegedActionAllowed(true, true, true, false, true, false, false) ? 16777216 else 0) +
            (if PrivilegedActionAllowed(true, true, true, true, false, true, true) ? 33554432 else 0) +
            (if not PrivilegedActionAllowed(false, false, true, false, true, false, false) ? 67108864 else 0) +
            (if not PrivilegedActionAllowed(true, true, true, false, false, false, false) ? 134217728 else 0) +
            (if not PrivilegedActionAllowed(true, true, true, true, true, false, true) ? 268435456 else 0) +
            (if not PrivilegedActionAllowed(true, true, false, false, true, false, false) ? 536870912 else 0) +
            (if not PrivilegedActionAllowed(true, true, true, true, true, true, false) ? 1073741824 else 0);
    }
}
