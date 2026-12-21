package WithdrawalReceiptProbe {
    private import IdentityFunctionalArchitecture::WithdrawalAcknowledged;
    private import IdentityProductArchitecture::accessOperations;
    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import ProtectedLoggingRequirements::SensitiveResult;
    private import ProtectedLoggingRequirements::WithdrawalDenialRequired;
    private import ProtectedLoggingRequirements::ReleasePermitted;

    ref item realm : SensitiveOperation = accessOperations.'Remove realm access';
    ref item mapping : SensitiveOperation = accessOperations.'Remove local sign-in';
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, true, true, true, true, false) ? 1 else 0) +
            (if not WithdrawalAcknowledged(realm, "other", "keycloak.withdraw", true, true, true, true, true, true, false) ? 2 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "other", true, true, true, true, true, true, false) ? 4 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", false, true, true, true, true, true, false) ? 8 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, false, true, true, true, true, false) ? 16 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, false, true, true, true, false) ? 32 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, true, false, true, true, false) ? 64 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, true, true, false, true, false) ? 128 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, true, true, true, false, false) ? 256 else 0) +
            (if not WithdrawalAcknowledged(realm, "realm", "keycloak.withdraw", true, true, true, true, true, true, true) ? 512 else 0) +
            (if WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, true, true, true, true, false) ? 1024 else 0) +
            (if not WithdrawalAcknowledged(mapping, "other", "workstation.withdraw", true, true, true, true, true, true, false) ? 2048 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "other", true, true, true, true, true, true, false) ? 4096 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", false, true, true, true, true, true, false) ? 8192 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, false, true, true, true, true, false) ? 16384 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, false, true, true, true, false) ? 32768 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, true, false, true, true, false) ? 65536 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, true, true, false, true, false) ? 131072 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, true, true, true, false, false) ? 262144 else 0) +
            (if not WithdrawalAcknowledged(mapping, "workstation", "workstation.withdraw", true, true, true, true, true, true, true) ? 524288 else 0) +
            (if WithdrawalDenialRequired(true, true) ? 1048576 else 0) +
            (if not ReleasePermitted(SensitiveResult::evidenceOnly, true) ? 2097152 else 0) +
            (if not ReleasePermitted(SensitiveResult::success, true) ? 4194304 else 0);
    }
}
