package IdentityWithdrawalProbe {
    private import IdentityFunctionalArchitecture::WithdrawalVerdict;
    private import IdentityFunctionalArchitecture::WithdrawalCoverage;
    private import IdentityFunctionalArchitecture::WithdrawalReason;
    private import HomelabRecoveryRequirements::RestorationVerdict;
    private import HomelabRecoveryRequirements::MeetsRestorationSla;
    private import HomelabRecoveryRequirements::RestorationSla;

    item trial : RestorationSla {
        attribute :>> revision = "synthetic";
        attribute :>> startEvent = "test loss";
        attribute :>> serviceDeadlineSeconds = 10;
        attribute :>> protectionDeadlineSeconds = 25;
    }

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if WithdrawalVerdict("host", "host", true, 30, 100, 130, 200, true, false, false) ==
                RestorationVerdict::met ? 1 else 0) +
            (if WithdrawalVerdict("host", "host", true, 0, 100, 100, 200, true, false, false) ==
                RestorationVerdict::met ? 2 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 131, 200, true, false, false) ==
                RestorationVerdict::missed ? 4 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 130, 200, false, true, false) ==
                RestorationVerdict::open ? 8 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 131, 200, false, true, false) ==
                RestorationVerdict::missed ? 16 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 131, 200, false, false, false) ==
                RestorationVerdict::open ? 32 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 125, 200, true, false, true) ==
                RestorationVerdict::missed ? 64 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 99, 200, true, false, false) ==
                RestorationVerdict::open ? 128 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 201, 200, true, false, false) ==
                RestorationVerdict::open ? 256 else 0) +
            (if WithdrawalVerdict("host", "host", true, -1, 100, 100, 200, true, false, false) ==
                RestorationVerdict::open ? 512 else 0) +
            (if WithdrawalVerdict("host", "host", true, 30, 100, 125, 200, true, true, false) ==
                RestorationVerdict::open ? 1024 else 0) +
            (if WithdrawalVerdict("host", "host", false, 30, 100, 125, 200, true, false, false) ==
                RestorationVerdict::open ? 2048 else 0) +
            (if WithdrawalVerdict("host", "other", true, 30, 100, 125, 200, true, false, false) ==
                RestorationVerdict::open ? 4096 else 0) +
            (if WithdrawalVerdict("", "", true, 30, 100, 125, 200, true, false, false) ==
                RestorationVerdict::open ? 8192 else 0) +
            (if WithdrawalCoverage(WithdrawalReason::keyLoss, 3, 3, true, true, false, false) ? 16384 else 0) +
            (if WithdrawalCoverage(WithdrawalReason::deviceLoss, 2, 2, true, true, false, false) ? 32768 else 0) +
            (if WithdrawalCoverage(WithdrawalReason::authorityLoss, 1, 1, true, true, false, false) ? 65536 else 0) +
            (if WithdrawalCoverage(WithdrawalReason::grantWithdrawal, 1, 1, true, true, true, false) ? 131072 else 0) +
            (if WithdrawalCoverage(WithdrawalReason::departure, 4, 4, true, true, false, true) ? 262144 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::keyLoss, 0, 0, true, true, false, false) ? 524288 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::deviceLoss, 3, 2, true, true, false, false) ? 1048576 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::authorityLoss, 2, 2, false, true, false, false) ? 2097152 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::grantWithdrawal, 1, 1, true, false, true, false) ? 4194304 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::grantWithdrawal, 1, 1, true, true, false, false) ? 8388608 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::grantWithdrawal, 1, 1, true, true, true, true) ? 16777216 else 0) +
            (if not WithdrawalCoverage(WithdrawalReason::departure, 4, 4, true, true, false, false) ? 33554432 else 0) +
            (if MeetsRestorationSla(true, true, true, 10, 25, trial) ? 67108864 else 0) +
            (if not MeetsRestorationSla(true, true, true, 11, 25, trial) ? 134217728 else 0) +
            (if not MeetsRestorationSla(true, true, true, 10, 26, trial) ? 268435456 else 0) +
            (if not MeetsRestorationSla(true, true, false, 10, 20, trial) ? 536870912 else 0);
    }
}
