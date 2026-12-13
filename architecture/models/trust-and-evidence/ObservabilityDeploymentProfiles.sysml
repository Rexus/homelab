package ObservabilityDeploymentProfiles {
    private import Parts::Part;
    private import HomelabCapabilityArchitecture::OperationalTelemetry;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import ObservabilityVmRealization::DedicatedObservabilityReference;

    enum def DeploymentProfileUse {
        enum normalReference;
        enum optionalAlternative;
    }
    part def ObservabilityRuntimeProfile {
        attribute profileUse : DeploymentProfileUse;
    }
    part def CentralObservabilityDeployment;

    part <'HL-OBS-DEPLOYMENT-KAAS'> 'Services KaaS observability' : ObservabilityRuntimeProfile {
        attribute :>> profileUse = DeploymentProfileUse::normalReference;
        ref part <'HL-OBS-DEPLOYMENT-KAAS-CLUSTER'> 'Existing Services KaaS' : KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part <'HL-OBS-DEPLOYMENT-KAAS-INGEST'> 'Kubernetes signal paths' : Part =
            ObservabilityProductArchitecture::'Approved observability signal paths';
        ref part <'HL-OBS-DEPLOYMENT-KAAS-ANALYSIS'> 'Kubernetes reader paths' : Part =
            ObservabilityProductArchitecture::'Observability reader authorization';
        allocation <'HL-ALLOC-TELEMETRY-INGEST-SERVICES'> allocate
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Ingestion
            to HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        allocation <'HL-ALLOC-TELEMETRY-ANALYSIS-SERVICES'> allocate
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry'.Analysis
            to HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        doc /* Guide Action 1a uses the existing Tier 1 cluster and the
            observability-platform playbook's observability_platform role. */
    }
    part <'HL-OBS-DEPLOYMENT-VM'> 'Dedicated VM observability' : ObservabilityRuntimeProfile {
        attribute :>> profileUse = DeploymentProfileUse::optionalAlternative;
        ref part <'HL-OBS-DEPLOYMENT-VM-RUNTIME'> 'Dedicated VM reference' : DedicatedObservabilityReference =
            ObservabilityVmRealization::'Dedicated observability VMs';
        doc /* Action 1b replaces the Kubernetes installer for this deployment scope.
            The observability Terraform root and observability_vm role own the guest
            resources and dedicated Podman/systemd services. The same ingestion and
            analysis responsibilities are allocated inside that product reference. */
    }

    part <'HL-OBS-DEPLOYMENT-REFERENCE'> 'Central observability deployment' : CentralObservabilityDeployment {
        ref part <'HL-OBS-DEPLOYMENT-TELEMETRY'> 'Tier 1 operational telemetry' : OperationalTelemetry =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry';

        variation part <'HL-OBS-DEPLOYMENT-CHOICE'> 'Stage 08 runtime'[1] : ObservabilityRuntimeProfile {
            variant 'Services KaaS observability';
            variant 'Dedicated VM observability';
        }
        doc /* Source: docs/03-deployment/stage-08-observability/README.md, Step 1, and
            step-1b-dedicated-vms.md. The reference marks the normal design route and a
            separately qualified alternative. One adopted Stage 08 deployment selects
            exactly one central runtime for its scope. Site choice and acceptance are external.
            Both routes preserve their shared responsibility and rejoin at Action 13.
            Tier-local collectors, protected originals, and independent Tier 0 diagnostics
            remain outside either central runtime option. */
    }

    verification def <'HL-VC-OBS-PROFILE-ACCEPTANCE'> assessObservabilityProfile {
        subject deployment : CentralObservabilityDeployment = 'Central observability deployment';
        objective { doc /* For the adopted deployment scope, assess the recorded runtime
            selection, approved signal ingestion, scoped reads and recoverability without
            Tier 2. Clients cannot acquire original-evidence or retention authority. */ }
        doc Method /* Stage 08 Actions 15-16 and the selected product's procedure own the
            implementation checks. Record path-specific accepted inputs, evidence and
            restoration observations. Evidence for one profile does not qualify the other.
            No site choice, evaluated variant count or runtime verdict is asserted. */
    }
    verification def <'HL-VC-OBS-KAAS-REFERENCE'> assessServicesKaasObservability {
        subject profile : ObservabilityRuntimeProfile =
            'Services KaaS observability';
        objective { doc /* Check the selected cluster workload, network and reader policies,
            persistent claims, accepted database backup path and isolated restoration. */ }
        doc Method /* tests/test_tier_observability_platform.py, the observability platform
            configuration and Stage 08 acceptance own the Kubernetes evidence route.
            A template or manifest check cannot replace commissioned workload observations. */
    }
    dependency <'HL-OBS-PROFILE-KAAS-CHECK'> 'Kubernetes profile evidence'
        from assessObservabilityProfile to assessServicesKaasObservability;
    dependency <'HL-OBS-PROFILE-VM-CHECK'> 'Dedicated VM profile evidence'
        from assessObservabilityProfile to ObservabilityVmRealization::assessDedicatedObservability;
    dependency <'HL-OBS-PROFILE-RECOVERY-CHECK'> 'Contributes to Tier 1 recovery'
        from assessObservabilityProfile to HomelabRecoveryVerificationCases::assessTier1Recovery;
    dependency <'HL-OBS-PROFILE-EVIDENCE-AUTHORITY'> 'Shares the original-evidence authority boundary'
        from assessObservabilityProfile to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
}
