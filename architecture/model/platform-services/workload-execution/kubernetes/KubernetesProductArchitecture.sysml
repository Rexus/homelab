package KubernetesProductArchitecture {
    private import HomelabLogicalArchitecture::KubernetesService;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import TalosKaasMemberRealization::TierLocalTalosRoot;

    part <'HL-K8S-PROVISIONING'> 'Cluster provisioning' {
        doc /* Source at 384c925: tier-{2,1,0}/terraform/deployments/kubernetes/{main,machines,outputs}.tf
            and shared/scripts/kubernetes-cluster.sh. Each operator root combines Proxmox VM
            management with Talos configuration and privileged bootstrap outputs. Keep that
            tier's original backend and protected operator. The Software Intake delegation
            grants no access here. Reassess writer scope if a root or state boundary changes. */

        ref part <'HL-K8S-LAB-SERVICE'> 'Lab KaaS' : KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        ref part <'HL-K8S-SERVICES-SERVICE'> 'Services KaaS' : KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part <'HL-K8S-CONTROL-SERVICE'> 'Control KaaS' : KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        ref part <'HL-K8S-LAB-ROOT'> 'Tier 2 Talos root' : TierLocalTalosRoot =
            TalosKaasMemberRealization::'Lab Talos reference runtime';
        ref part <'HL-K8S-SERVICES-ROOT'> 'Tier 1 Talos root' : TierLocalTalosRoot =
            TalosKaasMemberRealization::'Services Talos reference runtime';
        ref part <'HL-K8S-CONTROL-ROOT'> 'Tier 0 Talos root' : TierLocalTalosRoot =
            TalosKaasMemberRealization::'Control Talos root contract';
        ref part <'HL-K8S-EXECUTION'> 'Shared Proxmox' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;

        dependency <'HL-K8S-LAB-SETUP'> 'Provision Lab' from 'Lab KaaS' to 'Tier 2 Talos root';
        dependency <'HL-K8S-SERVICES-SETUP'> 'Provision Services' from 'Services KaaS' to 'Tier 1 Talos root';
        dependency <'HL-K8S-CONTROL-SETUP'> 'Provision Control' from 'Control KaaS' to 'Tier 0 Talos root';
        dependency <'HL-K8S-LAB-VM'> 'Lab VMs' from 'Tier 2 Talos root' to 'Shared Proxmox';
        dependency <'HL-K8S-SERVICES-VM'> 'Services VMs' from 'Tier 1 Talos root' to 'Shared Proxmox';
        dependency <'HL-K8S-CONTROL-VM'> 'Control VMs' from 'Tier 0 Talos root' to 'Shared Proxmox';
        doc Scope /* These are provisioning dependencies. Running workloads and the cluster
            APIs can continue while the operator workflow is offline. Inspect each runtime's
            network, system disks and voter placement separately. Worker counts are selected
            independently. No common state, credentials or shared Kubernetes API are implied. */
    }

    allocation <'HL-K8S-LAB-WRITE'> allocate KubernetesLogicalArchitecture::commissionLab.apply
        to 'Cluster provisioning'.'Tier 2 Talos root';
    allocation <'HL-K8S-SERVICES-WRITE'> allocate KubernetesLogicalArchitecture::commissionServices.apply
        to 'Cluster provisioning'.'Tier 1 Talos root';
    allocation <'HL-K8S-CONTROL-WRITE'> allocate KubernetesLogicalArchitecture::commissionControl.apply
        to 'Cluster provisioning'.'Tier 0 Talos root';

    satisfy KubernetesRequirements::independentAuthority by 'Cluster provisioning'.'Lab KaaS';
    satisfy KubernetesRequirements::independentAuthority by 'Cluster provisioning'.'Services KaaS';
    satisfy KubernetesRequirements::independentAuthority by 'Cluster provisioning'.'Control KaaS';
}
