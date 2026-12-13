package BootProtectionProbe {
    private import ScalarValues::Integer;
    private import PlatformBootIntegrity::*;

    item guest : GuestBootBoundary { attribute :>> identity = "guest-a"; }
    item trust : EnrolledFirmwareTrust {
        ref item :>> machine = guest;
        attribute :>> identity = "firmware-trust-a";
    }
    item signedComponents : SignedBootComponents { attribute :>> identity = "signed-image-a"; }
    item attempt : SignedBootAttempt {
        ref item :>> boundary = guest;
        ref item :>> firmwareTrust = trust;
        ref item :>> signedComponents = BootProtectionProbe::signedComponents;
    }
    item admitted : BootAdmission {
        ref item :>> attempt = BootProtectionProbe::attempt;
        attribute :>> trustCurrentAndAccepted = true;
        attribute :>> exactArtifactSignatureVerified = true;
        attribute :>> bootVerificationEnforced = true;
    }
    item refused : BootAdmission {
        ref item :>> attempt = BootProtectionProbe::attempt;
        attribute :>> trustCurrentAndAccepted = true;
        attribute :>> exactArtifactSignatureVerified = false;
        attribute :>> bootVerificationEnforced = true;
    }
    item startup : OsStartupQualification {
        ref item :>> admission = admitted;
        attribute :>> installedDiskColdBootObserved = false;
    }
    part guestTpm : VirtualTpm {
        ref item :>> machine = guest;
        attribute :>> identity = "vtpm-a";
    }
    part enrolledVolume : EnrolledEncryptedVolume {
        ref item :>> machine = guest;
        ref part :>> enrolledTpm = guestTpm;
        attribute :>> identity = "volume-a";
        attribute :>> enrolledPolicyIdentity = "policy-a";
    }
    item unlockRequest : EnrolledVolumeUnlockRequest {
        ref item :>> bootAdmission = admitted;
        ref part :>> volume = enrolledVolume;
        ref part :>> presentedTpm = guestTpm;
    }
    item unlockFinding : EnrolledVolumeUnlockFinding {
        ref item :>> request = unlockRequest;
        attribute :>> machineVolumeAndTpmMatch = true;
        attribute :>> enrolledPolicySatisfied = true;
    }

    calc def Prove {
        return scenarioMask : Integer =
            (if startup.startupPermitted and not startup.installedDiskColdBootObserved ? 1 else 0) +
            (if not refused.permitted ? 2 else 0) +
            (if not bootAdmissionPermits("guest-a", "guest-b", "trust-a", "image-a", true, true, true) ? 4 else 0) +
            (if not bootAdmissionPermits("guest-a", "guest-a", "trust-a", "image-a", true, true, false) ? 8 else 0) +
            (if not bootAdmissionPermits("guest-a", "guest-a", "", "image-a", true, true, true) ? 16 else 0) +
            (if not bootAdmissionPermits("guest-a", "guest-a", "trust-a", "", true, true, true) ? 32 else 0) +
            (if unlockFinding.permitted ? 64 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-b", "guest-a", "guest-a", "vol", "tpm-a", "tpm-a", "pcr", true, true, true) ? 128 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-a", "guest-a", "vol", "tpm-a", "tpm-b", "pcr", true, true, true) ? 256 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-a", "guest-a", "vol", "tpm-a", "tpm-a", "pcr", true, true, false) ? 512 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-a", "guest-a", "vol", "tpm-a", "tpm-a", "pcr", refused.permitted, true, true) ? 1024 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-a", "guest-a", "vol", "", "", "", true, true, true) ? 2048 else 0) +
            (if originalBootRecoveryAccepted("guest-a", "guest-a", true, true, true, true) ? 4096 else 0) +
            (if not originalBootRecoveryAccepted("guest-a", "guest-b", true, true, true, true) ? 8192 else 0) +
            (if not originalBootRecoveryAccepted("guest-a", "guest-a", true, true, false, true) ? 16384 else 0) +
            (if not originalBootRecoveryAccepted("guest-a", "guest-a", refused.permitted, true, true, true) ? 32768 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-b", "guest-a", "vol", "tpm-a", "tpm-a", "pcr", true, true, true) ? 65536 else 0) +
            (if not enrolledUnlockPermits("guest-a", "guest-a", "guest-a", "guest-b", "vol", "tpm-a", "tpm-a", "pcr", true, true, true) ? 131072 else 0);
    }
}
