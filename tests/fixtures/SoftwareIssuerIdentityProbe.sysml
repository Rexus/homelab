package SoftwareIssuerIdentityProbe {
    private import ScalarValues::Integer;
    private import SoftwareIssuerKeyRealization::matchAcceptedSoftwareToken;

    calc def Prove {
        return scenarioMask : Integer =
            (if matchAcceptedSoftwareToken("token-1", "fingerprint-1", "pkcs11:object=fixture",
                "token-1", "fingerprint-1", "pkcs11:object=fixture") ? 1 else 0) +
            (if not matchAcceptedSoftwareToken("", "fingerprint-1", "pkcs11:object=fixture",
                "", "fingerprint-1", "pkcs11:object=fixture") ? 2 else 0) +
            (if not matchAcceptedSoftwareToken("token-1", "", "pkcs11:object=fixture",
                "token-1", "", "pkcs11:object=fixture") ? 4 else 0) +
            (if not matchAcceptedSoftwareToken("token-1", "fingerprint-1", "",
                "token-1", "fingerprint-1", "") ? 8 else 0) +
            (if not matchAcceptedSoftwareToken("token-1", "fingerprint-1", "pkcs11:object=fixture",
                "token-2", "fingerprint-1", "pkcs11:object=fixture") ? 16 else 0) +
            (if not matchAcceptedSoftwareToken("token-1", "fingerprint-1", "pkcs11:object=fixture",
                "token-1", "fingerprint-2", "pkcs11:object=fixture") ? 32 else 0) +
            (if not matchAcceptedSoftwareToken("token-1", "fingerprint-1", "pkcs11:object=fixture",
                "token-1", "fingerprint-1", "pkcs11:object=other") ? 64 else 0);
    }
}
