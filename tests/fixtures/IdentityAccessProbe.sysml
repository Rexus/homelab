package IdentityAccessProbe {
    private import IdentityFunctionalArchitecture::ScopedDecision;
    private import IdentityFunctionalArchitecture::WithdrawalComplete;
    private import IdentityFunctionalArchitecture::IndependentAccess;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ScopedDecision(true, true, true, true, true) ? 1 else 0) +
            (if ScopedDecision(true, true, false, false, false) ? 2 else 0) +
            (if not ScopedDecision(true, true, false, true, true) ? 4 else 0) +
            (if not ScopedDecision(true, false, true, true, true) ? 8 else 0) +
            (if not ScopedDecision(false, true, true, true, true) ? 16 else 0) +
            (if not ScopedDecision(true, true, false, false, true) ? 32 else 0) +
            (if WithdrawalComplete(true, true, true, true, true, 60, 60) ? 64 else 0) +
            (if not WithdrawalComplete(false, true, true, true, true, 0, 60) ? 128 else 0) +
            (if not WithdrawalComplete(true, false, true, true, true, 30, 60) ? 256 else 0) +
            (if not WithdrawalComplete(true, true, true, false, true, 30, 60) ? 512 else 0) +
            (if not WithdrawalComplete(true, true, true, true, false, 30, 60) ? 1024 else 0) +
            (if not WithdrawalComplete(true, true, true, true, true, 61, 60) ? 2048 else 0) +
            (if IndependentAccess(true, true, true, true, true, true) ? 4096 else 0) +
            (if not IndependentAccess(true, true, false, true, true, true) ? 8192 else 0) +
            (if not IndependentAccess(true, true, true, true, false, true) ? 16384 else 0) +
            (if not IndependentAccess(true, true, true, true, true, false) ? 32768 else 0);
    }
}
