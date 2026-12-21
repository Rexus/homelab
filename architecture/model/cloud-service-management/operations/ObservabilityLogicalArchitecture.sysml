package ObservabilityLogicalArchitecture {
    private import HomelabCapabilityArchitecture::OperationalTelemetry;
    private import HomelabCapabilityArchitecture::CentralTelemetryAnalysis;
    private import HomelabCapabilityArchitecture::CentralTelemetryIngest;
    private import HomelabLogicalArchitecture::context;
    private import ScalarValues::Integer;
    private import ScalarValues::Boolean;

    ref part <'HL-OBS-TELEMETRY'> telemetry : OperationalTelemetry =
        context.homelab.'Operations and recovery'.'Operational telemetry';
    ref part <'HL-OBS-INGESTION'> ingestion : CentralTelemetryIngest = telemetry.Ingestion;
    ref part <'HL-OBS-ANALYSIS'> queryAnalysis : CentralTelemetryAnalysis = telemetry.Analysis;
    ref part <'HL-OBS-EVIDENCE-OWNER'> originals : HomelabCapabilityArchitecture::ProtectedLogging =
        context.homelab.'Operations and recovery'.'Protected logging';
    ref part <'HL-OBS-INDEPENDENT-HEALTH'> independentHealth : HomelabCapabilityArchitecture::IndependentHealth =
        context.homelab.'Operations and recovery'.'Independent health';

    item def ReadWindowFinding {
        ref part assessedPath : CentralTelemetryAnalysis;
        attribute authorized : Boolean;
        attribute sourceMatched : Boolean;
        attribute requestedStart : Integer;
        attribute requestedEnd : Integer;
        attribute verifiedStart : Integer;
        attribute verifiedEnd : Integer;
        attribute unresolvedGaps : Integer;
        doc /* Retain the reader, source, copy, interval, observations and revision together.
            Bind the judgment to the path being restored. A second store needs its own review. */
    }
    allocation <'HL-ALLOC-OBS-READ'> allocate ObservabilityFunctionalArchitecture::assessReadWindow to queryAnalysis;
    allocation <'HL-ALLOC-OBS-PROJECTION'> allocate ObservabilityFunctionalArchitecture::assessProjection to ingestion;
    dependency <'HL-OBS-APPROVAL-OWNER'> 'Source controls the approved projection'
        from ObservabilityFunctionalArchitecture::assessProjection to originals;
    dependency <'HL-OBS-HEALTH-AUTHORITY'> 'Check the independent detector during central loss'
        from ObservabilityUseCases::restoreReliableQueries to independentHealth;
    doc /* OperationsAndRecovery owns the approved-copy flow to OperationalTelemetry.
        Its independent detector and separate observer retain critical response. Neither
        service needs a working central query path for startup, access or restoration. */
}
