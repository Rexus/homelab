package IndependentReceiptProbe {
    private import ScalarValues::Integer;
    private import ProtectedLoggingProductArchitecture::'Independent receipt authority';
    private import ProtectedLoggingRequirements::ReceiptPlacement;
    private import ProtectedLoggingRequirements::ReceiptQuorum;
    private import ProtectedLoggingRequirements::ReceiptCommitVisible;
    private import ProtectedLoggingRequirements::TerminalReceiptVerified;
    private import HomelabTrustAndEvidenceContracts::EvidenceReceiptEligible;
    private import HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission;
    private import HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceRecord;
    private import HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;

    item terminal : ReceiptEligibleEvidenceSubmission {
        attribute :>> operationIdentity = "retire";
        attribute :>> eventIdentity = "completed";
        attribute :>> contentIdentity = "body";
        attribute :>> claimedProducerIdentity = "owner";
        attribute :>> claimedScopeIdentity = "approved";
    }
    item original : ReceiptEligibleEvidenceRecord {
        ref item :>> original = IndependentReceiptProbe::terminal;
        attribute :>> authenticatedProducerIdentity = "owner";
        attribute :>> receiverScopeIdentity = "approved";
        attribute :>> acceptanceIdentity = "accepted";
    }
    item recovered : DurableEvidenceReceipt {
        ref item :>> record = IndependentReceiptProbe::original;
        attribute :>> operationIdentity = terminal.operationIdentity;
        attribute :>> eventIdentity = terminal.eventIdentity;
        attribute :>> contentIdentity = terminal.contentIdentity;
        attribute :>> authenticatedProducerIdentity = original.authenticatedProducerIdentity;
        attribute :>> receiverScopeIdentity = original.receiverScopeIdentity;
        attribute :>> receiptIdentity = original.acceptanceIdentity;
    }
    calc def Prove {
        return scenarioMask : Integer =
            (if SequenceFunctions::size('Independent receipt authority'.members) == 3 and
                'Independent receipt authority'.voterCount == 3 and
                SequenceFunctions::same('Independent receipt authority'.members.host,
                    (FourHostMaintenance::runtimes.pve01, FourHostMaintenance::runtimes.pve02,
                     FourHostMaintenance::runtimes.pve03)) and
                SequenceFunctions::equals('Independent receipt authority'.votersByHost, (1, 1, 1, 0)) and
                ReceiptPlacement('Independent receipt authority'.hostCount, 'Independent receipt authority'.voterCount,
                    'Independent receipt authority'.quorum, 'Independent receipt authority'.votersByHost) ? 1 else 0) +
            (if ReceiptPlacement(6, 5, 3, (1, 1, 1, 1, 1, 0)) ? 2 else 0) +
            (if not ReceiptPlacement(4, 3, 2, (2, 1, 0, 0)) ? 4 else 0) +
            (if not ReceiptPlacement(4, 2, 2, (1, 1, 0, 0)) ? 8 else 0) +
            (if not ReceiptPlacement(3, 3, 1, (1, 1, 1)) ? 16 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "unrelated",
                true, 1, true, true, true, true, true) ? 32 else 0) +
            (if ReceiptQuorum(3, 2, 2, true, true) ? 64 else 0) +
            (if not ReceiptQuorum(3, 2, 1, true, true) ? 128 else 0) +
            (if not ReceiptQuorum(3, 2, 2, false, true) ? 256 else 0) +
            (if not ReceiptQuorum(3, 2, 2, true, false) ? 512 else 0) +
            (if EvidenceReceiptEligible(true, true, true, true, true, true, true) ? 1024 else 0) +
            (if not EvidenceReceiptEligible(false, true, true, true, true, true, true) ? 2048 else 0) +
            (if not EvidenceReceiptEligible(true, false, true, true, true, true, true) ? 4096 else 0) +
            (if not EvidenceReceiptEligible(true, true, false, true, true, true, true) ? 8192 else 0) +
            (if not EvidenceReceiptEligible(true, true, true, false, true, true, true) ? 16384 else 0) +
            (if not EvidenceReceiptEligible(true, true, true, true, false, true, true) ? 32768 else 0) +
            (if not EvidenceReceiptEligible(true, true, true, true, true, false, true) ? 65536 else 0) +
            (if not EvidenceReceiptEligible(true, true, true, true, true, true, false) ? 131072 else 0) +
            (if ReceiptCommitVisible("a", "a", "a", "", true, true) ? 262144 else 0) +
            (if ReceiptCommitVisible("a", "a", "a", "a", false, true) ? 524288 else 0) +
            (if not ReceiptCommitVisible("a", "a", "a", "b", false, true) ? 1048576 else 0) +
            (if not ReceiptCommitVisible("a", "a", "b", "a", false, true) ? 2097152 else 0) +
            (if not ReceiptCommitVisible("a", "b", "a", "a", false, true) ? 4194304 else 0) +
            (if not ReceiptCommitVisible("a", "a", "a", "", true, false) ? 8388608 else 0) +
            (if TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                true, 1, true, true, true, true, true) ? 16777216 else 0) +
            (if not TerminalReceiptVerified(terminal, null, "owner", "approved", "accepted",
                true, 1, true, true, true, true, true) ? 33554432 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                false, 1, true, true, true, true, true) ? 67108864 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                true, 2, true, true, true, true, true) ? 134217728 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                true, 1, true, false, true, true, true) ? 268435456 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                true, 1, true, true, true, false, true) ? 536870912 else 0) +
            (if not TerminalReceiptVerified(terminal, recovered, "owner", "approved", "accepted",
                true, 1, true, true, true, true, false) ? 1073741824 else 0);
    }
}
