package SoftwareIntakeProductArchitecture {
    private import ScalarValues::String;
    private import SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource;
    private import SoftwareIntakeLogicalArchitecture::CacheAccessPort;
    private import SoftwareIntakeLogicalArchitecture::CachedResponse;
    private import SoftwareIntakeLogicalArchitecture::UpdateClient;
    private import HomelabLogicalArchitecture::SoftwareSupplyPort;

    doc /* Repository-observed realization and an explicitly selected reference-example context;
        no deployed inventory, measured failover or physical failure-domain independence.
        tier-2/terraform/deployments/cache/terraform.tfvars.example selects cache-1/cache-2,
        local scsi1 cache disks and external_edge; ansible/group_vars/cache.yml.example
        selects dedicated /var/spool/squid volumes and a keepalived active-owner VIP.
        The example permits extra members. Two members are not a system-wide fixed requirement. */
    part def SquidProxy specializes SoftwareIntakeLogicalArchitecture::PolicyProxy {
        port listener : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::listener;
        port outbound : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::outbound;
        port cacheAccess : CacheAccessPort
            :>> SoftwareIntakeLogicalArchitecture::PolicyProxy::cacheAccess;
    }
    part <'HL-PRODUCT-SQUID'> squid : SquidProxy {
        doc /* Preserved generic selected-product role. The independent referenceExample
            below illustrates the IaC example configuration; these contexts are not asserted
            to be a combined deployed inventory or an extra running proxy. */
    }
    part def ActiveOwnerListener specializes SoftwareIntakeLogicalArchitecture::SharedListener {
        port inbound : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::inbound;
        port dispatch : SoftwareSupplyPort
            :>> SoftwareIntakeLogicalArchitecture::SharedListener::dispatch;
        doc /* Keepalived advertises one example VIP. Its configured health script checks
            Squid service-active status; this is not end-to-end source/TLS health or proven HA. */
    }
    part def KeepalivedProcess {
        doc /* The selected service participates in unicast VRRP and tracks its local
            Squid service-active check before advertising the shared VIP. The check does
            not establish upstream reachability or end-to-end availability. */
    }
    part def LocalCacheVolume specializes SoftwareIntakeLogicalArchitecture::DisposableCache {
        port access : CacheAccessPort
            :>> SoftwareIntakeLogicalArchitecture::DisposableCache::access;
        attribute storageClass : String;
        attribute diskInterface : String;
        attribute mountPath : String;
    }
    part def VirtualCacheGuest {
        part Squid : SquidProxy;
        part keepalived : KeepalivedProcess;
        part cacheVolume : LocalCacheVolume;
        doc /* Virtual execution and storage roles. The selected guests explicitly connect
            Squid to their own cache volumes. A guest disk does not identify a physical
            drive, host placement or independent hardware failure domain. */
    }
    part <'HL-PRODUCT-CACHE-EXAMPLE'> referenceExample {
        part <'HL-PRODUCT-CACHE-1'> 'cache-1' : VirtualCacheGuest {
            part <'HL-PRODUCT-SQUID-1'> Squid : SquidProxy :>> VirtualCacheGuest::Squid;
            part <'HL-PRODUCT-KEEPALIVED-1'> keepalived : KeepalivedProcess
                :>> VirtualCacheGuest::keepalived;
            part <'HL-PRODUCT-CACHE-1-DISK'> scsi1 : LocalCacheVolume :>> VirtualCacheGuest::cacheVolume {
                attribute storageClass :>> LocalCacheVolume::storageClass = "local";
                attribute diskInterface :>> LocalCacheVolume::diskInterface = "scsi1";
                attribute mountPath :>> LocalCacheVolume::mountPath = "/var/spool/squid";
                item <'HL-PRODUCT-CACHED-CONTENT-1'> 'Cached content'[0..*] : CachedResponse
                    :>> SoftwareIntakeLogicalArchitecture::DisposableCache::contents;
            }
            connection <'HL-PRODUCT-CACHE-IO-1'> 'Cache I/O'
                connect Squid.cacheAccess to scsi1.access;
        }
        part <'HL-PRODUCT-CACHE-2'> 'cache-2' : VirtualCacheGuest {
            part <'HL-PRODUCT-SQUID-2'> Squid : SquidProxy :>> VirtualCacheGuest::Squid;
            part <'HL-PRODUCT-KEEPALIVED-2'> keepalived : KeepalivedProcess
                :>> VirtualCacheGuest::keepalived;
            part <'HL-PRODUCT-CACHE-2-DISK'> scsi1 : LocalCacheVolume :>> VirtualCacheGuest::cacheVolume {
                attribute storageClass :>> LocalCacheVolume::storageClass = "local";
                attribute diskInterface :>> LocalCacheVolume::diskInterface = "scsi1";
                attribute mountPath :>> LocalCacheVolume::mountPath = "/var/spool/squid";
                item <'HL-PRODUCT-CACHED-CONTENT-2'> 'Cached content'[0..*] : CachedResponse
                    :>> SoftwareIntakeLogicalArchitecture::DisposableCache::contents;
            }
            connection <'HL-PRODUCT-CACHE-IO-2'> 'Cache I/O'
                connect Squid.cacheAccess to scsi1.access;
        }
        ref part <'HL-PRODUCT-CACHE-CLIENTS'> 'Approved update clients' : UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            port access : SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::UpdateClient::access;
        }
        ref part <'HL-PRODUCT-CACHE-SOURCES'> 'Approved Internet / upstream proxy' : ApprovedSoftwareSource =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources {
            port access : SoftwareSupplyPort
                :>> SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource::access;
        }
        part <'HL-PRODUCT-CACHE-LISTENER'> 'Cache VIP' : ActiveOwnerListener;
        connection <'HL-PRODUCT-CACHE-REQUEST'> 'HTTP / HTTPS CONNECT'
            connect 'Approved update clients'.access to 'Cache VIP'.inbound;
        connection <'HL-PRODUCT-CACHE-LISTENER-1'> 'VIP when cache-1 owns it'
            connect 'Cache VIP'.dispatch to 'cache-1'.Squid.listener;
        connection <'HL-PRODUCT-CACHE-LISTENER-2'> 'VIP when cache-2 owns it'
            connect 'Cache VIP'.dispatch to 'cache-2'.Squid.listener;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-1'> 'Source retrieval from cache-1'
            connect 'cache-1'.Squid.outbound to 'Approved Internet / upstream proxy'.access;
        connection <'HL-PRODUCT-CACHE-UPSTREAM-2'> 'Source retrieval from cache-2'
            connect 'cache-2'.Squid.outbound to 'Approved Internet / upstream proxy'.access;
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
        to referenceExample.'cache-1'.Squid;
    allocation <'HL-ALLOC-INTAKE-SECOND-PROXY'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy
        to referenceExample.'cache-2'.Squid;
    allocation <'HL-ALLOC-INTAKE-LISTENER'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.listener
        to referenceExample.'Cache VIP';
    allocation <'HL-ALLOC-INTAKE-CACHE-1'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.'cache-1'.scsi1;
    allocation <'HL-ALLOC-INTAKE-CACHE-2'> allocate
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache
        to referenceExample.'cache-2'.scsi1;
    dependency <'HL-CACHE-1-HOSTING'> 'Uses virtual execution: cache-1'
        from referenceExample::'cache-1' to PlatformProductArchitecture::virtualization;
    dependency <'HL-CACHE-2-HOSTING'> 'Uses virtual execution: cache-2'
        from referenceExample::'cache-2' to PlatformProductArchitecture::virtualization;
    dependency <'HL-CACHE-1-NETWORK'> 'Uses guest attachment: cache-1'
        from referenceExample::'cache-1'
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    dependency <'HL-CACHE-2-NETWORK'> 'Uses guest attachment: cache-2'
        from referenceExample::'cache-2'
        to PlatformProductArchitecture::virtualization::'Guest attachment';
    dependency <'HL-CACHE-1-STORAGE'> 'Uses local guest disks: cache-1'
        from referenceExample::'cache-1'::scsi1
        to PlatformProductArchitecture::virtualization::'Local guest disks';
    dependency <'HL-CACHE-2-STORAGE'> 'Uses local guest disks: cache-2'
        from referenceExample::'cache-2'::scsi1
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

    part def PublicationWebServer {
        doc /* The selected Nginx template serves GET and HEAD under /srv/intake/public.
            It reads the publication tree without access to private work or quarantine.
            The installer receives externally issued HTTPS trust material. */ }
    part def PublicationDisk {
        doc /* One local virtual disk assigned to this guest. That attachment does not
            identify a physical drive or establish availability, restore or fault separation. */ }
    part def PublicationTimer {
        doc /* Optional systemd scheduling. The installer leaves the timer disabled by
            default; enabling it schedules this same serialized service. */ }

    part <'HL-VERIFIED-PUBLICATION-REFERENCE'> 'Verified publication reference' {
        doc /* Tier 1 reference solution from the Stage 2 step-15b guide, the tier-1
            Terraform intake example, and the software_intake runtime and Nginx templates.
            This independently configured one-guest option selects delivery_edge. The
            Stage 1 cache route, if used, remains on external_edge. The selected guest
            does not require Harbor or Kubernetes. Its contents are design/reference
            observations, not inventory or qualified availability. */
        ref part <'HL-VERIFIED-PUBLICATION-UPSTREAM'> 'Approved publishers / definitions'
            : ApprovedSoftwareSource =
                HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources;
        ref part <'HL-VERIFIED-PUBLICATION-PROXY'> 'Stage 1 Cache VIP' : ActiveOwnerListener =
            referenceExample.'Cache VIP' {
            doc /* Reference to the existing Stage 1 realization only where this
                acquisition route is chosen. An independently approved supply path
                remains possible. */ }
        ref part <'HL-VERIFIED-PUBLICATION-CONSUMER'> 'Tier 0 verifier' : UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            doc /* This view selects the Tier 0 reader scope of the existing update
                client role. A versioned receipt and permitted TLS endpoint do not
                replace consumer verification or independently retained supply for
                recovery. No routine dependence on live Tier 1 delivery is introduced. */ }
        part <'HL-VERIFIED-PUBLICATION-GUEST'> 'intake-1' {
            ref part <'HL-VERIFIED-PUBLICATION-JOB'> 'intake.service' : VerifiedPublicationWorker =
                publicationWorker;
            part <'HL-VERIFIED-PUBLICATION-TIMER'> 'intake.timer'[0..1] : PublicationTimer;
            part <'HL-VERIFIED-PUBLICATION-NGINX'> 'Nginx · HTTPS GET/HEAD' : PublicationWebServer;
            part <'HL-VERIFIED-PUBLICATION-OS'> 'scsi0 · OS disk' : PublicationDisk {
                doc /* Contains guest OS, policy, issued TLS material and selected
                    scanner definitions. This is not a fallback for intake data. */ }
            part <'HL-VERIFIED-PUBLICATION-DATA'> 'scsi1 · /srv/intake' : PublicationDisk {
                doc /* Stores private work, quarantine, approved versions and receipts
                    in separate paths. Only the public tree is exposed for read-only
                    retrieval. Terraform owns the volume and Ansible its UUID mount. */ }

            dependency <'HL-VERIFIED-PUBLICATION-SCHEDULE'> 'Schedules when enabled'
                from 'intake.timer' to 'intake.service';
            dependency <'HL-VERIFIED-PUBLICATION-POLICY'> 'Policy, TLS and scanner inputs'
                from 'intake.service' to 'scsi0 · OS disk';
            dependency <'HL-VERIFIED-PUBLICATION-PUBLISH'> 'Gated publication'
                from 'intake.service' to 'scsi1 · /srv/intake';
            dependency <'HL-VERIFIED-PUBLICATION-READ'> 'Reads public files only'
                from 'Nginx · HTTPS GET/HEAD' to 'scsi1 · /srv/intake';
        }

        dependency <'HL-VERIFIED-PUBLICATION-SOURCE'> 'Checks approved source identity'
            from 'intake-1'::'intake.service' to 'Approved publishers / definitions';
        dependency <'HL-VERIFIED-PUBLICATION-ROUTE'> 'Uses proxy if configured'
            from 'intake-1'::'intake.service' to 'Stage 1 Cache VIP';
        dependency <'HL-VERIFIED-PUBLICATION-GET'> 'Retrieves selected version over HTTPS'
            from 'Tier 0 verifier' to 'intake-1'::'Nginx · HTTPS GET/HEAD';
    }
}
