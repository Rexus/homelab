package ServiceRouteProbe {
    private import ServiceRouteVerificationCases::RouteQualified;
    doc /* Private HTTPS with an internal HTTP Service, then a public listener with
        independently verified origin TLS. Withhold on a different client scope, partial
        DNS set, wrong or absent backend, denied connection, untrusted peer, missing
        result or refusal, superseded revision or empty identifiers. Inputs represent
        findings, without exercising DNS, policy enforcement or an actual application. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if RouteQualified("private", "private", "v4+v6", "v4+v6", "app", "app",
                true, true, true, true, false, false, true, true, true) ? 1 else 0) +
            (if RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, true, true, true, true, true, true, true, true) ? 2 else 0) +
            (if not RouteQualified("private", "other", "v4+v6", "v4+v6", "app", "app",
                true, true, true, true, false, false, true, true, true) ? 4 else 0) +
            (if not RouteQualified("private", "private", "v4+v6", "v4", "app", "app",
                true, true, true, true, false, false, true, true, true) ? 8 else 0) +
            (if not RouteQualified("private", "private", "v4+v6", "v4+v6", "app", "old",
                true, true, true, true, false, false, true, true, true) ? 16 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "", "",
                true, true, true, true, true, true, true, true, true) ? 32 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                false, true, true, true, true, true, true, true, true) ? 64 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, false, true, true, true, true, true, true, true) ? 128 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, true, false, true, true, true, true, true, true) ? 256 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, true, true, false, true, true, true, true, true) ? 512 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, true, true, true, true, false, true, true, true) ? 1024 else 0) +
            (if not RouteQualified("private", "private", "v4+v6", "v4+v6", "app", "app",
                true, true, true, true, false, false, false, true, true) ? 2048 else 0) +
            (if not RouteQualified("public", "public", "edge", "edge", "origin", "origin",
                true, true, true, true, true, true, true, false, true) ? 4096 else 0) +
            (if not RouteQualified("private", "private", "v4+v6", "v4+v6", "app", "app",
                true, true, true, true, false, false, true, true, false) ? 8192 else 0) +
            (if not RouteQualified("", "", "edge", "edge", "origin", "origin",
                true, true, true, true, true, true, true, true, true) ? 16384 else 0) +
            (if not RouteQualified("private", "private", "", "", "app", "app",
                true, true, true, true, false, false, true, true, true) ? 32768 else 0);
    }
}
