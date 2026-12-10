package HomelabPlacementViews {
    doc /* Read-only placement review context. Every reference below is bound to an existing
        occurrence in the authoritative logical/product model. This context does not create
        another host, cluster, database, secret service or operational volume. Host frames in
        its saved view communicate the native allocations without changing ownership. */
    part <'HL-PLACEMENT-CONTEXT'> placementContext {
        ref part system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        ref part <'VIEW-HL-HOST-A'> 'Physical host A' : PlatformLogicalArchitecture::ServerEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostA {
            port attachment : PlatformLogicalArchitecture::PhysicalAttachment
                :>> PlatformLogicalArchitecture::ServerEquipment::attachment;
        }
        ref part <'VIEW-HL-PROXMOX-HOST-A'> 'Proxmox A' : PlatformProductArchitecture::ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.hostA;
        ref part <'VIEW-HL-CEPH-HOST-A'> 'Ceph MON and OSD services A' : PlatformProductArchitecture::CephHostServices =
            PlatformProductArchitecture::replicatedBlock.hostA;
        ref part <'VIEW-HL-LAB-MEMBER-A'> 'Lab member A' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberA;
        ref part <'VIEW-HL-SERVICES-MEMBER-A'> 'Services member A' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberA;
        ref part <'VIEW-HL-CONTROL-MEMBER-A'> 'Control member A' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberA;
        ref part <'VIEW-HL-IDP-DB-MEMBER-A'> 'Identity PostgreSQL A' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::identityDatabase.memberA {
            part <'VIEW-HL-IDP-DB-VOLUME-A'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::identityDatabase.memberA.dataVolume;
        }
        ref part <'VIEW-HL-INVENTORY-DB-MEMBER-A'> 'Inventory PostgreSQL A' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::inventoryDatabase.memberA {
            part <'VIEW-HL-INVENTORY-DB-VOLUME-A'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::inventoryDatabase.memberA.dataVolume;
        }
        ref part <'VIEW-HL-VAULT-MEMBER-A'> 'Vault voter A' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::secretService.memberA {
            part <'VIEW-HL-VAULT-VOLUME-A'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::secretService.memberA.dataVolume;
        }
        ref part <'VIEW-HL-HOST-B'> 'Physical host B' : PlatformLogicalArchitecture::ServerEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostB {
            port attachment : PlatformLogicalArchitecture::PhysicalAttachment
                :>> PlatformLogicalArchitecture::ServerEquipment::attachment;
        }
        ref part <'VIEW-HL-PROXMOX-HOST-B'> 'Proxmox B' : PlatformProductArchitecture::ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.hostB;
        ref part <'VIEW-HL-CEPH-HOST-B'> 'Ceph MON and OSD services B' : PlatformProductArchitecture::CephHostServices =
            PlatformProductArchitecture::replicatedBlock.hostB;
        ref part <'VIEW-HL-LAB-MEMBER-B'> 'Lab member B' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberB;
        ref part <'VIEW-HL-SERVICES-MEMBER-B'> 'Services member B' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberB;
        ref part <'VIEW-HL-CONTROL-MEMBER-B'> 'Control member B' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberB;
        ref part <'VIEW-HL-IDP-DB-MEMBER-B'> 'Identity PostgreSQL B' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::identityDatabase.memberB {
            part <'VIEW-HL-IDP-DB-VOLUME-B'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::identityDatabase.memberB.dataVolume;
        }
        ref part <'VIEW-HL-INVENTORY-DB-MEMBER-B'> 'Inventory PostgreSQL B' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::inventoryDatabase.memberB {
            part <'VIEW-HL-INVENTORY-DB-VOLUME-B'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::inventoryDatabase.memberB.dataVolume;
        }
        ref part <'VIEW-HL-VAULT-MEMBER-B'> 'Vault voter B' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::secretService.memberB {
            part <'VIEW-HL-VAULT-VOLUME-B'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::secretService.memberB.dataVolume;
        }
        ref part <'VIEW-HL-HOST-C'> 'Physical host C' : PlatformLogicalArchitecture::ServerEquipment =
            HomelabLogicalArchitecture::context.homelab.Hardware.'Physical servers'.hostC {
            port attachment : PlatformLogicalArchitecture::PhysicalAttachment
                :>> PlatformLogicalArchitecture::ServerEquipment::attachment;
        }
        ref part <'VIEW-HL-PROXMOX-HOST-C'> 'Proxmox C' : PlatformProductArchitecture::ProxmoxHostRuntime =
            PlatformProductArchitecture::virtualization.hostC;
        ref part <'VIEW-HL-CEPH-HOST-C'> 'Ceph MON and OSD services C' : PlatformProductArchitecture::CephHostServices =
            PlatformProductArchitecture::replicatedBlock.hostC;
        ref part <'VIEW-HL-LAB-MEMBER-C'> 'Lab member C' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS'.memberC;
        ref part <'VIEW-HL-SERVICES-MEMBER-C'> 'Services member C' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS'.memberC;
        ref part <'VIEW-HL-CONTROL-MEMBER-C'> 'Control member C' : HomelabLogicalArchitecture::ClusterControlPlaneMember =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS'.memberC;
        ref part <'VIEW-HL-IDP-DB-MEMBER-C'> 'Identity PostgreSQL C' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::identityDatabase.memberC {
            part <'VIEW-HL-IDP-DB-VOLUME-C'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::identityDatabase.memberC.dataVolume;
        }
        ref part <'VIEW-HL-INVENTORY-DB-MEMBER-C'> 'Inventory PostgreSQL C' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::inventoryDatabase.memberC {
            part <'VIEW-HL-INVENTORY-DB-VOLUME-C'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::inventoryDatabase.memberC.dataVolume;
        }
        ref part <'VIEW-HL-VAULT-MEMBER-C'> 'Vault voter C' : ControlServicesProductArchitecture::StatefulMember =
            ControlServicesProductArchitecture::secretService.memberC {
            part <'VIEW-HL-VAULT-VOLUME-C'> dataVolume : ControlServicesProductArchitecture::RbdVolume
                :>> ControlServicesProductArchitecture::StatefulMember::dataVolume =
                ControlServicesProductArchitecture::secretService.memberC.dataVolume;
        }
        doc Scope /* A/B/C are accepted design slots. Each KaaS uses a separate VM on
            each physical host. The three selected stateful services run on the corresponding
            Control member and own separate Ceph-backed volumes. Ceph remains proposed and
            outside KaaS; control-plane boot disks may remain local. Primary/leader authority
            is dynamic. Directory, issuer, audit and other Control dataset placements remain
            uncovered by this selected solution. Counts, placement and durability are design
            intent rather than a discovered inventory or an executed host-failure result. */
    }
}
