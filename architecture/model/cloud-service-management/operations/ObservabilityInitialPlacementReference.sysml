package ObservabilityInitialPlacementReference {
    private import ObservabilityDeploymentProfiles::ObservabilityRuntimeProfile;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;

    part def DedicatedObservabilityInitialPlacement;

    part <'HL-OBS-VM-STARTER-PLACEMENT'> 'Dedicated observability initial placement'
        : DedicatedObservabilityInitialPlacement {
        ref part alternative : ObservabilityRuntimeProfile =
            ObservabilityDeploymentProfiles::'Dedicated VM observability';
        ref part <'HL-OBS-PLACEMENT-HOST-A'> 'pve01 · Proxmox slot A' : ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.pve01;
        ref part <'HL-OBS-PLACEMENT-HOST-B'> 'pve02 · Proxmox slot B' : ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.pve02;
        ref part <'HL-OBS-PLACEMENT-HOST-C'> 'pve03 · Proxmox slot C' : ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.pve03;

        allocation <'HL-OBS-INITIAL-OTEL-1'> 'Place otel-1' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'otel-1' to 'pve01 · Proxmox slot A';
        allocation <'HL-OBS-INITIAL-METRIC-1'> 'Place metric-1' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'metric-1' to 'pve01 · Proxmox slot A';
        allocation <'HL-OBS-INITIAL-SEARCH-1'> 'Place search-1' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'search-1' to 'pve01 · Proxmox slot A';
        allocation <'HL-OBS-INITIAL-OTEL-2'> 'Place otel-2' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'otel-2' to 'pve02 · Proxmox slot B';
        allocation <'HL-OBS-INITIAL-METRIC-2'> 'Place metric-2' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'metric-2' to 'pve02 · Proxmox slot B';
        allocation <'HL-OBS-INITIAL-SEARCH-2'> 'Place search-2' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'search-2' to 'pve02 · Proxmox slot B';
        allocation <'HL-OBS-INITIAL-SEARCH-3'> 'Place search-3' allocate
            ObservabilityVmRealization::'Dedicated observability VMs'.'search-3' to 'pve03 · Proxmox slot C';

        doc Placement /* Initial placement in the optional Stage 08 starter. The seven
            existing Tier 1 guests share the observability network and use their existing
            local guest-disk contracts. The starter Proxmox names label the three already
            modeled runtime slots. Their physical equipment allocations stay in
            PlatformProductArchitecture. Source: tier-1/terraform/deployments/
            observability/terraform.tfvars.example and the Stage 08 dedicated VM guide. */
        doc Ownership /* Tier 1 Terraform resolves the initial node per guest, and the
            Tier 0 platform operates the hosts. The VM module ignores later node_name
            changes. The example records no site node binding, anti-affinity, data or
            runtime acceptance. A chosen site records its actual hosts separately. */
    }

    verification def <'HL-VC-OBS-VM-INITIAL-PLACEMENT'> assessDedicatedInitialPlacement {
        subject reference : DedicatedObservabilityInitialPlacement = 'Dedicated observability initial placement';
        objective { doc /* Check the optional startup placement against the resolved deployment. */ }
        doc Method /* Planned. Compare the selected guest keys with Tier 1 inventory, its
            resolved Terraform plan and observability network attachment. For each
            candidate, confirm its initial Proxmox node and its distinct local boot and
            data disks. Record commissioned placement and storage observations separately.
            When continuous separation or recovery is required, review the actual
            Proxmox policy and scope, and test the required service behavior separately. */
    }
    dependency <'HL-OBS-INITIAL-PLACEMENT-QUALIFICATION'> 'Check the selected deployment inputs'
        from ObservabilityVmRealization::assessDedicatedObservability to assessDedicatedInitialPlacement;
}
