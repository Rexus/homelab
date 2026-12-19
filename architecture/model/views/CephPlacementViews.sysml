package CephPlacementViews {
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformNetworkArchitecture::StorageLink;
    private import PlatformNetworkArchitecture::StorageSegment;
    doc /* Each column selects the existing runtime. The saved view expands the native
        ceph part and its children from ProxmoxHostRuntime. No service is defined here. */
    part <'VIEW-CEPH-DEPLOYMENT'> deployment {
        ref part <'VIEW-CEPH-PUBLIC'> 'Storage clients' : StorageSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage clients' {
            port hosts : StorageLink :>> StorageSegment::hosts;
        }
        ref part <'VIEW-CEPH-CLUSTER'> 'Storage replication' : StorageSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Storage replication' {
            port hosts : StorageLink :>> StorageSegment::hosts;
        }
        ref part <'VIEW-CEPH-A'> pve01 : ProxmoxHostRuntime;
        bind pve01 = FourHostMaintenance::runtimes.pve01;
        ref part <'VIEW-CEPH-B'> pve02 : ProxmoxHostRuntime;
        bind pve02 = FourHostMaintenance::runtimes.pve02;
        ref part <'VIEW-CEPH-C'> pve03 : ProxmoxHostRuntime;
        bind pve03 = FourHostMaintenance::runtimes.pve03;
        ref part <'VIEW-CEPH-D'> pve04 : ProxmoxHostRuntime;
        bind pve04 = FourHostMaintenance::runtimes.pve04;
        doc Connections /* Project the two links on the owned Ceph role at each host. */
        connection <'HL-CEPH-PUBLIC-A'> 'Public 1' connect pve01.ceph.publicLink to 'Storage clients'.hosts;
        connection <'HL-CEPH-CLUSTER-A'> 'Cluster 1' connect pve01.ceph.clusterLink to 'Storage replication'.hosts;
        connection <'HL-CEPH-PUBLIC-B'> 'Public 2' connect pve02.ceph.publicLink to 'Storage clients'.hosts;
        connection <'HL-CEPH-CLUSTER-B'> 'Cluster 2' connect pve02.ceph.clusterLink to 'Storage replication'.hosts;
        connection <'HL-CEPH-PUBLIC-C'> 'Public 3' connect pve03.ceph.publicLink to 'Storage clients'.hosts;
        connection <'HL-CEPH-CLUSTER-C'> 'Cluster 3' connect pve03.ceph.clusterLink to 'Storage replication'.hosts;
        connection <'HL-CEPH-PUBLIC-D'> 'Public 4' connect pve04.ceph.publicLink to 'Storage clients'.hosts;
        connection <'HL-CEPH-CLUSTER-D'> 'Cluster 4' connect pve04.ceph.clusterLink to 'Storage replication'.hosts;
    }
}
