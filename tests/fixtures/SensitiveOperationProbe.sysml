package SensitiveOperationProbe {
    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import ProtectedLoggingRequirements::SensitiveSetMatches;
    private import ProtectedLoggingRequirements::IngressVerified;
    private import ProtectedLoggingRequirements::SensitiveReceiptBound;
    private import ProtectedLoggingRequirements::SensitiveResult;
    private import ProtectedLoggingRequirements::SensitiveDisposition;
    private import ProtectedLoggingRequirements::ReleasePermitted;
    private import ProtectedLoggingRequirements::WithdrawalDenialRequired;
    private import ProtectedLoggingRequirements::ExactIdentitySet;
    private import CryptographicTrustProductArchitecture::issuerOperations;
    private import IdentityProductArchitecture::accessOperations;

    item issue : SensitiveOperation {
        attribute :>> decision = "issued";
        attribute :>> producer = "issuer";
        attribute :>> kind = "issuer.issue";
        attribute :>> ingressPaths = ("cli", "portal");
    }
    item reordered : SensitiveOperation {
        attribute :>> decision = "issued";
        attribute :>> producer = "issuer";
        attribute :>> kind = "issuer.issue";
        attribute :>> ingressPaths = ("portal", "cli");
    }
    item withdraw : SensitiveOperation {
        attribute :>> decision = "withdrawn";
        attribute :>> producer = "broker";
        attribute :>> kind = "broker.withdraw";
        attribute :>> ingressPaths = "api";
    }
    item wrongOrigin : SensitiveOperation {
        attribute :>> decision = "issued";
        attribute :>> producer = "other";
        attribute :>> kind = "issuer.issue";
        attribute :>> ingressPaths = ("cli", "portal");
    }
    item wrongKind : SensitiveOperation {
        attribute :>> decision = "issued";
        attribute :>> producer = "issuer";
        attribute :>> kind = "issuer.renew";
        attribute :>> ingressPaths = ("cli", "portal");
    }
    item partial : SensitiveOperation {
        attribute :>> decision = "issued";
        attribute :>> producer = "issuer";
        attribute :>> kind = "issuer.issue";
        attribute :>> ingressPaths = "cli";
    }
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ExactIdentitySet(2, ("issuer.issue", "issuer.revoke"), issuerOperations.operations.kind) and
                SensitiveSetMatches(issuerOperations.operations, issuerOperations.operations) ? 1 else 0) +
            (if ExactIdentitySet(10, ("ssh-issuer.enroll", "ssh-issuer.issue", "ssh-issuer.withdraw",
                "admin-approval.switch", "admin-approval.root-shell", "admin-approval.retire",
                "keycloak.withdraw", "workstation.withdraw", "session.terminate", "target.authorize"),
                accessOperations.operations.kind) and
                SensitiveSetMatches(accessOperations.operations, accessOperations.operations) ? 2 else 0) +
            (if SensitiveSetMatches((issue, withdraw), (withdraw, reordered)) ? 4 else 0) +
            (if not SensitiveSetMatches(null, null) ? 8 else 0) +
            (if not SensitiveSetMatches((issue, withdraw), issue) ? 16 else 0) +
            (if not SensitiveSetMatches((issue, withdraw), (issue, reordered)) ? 32 else 0) +
            (if not SensitiveSetMatches((issue, reordered), (issue, reordered)) ? 64 else 0) +
            (if not SensitiveSetMatches(issue, wrongOrigin) ? 128 else 0) +
            (if not SensitiveSetMatches(issue, wrongKind) ? 256 else 0) +
            (if not SensitiveSetMatches(issue, partial) ? 512 else 0) +
            (if not SensitiveSetMatches(partial, issue) ? 1024 else 0) +
            (if IngressVerified(issue, ("portal", "cli"), true, true, true, true) ? 2048 else 0) +
            (if not IngressVerified(issue, "cli", true, true, true, true) ? 4096 else 0) +
            (if not IngressVerified(issue, ("portal", "cli"), false, true, true, true) ? 8192 else 0) +
            (if not IngressVerified(issue, ("portal", "cli"), true, false, true, true) ? 16384 else 0) +
            (if not IngressVerified(issue, ("portal", "cli"), true, true, false, true) ? 32768 else 0) +
            (if not IngressVerified(issue, ("portal", "cli"), true, true, true, false) ? 65536 else 0) +
            (if SensitiveDisposition(true, false, true, true, false, false, true) == SensitiveResult::success and
                ReleasePermitted(SensitiveResult::success, false) ? 131072 else 0) +
            (if SensitiveDisposition(false, true, false, false, false, false, false) == SensitiveResult::refused ? 262144 else 0) +
            (if SensitiveDisposition(false, false, false, false, true, false, false) == SensitiveResult::uncertain ? 524288 else 0) +
            (if SensitiveDisposition(true, false, true, false, false, false, true) == SensitiveResult::pending ? 1048576 else 0) +
            (if SensitiveDisposition(true, false, false, true, false, true, true) == SensitiveResult::pending ? 2097152 else 0) +
            (if SensitiveDisposition(true, false, true, true, true, false, true) == SensitiveResult::evidenceOnly and
                not ReleasePermitted(SensitiveResult::evidenceOnly, false) ? 4194304 else 0) +
            (if SensitiveDisposition(true, false, true, true, false, false, false) == SensitiveResult::evidenceOnly ? 8388608 else 0) +
            (if SensitiveDisposition(true, false, true, false, false, true, false) == SensitiveResult::pending and
                WithdrawalDenialRequired(true, true) and not ReleasePermitted(SensitiveResult::pending, true) ? 16777216 else 0) +
            (if SensitiveDisposition(true, false, true, true, false, true, false) == SensitiveResult::success and
                not ReleasePermitted(SensitiveResult::success, true) ? 33554432 else 0) +
            (if SensitiveReceiptBound(issue, "issuer.issue", "issued", "issuer", true) ? 67108864 else 0) +
            (if not SensitiveReceiptBound(issue, "issuer.issue", "issued", "other", true) ? 134217728 else 0) +
            (if not SensitiveReceiptBound(issue, "issuer.revoke", "issued", "issuer", true) ? 268435456 else 0) +
            (if not SensitiveReceiptBound(issue, "issuer.issue", "issued", "issuer", false) ? 536870912 else 0) +
            (if not SensitiveReceiptBound(issue, "issuer.issue", "revoked", "issuer", true) ? 1073741824 else 0);
    }
}
