package PlatformProductArchitecture {
    doc /* Repository-observed provider selection, checked 2026-12-05 against
        tier-2/terraform/modules/vm/main.tf: the proxmox_virtual_environment_vm resource,
        selected datastore disks and bridge/VLAN guest attachment. The other tier roots
        preserve their own resources/state. This captures existing selection rather than
        asserting a running site, a physical inventory or high availability. */

    part def LocalGuestDiskService {
        doc /* Selected local guest-disk role, preserving the legacy platform/cache baseline.
            The Terraform module also permits explicitly selected datastore classes; this
            observation does not forbid other qualified storage or select them for every guest. */
    }
    part def ProxmoxGuestAttachment {
        doc /* Virtual NIC attached to the selected host bridge and VLAN. The configured
            firewall flag and attachment do not establish the external enforcement policy. */
    }
    part def ProxmoxVirtualization {
        ref part configuration : PlatformConfiguration::PlatformConfiguration;
        attribute hostCount : ScalarValues::Integer = configuration.hostCount;
        part hosts[hostCount] : ProxmoxHostRuntime;
        part <'HL-PRODUCT-GUEST-DISK'> 'Local guest disks' : LocalGuestDiskService;
        part <'HL-PRODUCT-GUEST-NETWORK'> 'Guest attachment' : ProxmoxGuestAttachment;
    }
    part <'HL-PRODUCT-PROXMOX'> virtualization : ThreeHostBaseline::ProxmoxTopology;
    part def ProxmoxHostRuntime {
        doc /* Proxmox execution on one tangible host, not another equipment instance.
            Logical control-plane member allocations designate distinct VMs on this runtime.
            Capacity, placement enforcement, quorum and fencing remain unverified. */
    }
    allocation <'HL-PLACE-PROXMOX-A'> allocate virtualization.hostA
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostA;
    allocation <'HL-PLACE-PROXMOX-B'> allocate virtualization.hostB
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostB;
    allocation <'HL-PLACE-PROXMOX-C'> allocate virtualization.hostC
        to HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostC;
    allocation <'HL-PLACE-LAB-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberA to virtualization.hostA;
    allocation <'HL-PLACE-LAB-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberB to virtualization.hostB;
    allocation <'HL-PLACE-LAB-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberC to virtualization.hostC;
    allocation <'HL-PLACE-SERVICES-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberA to virtualization.hostA;
    allocation <'HL-PLACE-SERVICES-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberB to virtualization.hostB;
    allocation <'HL-PLACE-SERVICES-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberC to virtualization.hostC;
    allocation <'HL-PLACE-CONTROL-A'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberA to virtualization.hostA;
    allocation <'HL-PLACE-CONTROL-B'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberB to virtualization.hostB;
    allocation <'HL-PLACE-CONTROL-C'> allocate
        HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberC to virtualization.hostC;

    part def CephMonitor;
    part def CephObjectStorageService;
    part def CephHostServices {
        ref part monitors[0..*] : CephMonitor;
        attribute osdCount : ScalarValues::Integer;
        part objectStorageDaemons[osdCount] : CephObjectStorageService;
        assert constraint { osdCount >= 1 }
        doc /* Storage-host role with a configurable OSD population. Monitor references
            are separate from daemon/disk counts. A configuration may select heterogeneous
            per-host OSD counts; actual device/capacity assignments remain site inputs. */
    }
    part def CephReplicatedBlockService {
        ref part configuration : PlatformConfiguration::CephConfiguration;
        attribute storageHostCount : ScalarValues::Integer = configuration.storageHostCount;
        attribute monitorCount : ScalarValues::Integer = configuration.monitorCount;
        part storageHosts : CephHostServices[storageHostCount] ordered;
        part monitors[monitorCount] : CephMonitor;
        assert constraint {
            (1..storageHostCount)->ControlFunctions::forAll {
                in i : ScalarValues::Integer;
                storageHosts#(i).osdCount == configuration.osdCountsByHost#(i)
            }
        }
        attribute replicas : ScalarValues::Integer = configuration.poolReplicaCount;
        attribute minimumReplicasForIO : ScalarValues::Integer = configuration.minimumReplicasForIO;
        attribute monitorQuorum : ScalarValues::Integer = configuration.monitorQuorum;
        doc DesignStatus /* Proposed realization reviewed with the owner on 2026-12-05;
            not an installed or fully qualified Ceph selection. Use replicated RBD with
            host-level CRUSH separation. storageHosts follows configuration.storageHostIndices;
            its per-host OSD populations match the aligned configuration vector. A healthy
            object's replica count and admitted
            placement patterns are selected independently of total host/OSD count.
            After one host loss, the configured I/O floor must remain available after safe
            peering. A three-storage-host baseline cannot restore three distinct host copies
            until repair/replacement. Never lower the
            durability floor to keep writes available. Underlying flushes must reach durable
            media; client cache acknowledgment alone does not establish a durable service write.
            This block contract selects neither CephFS nor an object gateway nor a backup. */
        doc Sources /* https://docs.ceph.com/en/squid/rados/operations/pools/ ;
            https://docs.ceph.com/en/squid/rados/operations/monitoring-osd-pg/ ;
            https://docs.ceph.com/en/squid/rbd/rbd-config-ref/#cache-settings .
            Existing shared/ansible/roles/cluster_platform consumes a commissioned Ceph pool
            through RBD CSI; it does not establish these pool or physical placement settings. */
    }
    part <'HL-PRODUCT-CEPH'> replicatedBlock : ThreeHostBaseline::CephTopology;
    allocation <'HL-PLACE-CEPH-A'> allocate replicatedBlock.hostA to virtualization.hostA;
    allocation <'HL-PLACE-CEPH-B'> allocate replicatedBlock.hostB to virtualization.hostB;
    allocation <'HL-PLACE-CEPH-C'> allocate replicatedBlock.hostC to virtualization.hostC;
    dependency <'HL-CEPH-STORAGE-EQUIPMENT'> 'Requires qualified physical storage'
        from replicatedBlock
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';

    allocation <'HL-ALLOC-HOSTING-PRODUCT'> allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting
        to virtualization;
    allocation <'HL-ALLOC-STORAGE-PRODUCT'> allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage'.local
        to virtualization.'Local guest disks';
    allocation <'HL-ALLOC-REPLICATED-STORAGE'> allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage'.replicated
        to replicatedBlock;
    allocation <'HL-ALLOC-NETWORK-PRODUCT'> allocate
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest network'
        to virtualization.'Guest attachment';

    dependency <'HL-HOSTING-EQUIPMENT'> 'Requires physical server capacity'
        from virtualization
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Physical servers';
    dependency <'HL-STORAGE-EQUIPMENT'> 'Reference local storage backing'
        from virtualization::'Local guest disks'
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Storage devices';
    dependency <'HL-NETWORK-EQUIPMENT'> 'Reference host network backing'
        from virtualization::'Guest attachment'
        to HomelabLogicalArchitecture::context::homelab::Hardware::'Network equipment';

    doc /* Backing dependencies identify required resource kinds, not actual host/drive/switch
        inventory. Host allocations above add accepted to-be placement while preserving these
        resource-kind dependencies. Proxmox does not absorb independent offline custody.
        Sources: legacy architecture/models/platform/SharedPlatform.sysml and current
        docs/08-reference/capabilities/04-hosting/01-runtime.md. Owner decisions on 2026-12-05
        select exactly three shared Proxmox hosts. Reserve CPU/RAM, disk I/O and network for
        Control and Ceph on the surviving two hosts, including backfill; Lab must not starve them.
        Local control-plane boot disks remain allowed: the failed member may stay down until
        repair. VM restart elsewhere requires its complete disk/device/network set and safe
        fencing, not merely one accessible data disk. No deployment or outage test is claimed. */
}
