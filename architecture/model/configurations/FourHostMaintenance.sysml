package FourHostMaintenance {
    private import PlatformLogicalArchitecture::ServerEquipment;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    doc /* Minimum host selection for planned maintenance, 2026-12-17. Evaluate each
        target in turn. No dedicated spare, extra cluster voter, storage topology or
        workload placement is selected here. The ordinary three-host HA reference
        remains a refusal case for this use. A larger inventory uses the same rule. */
    part <'HL-MAINT-CONFIG'> configuration : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 4;
        attribute :>> oneHostFailureBudget = 1;
        assert constraint <'HL-MAINT-RETAIN-HA'> {
            HomelabRecoveryRequirements::HostMaintenancePopulation(hostCount)
        }
    }
    dependency <'HL-MAINT-SELECTION-RULE'> from configuration
        to HomelabRecoveryRequirements::hostMaintenance;
    part <'HL-MAINT-SERVERS'> servers : PlatformLogicalArchitecture::ServerEquipmentGroup {
        part <'HL-MAINT-SERVER-01'> server01 : ServerEquipment subsets hosts;
        part <'HL-MAINT-SERVER-02'> server02 : ServerEquipment subsets hosts;
        part <'HL-MAINT-SERVER-03'> server03 : ServerEquipment subsets hosts;
        part <'HL-MAINT-SERVER-04'> server04 : ServerEquipment subsets hosts;
        part :>> hosts = (server01, server02, server03, server04);
    }
    bind servers.configuration = configuration;
    part <'HL-MAINT-RUNTIMES'> runtimes : PlatformProductArchitecture::ProxmoxVirtualization {
        part <'HL-MAINT-RUNTIME-01'> pve01 : ProxmoxHostRuntime subsets hosts;
        part <'HL-MAINT-RUNTIME-02'> pve02 : ProxmoxHostRuntime subsets hosts;
        part <'HL-MAINT-RUNTIME-03'> pve03 : ProxmoxHostRuntime subsets hosts;
        part <'HL-MAINT-RUNTIME-04'> pve04 : ProxmoxHostRuntime subsets hosts;
        part :>> hosts = (pve01, pve02, pve03, pve04);
    }
    bind runtimes.configuration = configuration;
    allocation <'HL-MAINT-PLACE-01'> allocate runtimes.pve01 to servers.server01;
    allocation <'HL-MAINT-PLACE-02'> allocate runtimes.pve02 to servers.server02;
    allocation <'HL-MAINT-PLACE-03'> allocate runtimes.pve03 to servers.server03;
    allocation <'HL-MAINT-PLACE-04'> allocate runtimes.pve04 to servers.server04;
}
