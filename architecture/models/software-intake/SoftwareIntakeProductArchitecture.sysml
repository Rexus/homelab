package SoftwareIntakeProductArchitecture {
    doc /* Repository-observed realization and an explicitly selected reference-example context;
        no deployed inventory, measured failover or physical failure-domain independence.
        tier-2/terraform/deployments/cache/terraform.tfvars.example selects cache-1/cache-2,
        local scsi1 cache disks and external_edge; ansible/group_vars/cache.yml.example
        selects dedicated /var/spool/squid volumes and a keepalived active-owner VIP.
        The example permits extra members. Two members are not a system-wide fixed requirement. */
    part def SquidProxy specializes SoftwareIntakeLogicalArchitecture::PolicyProxy {
        port listener : HomelabLogicalArchitecture::SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::listener;
        port outbound : HomelabLogicalArchitecture::SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::outbound;
    }
    part <'HL-PRODUCT-SQUID'> squid : SquidProxy {
        doc /* Preserved generic selected-product role. The independent referenceExample
            below illustrates the IaC example configuration; these contexts are not asserted
            to be a combined deployed inventory or an extra running proxy. */
    }
    part def ActiveOwnerListener specializes SoftwareIntakeLogicalArchitecture::SharedListener {
        port inbound : HomelabLogicalArchitecture::SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::inbound;
        port dispatch : HomelabLogicalArchitecture::SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::dispatch;
        doc /* Keepalived advertises one example VIP. Its configured health script checks
            Squid service-active status; this is not end-to-end source/TLS health or proven HA. */
    }
    part def VirtualCacheGuest {
        part proxy : SquidProxy;
        part storage : SoftwareIntakeLogicalArchitecture::DisposableCache;
        connection cacheIO connect proxy.cacheAccess to storage.access;
        doc /* Virtual execution/storage role. A guest disk does not identify a physical
            drive, host placement or independent hardware failure domain. */
    }
    part <'HL-PRODUCT-CACHE-EXAMPLE'> referenceExample {
        part <'HL-PRODUCT-CACHE-1'> cache1 : VirtualCacheGuest {
            part <'HL-PRODUCT-SQUID-1'> proxy :>> VirtualCacheGuest::proxy;
            part <'HL-PRODUCT-CACHE-1-DISK'> storage :>> VirtualCacheGuest::storage {
                attribute storageClass : ScalarValues::String = "local";
                attribute diskInterface : ScalarValues::String = "scsi1";
                attribute mountPath : ScalarValues::String = "/var/spool/squid";
            }
        }
        part <'HL-PRODUCT-CACHE-2'> cache2 : VirtualCacheGuest {
            part <'HL-PRODUCT-SQUID-2'> proxy :>> VirtualCacheGuest::proxy;
            part <'HL-PRODUCT-CACHE-2-DISK'> storage :>> VirtualCacheGuest::storage {
                attribute storageClass : ScalarValues::String = "local";
                attribute diskInterface : ScalarValues::String = "scsi1";
                attribute mountPath : ScalarValues::String = "/var/spool/squid";
            }
        }
        ref part <'HL-PRODUCT-CACHE-CLIENTS'> 'Approved update clients' : SoftwareIntakeLogicalArchitecture::UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            port access : HomelabLogicalArchitecture::SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::UpdateClient::access;
        }
        ref part <'HL-PRODUCT-CACHE-SOURCES'> 'Approved upstreams' : SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources {
            port access : HomelabLogicalArchitecture::SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource::access;
        }
        part <'HL-PRODUCT-CACHE-LISTENER'> listener : ActiveOwnerListener;
        connection <'HL-PRODUCT-CACHE-REQUEST'> 'Proxy requests'
            connect 'Approved update clients'.access to listener.inbound;
        connection <'HL-PRODUCT-CACHE-LISTENER-1'> firstMember
            connect listener.dispatch to cache1.proxy.listener;
        connection <'HL-PRODUCT-CACHE-LISTENER-2'> secondMember
            connect listener.dispatch to cache2.proxy.listener;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-1'> 'Approved retrieval from cache-1'
            connect cache1.proxy.outbound to 'Approved upstreams'.access;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-2'> 'Approved retrieval from cache-2'
            connect cache2.proxy.outbound to 'Approved upstreams'.access;
        doc /* Clients and upstreams bind to the existing intake boundary. Existing cache network
            attachment is supplied by the reference external_edge input. Squid and keepalived are
            installed on each example cache guest. The VIP may be owned by either member.
            Connections expose possible listener/member paths, not concurrent ownership
            or load balancing. Per-member data is disposable; there is no shared cache-volume
            assumption. Existing mounted cache storage must retain its UUID and data; storage.yml
            inspects/validates before stopping Squid or preparing a device. Defaults alone allow
            data_disk_enabled=false; dedicated disks are this explicit example selection. */
    }
    allocation <'HL-ALLOC-INTAKE-PRODUCT'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to squid;
    allocation <'HL-ALLOC-INTAKE-FIRST-PROXY'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to referenceExample.cache1.proxy;
    allocation <'HL-ALLOC-INTAKE-SECOND-PROXY'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to referenceExample.cache2.proxy;
    allocation <'HL-ALLOC-INTAKE-LISTENER'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.listener
        to referenceExample.listener;
    allocation <'HL-ALLOC-INTAKE-CACHE-1'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.cache1.storage;
    allocation <'HL-ALLOC-INTAKE-CACHE-2'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.cache2.storage;
    dependency <'HL-CACHE-1-HOSTING'> 'Uses virtual execution: cache-1'
        from referenceExample::cache1 to PlatformProductArchitecture::virtualization;
    dependency <'HL-CACHE-2-HOSTING'> 'Uses virtual execution: cache-2'
        from referenceExample::cache2 to PlatformProductArchitecture::virtualization;
    dependency <'HL-CACHE-1-NETWORK'> 'Uses guest attachment: cache-1'
        from referenceExample::cache1
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    dependency <'HL-CACHE-2-NETWORK'> 'Uses guest attachment: cache-2'
        from referenceExample::cache2
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    dependency <'HL-CACHE-1-STORAGE'> 'Uses local guest disks: cache-1'
        from referenceExample::cache1::storage
        to PlatformProductArchitecture::virtualization::'Local guest disks';
    dependency <'HL-CACHE-2-STORAGE'> 'Uses local guest disks: cache-2'
        from referenceExample::cache2::storage
        to PlatformProductArchitecture::virtualization::'Local guest disks';
    doc BackingProvenance /* Recovered per-member provider paths from the previous intake
        solution, checked against tier-2/terraform/deployments/cache/terraform.tfvars.example
        and terraform/modules/vm/main.tf. These dependencies name selected resource kinds,
        not physical host/drive placement, fault independence or measured availability. */

    part def VerifiedPublicationWorker {
        doc /* Distinct Tier 1 product role, observed in tier-1/ansible/roles/software_intake/
            files/runtime/tasks/source.yml: acquire selected HTTPS artifact/APT/RPM input,
            seal it privately, verify publisher/content, scan with selected ClamAV definitions,
            recheck the assessed file manifest, then publish an immutable read-only version.
            Failure before selection quarantines/records the candidate and preserves the previous
            selection. A reporting error after selection is a committed-state incident, not a
            rejected candidate; quarantine.yml reconciles the actual discovery state.
            publish.yml rehashes retained content before selecting it. scan.yml rejects missing,
            stale or failing definitions/engine. This path is not a feature of the Squid proxy.
            Native fixtures: tests/test_tier_intake_pipeline.py and tests/test_tier_intake_repositories.py;
            EICAR/old-CVD fixture success would not prove current definitions, general malware
            coverage, deployed filesystem/account isolation or runtime service acceptance. */
    }
    part <'HL-PRODUCT-PUBLICATION'> publicationWorker : VerifiedPublicationWorker;
    allocation <'HL-ALLOC-PUBLICATION-WORKER'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Publication
        to publicationWorker;
}
