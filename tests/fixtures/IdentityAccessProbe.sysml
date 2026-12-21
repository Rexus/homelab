package IdentityAccessProbe {
    private import IdentityFunctionalArchitecture::ScopedDecision;
    private import IdentityFunctionalArchitecture::WithdrawalComplete;
    private import IdentityFunctionalArchitecture::IndependentAccess;
    private import IdentityFunctionalArchitecture::TemporaryLocalAllowed;
    private import IdentityFunctionalArchitecture::TransitionComplete;
    private import IdentityFunctionalArchitecture::CredentialRecoveryComplete;
    private import IdentityFunctionalArchitecture::HumanProofAccepted;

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
            (if not IndependentAccess(true, true, true, true, true, false) ? 32768 else 0) +
            (if TemporaryLocalAllowed(true, true, true, 15, true, true, true) ? 65536 else 0) +
            (if not TemporaryLocalAllowed(true, true, true, 14, true, true, true) ? 131072 else 0) +
            (if not TemporaryLocalAllowed(false, true, true, 15, true, true, true) ? 262144 else 0) +
            (if not TemporaryLocalAllowed(true, true, false, 15, true, true, true) ? 524288 else 0) +
            (if not TemporaryLocalAllowed(true, true, true, 15, false, true, true) ? 1048576 else 0) +
            (if not TemporaryLocalAllowed(true, true, true, 15, true, false, true) ? 2097152 else 0) +
            (if TransitionComplete(true, true, true) ? 4194304 else 0) +
            (if not TransitionComplete(true, false, true) ? 8388608 else 0) +
            (if not TransitionComplete(true, true, false) ? 16777216 else 0) +
            (if CredentialRecoveryComplete(true, true, true, true, true, true) ? 33554432 else 0) +
            (if not CredentialRecoveryComplete(false, true, true, true, true, true) ? 67108864 else 0) +
            (if not CredentialRecoveryComplete(true, false, true, true, true, true) ? 134217728 else 0) +
            (if not CredentialRecoveryComplete(true, true, true, false, true, true) ? 268435456 else 0) +
            (if not CredentialRecoveryComplete(true, true, true, true, true, false) ? 536870912 else 0) +
            (if not HumanProofAccepted(true, false, true, true, true) ? 1073741824 else 0);
    }
}
