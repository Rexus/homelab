package ControlAuditReceiptProbe {
    private import ScalarValues::Integer;
    private import HomelabRecoveryRequirements::AuditRequiredControlSuccess;
    private import HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
    private import HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceRecord;
    private import HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;

    item submitted : ReceiptEligibleEvidenceSubmission {
        attribute :>> operationIdentity = "operation-a";
        attribute :>> eventIdentity = "terminal-event-a";
        attribute :>> contentIdentity = "terminal-content-a";
        attribute :>> claimedProducerIdentity = "producer-a";
        attribute :>> claimedScopeIdentity = "scope-a";
    }
    item retained : ReceiptEligibleEvidenceRecord {
        ref item :>> original = submitted;
        attribute :>> operationIdentity = "operation-a";
        attribute :>> eventIdentity = "terminal-event-a";
        attribute :>> contentIdentity = "terminal-content-a";
        attribute :>> authenticatedProducerIdentity = "producer-a";
        attribute :>> receiverScopeIdentity = "scope-a";
        attribute :>> acceptanceIdentity = "acceptance-a";
    }
    item trustedReceipt : DurableEvidenceReceipt {
        ref item :>> record = retained;
        attribute :>> operationIdentity = "operation-a";
        attribute :>> eventIdentity = "terminal-event-a";
        attribute :>> contentIdentity = "terminal-content-a";
        attribute :>> authenticatedProducerIdentity = "producer-a";
        attribute :>> receiverScopeIdentity = "scope-a";
        attribute :>> receiptIdentity = "acceptance-a";
    }

    calc def Prove {
        return scenarioMask : Integer =
            (if AuditRequiredControlSuccess(
                true, true, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-a", trustedReceipt) ? 1 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-a", null) ? 2 else 0) +
            (if not AuditRequiredControlSuccess(
                true, false, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-a", trustedReceipt) ? 4 else 0) +
            (if not AuditRequiredControlSuccess(
                false, true, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-a", trustedReceipt) ? 8 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-b", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-a", trustedReceipt) ? 16 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-a", "another-event", "terminal-content-a",
                "producer-a", "scope-a", trustedReceipt) ? 32 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-a", "terminal-event-a", "another-content",
                "producer-a", "scope-a", trustedReceipt) ? 64 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-b", "scope-a", trustedReceipt) ? 128 else 0) +
            (if not AuditRequiredControlSuccess(
                true, true, "operation-a", "terminal-event-a", "terminal-content-a",
                "producer-a", "scope-b", trustedReceipt) ? 256 else 0);
    }
}
