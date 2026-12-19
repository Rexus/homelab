package ApplicationServiceProbe {
    private import ControlApplicationsFunctionalArchitecture::ApplicationServiceReady;
    doc /* Synthetic application-owned and delegated authorization cases. Then reject
        empty or different target and revision, followed by one failed condition at a
        time in the decision's input order. No application or recovery action runs. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ApplicationServiceReady("idp", "idp", "r1", "r1", true, true, true, true, true, true, true, true, true, true) ? 1 else 0) +
            (if ApplicationServiceReady("viewer", "viewer", "r2", "r2", true, true, true, true, true, true, true, true, true, true) ? 2 else 0) +
            (if not ApplicationServiceReady("", "", "r1", "r1", true, true, true, true, true, true, true, true, true, true) ? 4 else 0) +
            (if not ApplicationServiceReady("idp", "vault", "r1", "r1", true, true, true, true, true, true, true, true, true, true) ? 8 else 0) +
            (if not ApplicationServiceReady("idp", "idp", "", "", true, true, true, true, true, true, true, true, true, true) ? 16 else 0) +
            (if not ApplicationServiceReady("idp", "idp", "r1", "r0", true, true, true, true, true, true, true, true, true, true) ? 32 else 0) +
            (if not ApplicationServiceReady("netbox", "netbox", "r2", "r2", false, true, true, true, true, true, true, true, true, true) ? 64 else 0) +
            (if not ApplicationServiceReady("vault", "vault", "r2", "r2", true, false, true, true, true, true, true, true, true, true) ? 128 else 0) +
            (if not ApplicationServiceReady("idp", "idp", "r2", "r2", true, true, false, true, true, true, true, true, true, true) ? 256 else 0) +
            (if not ApplicationServiceReady("viewer", "viewer", "r2", "r2", true, true, true, false, true, true, true, true, true, true) ? 512 else 0) +
            (if not ApplicationServiceReady("netbox", "netbox", "r2", "r2", true, true, true, true, false, true, true, true, true, true) ? 1024 else 0) +
            (if not ApplicationServiceReady("vault", "vault", "r2", "r2", true, true, true, true, true, false, true, true, true, true) ? 2048 else 0) +
            (if not ApplicationServiceReady("idp", "idp", "r2", "r2", true, true, true, true, true, true, false, true, true, true) ? 4096 else 0) +
            (if not ApplicationServiceReady("viewer", "viewer", "r2", "r2", true, true, true, true, true, true, true, false, true, true) ? 8192 else 0) +
            (if not ApplicationServiceReady("netbox", "netbox", "r2", "r2", true, true, true, true, true, true, true, true, false, true) ? 16384 else 0) +
            (if not ApplicationServiceReady("vault", "vault", "r2", "r2", true, true, true, true, true, true, true, true, true, false) ? 32768 else 0);
    }
}
