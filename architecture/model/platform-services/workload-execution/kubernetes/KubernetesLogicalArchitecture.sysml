package KubernetesLogicalArchitecture {
    private import KubernetesFunctionalArchitecture::ProvisionCluster;

    doc /* KubernetesService in HomelabLogicalArchitecture owns the common API, state,
        credentials and independently sized member roles. Bind its three existing occurrences.
        Each tier operates its cluster. Shared Platform controls infrastructure writes. */

    action <'HL-K8S-COMMISSION-LAB'> commissionLab : ProvisionCluster {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        attribute :>> owningTier = HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.tier;
    }
    action <'HL-K8S-COMMISSION-SERVICES'> commissionServices : ProvisionCluster {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        attribute :>> owningTier = HomelabLogicalArchitecture::context.homelab.'Services KaaS'.tier;
    }
    action <'HL-K8S-COMMISSION-CONTROL'> commissionControl : ProvisionCluster {
        ref part :>> cluster = HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        attribute :>> owningTier = HomelabLogicalArchitecture::context.homelab.'Control KaaS'.tier;
    }

    allocation <'HL-K8S-LAB-ADMISSION'> allocate commissionLab.assess
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-K8S-SERVICES-ADMISSION'> allocate commissionServices.assess
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-K8S-CONTROL-ADMISSION'> allocate commissionControl.assess
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-K8S-LAB-INSPECT'> allocate commissionLab.inspectResult
        to HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    allocation <'HL-K8S-SERVICES-INSPECT'> allocate commissionServices.inspectResult
        to HomelabLogicalArchitecture::context.homelab.'Services KaaS';
    allocation <'HL-K8S-CONTROL-INSPECT'> allocate commissionControl.inspectResult
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
}
