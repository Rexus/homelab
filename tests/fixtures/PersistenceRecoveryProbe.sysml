package PersistenceRecoveryProbe {
    private import PersistenceRecoveryVerificationCases::RecoveryPointUsable;

    doc /* Synthetic seconds. Accept one completed files endpoint at the loss limit
        and a point inside a continuous object archive. Refuse mismatched or empty
        identities, unknown mode, extended file range, missing WAL, out-of-range,
        future or stale points, failed verification, dependent access or incompatible inputs. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 100, 10, true, false, true, true) ? 1 else 0) +
            (if RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "object", 40, 99, 90, 100, 10, true, true, true, true) ? 2 else 0) +
            (if not RecoveryPointUsable("keycloak", "netbox", "approved", "approved", "files", 90, 90, 90, 100, 10, true, false, true, true) ? 4 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "old-set", "files", 90, 90, 90, 100, 10, true, false, true, true) ? 8 else 0) +
            (if not RecoveryPointUsable("", "", "approved", "approved", "files", 90, 90, 90, 100, 10, true, false, true, true) ? 16 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "", "", "files", 90, 90, 90, 100, 10, true, false, true, true) ? 32 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "other", 90, 90, 90, 100, 10, true, false, true, true) ? 64 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 80, 90, 90, 100, 10, true, false, true, true) ? 128 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "object", 40, 90, 90, 100, 10, true, false, true, true) ? 256 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "object", 90, 90, 89, 100, 10, true, true, true, true) ? 512 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "object", 90, 90, 91, 100, 10, true, true, true, true) ? 1024 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 89, 10, true, false, true, true) ? 2048 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 101, 10, true, false, true, true) ? 4096 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 100, 10, false, false, true, true) ? 8192 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 100, 10, true, false, false, true) ? 16384 else 0) +
            (if not RecoveryPointUsable("keycloak", "keycloak", "approved", "approved", "files", 90, 90, 90, 100, 10, true, false, true, false) ? 32768 else 0);
    }
}
