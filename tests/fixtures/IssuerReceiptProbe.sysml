package IssuerReceiptProbe {
    private import CryptographicTrustRequirements::IssuerTerminal;
    private import CryptographicTrustRequirements::IssuerTerminalMatches;
    private import CryptographicTrustRequirements::IssuerSuccessAllowed;
    private import CryptographicTrustProductArchitecture::issuerOperations;
    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import ProtectedLoggingRequirements::SensitiveResult;
    private import ProtectedLoggingRequirements::SensitiveSetMatches;
    private import ProtectedLoggingRequirements::WithdrawalDenialRequired;
    private import ProtectedLoggingRequirements::ReleasePermitted;

    ref item issue : SensitiveOperation = issuerOperations.'Issue or renew a certificate';
    ref item revoke : SensitiveOperation = issuerOperations.'Revoke a certificate';
    item original : IssuerTerminal {
        attribute :>> realm = "a";
        attribute :>> generation = "g1";
        attribute :>> workflow = "w1";
        attribute :>> serial = "11";
        attribute :>> leafIdentity = "leaf-a";
        attribute :>> originalDigest = "event-a";
    }
    item rotation : IssuerTerminal {
        attribute :>> realm = "a";
        attribute :>> generation = "new";
        attribute :>> workflow = "w1";
        attribute :>> serial = "11";
        attribute :>> leafIdentity = "leaf-a";
        attribute :>> originalDigest = "event-a";
    }
    item emptyRealm : IssuerTerminal {
        attribute :>> realm = "";
        attribute :>> generation = "g1";
        attribute :>> workflow = "w1";
        attribute :>> serial = "11";
        attribute :>> leafIdentity = "leaf-a";
        attribute :>> originalDigest = "event-a";
    }

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if IssuerTerminalMatches(original, "a", "g1", "w1", "11", "leaf-a", "event-a", "event-a") ? 1 else 0) +
            (if IssuerTerminalMatches(rotation, "a", "new", "w1", "11", "leaf-a", "event-a", "event-a") ? 2 else 0) +
            (if not IssuerTerminalMatches(original, "new", "g1", "w1", "11", "leaf-a", "event-a", "event-a") ? 4 else 0) +
            (if not IssuerTerminalMatches(original, "a", "new", "w1", "11", "leaf-a", "event-a", "event-a") ? 8 else 0) +
            (if not IssuerTerminalMatches(original, "a", "g1", "new", "11", "leaf-a", "event-a", "event-a") ? 16 else 0) +
            (if not IssuerTerminalMatches(original, "a", "g1", "w1", "new", "leaf-a", "event-a", "event-a") ? 32 else 0) +
            (if not IssuerTerminalMatches(original, "a", "g1", "w1", "11", "new", "event-a", "event-a") ? 64 else 0) +
            (if not IssuerTerminalMatches(original, "a", "g1", "w1", "11", "leaf-a", "new", "event-a") ? 128 else 0) +
            (if not IssuerTerminalMatches(original, "a", "g1", "w1", "11", "leaf-a", "event-a", "new") ? 256 else 0) +
            (if not IssuerTerminalMatches(emptyRealm, "", "g1", "w1", "11", "leaf-a", "event-a", "event-a") ? 512 else 0) +
            (if IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, true, SensitiveResult::success) ? 1024 else 0) +
            (if IssuerSuccessAllowed(revoke, true, "REVOKED", true, true, true, true, SensitiveResult::success) ? 2048 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "REVOKED", true, true, true, true, SensitiveResult::success) ? 4096 else 0) +
            (if not IssuerSuccessAllowed(revoke, true, "CRL_ISSUANCE_PENDING", true, true, true, true, SensitiveResult::success) ? 8192 else 0) +
            (if not IssuerSuccessAllowed(revoke, true, "ISSUED", true, true, true, true, SensitiveResult::success) ? 16384 else 0) +
            (if not IssuerSuccessAllowed(revoke, false, "ISSUED", true, true, true, true, SensitiveResult::success) ? 32768 else 0) +
            (if not IssuerSuccessAllowed(issue, true, "REVOKED", true, true, true, true, SensitiveResult::success) ? 65536 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", false, true, true, true, SensitiveResult::success) ? 131072 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, false, true, true, SensitiveResult::success) ? 262144 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, false, true, SensitiveResult::success) ? 524288 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, false, SensitiveResult::success) ? 1048576 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, true, SensitiveResult::pending) ? 2097152 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, true, SensitiveResult::evidenceOnly) ? 4194304 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, true, SensitiveResult::uncertain) ? 8388608 else 0) +
            (if not IssuerSuccessAllowed(issue, false, "ISSUED", true, true, true, true, SensitiveResult::refused) ? 16777216 else 0) +
            (if SensitiveSetMatches(issuerOperations.operations, (revoke, issue)) ? 33554432 else 0) +
            (if not SensitiveSetMatches(issuerOperations.operations, issue) ? 67108864 else 0) +
            (if WithdrawalDenialRequired(true, true) and not ReleasePermitted(SensitiveResult::pending, true) ? 134217728 else 0);
    }
}
