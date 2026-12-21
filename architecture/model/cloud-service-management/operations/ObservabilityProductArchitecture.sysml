package ObservabilityProductArchitecture {
    private import KubernetesWorkloadArchitecture::KubernetesDeployment;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import HomelabCapabilityArchitecture::IndependentHealth;
    private import HomelabCapabilityArchitecture::CentralTelemetryIngest;
    private import ObservabilityVmRealization::MetricsQuery;
    private import ObservabilityVmRealization::SearchFrontend;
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

    part def GatewayQueueClaim {
        doc /* StatefulSet PVC for the file-backed sending queues of one gateway replica.
            Actual claim name, StorageClass and size come from the deployment inputs. */
    }
    part def GatewayReplica {
        ref part queueClaim[1] : GatewayQueueClaim;
    }
    part def DataPrepperReplica;
    part def OpenSearchMember;
    part def EnrolledProducers {
        port selectedSignalsOut : SelectedSignalsOutput;
    }
    part def CollectionGateway specializes CentralTelemetryIngest {
        port selectedSignalsIn : SelectedSignalsInput;
        port approvedProjectionIn : ApprovedProjectionInput;
        port metricSamplesIn : MetricSamplesInput;
        port metricSamplesOut : MetricSamplesOutput;
        port logAndTraceRecordsOut : LogAndTraceRecordsOutput;
    }
    part def PersistentMetricStore {
        port metricSamplesIn : MetricSamplesInput;
    }
    part def IndexPipeline {
        port logAndTraceRecordsIn : LogAndTraceRecordsInput;
        port logAndTraceRecordsOut : LogAndTraceRecordsOutput;
    }
    part def SearchCluster {
        port logAndTraceRecordsIn : LogAndTraceRecordsInput;
    }
    part def DiagnosticParent;
    part def DiagnosticMetricExporter;
    part def MetricsDashboard;
    part def DashboardDatabase;
    part def MetricBridge {
        port metricSamplesIn : MetricSamplesInput;
        port metricSamplesOut : MetricSamplesOutput;
    }
    part def ProjectionExporter {
        port approvedProjectionIn : ApprovedProjectionInput;
        port approvedProjectionOut : ApprovedProjectionOutput;
    }

    part <'HL-OBS-SIGNALS'> 'Approved observability signal paths' {
        doc /* Selected Services KaaS reference from Stage 08 and the observability_platform
            role. Metrics go to both write endpoints. Tier 0 originals retain separate custody
            and a separately approved projection. */
        doc Binding /* The preflight gates reference capacity floors and odd search membership.
            The effective IaC counts, claim template, storage inputs and TLS material remain
            owned by the role configuration. No deployed count or site acceptance is inferred. */
        part <'HL-OBS-SIGNALS-PRODUCERS'> 'Approved producers' : EnrolledProducers {
            doc /* Tier-owned selected metrics, logs and traces. Producer authentication is scoped. */
        }
        ref part <'HL-OBS-SIGNALS-PROJECTION'> 'Approved protected copy' : HomelabCapabilityArchitecture::ProtectedLogging =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            doc /* Only authorized fields from the protected evidence projection. No raw original
                access. */
            port approvedProjectionOut : ApprovedProjectionOutput;
        }
        ref part <'HL-OBS-SIGNALS-GATEWAY'> 'otel-gateway' : CollectionGateway =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Ingestion {
            doc /* Mutual TLS authenticates named producers. The reference keeps a file-backed
                sending queue for each StatefulSet replica. */
            part <'HL-OBS-SIGNALS-GATEWAY-REPLICAS'> 'Collector replicas'[2..*] : GatewayReplica;
        }
        part <'HL-OBS-SIGNALS-GATEWAY-CLAIMS'> 'Separate queue PVCs'[2..*] : GatewayQueueClaim;
        dependency <'HL-OBS-SIGNALS-GATEWAY-QUEUE'> 'One claim per replica'
            from 'otel-gateway'::'Collector replicas' to 'Separate queue PVCs';
        part <'HL-OBS-SIGNALS-PREP'> 'data-prepper' : IndexPipeline {
            doc /* Accepts admitted logs and traces over verified TLS. */
            part <'HL-OBS-SIGNALS-PREP-REPLICAS'> 'Processor replicas'[2..*] : DataPrepperReplica;
        }
        part <'HL-OBS-SIGNALS-METRICS1'> 'metrics-1' : PersistentMetricStore {
            doc /* VictoriaMetrics write endpoint with separate persistent storage. */
        }
        part <'HL-OBS-SIGNALS-METRICS2'> 'metrics-2' : PersistentMetricStore {
            doc /* Second VictoriaMetrics write endpoint with separate persistent storage. */
        }
        part <'HL-OBS-SIGNALS-SEARCH'> 'opensearch' : SearchCluster {
            doc /* Each member has separate persistent storage. The role rejects even counts. */
            part <'HL-OBS-SIGNALS-SEARCH-MEMBERS'> 'Search members'[3..*] : OpenSearchMember;
        }
        flow <'HL-OBS-SIGNALS-R1'> 'Scoped OTLP / mTLS'
            from 'Approved producers'.selectedSignalsOut.payload
            to 'otel-gateway'.selectedSignalsIn.payload;
        flow <'HL-OBS-SIGNALS-R2'> 'Authorized evidence projection'
            from 'Approved protected copy'.approvedProjectionOut.payload
            to 'otel-gateway'.approvedProjectionIn.payload;
        flow <'HL-OBS-SIGNALS-R3'> 'Metrics / verified TLS'
            from 'otel-gateway'.metricSamplesOut.payload
            to 'metrics-1'.metricSamplesIn.payload;
        flow <'HL-OBS-SIGNALS-R4'> 'Second write / verified TLS'
            from 'otel-gateway'.metricSamplesOut.payload
            to 'metrics-2'.metricSamplesIn.payload;
        flow <'HL-OBS-SIGNALS-R5'> 'Logs/traces / verified TLS'
            from 'otel-gateway'.logAndTraceRecordsOut.payload
            to 'data-prepper'.logAndTraceRecordsIn.payload;
        flow <'HL-OBS-SIGNALS-R6'> 'Indexing / verified TLS'
            from 'data-prepper'.logAndTraceRecordsOut.payload
            to 'opensearch'.logAndTraceRecordsIn.payload;
    }

    verification def <'HL-VC-KAAS-SIGNAL-PATHS'> assessKubernetesSignalPaths {
        subject paths : Parts::Part = 'Approved observability signal paths';
        objective { doc /* Check one separately bound persistent queue claim per gateway replica,
            both metrics writes, source-scoped OTLP and verified TLS through the central
            processing and search path. Confirm reference floors and odd search membership. */ }
        doc Method /* Planned. Inspect the selected role inputs and pinned chart render. Reuse
            tests/test_tier_observability_platform.py for dual exporters, native StatefulSet
            claim templates, gateway mounts and CA-verified indexing. Check effective Pods,
            bound PVC identities and failure-domain placement at the site. With approved test
            signals, compare both metric stores and the scoped search index, reject a wrong
            source identity or backend CA, then exercise queue retention and replay after a
            temporary backend outage. No deployed outcome is recorded here. */
    }
    dependency <'HL-OBS-KAAS-VERIFY-SIGNAL-PATHS'> 'Adds signal path qualification'
        from ObservabilityDeploymentProfiles::assessServicesKaasObservability to assessKubernetesSignalPaths;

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
        part <'HL-OBS-READ-GRAFANA'> 'grafana' : MetricsDashboard {
            doc /* Metrics and dashboard configuration. Stateless replicas. */
        }
        part <'HL-OBS-READ-DASH'> 'dashboards' : SearchFrontend {
            doc /* OpenSearch Dashboards. Stateless replicas and distinct OIDC client. */
        }
        part <'HL-OBS-READ-QUERY'> 'metrics-query (vmauth)' : MetricsQuery {
            doc /* Routes reads to the selected allowlisted member. Reference default is metrics-1. */
        }
        part <'HL-OBS-READ-DB'> 'grafana-db' : DashboardDatabase {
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
        part <'HL-OBS-READ-NETDATA1'> 'netdata-1' : DiagnosticParent {
            doc /* Diagnostic parent, local PVC and children enrolled by the selected chart. */
        }
        part <'HL-OBS-READ-NETDATA2'> 'netdata-2' : DiagnosticParent {
            doc /* Second diagnostic parent with a separate PVC. */
        }
        part <'HL-OBS-READ-NETMETRICS'> 'netdata-metrics'[0..1] : DiagnosticMetricExporter {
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

    part def LabTelemetryPlacement;
    part def CollectorQueueClaim;
    part def CollectorClientSecret;

    action def CollectorRoutingDecision {
        in attribute connectionAdmitted : ScalarValues::Boolean;
        in attribute selectedBackendCount : ScalarValues::Integer;
        in attribute selectedBackendsEligible : ScalarValues::Boolean;
        out attribute conforms : ScalarValues::Boolean =
            if (connectionAdmitted) ? (selectedBackendCount == 1 and selectedBackendsEligible)
            else selectedBackendCount == 0;
        doc /* Specify the permitted outcome of one new connection-routing decision. A new connection can select another
            eligible backend. This does not describe exactly-once delivery or durable acknowledgement. */
    }

    part <'HL-OBS-LAB'> 'Lab scoped telemetry export' : LabTelemetryPlacement {
        doc /* Selected Stage 10 example for the existing Lab and Services KaaS runtimes.
            Stage 10 Step 5b, the workload_telemetry input example and role own namespace,
            endpoint, storage class and policy input values. This is not a commissioned inventory. */

        part <'HL-OBS-LAB-NAMESPACE'> 'lab-demo' {
            doc /* Existing application namespace in the selected Stage 10 example. The
                workload_telemetry recipe adds a collector, policies and selected references. */
            ref part <'HL-OBS-LAB-APP'> 'lab-app' : KubernetesDeployment =
                HomelabAccessProductArchitecture::'Private lab application reference'.'lab-app Deployment' {
                doc /* SDK instrumentation prerequisite. The application owns instrumentation and
                    emits only enrolled operational signals. */
                port workloadSignalsOut : WorkloadSignalsOutput;
            }
            ref part <'HL-OBS-LAB-NAMESPACE-CONTROLS'> 'Namespace controls' : Parts::Part =
                HomelabAccessProductArchitecture::'Private lab application reference'.'Namespace controls';
            part <'HL-OBS-LAB-SVC'> 'otel-agent Service' {
                doc /* Namespace-local OTLP/gRPC entry point. The two target paths are alternatives
                    for a new connection. An admitted submission uses the eligible replica
                    selected for its connection and that replica's queue. */
                perform action <'HL-FN-LAB-TELEMETRY-TARGET'> routeCollectorConnection : CollectorRoutingDecision;
                port workloadSignalsIn : WorkloadSignalsInput;
                port workloadSignalsOut : WorkloadSignalsOutput;
            }
            part <'HL-OBS-LAB-STATEFULSET'> 'otel-agent / StatefulSet' {
                doc /* The selected chart recipe sets StatefulSet mode and the two example ordinals.
                    The StatefulSet controls the Pod lifecycle. It creates a distinct claim for each ordinal. */
            }
            part <'HL-OBS-LAB-AGENT0'> 'otel-agent-0' {
                port workloadSignalsIn : WorkloadSignalsInput;
                port workloadSignalsOut : WorkloadSignalsOutput;
            }
            part <'HL-OBS-LAB-AGENT1'> 'otel-agent-1' {
                port workloadSignalsIn : WorkloadSignalsInput;
                port workloadSignalsOut : WorkloadSignalsOutput;
            }
            part <'HL-OBS-LAB-QUEUE0'> 'queue PVC · otel-agent-0' : CollectorQueueClaim;
            part <'HL-OBS-LAB-QUEUE1'> 'queue PVC · otel-agent-1' : CollectorQueueClaim;
            part <'HL-OBS-LAB-METRICS-SECRET'> 'otel-agent-metrics-client' : CollectorClientSecret;
            part <'HL-OBS-LAB-APPLICATION-SECRET'> 'otel-agent-application-client' : CollectorClientSecret;

            dependency <'HL-OBS-LAB-CONTROLLER0'> 'StatefulSet manages Pod 0'
                from 'otel-agent-0' to 'otel-agent / StatefulSet';
            dependency <'HL-OBS-LAB-CONTROLLER1'> 'StatefulSet manages Pod 1'
                from 'otel-agent-1' to 'otel-agent / StatefulSet';
            dependency <'HL-OBS-LAB-STORAGE0'> 'Mounts queue 0'
                from 'otel-agent-0' to 'queue PVC · otel-agent-0';
            dependency <'HL-OBS-LAB-STORAGE1'> 'Mounts queue 1'
                from 'otel-agent-1' to 'queue PVC · otel-agent-1';
            dependency <'HL-OBS-LAB-METRICS-CREDENTIAL'> 'Exporter mounts metrics credentials'
                from 'otel-agent / StatefulSet' to 'otel-agent-metrics-client';
            dependency <'HL-OBS-LAB-APPLICATION-CREDENTIAL'> 'Exporter mounts application credentials'
                from 'otel-agent / StatefulSet' to 'otel-agent-application-client';

            ref part <'HL-OBS-LAB-GATEWAY'> 'otel-gateway' : HomelabCapabilityArchitecture::CentralTelemetryIngest =
                'Approved observability signal paths'.'otel-gateway' {
                doc /* Reference to existing private Tier 1 ingress, outside the Lab runtime. Metrics and
                    application listeners have separately scoped producer credentials. */
                port workloadSignalsIn : WorkloadSignalsInput;
                port 'Metrics TLS endpoint' : MetricSamplesInput;
                port 'Application TLS endpoint' : LogAndTraceRecordsInput;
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

        satisfy scopedWorkloadHandoff;
        allocation <'HL-ALLOC-LAB-TELEMETRY-NAMESPACE'> allocate
            'lab-demo' to HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        dependency <'HL-OBS-LAB-SERVICES-RUNTIME'> 'Uses existing Services KaaS ingestion'
            from 'lab-demo'::'otel-gateway' to ObservabilityDeploymentProfiles::'Services KaaS observability';
        dependency <'HL-OBS-LAB-LOCAL-NETWORK-POLICY'> 'Requires namespace network enforcement'
            from 'lab-demo'::'otel-agent Service' to 'lab-demo'::'Namespace controls';
        dependency <'HL-OBS-LAB-METRICS-LISTENER'> 'Requires the selected metrics intake'
            from 'lab-demo'::'otel-agent / StatefulSet' to 'lab-demo'::'otel-gateway'::'Metrics TLS endpoint';
        dependency <'HL-OBS-LAB-APPLICATION-LISTENER'> 'Requires the selected application intake'
            from 'lab-demo'::'otel-agent / StatefulSet' to 'lab-demo'::'otel-gateway'::'Application TLS endpoint';
        dependency <'HL-OBS-LAB-TLS-CHECK'> 'Verify the private gateway peer'
            from 'lab-demo'::'otel-agent / StatefulSet' to HomelabRuntimeTrust::runtimeTrust::verifyServicePeer;
    }

    requirement <'HL-REQ-LAB-TELEMETRY-HANDOFF'> scopedWorkloadHandoff : SYSMOD::ExtendedRequirement {
        subject placement : LabTelemetryPlacement;
        require constraint {
            doc /* The namespace Service shall select one eligible Collector replica per admitted connection.
                The selected Collector shall buffer accepted signals in its own persistent queue and export
                metrics and application signals over their separately authenticated Tier 1 paths.
                A reconnect can select a different eligible Collector. */
        }
        doc Provenance /* Stage 10 Step 5b expected outcome, rollout and verification sections.
            The scoped path transports operational signals. Protected security evidence keeps its
            independently accepted Tier 0 route. */
    }
    dependency <'HL-OBS-LAB-ENVIRONMENT-SCENARIO'> 'Operational diagnostics for the selected Lab environment'
        from 'Lab scoped telemetry export' to HomelabLabEnvironmentSpecification::useIsolatedLab;
    dependency <'HL-OBS-LAB-TARGET-CONTRACT'> 'One eligible backend per admitted Service connection'
        from 'Lab scoped telemetry export'::'lab-demo'::'otel-agent Service'::routeCollectorConnection
        to scopedWorkloadHandoff;

    verification def <'HL-VC-LAB-TELEMETRY-HANDOFF'> assessScopedWorkloadHandoff {
        subject placement : LabTelemetryPlacement = 'Lab scoped telemetry export';
        objective { verify scopedWorkloadHandoff; }
        doc Method /* Planned. Inspect the pinned rendered chart and policies for the namespace
            Service, its selected replicas, their distinct bound claims and per-signal credential
            references. On an isolated commissioned profile, use a uniquely correlated emission
            with retry disabled for that observation. Follow the selected connection and queue.
            Exercise both eligible targets on separate connections,
            then deny a cross-namespace source or an ineligible target. Disable the selected
            gateway, inspect per-replica queue buffering, restore the gateway and observe accepted
            exports. Try wrong-scope credentials for each listener. Repeat any separately accepted
            reconnect behavior under its own criterion. A gateway response is not proof of
            destination retention. No execution result is recorded. */
    }
    dependency <'HL-OBS-LAB-ACCEPTANCE-PROFILE'> 'Qualifies the referenced Tier 1 gateway profile'
        from assessScopedWorkloadHandoff to ObservabilityDeploymentProfiles::assessServicesKaasObservability;
    dependency <'HL-OBS-LAB-EVIDENCE-AUTHORITY'> 'Keeps protected originals on the separate accepted route'
        from assessScopedWorkloadHandoff to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;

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
        part <'HL-OBS-TIER0-EXPORT'> 'security-log-projection-operations' : ProjectionExporter {
            doc /* Local queue and persistent cursor. Push-only enrollment with no Tier 1 pull path. */
        }
        ref part <'HL-OBS-TIER0-NETDATA'> 'Independent Netdata parent' : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health' {
            doc /* Selected infrastructure metrics from local checks; no general management API
                exposure. */
            port metricSamplesOut : MetricSamplesOutput;
        }
        part <'HL-OBS-TIER0-BRIDGE'> 'Allowlisted metric bridge' : MetricBridge {
            doc /* Forwards only enrolled Prometheus metrics over approved OTLP. */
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
    dependency <'HL-OPS-WORKLOAD-INGEST'> 'Check accepted Lab signal'
        from OperationsVisibilityFunctionalArchitecture::checkWorkloadVisibility
        to 'Approved observability signal paths'::'otel-gateway';
    dependency <'HL-OPS-WORKLOAD-READERS'> 'Compare permitted and denied queries'
        from OperationsVisibilityFunctionalArchitecture::checkWorkloadVisibility
        to 'Observability reader authorization';
    dependency <'HL-OPS-PROJECTION-CHECK'> 'Separately enrolled copy only'
        from OperationsVisibilityVerificationCases::assessWorkloadVisibility
        to 'Approved Tier 0 telemetry exports'::'operations projection';
    doc NotificationScope /* The Tier 1 Grafana templates disable unified alerting.
        A selected application alert requires its own rule, delivery route, owner and
        recovery evidence. No installed notifier is inferred from query access. */

    part <'HL-OBS-SOLUTION'> 'Services KaaS observability solution' {
        doc /* Stage 8, normal runtime. The observability_platform role renders the
            selected workloads. The guide selects Flux ownership. Verify a single
            writer on adoption. Use the existing dedicated VM profile separately
            when selected. Both profiles leave independent monitoring with Tier 0. */
        ref part <'HL-OBS-SOL-PRODUCERS'> 'Approved producers' : EnrolledProducers =
            'Approved observability signal paths'.'Approved producers';
        ref part <'HL-OBS-SOL-GATEWAY'> 'otel-gateway' : CollectionGateway =
            'Approved observability signal paths'.'otel-gateway';
        ref part <'HL-OBS-SOL-METRICS'> 'metrics-1 and metrics-2'[2] : PersistentMetricStore = (
            'Approved observability signal paths'.'metrics-1',
            'Approved observability signal paths'.'metrics-2'
        );
        ref part <'HL-OBS-SOL-PREP'> 'data-prepper' : IndexPipeline =
            'Approved observability signal paths'.'data-prepper';
        ref part <'HL-OBS-SOL-SEARCH'> opensearch : SearchCluster =
            'Approved observability signal paths'.opensearch;
        ref part <'HL-OBS-SOL-GRAFANA'> grafana : MetricsDashboard =
            'Observability reader authorization'.grafana;
        ref part <'HL-OBS-SOL-QUERY'> 'metrics-query' : MetricsQuery =
            'Observability reader authorization'.'metrics-query (vmauth)';
        ref part <'HL-OBS-SOL-DB'> 'grafana-db' : DashboardDatabase =
            'Observability reader authorization'.'grafana-db';
        ref part <'HL-OBS-SOL-DASH'> dashboards : SearchFrontend =
            'Observability reader authorization'.dashboards;
        ref part <'HL-OBS-SOL-DIAGNOSTICS'> 'netdata-1 and netdata-2'[2] : DiagnosticParent = (
            'Observability reader authorization'.'netdata-1',
            'Observability reader authorization'.'netdata-2'
        );
        ref part <'HL-OBS-SOL-NETMETRICS'> 'netdata-metrics'[0..1] : DiagnosticMetricExporter =
            KubernetesDiagnosticRealization::'Kubernetes diagnostic metric export'.'netdata-metrics' {
            doc /* The starter selects a nonempty observability_netdata_scrape_metrics.
                An empty list omits this Tier 1 release. Follow the diagnostic export
                realization for the chosen parent, scoped scrape and OTLP delivery. */
        }
        ref part <'HL-OBS-SOL-CLUSTER'> 'Services KaaS' : KubernetesService =
            ObservabilityDeploymentProfiles::'Services KaaS observability'.'Existing Services KaaS';
        ref part <'HL-OBS-SOL-BRIDGE'> 'Allowlisted metric bridge'[0..1] : MetricBridge =
            'Approved Tier 0 telemetry exports'.'Allowlisted metric bridge';
        ref part <'HL-OBS-SOL-PROJECTION'> 'Approved evidence exporter'[0..1] : ProjectionExporter =
            'Approved Tier 0 telemetry exports'.'security-log-projection-operations';
        ref part <'HL-OBS-SOL-MONITOR'> 'Independent Netdata parent' : IndependentHealth =
            'Approved Tier 0 telemetry exports'.'Independent Netdata parent' {
            port metricSamplesOut : MetricSamplesOutput;
        }

        flow <'HL-OBS-SOL-R1'> 'Scoped OTLP'
            from 'Approved producers'.selectedSignalsOut.payload to 'otel-gateway'.selectedSignalsIn.payload;
        flow <'HL-OBS-SOL-R2'> 'Write both copies'
            from 'otel-gateway'.metricSamplesOut.payload to 'metrics-1 and metrics-2'.metricSamplesIn.payload;
        flow <'HL-OBS-SOL-R3'> 'Logs and traces'
            from 'otel-gateway'.logAndTraceRecordsOut.payload to 'data-prepper'.logAndTraceRecordsIn.payload;
        flow <'HL-OBS-SOL-R4'> 'Index records'
            from 'data-prepper'.logAndTraceRecordsOut.payload to opensearch.logAndTraceRecordsIn.payload;
        dependency <'HL-OBS-SOL-R5'> 'Scoped queries' from grafana to 'metrics-query';
        dependency <'HL-OBS-SOL-R6'> 'Only qualified copies' from 'metrics-query' to 'metrics-1 and metrics-2';
        dependency <'HL-OBS-SOL-R7'> 'PostgreSQL state' from grafana to 'grafana-db';
        dependency <'HL-OBS-SOL-R8'> 'Scoped indices' from dashboards to opensearch;
        dependency <'HL-OBS-SOL-R9'> 'Queue claims' from 'otel-gateway' to 'Services KaaS';
        dependency <'HL-OBS-SOL-R10'> 'Agent access' from 'netdata-1 and netdata-2' to 'Services KaaS';
        flow <'HL-OBS-SOL-R11'> 'Selected metrics'
            from 'Independent Netdata parent'.metricSamplesOut.payload to 'Allowlisted metric bridge'.metricSamplesIn.payload;
        flow <'HL-OBS-SOL-R12'> 'Optional metrics'
            from 'Allowlisted metric bridge'.metricSamplesOut.payload to 'otel-gateway'.metricSamplesIn.payload;
        flow <'HL-OBS-SOL-R13'> 'Optional projection'
            from 'Approved evidence exporter'.approvedProjectionOut.payload to 'otel-gateway'.approvedProjectionIn.payload;
        dependency <'HL-OBS-SOL-R14'> 'One selected parent' from 'netdata-metrics' to 'netdata-1 and netdata-2';
        dependency <'HL-OBS-SOL-R15'> 'Requires OTLP receiver' from 'netdata-metrics' to 'otel-gateway';
        doc Reads /* The two write targets remain independent. Authorize a separate subset
            through observability_metrics_read_members. The query-values.yml.j2
            first_available policy selects a reachable member without measuring catch-up.
            Review each entry, initially metrics-1, before offering complete reads. */
    }

    dependency <'HL-OBS-SOLUTION-RUNTIME'> from 'Services KaaS observability solution'
        to ObservabilityDeploymentProfiles::'Services KaaS observability';
    dependency <'HL-OBS-SOLUTION-DIAGNOSTICS'> from 'Services KaaS observability solution'::'netdata-1 and netdata-2'
        to KubernetesDiagnosticRealization::'Kubernetes diagnostic metric export';
    dependency <'HL-OBS-SOLUTION-MONITOR'> 'Read-only selection from independent monitoring'
        from 'Services KaaS observability solution'::'Allowlisted metric bridge'
        to IndependentOperationsProductArchitecture::'Independent monitoring runtime'::'Netdata parent';
    dependency <'HL-OBS-READ-ROUTE'> 'Review every allowed read member'
        from ObservabilityFunctionalArchitecture::assessReadWindow
        to 'Services KaaS observability solution'::'metrics-query';
    dependency <'HL-OBS-READ-INDEX'> 'Review index and shard coverage'
        from ObservabilityFunctionalArchitecture::assessReadWindow
        to 'Services KaaS observability solution'::opensearch;
    dependency <'HL-OBS-SCOPE-EXPORT'> 'Check enrolled fields and fixed index'
        from ObservabilityFunctionalArchitecture::assessProjection
        to 'Services KaaS observability solution'::'Approved evidence exporter';
    satisfy ObservabilityRequirements::completeRead by ObservabilityLogicalArchitecture::telemetry {
        doc /* Keep an incomplete member out of complete-result routing. This requires
            measured coverage and an operator decision before changing the read set. */
    }
    satisfy ObservabilityRequirements::restrictedCopy by ObservabilityLogicalArchitecture::telemetry {
        doc /* Source authorization, push-only export and restricted indexing are separate
            controls. Confirm the effective scopes and negative tests at commissioning. */
    }
}
