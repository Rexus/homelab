package ObservabilityVmRealization {
    private import ObservabilityProductArchitecture::ApprovedProjectionInput;
    private import ObservabilityProductArchitecture::LogAndTraceRecordsInput;
    private import ObservabilityProductArchitecture::LogAndTraceRecordsOutput;
    private import ObservabilityProductArchitecture::MetricSamplesInput;
    private import ObservabilityProductArchitecture::MetricSamplesOutput;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::PreparedSdnGuestAttachment;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    doc /* Dedicated-VM alternative to the Services KaaS observability deployment. This
        is the Tier 1 Terraform and Ansible reference topology. Runtime state, data
        durability, physical placement and repository retention require site evidence. */

    part def Collector {
        port metricIngress : MetricSamplesInput;
        port applicationIngress : LogAndTraceRecordsInput;
        port projectionIngress[0..1] : ApprovedProjectionInput;
        port metricsWrite : MetricSamplesOutput;
        port scopedSignals : LogAndTraceRecordsOutput;
        doc /* OpenTelemetry Collector admits metrics and log/trace scopes using their
            accepted client CAs. Protected projections supply approved log fields.
            Each selected exporter owns a persistently queued send on this guest's
            data disk. Two delivery queues do not establish atomic dual acceptance. */
    }
    part def SignalProcessor {
        port admitted : LogAndTraceRecordsInput;
        port indexed : LogAndTraceRecordsOutput;
        doc /* Data Prepper receives this gateway's scoped Collector exports over TLS.
            Application and approved evidence projection records keep separate indices. */
    }
    part def MetricStore {
        port ingest : MetricSamplesInput;
        doc /* An independent VictoriaMetrics store. It owns this guest's metric copy. The
            alternate store does not share the data disk or synchronize missed writes. */
    }
    part def SearchStore {
        port indexIngress : LogAndTraceRecordsInput;
        doc /* One OpenSearch cluster member. Its index files and original node identity
            remain on its own data disk. Authorized TLS peering and guarded bootstrap
            are distinct from commissioned quorum, valid retention and recovery tests. */
    }
    part def MetricsQuery {
        doc /* vmauth routes approved reads only to the configured members. Selecting a
            different read member requires a scoped decision and data checks. A second
            write target never silently becomes the selected read target. */
    }
    part def SearchFrontend {
        doc /* OpenSearch Dashboards reads allowed indices through its own access policy.
            Dashboard and Grafana OIDC clients, scopes and sessions remain distinct. */
    }
    part def GrafanaFrontend {
        doc /* One selected Grafana on the VM branch, with a guest-local SQLite state file.
            Queries use the allowed vmauth endpoint. Independent backup of the selected
            state and a compatible restore must be checked separately. */
    }
    part def ApprovedVmSignalProducers {
        port metrics : MetricSamplesOutput;
        port applicationSignals : LogAndTraceRecordsOutput;
        doc /* Enrolled producers use the scoped receiver for their approved signals. */
    }
    item def DiagnosticSamples;
    port def DiagnosticSamplesOutput { out item payload : DiagnosticSamples; }
    port def DiagnosticSamplesInput { in item payload : DiagnosticSamples; }
    part def NetdataNode {
        port streamOut : DiagnosticSamplesOutput;
        doc /* Guest diagnostics preserve per-guest identity and history on that guest's
            data disk. Application readers use scoped frontends. Separate administrators
            access native diagnostics. Tier 0 alerting stays independently owned. */
    }
    part def NetdataParent specializes NetdataNode {
        port streamIn : DiagnosticSamplesInput;
        port approvedBridge : MetricSamplesOutput;
        doc /* A parent accepts authenticated child streams and peer-streams with the
            other parent. Only the selected parent exports metrics from the allowlist
            to its local Collector. A second parent does not double-collect. */
    }
    part def NetdataChild specializes NetdataNode;
    part def QualifiedObservabilityDataDisk specializes VirtualGuestDisk {
        doc /* The Tier 1 role selects the prepared scsi1-backed disk through the shared
            data-volume selector, validates persistent identity, and guards the service
            mount. Source of device, filesystem and mount parameters:
            tier-1/ansible/roles/observability_vm/defaults/main.yml and tasks/main.yml.
            Missing or wrong storage must not fall through to the OS root filesystem. */
    }
    part def ObservabilityVm specializes TemplateDerivedLinuxGuest {
        part dataDisk : QualifiedObservabilityDataDisk;
        doc /* The VM root owns the selected Proxmox guest NIC, separate boot and data
            disks, and approved clone inputs. Source: tier-1/terraform/deployments/
            observability/terraform.tfvars.example and tier-1/terraform/common.tfvars.example.
            Site host, disk identity, IP, capacity and effective network parameters are
            resolved from the implementation and acceptance records. */
    }
    part def GatewayOs specializes LinuxGuestOperatingSystem {
        part collector : Collector;
        part prepper : SignalProcessor;
        part readRouter : MetricsQuery;
        part dashboards : SearchFrontend;
        part diagnostics : NetdataParent;
    }
    part def GrafanaGatewayOs specializes GatewayOs {
        part grafana : GrafanaFrontend;
    }
    part def MetricOs specializes LinuxGuestOperatingSystem {
        part store : MetricStore;
        part diagnostics : NetdataChild;
    }
    part def SearchOs specializes LinuxGuestOperatingSystem {
        part store : SearchStore;
        part diagnostics : NetdataChild;
    }

    part def DedicatedObservabilityReference;
    part <'HL-OBS-VM-REFERENCE'> 'Dedicated observability VMs' : DedicatedObservabilityReference {
        ref part <'HL-OBS-VM-NETWORK'> 'Observability network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Observability backends' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-OBS-VM-SDN'> 'Prepared SDN attachment' : PreparedSdnGuestAttachment =
            PlatformProductArchitecture::guestAttachmentProfile.'Prepared SDN VNet';
        ref part <'HL-OBS-VM-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-OBS-VM-LOCAL-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-OBS-VM-INGEST-ROLE'> 'Operational telemetry ingestion'
            : HomelabCapabilityArchitecture::CentralTelemetryIngest =
                HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Ingestion;
        ref part <'HL-OBS-VM-ANALYSIS-ROLE'> 'Operational telemetry analysis'
            : HomelabCapabilityArchitecture::CentralTelemetryAnalysis =
                HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Analysis;
        part <'HL-OBS-VM-PRODUCERS'> 'Enrolled signal producers' : ApprovedVmSignalProducers;
        ref part <'HL-OBS-VM-PROJECTION-ROLE'> 'Optional approved Tier 0 projection'
            : HomelabCapabilityArchitecture::ProtectedLogging =
                HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging' {
            port approvedProjectionOut[0..1] : ObservabilityProductArchitecture::ApprovedProjectionOutput;
            doc /* Approved projected fields only. Raw originals, independent retention,
                acceptance receipts and source custodial authority remain with Tier 0.
                Receiver scope is optional and omitted from the starter configuration.
                Source enrollment and applicable trust roots must be accepted. */
        }
        part <'HL-OBS-VM-OTEL-1'> 'otel-1' : ObservabilityVm {
            part <'HL-OBS-VM-OTEL-1-OS'> 'Linux guest OS' : GrafanaGatewayOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-OTEL-1-COLLECTOR'> 'OTel Collector' : Collector :>> GatewayOs::collector;
                part <'HL-OBS-VM-OTEL-1-PREPPER'> 'Data Prepper' : SignalProcessor :>> GatewayOs::prepper;
                part <'HL-OBS-VM-OTEL-1-READROUTER'> 'vmauth' : MetricsQuery :>> GatewayOs::readRouter;
                part <'HL-OBS-VM-OTEL-1-DASHBOARDS'> 'Dashboards' : SearchFrontend :>> GatewayOs::dashboards;
                part <'HL-OBS-VM-OTEL-1-DIAGNOSTICS'> 'Netdata parent' : NetdataParent :>> GatewayOs::diagnostics;
                part <'HL-OBS-VM-OTEL-1-GRAFANA'> 'Grafana · SQLite' : GrafanaFrontend :>> GrafanaGatewayOs::grafana;
            }
            part <'HL-OBS-VM-OTEL-1-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-OTEL-1-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-OTEL-1-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-OTEL-2'> 'otel-2' : ObservabilityVm {
            part <'HL-OBS-VM-OTEL-2-OS'> 'Linux guest OS' : GatewayOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-OTEL-2-COLLECTOR'> 'OTel Collector' : Collector :>> GatewayOs::collector;
                part <'HL-OBS-VM-OTEL-2-PREPPER'> 'Data Prepper' : SignalProcessor :>> GatewayOs::prepper;
                part <'HL-OBS-VM-OTEL-2-READROUTER'> 'vmauth' : MetricsQuery :>> GatewayOs::readRouter;
                part <'HL-OBS-VM-OTEL-2-DASHBOARDS'> 'Dashboards' : SearchFrontend :>> GatewayOs::dashboards;
                part <'HL-OBS-VM-OTEL-2-DIAGNOSTICS'> 'Netdata parent' : NetdataParent :>> GatewayOs::diagnostics;
            }
            part <'HL-OBS-VM-OTEL-2-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-OTEL-2-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-OTEL-2-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-METRIC-1'> 'metric-1' : ObservabilityVm {
            part <'HL-OBS-VM-METRIC-1-OS'> 'Linux guest OS' : MetricOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-METRIC-1-STORE'> 'VictoriaMetrics' : MetricStore :>> MetricOs::store;
                part <'HL-OBS-VM-METRIC-1-DIAGNOSTICS'> 'Netdata child' : NetdataChild :>> MetricOs::diagnostics;
            }
            part <'HL-OBS-VM-METRIC-1-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-METRIC-1-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-METRIC-1-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-METRIC-2'> 'metric-2' : ObservabilityVm {
            part <'HL-OBS-VM-METRIC-2-OS'> 'Linux guest OS' : MetricOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-METRIC-2-STORE'> 'VictoriaMetrics' : MetricStore :>> MetricOs::store;
                part <'HL-OBS-VM-METRIC-2-DIAGNOSTICS'> 'Netdata child' : NetdataChild :>> MetricOs::diagnostics;
            }
            part <'HL-OBS-VM-METRIC-2-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-METRIC-2-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-METRIC-2-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-SEARCH-1'> 'search-1' : ObservabilityVm {
            part <'HL-OBS-VM-SEARCH-1-OS'> 'Linux guest OS' : SearchOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-SEARCH-1-STORE'> 'OpenSearch' : SearchStore :>> SearchOs::store;
                part <'HL-OBS-VM-SEARCH-1-DIAGNOSTICS'> 'Netdata child' : NetdataChild :>> SearchOs::diagnostics;
            }
            part <'HL-OBS-VM-SEARCH-1-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-SEARCH-1-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-SEARCH-1-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-SEARCH-2'> 'search-2' : ObservabilityVm {
            part <'HL-OBS-VM-SEARCH-2-OS'> 'Linux guest OS' : SearchOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-SEARCH-2-STORE'> 'OpenSearch' : SearchStore :>> SearchOs::store;
                part <'HL-OBS-VM-SEARCH-2-DIAGNOSTICS'> 'Netdata child' : NetdataChild :>> SearchOs::diagnostics;
            }
            part <'HL-OBS-VM-SEARCH-2-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-SEARCH-2-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-SEARCH-2-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        part <'HL-OBS-VM-SEARCH-3'> 'search-3' : ObservabilityVm {
            part <'HL-OBS-VM-SEARCH-3-OS'> 'Linux guest OS' : SearchOs :>> LinuxVirtualGuest::linux {
                part <'HL-OBS-VM-SEARCH-3-STORE'> 'OpenSearch' : SearchStore :>> SearchOs::store;
                part <'HL-OBS-VM-SEARCH-3-DIAGNOSTICS'> 'Netdata child' : NetdataChild :>> SearchOs::diagnostics;
            }
            part <'HL-OBS-VM-SEARCH-3-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-OBS-VM-SEARCH-3-BOOT'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
            part <'HL-OBS-VM-SEARCH-3-DATA'> 'scsi1 · local service state' : QualifiedObservabilityDataDisk :>> ObservabilityVm::dataDisk;
        }
        doc Protection /* Require the corresponding Platform rule for each function selected
            for redundancy or HA. The three groups may share hosts with one another.
            Initial placement alone cannot establish enforcement or service continuity. */
        ref part <'HL-OTEL-HA-RULE'> 'Collector separation'[0..1] : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 2;
            ref part :>> resources = ('otel-1', 'otel-2');
        }
        ref part <'HL-METRIC-HA-RULE'> 'Metrics separation'[0..1] : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 2;
            ref part :>> resources = ('metric-1', 'metric-2');
        }
        ref part <'HL-SEARCH-HA-RULE'> 'Search separation'[0..1] : ProxmoxHaBehavior::KeepSeparateRule
            subsets PlatformProductArchitecture::virtualization.protectedGroups {
            attribute :>> resourceCount = 3;
            ref part :>> resources = ('search-1', 'search-2', 'search-3');
        }
        dependency <'HL-OBS-VM-VNET-BINDING'> 'Consumes the prepared network attachment'
            from 'Observability network' to 'Prepared SDN attachment';
        connection <'HL-OBS-VM-OTEL-1-ATTACHMENT'> 'otel-1 guest attachment'
            connect 'otel-1'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-OTEL-1-EXECUTES'> 'Proxmox execution for otel-1'
            from 'otel-1' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-OTEL-1-BOOT-BACKING'> 'Local boot backing for otel-1'
            from 'otel-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-OTEL-1-DATA-BACKING'> 'Local service disk backing for otel-1'
            from 'otel-1'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-OTEL-1-DIAG-STATE'> 'Diagnostics identity and history on otel-1'
            from 'otel-1'::'Linux guest OS'::'Netdata parent' to 'otel-1'::'scsi1 · local service state';
        connection <'HL-OBS-VM-OTEL-2-ATTACHMENT'> 'otel-2 guest attachment'
            connect 'otel-2'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-OTEL-2-EXECUTES'> 'Proxmox execution for otel-2'
            from 'otel-2' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-OTEL-2-BOOT-BACKING'> 'Local boot backing for otel-2'
            from 'otel-2'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-OTEL-2-DATA-BACKING'> 'Local service disk backing for otel-2'
            from 'otel-2'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-OTEL-2-DIAG-STATE'> 'Diagnostics identity and history on otel-2'
            from 'otel-2'::'Linux guest OS'::'Netdata parent' to 'otel-2'::'scsi1 · local service state';
        connection <'HL-OBS-VM-METRIC-1-ATTACHMENT'> 'metric-1 guest attachment'
            connect 'metric-1'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-METRIC-1-EXECUTES'> 'Proxmox execution for metric-1'
            from 'metric-1' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-METRIC-1-BOOT-BACKING'> 'Local boot backing for metric-1'
            from 'metric-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-METRIC-1-DATA-BACKING'> 'Local service disk backing for metric-1'
            from 'metric-1'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-METRIC-1-DIAG-STATE'> 'Diagnostics identity and history on metric-1'
            from 'metric-1'::'Linux guest OS'::'Netdata child' to 'metric-1'::'scsi1 · local service state';
        dependency <'HL-OBS-VM-METRIC-1-SERVICE-STATE'> 'VictoriaMetrics persistence on metric-1'
            from 'metric-1'::'Linux guest OS'::'VictoriaMetrics' to 'metric-1'::'scsi1 · local service state';
        flow <'HL-OBS-VM-METRIC-1-STREAM-OTEL-1'> 'Authenticated diagnostics from metric-1 to otel-1'
            from 'metric-1'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-METRIC-1-STREAM-OTEL-2'> 'Authenticated diagnostics from metric-1 to otel-2'
            from 'metric-1'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        connection <'HL-OBS-VM-METRIC-2-ATTACHMENT'> 'metric-2 guest attachment'
            connect 'metric-2'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-METRIC-2-EXECUTES'> 'Proxmox execution for metric-2'
            from 'metric-2' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-METRIC-2-BOOT-BACKING'> 'Local boot backing for metric-2'
            from 'metric-2'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-METRIC-2-DATA-BACKING'> 'Local service disk backing for metric-2'
            from 'metric-2'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-METRIC-2-DIAG-STATE'> 'Diagnostics identity and history on metric-2'
            from 'metric-2'::'Linux guest OS'::'Netdata child' to 'metric-2'::'scsi1 · local service state';
        dependency <'HL-OBS-VM-METRIC-2-SERVICE-STATE'> 'VictoriaMetrics persistence on metric-2'
            from 'metric-2'::'Linux guest OS'::'VictoriaMetrics' to 'metric-2'::'scsi1 · local service state';
        flow <'HL-OBS-VM-METRIC-2-STREAM-OTEL-1'> 'Authenticated diagnostics from metric-2 to otel-1'
            from 'metric-2'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-METRIC-2-STREAM-OTEL-2'> 'Authenticated diagnostics from metric-2 to otel-2'
            from 'metric-2'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        connection <'HL-OBS-VM-SEARCH-1-ATTACHMENT'> 'search-1 guest attachment'
            connect 'search-1'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-SEARCH-1-EXECUTES'> 'Proxmox execution for search-1'
            from 'search-1' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-SEARCH-1-BOOT-BACKING'> 'Local boot backing for search-1'
            from 'search-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-1-DATA-BACKING'> 'Local service disk backing for search-1'
            from 'search-1'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-1-DIAG-STATE'> 'Diagnostics identity and history on search-1'
            from 'search-1'::'Linux guest OS'::'Netdata child' to 'search-1'::'scsi1 · local service state';
        dependency <'HL-OBS-VM-SEARCH-1-SERVICE-STATE'> 'OpenSearch persistence on search-1'
            from 'search-1'::'Linux guest OS'::'OpenSearch' to 'search-1'::'scsi1 · local service state';
        flow <'HL-OBS-VM-SEARCH-1-STREAM-OTEL-1'> 'Authenticated diagnostics from search-1 to otel-1'
            from 'search-1'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-SEARCH-1-STREAM-OTEL-2'> 'Authenticated diagnostics from search-1 to otel-2'
            from 'search-1'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        connection <'HL-OBS-VM-SEARCH-2-ATTACHMENT'> 'search-2 guest attachment'
            connect 'search-2'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-SEARCH-2-EXECUTES'> 'Proxmox execution for search-2'
            from 'search-2' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-SEARCH-2-BOOT-BACKING'> 'Local boot backing for search-2'
            from 'search-2'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-2-DATA-BACKING'> 'Local service disk backing for search-2'
            from 'search-2'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-2-DIAG-STATE'> 'Diagnostics identity and history on search-2'
            from 'search-2'::'Linux guest OS'::'Netdata child' to 'search-2'::'scsi1 · local service state';
        dependency <'HL-OBS-VM-SEARCH-2-SERVICE-STATE'> 'OpenSearch persistence on search-2'
            from 'search-2'::'Linux guest OS'::'OpenSearch' to 'search-2'::'scsi1 · local service state';
        flow <'HL-OBS-VM-SEARCH-2-STREAM-OTEL-1'> 'Authenticated diagnostics from search-2 to otel-1'
            from 'search-2'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-SEARCH-2-STREAM-OTEL-2'> 'Authenticated diagnostics from search-2 to otel-2'
            from 'search-2'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        connection <'HL-OBS-VM-SEARCH-3-ATTACHMENT'> 'search-3 guest attachment'
            connect 'search-3'.'VirtIO NIC'.attachment to 'Observability network'.guests;
        dependency <'HL-OBS-VM-SEARCH-3-EXECUTES'> 'Proxmox execution for search-3'
            from 'search-3' to 'Proxmox virtual execution';
        dependency <'HL-OBS-VM-SEARCH-3-BOOT-BACKING'> 'Local boot backing for search-3'
            from 'search-3'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-3-DATA-BACKING'> 'Local service disk backing for search-3'
            from 'search-3'::'scsi1 · local service state' to 'Proxmox local guest disks';
        dependency <'HL-OBS-VM-SEARCH-3-DIAG-STATE'> 'Diagnostics identity and history on search-3'
            from 'search-3'::'Linux guest OS'::'Netdata child' to 'search-3'::'scsi1 · local service state';
        dependency <'HL-OBS-VM-SEARCH-3-SERVICE-STATE'> 'OpenSearch persistence on search-3'
            from 'search-3'::'Linux guest OS'::'OpenSearch' to 'search-3'::'scsi1 · local service state';
        flow <'HL-OBS-VM-SEARCH-3-STREAM-OTEL-1'> 'Authenticated diagnostics from search-3 to otel-1'
            from 'search-3'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-SEARCH-3-STREAM-OTEL-2'> 'Authenticated diagnostics from search-3 to otel-2'
            from 'search-3'.'Linux guest OS'.'Netdata child'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        allocation <'HL-OBS-VM-OTEL-1-INGEST-ROLE'> allocate 'Operational telemetry ingestion' to 'otel-1'.'Linux guest OS'.'OTel Collector';
        allocation <'HL-OBS-VM-OTEL-1-ANALYSIS-ROLE'> allocate 'Operational telemetry analysis' to 'otel-1'.'Linux guest OS'.'Dashboards';
        dependency <'HL-OBS-VM-OTEL-1-QUEUE'> 'Persistent exporter queues on otel-1'
            from 'otel-1'::'Linux guest OS'::'OTel Collector' to 'otel-1'::'scsi1 · local service state';
        flow <'HL-OBS-VM-OTEL-1-PEER'> 'Authenticated parent stream from otel-1 to otel-2'
            from 'otel-1'.'Linux guest OS'.'Netdata parent'.streamOut.payload
            to 'otel-2'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-OTEL-1-METRIC-INGEST'> 'Authorized metric samples to otel-1'
            from 'Enrolled signal producers'.metrics.payload
            to 'otel-1'.'Linux guest OS'.'OTel Collector'.metricIngress.payload;
        flow <'HL-OBS-VM-OTEL-1-SIGNAL-INGEST'> 'Authorized application signals to otel-1'
            from 'Enrolled signal producers'.applicationSignals.payload
            to 'otel-1'.'Linux guest OS'.'OTel Collector'.applicationIngress.payload;
        flow <'HL-OBS-VM-OTEL-1-PROJECTION'> 'Projection to otel-1 if approved'
            from 'Optional approved Tier 0 projection'.approvedProjectionOut.payload
            to 'otel-1'.'Linux guest OS'.'OTel Collector'.projectionIngress.payload;
        flow <'HL-OBS-VM-OTEL-1-PREP'> 'Local scoped Collector export on otel-1'
            from 'otel-1'.'Linux guest OS'.'OTel Collector'.scopedSignals.payload
            to 'otel-1'.'Linux guest OS'.'Data Prepper'.admitted.payload;
        flow <'HL-OBS-VM-OTEL-1-WRITE-METRIC-1'> 'Metrics write from otel-1 to metric-1'
            from 'otel-1'.'Linux guest OS'.'OTel Collector'.metricsWrite.payload
            to 'metric-1'.'Linux guest OS'.'VictoriaMetrics'.ingest.payload;
        flow <'HL-OBS-VM-OTEL-1-WRITE-METRIC-2'> 'Metrics write from otel-1 to metric-2'
            from 'otel-1'.'Linux guest OS'.'OTel Collector'.metricsWrite.payload
            to 'metric-2'.'Linux guest OS'.'VictoriaMetrics'.ingest.payload;
        flow <'HL-OBS-VM-OTEL-1-INDEX-SEARCH-1'> 'Indexed signals from otel-1 to search-1'
            from 'otel-1'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-1'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-1-QUERY-SEARCH-1'> 'Scoped index query from otel-1 to search-1'
            from 'otel-1'::'Linux guest OS'::'Dashboards' to 'search-1'::'Linux guest OS'::'OpenSearch';
        flow <'HL-OBS-VM-OTEL-1-INDEX-SEARCH-2'> 'Indexed signals from otel-1 to search-2'
            from 'otel-1'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-2'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-1-QUERY-SEARCH-2'> 'Scoped index query from otel-1 to search-2'
            from 'otel-1'::'Linux guest OS'::'Dashboards' to 'search-2'::'Linux guest OS'::'OpenSearch';
        flow <'HL-OBS-VM-OTEL-1-INDEX-SEARCH-3'> 'Indexed signals from otel-1 to search-3'
            from 'otel-1'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-3'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-1-QUERY-SEARCH-3'> 'Scoped index query from otel-1 to search-3'
            from 'otel-1'::'Linux guest OS'::'Dashboards' to 'search-3'::'Linux guest OS'::'OpenSearch';
        dependency <'HL-OBS-VM-OTEL-1-SELECTED-METRICS'> 'otel-1 reads the selected metrics member'
            from 'otel-1'::'Linux guest OS'::'vmauth' to 'metric-1'::'Linux guest OS'::'VictoriaMetrics';
        allocation <'HL-OBS-VM-OTEL-2-INGEST-ROLE'> allocate 'Operational telemetry ingestion' to 'otel-2'.'Linux guest OS'.'OTel Collector';
        allocation <'HL-OBS-VM-OTEL-2-ANALYSIS-ROLE'> allocate 'Operational telemetry analysis' to 'otel-2'.'Linux guest OS'.'Dashboards';
        dependency <'HL-OBS-VM-OTEL-2-QUEUE'> 'Persistent exporter queues on otel-2'
            from 'otel-2'::'Linux guest OS'::'OTel Collector' to 'otel-2'::'scsi1 · local service state';
        flow <'HL-OBS-VM-OTEL-2-PEER'> 'Authenticated parent stream from otel-2 to otel-1'
            from 'otel-2'.'Linux guest OS'.'Netdata parent'.streamOut.payload
            to 'otel-1'.'Linux guest OS'.'Netdata parent'.streamIn.payload;
        flow <'HL-OBS-VM-OTEL-2-METRIC-INGEST'> 'Authorized metric samples to otel-2'
            from 'Enrolled signal producers'.metrics.payload
            to 'otel-2'.'Linux guest OS'.'OTel Collector'.metricIngress.payload;
        flow <'HL-OBS-VM-OTEL-2-SIGNAL-INGEST'> 'Authorized application signals to otel-2'
            from 'Enrolled signal producers'.applicationSignals.payload
            to 'otel-2'.'Linux guest OS'.'OTel Collector'.applicationIngress.payload;
        flow <'HL-OBS-VM-OTEL-2-PROJECTION'> 'Projection to otel-2 if approved'
            from 'Optional approved Tier 0 projection'.approvedProjectionOut.payload
            to 'otel-2'.'Linux guest OS'.'OTel Collector'.projectionIngress.payload;
        flow <'HL-OBS-VM-OTEL-2-PREP'> 'Local scoped Collector export on otel-2'
            from 'otel-2'.'Linux guest OS'.'OTel Collector'.scopedSignals.payload
            to 'otel-2'.'Linux guest OS'.'Data Prepper'.admitted.payload;
        flow <'HL-OBS-VM-OTEL-2-WRITE-METRIC-1'> 'Metrics write from otel-2 to metric-1'
            from 'otel-2'.'Linux guest OS'.'OTel Collector'.metricsWrite.payload
            to 'metric-1'.'Linux guest OS'.'VictoriaMetrics'.ingest.payload;
        flow <'HL-OBS-VM-OTEL-2-WRITE-METRIC-2'> 'Metrics write from otel-2 to metric-2'
            from 'otel-2'.'Linux guest OS'.'OTel Collector'.metricsWrite.payload
            to 'metric-2'.'Linux guest OS'.'VictoriaMetrics'.ingest.payload;
        flow <'HL-OBS-VM-OTEL-2-INDEX-SEARCH-1'> 'Indexed signals from otel-2 to search-1'
            from 'otel-2'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-1'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-2-QUERY-SEARCH-1'> 'Scoped index query from otel-2 to search-1'
            from 'otel-2'::'Linux guest OS'::'Dashboards' to 'search-1'::'Linux guest OS'::'OpenSearch';
        flow <'HL-OBS-VM-OTEL-2-INDEX-SEARCH-2'> 'Indexed signals from otel-2 to search-2'
            from 'otel-2'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-2'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-2-QUERY-SEARCH-2'> 'Scoped index query from otel-2 to search-2'
            from 'otel-2'::'Linux guest OS'::'Dashboards' to 'search-2'::'Linux guest OS'::'OpenSearch';
        flow <'HL-OBS-VM-OTEL-2-INDEX-SEARCH-3'> 'Indexed signals from otel-2 to search-3'
            from 'otel-2'.'Linux guest OS'.'Data Prepper'.indexed.payload
            to 'search-3'.'Linux guest OS'.'OpenSearch'.indexIngress.payload;
        dependency <'HL-OBS-VM-OTEL-2-QUERY-SEARCH-3'> 'Scoped index query from otel-2 to search-3'
            from 'otel-2'::'Linux guest OS'::'Dashboards' to 'search-3'::'Linux guest OS'::'OpenSearch';
        dependency <'HL-OBS-VM-OTEL-2-SELECTED-METRICS'> 'otel-2 reads the selected metrics member'
            from 'otel-2'::'Linux guest OS'::'vmauth' to 'metric-1'::'Linux guest OS'::'VictoriaMetrics';
        flow <'HL-OBS-VM-NETDATA-BRIDGE'> 'One allowlisted diagnostics bridge'
            from 'otel-1'.'Linux guest OS'.'Netdata parent'.approvedBridge.payload
            to 'otel-1'.'Linux guest OS'.'OTel Collector'.metricIngress.payload;
        dependency <'HL-OBS-VM-GRAFANA-QUERY'> 'Grafana reads through vmauth'
            from 'otel-1'::'Linux guest OS'::'Grafana · SQLite' to 'otel-1'::'Linux guest OS'::'vmauth';
        dependency <'HL-OBS-VM-GRAFANA-STATE'> 'Grafana configuration in local SQLite'
            from 'otel-1'::'Linux guest OS'::'Grafana · SQLite' to 'otel-1'::'scsi1 · local service state';
        doc Binding /* Tier 1 Ansible defaults and the checked-in observability group variables
            select Grafana, permitted read members and one Netdata bridge. The VM storage and
            networking selectors are owned by Terraform. Verify an effective site plan and
            authorized source flows separately. No commissioning, high availability or service
            recovery result is asserted by this reference. */
    }
    verification def <'HL-VC-OBS-VM-DEDICATED'> assessDedicatedObservability {
        subject reference : DedicatedObservabilityReference = 'Dedicated observability VMs';
        objective { doc /* Check individual VM storage identity, approved ingest scopes,
            independent metrics delivery, scoped read and diagnostics paths and qualified
            retained state on the dedicated deployment. */ }
        doc Method /* tests/test_tier_observability_vm.py covers config source/fixtures.
            The stage 8 dedicated VM acceptance and resilience guides describe deployment
            checks. Measure partial delivery and replay, independent originals, refused
            scopes, read-member failure, search bootstrap refusal and retained-state restore
            separately in an authorized environment. The model records no executed verdict. */
    }
    dependency <'HL-OBS-VM-HA-ASSESSMENT'> 'Check each protected function separately'
        from assessDedicatedObservability to PlatformVerificationCases::assessProtectedVmGroup;
    dependency <'HL-OBS-VM-AUTHORITY-ASSESSMENT'> 'Cross-checks raw authority separation'
        from assessDedicatedObservability to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
}
