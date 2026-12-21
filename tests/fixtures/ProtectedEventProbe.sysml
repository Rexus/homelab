package ProtectedEventProbe {
    private import ProtectedLoggingRequirements::ProtectedEventMatched;
    private import ProtectedLoggingRequirements::ExactIdentitySet;
    private import ProtectedLoggingRequirements::ProtectedEventScope;
    private import ProtectedLoggingRequirements::OwnerEvent;
    private import CryptographicTrustProductArchitecture::'Issuer lifecycle evidence';

    item renewal : OwnerEvent {
        attribute :>> eventId = "e1";
        attribute :>> eventKind = "openxpki.renew";
        attribute :>> decision = "renewed";
        attribute :>> eventAt = 10;
        attribute :>> messageSHA256 = "digest";
    }
    item refused : OwnerEvent {
        attribute :>> eventId = "e2";
        attribute :>> eventKind = "target-authorization.sudo";
        attribute :>> decision = "refused";
        attribute :>> eventAt = 11;
        attribute :>> messageSHA256 = "denial";
    }
    part sender : ProtectedLogProducerRealization::JournalStream {
        item :>> enrollment { attribute :>> streamName = "target-os"; }
    }
    item access : ProtectedEventScope {
        ref part :>> stream = sender;
        attribute :>> eventKinds = "target-authorization.sudo";
    }
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 12, 13, true, true) ? 1 else 0) +
            (if ProtectedEventMatched(access, refused, "target-os",
                "e2", "target-authorization.sudo", "refused", 11, "denial", 11, 11, 11, true, true) ? 2 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-os",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 12, 13, true, true) ? 4 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e3", "openxpki.renew", "renewed", 10, "digest", 11, 12, 13, true, true) ? 8 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.issue", "renewed", 10, "digest", 11, 12, 13, true, true) ? 16 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "refused", 10, "digest", 11, 12, 13, true, true) ? 32 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 9, "digest", 11, 12, 13, true, true) ? 64 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "changed", 11, 12, 13, true, true) ? 128 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 9, 12, 13, true, true) ? 256 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 10, 13, true, true) ? 512 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 12, 11, true, true) ? 1024 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 12, 13, false, true) ? 2048 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', renewal, "ca-1-audit",
                "e1", "openxpki.renew", "renewed", 10, "digest", 11, 12, 13, true, false) ? 4096 else 0) +
            (if not ProtectedEventMatched('Issuer lifecycle evidence', refused, "ca-1-audit",
                "e2", "target-authorization.sudo", "refused", 11, "denial", 11, 11, 11, true, true) ? 8192 else 0) +
            (if ExactIdentitySet(2, ("e1", "e2"), ("e2", "e1")) ? 16384 else 0) +
            (if not ExactIdentitySet(2, ("e1", "e2"), ("e1", "e1")) ? 32768 else 0) +
            (if not ExactIdentitySet(2, ("e1", "e2"), "e1") ? 65536 else 0) +
            (if not ExactIdentitySet(2, ("e1", "e1"), ("e1", "e2")) ? 131072 else 0) +
            (if not ExactIdentitySet(0, null, null) ? 262144 else 0) +
            (if not ExactIdentitySet(1, "e1", ("e1", "e2")) ? 524288 else 0);
    }
}
