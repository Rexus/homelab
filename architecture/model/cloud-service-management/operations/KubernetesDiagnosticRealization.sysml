package KubernetesDiagnosticRealization {
    private import Parts::Part;
    private import ObservabilityProductArchitecture::MetricSamplesInput;
    private import ObservabilityProductArchitecture::DiagnosticMetricExporter;
    private import ObservabilityProductArchitecture::MetricSamplesOutput;
    private import ObservabilityProductArchitecture::SelectedSignalsInput;
    private import ObservabilityProductArchitecture::SelectedSignalsOutput;
    private import HomelabCapabilityArchitecture::CentralTelemetryIngest;

    doc /* Kubernetes-specific Stage 08 diagnostic metric path. The Netdata child/peer
        sessions, the optional scrape and the OTLP gateway connection are distinct.
        This reference neither selects the dedicated VM alternative nor asserts deployed
        credentials, policy enforcement, data catch-up or a qualified recovery point. */

    item def NetdataDiagnosticStream;
    port def DiagnosticStreamOutput { out item payload : NetdataDiagnosticStream; }
    port def DiagnosticStreamInput { in item payload : NetdataDiagnosticStream; }

    part def NetdataKubernetesAgent {
        port diagnosticStream : DiagnosticStreamOutput;
        doc /* The ordered destinations are netdata-1 and netdata-2. Verify each parent's
            TLS chain and service name. The child stream key and reviewed source pattern
            authorize ingestion. An ordered list does not mean concurrent durable dual writes. */
    }

    part def NetdataParentHistory {
        doc /* Separate parent database and alarm claims. The current native chart
            requests seven-day tier-0 database history. Retention and verified recovery
            depend on actual commissioned data and storage, not this chart input. */
    }

    part def KubernetesDiagnosticReference;
    part <'HL-OBS-KAAS-DIAGNOSTICS'> 'Kubernetes diagnostic metric export' : KubernetesDiagnosticReference {
        doc /* Existing Services KaaS observability reference. The view selects the
            repository's default scrape parent, netdata-1, when the bridge is enabled.
            IaC owns observability_netdata_scrape_parent and may select netdata-2 instead.
            Both parent services remain streaming destinations when the bridge is absent. */

        part <'HL-OBS-KAAS-DIAG-NODE'> 'Netdata node agents' : NetdataKubernetesAgent {
            doc /* Installed by the netdata-1 release with hostNetwork disabled.
                The node-local kubelet job uses HTTPS :10250/metrics, the approved
                kubelet CA and the service account bearer token. Qualify actual
                requested host access separately from the workload's network scope. */
        }
        part <'HL-OBS-KAAS-DIAG-STATE'> 'Netdata Kubernetes state agent' : NetdataKubernetesAgent {
            doc /* Also installed by the netdata-1 release. Its diagnostic ClusterRole
                permits selected Kubernetes API observations with get/list/watch.
                The RBAC source supplies no Secret read or cluster mutation permission. */
        }
        ref part <'HL-OBS-KAAS-DIAG-PARENT1'> 'netdata-1' : Part =
            ObservabilityProductArchitecture::'Observability reader authorization'.'netdata-1' {
            port children : DiagnosticStreamInput;
            port peerIn : DiagnosticStreamInput;
            port peerOut : DiagnosticStreamOutput;
            port scrapeSamples : MetricSamplesOutput;
            part <'HL-OBS-KAAS-DIAG-HISTORY1'> 'Local database and alarm claims' : NetdataParentHistory;
            doc /* Default service endpoint netdata-1.netdata-1.svc:19999.
                Netdata terminates TLS and checks reviewed source patterns and distinct
                child and peer keys. This release's parent identity and storage are its own. */
        }
        ref part <'HL-OBS-KAAS-DIAG-PARENT2'> 'netdata-2' : Part =
            ObservabilityProductArchitecture::'Observability reader authorization'.'netdata-2' {
            port children : DiagnosticStreamInput;
            port peerIn : DiagnosticStreamInput;
            port peerOut : DiagnosticStreamOutput;
            part <'HL-OBS-KAAS-DIAG-HISTORY2'> 'Local database and alarm claims' : NetdataParentHistory;
            doc /* Default service endpoint netdata-2.netdata-2.svc:19999. Independent
                identity and claims use the same parent admission rules. This release
                adds no duplicate node or Kubernetes-state agent. */
        }
        ref part <'HL-OBS-KAAS-DIAG-BRIDGE'> 'netdata-metrics'[0..1] : DiagnosticMetricExporter =
            ObservabilityProductArchitecture::'Observability reader authorization'.'netdata-metrics' {
            port parentSamples : MetricSamplesInput;
            port approvedMetrics : SelectedSignalsOutput;
            doc /* One Collector replica appears only when the configured metric list is
                nonempty. It uses exactly one selected parent and a CA-verified HTTPS
                scrape of /api/v1/allmetrics in Prometheus format. Its metrics pipeline
                sends to otel-gateway:4317 using the scoped gateway-client-tls Secret.
                Producer listeners and operator access are separate. */
            doc Qualification /* The role joins metric names into a Prometheus keep
                expression. Review literal names and check refusal of unlisted samples
                and regex expansion before claiming an effective exact-name allowlist. */
        }
        ref part <'HL-OBS-KAAS-DIAG-GATEWAY'> 'otel-gateway' : CentralTelemetryIngest =
            ObservabilityProductArchitecture::'Approved observability signal paths'.'otel-gateway' {
            port selectedSignalsIn : SelectedSignalsInput;
            port metricSamplesOut : MetricSamplesOutput;
            doc /* OTLP gRPC at :4317 verifies the bridge client with the configured
                metrics client CA. This view follows the existing independent persistent
                send queues described by HL-OBS-SIGNALS-R3 and HL-OBS-SIGNALS-R4. A
                write can complete independently at either backend. */
        }
        ref part <'HL-OBS-KAAS-DIAG-METRICS1'> 'metrics-1' : Part =
            ObservabilityProductArchitecture::'Approved observability signal paths'.'metrics-1' {
            port metricSamplesIn : MetricSamplesInput;
            doc /* VictoriaMetrics TLS :8428 write with service auth and its own PVC.
                Repository retention default is thirty days. Site retention is an input. */
        }
        ref part <'HL-OBS-KAAS-DIAG-METRICS2'> 'metrics-2' : Part =
            ObservabilityProductArchitecture::'Approved observability signal paths'.'metrics-2' {
            port metricSamplesIn : MetricSamplesInput;
            doc /* Second independent TLS :8428 write with service auth and its own PVC. */
        }

        flow <'HL-OBS-KAAS-DIAG-NODE1'> 'Node TLS stream · first'
            from 'Netdata node agents'.diagnosticStream.payload to 'netdata-1'.children.payload;
        flow <'HL-OBS-KAAS-DIAG-NODE2'> 'Node TLS stream · alternate'
            from 'Netdata node agents'.diagnosticStream.payload to 'netdata-2'.children.payload;
        flow <'HL-OBS-KAAS-DIAG-STATE1'> 'State TLS stream · first'
            from 'Netdata Kubernetes state agent'.diagnosticStream.payload to 'netdata-1'.children.payload;
        flow <'HL-OBS-KAAS-DIAG-STATE2'> 'State TLS stream · alternate'
            from 'Netdata Kubernetes state agent'.diagnosticStream.payload to 'netdata-2'.children.payload;
        flow <'HL-OBS-KAAS-DIAG-PEER12'> 'Peer TLS stream'
            from 'netdata-1'.peerOut.payload to 'netdata-2'.peerIn.payload;
        flow <'HL-OBS-KAAS-DIAG-PEER21'> 'Reverse peer TLS stream'
            from 'netdata-2'.peerOut.payload to 'netdata-1'.peerIn.payload;
        dependency <'HL-OBS-KAAS-DIAG-SCRAPE'> 'HTTPS scrape · selected default'
            from 'netdata-metrics' to 'netdata-1';
        flow <'HL-OBS-KAAS-DIAG-SAMPLES'> 'Prometheus metric samples'
            from 'netdata-1'.scrapeSamples.payload to 'netdata-metrics'.parentSamples.payload;
        flow <'HL-OBS-KAAS-DIAG-EXPORT'> 'Allowlisted metrics / mTLS'
            from 'netdata-metrics'.approvedMetrics.payload to 'otel-gateway'.selectedSignalsIn.payload;
        flow <'HL-OBS-KAAS-DIAG-WRITE1'> 'Queued HTTPS write'
            from 'otel-gateway'.metricSamplesOut.payload to 'metrics-1'.metricSamplesIn.payload;
        flow <'HL-OBS-KAAS-DIAG-WRITE2'> 'Separate queued HTTPS write'
            from 'otel-gateway'.metricSamplesOut.payload to 'metrics-2'.metricSamplesIn.payload;
    }

    dependency <'HL-OBS-KAAS-PROFILE-DIAGNOSTICS'> 'Kubernetes diagnostic signal realization'
        from ObservabilityDeploymentProfiles::'Services KaaS observability' to 'Kubernetes diagnostic metric export';

    verification def <'HL-VC-KAAS-DIAGNOSTIC-EXPORT'> assessKubernetesDiagnosticExport {
        subject reference : KubernetesDiagnosticReference = 'Kubernetes diagnostic metric export';
        objective { doc /* Check both authenticated parent destinations, distinct peer
            authorization, one optional scrape owner, approved metric scope and separate
            retained writes in the Kubernetes profile. */ }
        doc Method /* Planned. Check pinned offline role/chart render and the implemented
            Kubernetes trust/policy contract. Test default and alternate parent selection,
            empty list, unlisted metrics, and regex metacharacters. Confirm source admission
            and rejection, kubelet and parent trust, and scoped bridge/gateway mTLS at site.
            Block each backend independently and assess its own queue, replay, loss and
            catch-up. Verify independent Netdata history and read-member promotion separately. */
    }
    dependency <'HL-OBS-KAAS-VERIFY-DIAGNOSTICS'> 'Adds diagnostic qualification'
        from ObservabilityDeploymentProfiles::assessServicesKaasObservability to assessKubernetesDiagnosticExport;
}
