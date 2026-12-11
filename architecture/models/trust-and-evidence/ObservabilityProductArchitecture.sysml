package ObservabilityProductArchitecture {
    doc /* Repository reference profile for Tier 1 operational telemetry and a scoped Lab producer.
        This product elaboration realizes central ingestion and analysis responsibilities.
        Deployment inputs, commissioned sources and successful fault checks remain site evidence. */

    port def ApprovedProjectionInput { in item payload : HomelabTrustAndEvidenceContracts::ApprovedEvidenceProjection; }
    port def ApprovedProjectionOutput { out item payload : HomelabTrustAndEvidenceContracts::ApprovedEvidenceProjection; }
    item def LogAndTraceRecords;
    port def LogAndTraceRecordsInput { in item payload : LogAndTraceRecords; }
    port def LogAndTraceRecordsOutput { out item payload : LogAndTraceRecords; }
    item def MetricSamples;
    port def MetricSamplesInput { in item payload : MetricSamples; }
    port def MetricSamplesOutput { out item payload : MetricSamples; }
    item def SelectedSignals;
    port def SelectedSignalsInput { in item payload : SelectedSignals; }
    port def SelectedSignalsOutput { out item payload : SelectedSignals; }
    item def WorkloadSignals;
    port def WorkloadSignalsInput { in item payload : WorkloadSignals; }
    port def WorkloadSignalsOutput { out item payload : WorkloadSignals; }

    part <'HL-OBS-SIGNALS'> 'Approved observability signal paths' {
        doc /* Sources: stage-08-observability README and the observability_platform collector-
            config and defaults. Central runtime belongs to Services KaaS. Metrics go to both write
            endpoints. Tier 0 protected originals retain separate custody and a separately approved
            projection. */
        part <'HL-OBS-SIGNALS-PRODUCERS'> 'Approved producers' {
            doc /* Tier-owned selected metrics, logs and traces. Producer authentication is scoped. */
            port selectedSignalsOut : SelectedSignalsOutput;
        }
        ref part <'HL-OBS-SIGNALS-PROJECTION'> 'Approved protected copy' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            doc /* Only authorized fields from the protected evidence projection. No raw original
                access. */
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        ref part <'HL-OBS-SIGNALS-GATEWAY'> 'otel-gateway' : HomelabCapabilityArchitecture::CentralTelemetryIngest =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Ingestion {
            doc /* Two collector replicas with separate queues. Mutual TLS authenticates named
                producers. */
            port selectedSignalsIn : SelectedSignalsInput;
            port approvedProjectionIn : ApprovedProjectionInput;
            port metricSamplesOut : MetricSamplesOutput;
            port logAndTraceRecordsOut : LogAndTraceRecordsOutput;
        }
        part <'HL-OBS-SIGNALS-PREP'> 'data-prepper' {
            doc /* Two replicas accept the admitted logs and traces over verified TLS. */
            port logAndTraceRecordsIn : LogAndTraceRecordsInput;
            port logAndTraceRecordsOut : LogAndTraceRecordsOutput;
        }
        part <'HL-OBS-SIGNALS-METRICS1'> 'metrics-1' {
            doc /* VictoriaMetrics write endpoint with separate persistent storage. */
            port metricSamplesIn : MetricSamplesInput;
        }
        part <'HL-OBS-SIGNALS-METRICS2'> 'metrics-2' {
            doc /* Second VictoriaMetrics write endpoint with separate persistent storage. */
            port metricSamplesIn : MetricSamplesInput;
        }
        part <'HL-OBS-SIGNALS-SEARCH'> 'opensearch' {
            doc /* Three search members. Each member has separate persistent storage. */
            port logAndTraceRecordsIn : LogAndTraceRecordsInput;
        }
        flow <'HL-OBS-SIGNALS-R1'> 'Scoped OTLP / mTLS'
            from 'Approved producers'.selectedSignalsOut.payload
            to 'otel-gateway'.selectedSignalsIn.payload;
        flow <'HL-OBS-SIGNALS-R2'> 'Authorized evidence projection'
            from 'Approved protected copy'.approvedProjectionOut.payload
            to 'otel-gateway'.approvedProjectionIn.payload;
        flow <'HL-OBS-SIGNALS-R3'> 'Metrics write'
            from 'otel-gateway'.metricSamplesOut.payload
            to 'metrics-1'.metricSamplesIn.payload;
        flow <'HL-OBS-SIGNALS-R4'> 'Second metrics write'
            from 'otel-gateway'.metricSamplesOut.payload
            to 'metrics-2'.metricSamplesIn.payload;
        flow <'HL-OBS-SIGNALS-R5'> 'Logs and traces / TLS'
            from 'otel-gateway'.logAndTraceRecordsOut.payload
            to 'data-prepper'.logAndTraceRecordsIn.payload;
        flow <'HL-OBS-SIGNALS-R6'> 'Indexed logs and traces'
            from 'data-prepper'.logAndTraceRecordsOut.payload
            to 'opensearch'.logAndTraceRecordsIn.payload;
    }

    part <'HL-OBS-READ'> 'Observability reader authorization' {
        doc /* Sources: stage-08-observability query contract and observability_platform defaults.
            Grafana and Dashboards have deliberately separate OIDC client, group and session
            ownership. Raw diagnostics use their own operator path. No reader gains original receipt
            or retention authority. */
        part <'HL-OBS-READ-METRICREADER'> 'Metrics reader' {
            doc /* Application owner with approved Grafana scope. */
        }
        part <'HL-OBS-READ-SEARCHREADER'> 'Search reader' {
            doc /* Approved logs and traces scope. */
        }
        part <'HL-OBS-READ-GRAFANA'> 'grafana' {
            doc /* Metrics and dashboard configuration. Stateless replicas. */
        }
        part <'HL-OBS-READ-DASH'> 'dashboards' {
            doc /* OpenSearch Dashboards. Stateless replicas and distinct OIDC client. */
        }
        part <'HL-OBS-READ-QUERY'> 'metrics-query (vmauth)' {
            doc /* Routes reads to the selected allowlisted member. Reference default is metrics-1. */
        }
        part <'HL-OBS-READ-DB'> 'grafana-db' {
            doc /* PostgreSQL with three members and live block PVCs. SQL via grafana-db-rw. */
        }
        ref part <'HL-OBS-READ-SEARCH'> 'opensearch' : Parts::Part =
            'Approved observability signal paths'.opensearch {
            doc /* Scoped read roles permit only the approved indices. */
        }
        ref part <'HL-OBS-READ-METRICS'> 'metrics-1' : Parts::Part =
            'Approved observability signal paths'.'metrics-1' {
            doc /* Default selected read member. The separate metrics-2 write is retained. */
        }
        part <'HL-OBS-READ-DIAG'> 'Diagnostics operator' {
            doc /* Separate operator authorization for native diagnostics. */
        }
        part <'HL-OBS-READ-NETDATA1'> 'netdata-1' {
            doc /* Diagnostic parent, local PVC and children enrolled by the selected chart. */
        }
        part <'HL-OBS-READ-NETDATA2'> 'netdata-2' {
            doc /* Second diagnostic parent with a separate PVC. */
        }
        part <'HL-OBS-READ-NETMETRICS'> 'netdata-metrics' {
            doc /* Exact metric allowlist from the selected parent. Reference default selects
                netdata-1. */
        }
        dependency <'HL-OBS-READ-R1'> 'Metrics OIDC scope'
            from 'Metrics reader' to 'grafana';
        dependency <'HL-OBS-READ-R2'> 'Search OIDC scope'
            from 'Search reader' to 'dashboards';
        dependency <'HL-OBS-READ-R3'> 'Authorized metrics query'
            from 'grafana' to 'metrics-query (vmauth)';
        dependency <'HL-OBS-READ-R4'> 'Configuration SQL / TLS'
            from 'grafana' to 'grafana-db';
        dependency <'HL-OBS-READ-R5'> 'Scoped index query'
            from 'dashboards' to 'opensearch';
        dependency <'HL-OBS-READ-R6'> 'Selected read endpoint'
            from 'metrics-query (vmauth)' to 'metrics-1';
        dependency <'HL-OBS-READ-R7'> 'Native diagnostics scope'
            from 'Diagnostics operator' to 'netdata-1';
        dependency <'HL-OBS-READ-R8'> 'Second diagnostics parent'
            from 'Diagnostics operator' to 'netdata-2';
        dependency <'HL-OBS-READ-R9'> 'Allowlist from selected parent'
            from 'netdata-metrics' to 'netdata-1';
    }

    part <'HL-OBS-LAB'> 'Lab scoped telemetry export' {
        doc /* Sources: stage-10-lab-environments step-5b and the workload Collector deployment. The
            example identities are lab-demo and lab-app. Queue volumes are per replica. App logs and
            traces, and infrastructure metrics, need independently approved producer identities. */
        part <'HL-OBS-LAB-APP'> 'lab-app' {
            doc /* Application example in lab-demo. Exports only enrolled signals. */
            port workloadSignalsOut : WorkloadSignalsOutput;
        }
        part <'HL-OBS-LAB-SVC'> 'otel-agent Service' {
            doc /* Namespace-local OTLP/gRPC entry point. */
            port workloadSignalsIn : WorkloadSignalsInput;
            port workloadSignalsOut : WorkloadSignalsOutput;
        }
        part <'HL-OBS-LAB-AGENT0'> 'otel-agent-0' {
            doc /* Collector replica with its own persistent queue. */
            port workloadSignalsIn : WorkloadSignalsInput;
            port workloadSignalsOut : WorkloadSignalsOutput;
        }
        part <'HL-OBS-LAB-AGENT1'> 'otel-agent-1' {
            doc /* Collector replica with its own persistent queue. */
            port workloadSignalsIn : WorkloadSignalsInput;
            port workloadSignalsOut : WorkloadSignalsOutput;
        }
        ref part <'HL-OBS-LAB-GATEWAY'> 'otel-gateway' : HomelabCapabilityArchitecture::CentralTelemetryIngest =
            'Approved observability signal paths'.'otel-gateway' {
            doc /* Tier 1 enforces scoped producer credentials. */
            port workloadSignalsIn : WorkloadSignalsInput;
        }
        flow <'HL-OBS-LAB-R1'> 'Namespace OTLP/gRPC'
            from 'lab-app'.workloadSignalsOut.payload
            to 'otel-agent Service'.workloadSignalsIn.payload;
        flow <'HL-OBS-LAB-R2'> 'Collector target 0'
            from 'otel-agent Service'.workloadSignalsOut.payload
            to 'otel-agent-0'.workloadSignalsIn.payload;
        flow <'HL-OBS-LAB-R3'> 'Collector target 1'
            from 'otel-agent Service'.workloadSignalsOut.payload
            to 'otel-agent-1'.workloadSignalsIn.payload;
        flow <'HL-OBS-LAB-R4'> 'Replica 0 scoped mTLS'
            from 'otel-agent-0'.workloadSignalsOut.payload
            to 'otel-gateway'.workloadSignalsIn.payload;
        flow <'HL-OBS-LAB-R5'> 'Replica 1 scoped mTLS'
            from 'otel-agent-1'.workloadSignalsOut.payload
            to 'otel-gateway'.workloadSignalsIn.payload;
    }

    part <'HL-OBS-TIER0'> 'Approved Tier 0 telemetry exports' {
        doc /* Sources: stage-08-observability steps 13 and 14b. The reference metric bridge and
            protected projection are separate enrollment choices. A producer may push only its
            approved scope. The protected original and checkpoint stay with Tier 0, and search
            readers cannot operate the receiver or consume raw originals. */
        ref part <'HL-OBS-TIER0-GATEWAY'> 'otel-gateway' : HomelabCapabilityArchitecture::CentralTelemetryIngest =
            'Approved observability signal paths'.'otel-gateway' {
            doc /* Two replicas with distinct authorization for the approved projection listener and
                admitted metrics. */
            port approvedProjectionIn : ApprovedProjectionInput;
            port approvedProjectionOut : ApprovedProjectionOutput;
            port metricSamplesIn : MetricSamplesInput;
        }
        ref part <'HL-OBS-TIER0-PREP'> 'data-prepper' : Parts::Part =
            'Approved observability signal paths'.'data-prepper' {
            doc /* Retains the approved signal path and fixed protected-copy index routing. */
            port approvedProjectionIn : ApprovedProjectionInput;
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        ref part <'HL-OBS-TIER0-SEARCH'> 'opensearch' : Parts::Part =
            'Approved observability signal paths'.opensearch {
            doc /* Returns approved projection records through a scoped read role. */
            port approvedProjectionIn : ApprovedProjectionInput;
        }
        ref part <'HL-OBS-TIER0-RECORDS'> 'Original records on log-1' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            doc /* Separately retained protection, retention and checkpoint custody. */
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        part <'HL-OBS-TIER0-COPY'> 'operations projection' {
            doc /* Only approved fields and IDs. A read-only mount supplies the exporter. */
            port approvedProjectionIn : ApprovedProjectionInput;
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        part <'HL-OBS-TIER0-EXPORT'> 'security-log-projection-operations' {
            doc /* Local queue and persistent cursor. Push-only enrollment with no Tier 1 pull path. */
            port approvedProjectionIn : ApprovedProjectionInput;
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        ref part <'HL-OBS-TIER0-NETDATA'> 'Independent Netdata parent' : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health' {
            doc /* Selected infrastructure metrics from local checks; no general management API
                exposure. */
            port metricSamplesOut : MetricSamplesOutput;
        }
        part <'HL-OBS-TIER0-BRIDGE'> 'Allowlisted metric bridge' {
            doc /* Forwards only enrolled Prometheus metrics over approved OTLP. */
            port metricSamplesIn : MetricSamplesInput;
            port metricSamplesOut : MetricSamplesOutput;
        }
        flow <'HL-OBS-TIER0-R1'> 'Approved projection'
            from 'Original records on log-1'.approvedProjectionOut.payload
            to 'operations projection'.approvedProjectionIn.payload;
        flow <'HL-OBS-TIER0-R2'> 'Read-only approved files'
            from 'operations projection'.approvedProjectionOut.payload
            to 'security-log-projection-operations'.approvedProjectionIn.payload;
        flow <'HL-OBS-TIER0-R3'> 'Push-only scoped mTLS'
            from 'security-log-projection-operations'.approvedProjectionOut.payload
            to 'otel-gateway'.approvedProjectionIn.payload;
        flow <'HL-OBS-TIER0-R4'> 'Admitted projection / TLS'
            from 'otel-gateway'.approvedProjectionOut.payload
            to 'data-prepper'.approvedProjectionIn.payload;
        flow <'HL-OBS-TIER0-R5'> 'Fixed restricted index'
            from 'data-prepper'.approvedProjectionOut.payload
            to 'opensearch'.approvedProjectionIn.payload;
        flow <'HL-OBS-TIER0-R6'> 'Allowlisted Prometheus metrics'
            from 'Independent Netdata parent'.metricSamplesOut.payload
            to 'Allowlisted metric bridge'.metricSamplesIn.payload;
        flow <'HL-OBS-TIER0-R7'> 'Approved OTLP metrics'
            from 'Allowlisted metric bridge'.metricSamplesOut.payload
            to 'otel-gateway'.metricSamplesIn.payload;
    }
}
