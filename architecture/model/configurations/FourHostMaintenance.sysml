package FourHostMaintenance {
    private import PlatformLogicalArchitecture::ServerEquipment;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxGuestDatastore;
    private import PlatformProductArchitecture::CephFsImportStore;
    private import PlatformProductArchitecture::CephHostServices;
    private import PlatformProductArchitecture::CephReplicatedBlockService;
    doc /* Product selection, 2026-12-18. Four hosts each run one MON and two OSDs.
        The first two also run a manager. No dedicated spare or external vote is
        assumed. A host drain leaves three monitors. A further loss cannot retain
        their majority. Losing the two manager hosts in either order also removes
        management, and three copies cannot guarantee two live copies. Preserve this
        selection for review. It does not qualify for the interrupted drain. */
    part <'HL-MAINT-CONFIG'> configuration : PlatformConfiguration::PlatformConfiguration {
        attribute :>> hostCount = 4;
        attribute :>> oneHostFailureBudget = 1;
        part :>> ceph {
            attribute :>> storageHostCount = 4;
            attribute :>> storageHostIndices = (1, 2, 3, 4);
            attribute :>> osdCountsByHost = (2, 2, 2, 2);
            attribute :>> monitorCount = 4;
            attribute :>> monitorQuorum = 3;
            attribute :>> monitorsByHost = (1, 1, 1, 1);
            attribute :>> managerCount = 2;
            attribute :>> managersByHost = (1, 1, 0, 0);
            attribute :>> poolReplicaCount = 3;
            attribute :>> minimumReplicasForIO = 2;
            attribute :>> replicaCopiesByHost = (1, 1, 1, 0);
            doc Placement /* One admissible three-copy placement. CRUSH can use any three
                of the four hosts for a given object. OSD counts do not name physical media. */
        }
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
    attribute <'HL-VM-DISK-LOCAL-ID'> localDatastoreId : ScalarValues::String = "local-zfs";
    bind runtimes.'Local guest disks'.datastoreId = localDatastoreId;
    doc LocalStorage /* The same local ID on two hosts does not share disk contents. */
    part <'HL-PROXMOX-SHARED-STORE'> sharedVmDisks : ProxmoxGuestDatastore {
        attribute :>> datastoreId = "vm-data";
        ref part <'HL-VM-DISK-POOL'> backing : CephReplicatedBlockService;
        doc /* The owner identifies this as Ceph-backed VM storage. RBD is the product
            selection. Its actual storage type, poolName, cluster and eligible nodes
            require independent site evidence before accepting VM disks.
            This path is independent of Kubernetes CSI claims and backup storage. */
    }
    part <'HL-MAINT-STORAGE'> storage : CephReplicatedBlockService {
        ref part <'HL-MAINT-CEPH-01'> host01 : CephHostServices subsets storageHosts;
        ref part <'HL-MAINT-CEPH-02'> host02 : CephHostServices subsets storageHosts;
        ref part <'HL-MAINT-CEPH-03'> host03 : CephHostServices subsets storageHosts;
        ref part <'HL-MAINT-CEPH-04'> host04 : CephHostServices subsets storageHosts;
        ref part :>> storageHosts = (host01, host02, host03, host04);
        ref part :>> monitors = storageHosts.monitors;
    }
    bind sharedVmDisks.backing = storage;
    part <'HL-PROXMOX-CEPHFS-IMPORT'> templateImports : CephFsImportStore {
        attribute :>> datastoreId = "cephfs";
        doc /* Prepare Import content for image staging. When CephFS is unavailable,
            select local Import storage explicitly on the publishing node. */
    }
    bind templateImports.storageHosts = storage.storageHosts;
    dependency <'HL-VM-DISK-RBD'> 'RBD backing' from sharedVmDisks to storage;
    bind storage.configuration = configuration.ceph;
    bind storage.host01 = runtimes.pve01.ceph;
    bind storage.host02 = runtimes.pve02.ceph;
    bind storage.host03 = runtimes.pve03.ceph;
    bind storage.host04 = runtimes.pve04.ceph;
    allocation <'HL-MAINT-PLACE-01'> allocate runtimes.pve01 to servers.server01;
    allocation <'HL-MAINT-PLACE-02'> allocate runtimes.pve02 to servers.server02;
    allocation <'HL-MAINT-PLACE-03'> allocate runtimes.pve03 to servers.server03;
    allocation <'HL-MAINT-PLACE-04'> allocate runtimes.pve04 to servers.server04;
}
