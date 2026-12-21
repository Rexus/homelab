package ObservabilityUseCases {
    private import HomelabCapabilityArchitecture::OperationalTelemetry;
    private import HomelabLogicalArchitecture::context;

    use case <'HL-UC-OBS-RESTORE-READS'> restoreReliableQueries : SYSMOD::SystemUseCase {
        subject service : OperationalTelemetry = context.homelab.'Operations and recovery'.'Operational telemetry';
        actor operator : HomelabLogicalArchitecture::Administrator = context.Administrators;
        actor reader : HomelabLogicalArchitecture::ServiceOwner = context.'Service owners';
        objective { doc /* Recover a trustworthy answer to a workload query after an interruption. */ }
        ref action assessment : ObservabilityFunctionalArchitecture::AssessReadWindow =
            ObservabilityFunctionalArchitecture::assessReadWindow;
        doc Scenario /* Agree the enrolled source, reader scope, time basis and required interval.
            After an interruption exclude lagging copies. Verify a surviving read path, replay
            retained data and compare each candidate with the source before returning it to
            complete-result routing. Record resumption of service and restored protection separately. */
        doc Alternatives /* With no verified copy, withhold a complete result. Expose a gap even
            if its size is acceptable under the recovery agreement. During central loss the
            operator still needs independent health notices, access and acknowledgment. */
    }
    dependency <'HL-OBS-READ-USE'> from restoreReliableQueries to OperationsVisibilityUseCases::diagnoseWorkload;
    dependency <'HL-OBS-LOSS-USE'> from restoreReliableQueries to OperationsVisibilityUseCases::respondToSilence;

    use case <'HL-UC-OBS-PROJECTION'> changeSearchScope : SYSMOD::SystemUseCase {
        subject service : OperationalTelemetry = context.homelab.'Operations and recovery'.'Operational telemetry';
        actor operator : HomelabLogicalArchitecture::Administrator = context.Administrators;
        objective { doc /* Let an authorized reader investigate an approved copy of a protected event. */ }
        ref action assessment : ObservabilityFunctionalArchitecture::AssessProjection =
            ObservabilityFunctionalArchitecture::assessProjection;
        doc Scenario /* Start with no protected export. Obtain specific approval at the source,
            enable only the reviewed fields and destination, then check allowed and denied
            searches. Withdraw approval and prove the former route can no longer admit records.
            Rebuilding or removing a query copy leaves original records and custody intact. */
    }
    dependency <'HL-OBS-SCOPE-USE'> from changeSearchScope to OperationsVisibilityUseCases::diagnoseWorkload;
}
