package SoftwareIntakeLogicalArchitecture {
    doc /* Recovered bounded design intent from the f69366a software-intake model, reconciled
        with current cache_proxy and package-policy sources. This is a logical service boundary,
        not a deployed inventory. Tier 2 supplies accepted retrieval paths; clients own update
        authorization and verification. Independent network enforcement and retained recovery
        supply remain external obligations, not inferred properties of a proxy or cache. */

    item def <'HL-INTAKE-RETAINED-SOFTWARE'> RetainedSoftware :> HomelabTrustAndEvidenceContracts::RecoveryMaterial {
        attribute targetScope : ScalarValues::String;
        attribute revision : ScalarValues::String;
        attribute contentDigest : ScalarValues::String;
        doc /* Independently retained software for a specific restore. The digest is
            observed from the actual bytes. Approval, tools and trust come from the
            accepted recovery procedure. A queued update, the cache and a discovery
            pointer cannot serve as this recovery record. Site selection remains open. */
    }
    item def CachedResponse :> HomelabLogicalArchitecture::SoftwareSupply {
        doc /* Disposable HTTP response bytes and cache metadata. Neither authoritative
            retention, publisher trust, release approval nor an executing service. */
    }
    port def CacheAccessPort { inout item response : CachedResponse; }
    part def ApprovedSoftwareSource {
        port access : HomelabLogicalArchitecture::SoftwareSupplyPort;
        doc /* External repository role. The permitted hostname list is separate admission
            configuration; being listed does not authenticate every returned object. */
    }
    part def UpdateClient {
        port access : HomelabLogicalArchitecture::SoftwareSupplyPort;
        doc /* Separately owned client role. Pull through an accepted route; authenticate
            applicable source/publisher trust before use. A cache hit confers no approval. */
    }
    part def SharedListener {
        port inbound : HomelabLogicalArchitecture::SoftwareSupplyPort;
        port dispatch : HomelabLogicalArchitecture::SoftwareSupplyPort;
    }
    part def PolicyProxy {
        port listener : HomelabLogicalArchitecture::SoftwareSupplyPort;
        port outbound : HomelabLogicalArchitecture::SoftwareSupplyPort;
        port cacheAccess : CacheAccessPort;
        doc /* Admit client, destination and port before forwarding or cache access. Denied
            requests do not reach the source or reuse cached bytes. HTTP response reuse respects
            freshness/privacy; HTTPS CONNECT relays end-to-end TLS without payload caching,
            TLS interception or scanning. Detailed transport/retry policy is not specified here. */
    }
    part def DisposableCache {
        port access : CacheAccessPort;
        item contents[0..*] : CachedResponse;
        doc /* Rebuildable storage and its stored items are distinct elements. Losing these
            copies must not destroy independently retained recovery supply. The storage role
            alone does not establish that the independent supply or recovery procedure exists. */
    }
    part def <'HL-INTAKE-SERVICE-TYPE'> IntakeService {
        port supply : HomelabLogicalArchitecture::SoftwareSupplyPort;
        part <'HL-INTAKE-LISTENER'> listener : SharedListener;
        part <'HL-INTAKE-PROXY'> proxy : PolicyProxy;
        part <'HL-INTAKE-CACHE'> cache : DisposableCache;
        ref part <'HL-INTAKE-CLIENTS'> clients : UpdateClient;
        ref part <'HL-INTAKE-SOURCES'> sources : ApprovedSoftwareSource;
        bind supply = listener.inbound;
        connection <'HL-INTAKE-REQUEST'> 'Client retrieval'
            connect clients.access to listener.inbound;
        connection <'HL-INTAKE-DISPATCH'> 'Accepted listener'
            connect listener.dispatch to proxy.listener;
        connection <'HL-INTAKE-UPSTREAM'> 'Source retrieval'
            connect proxy.outbound to sources.access;
        connection <'HL-INTAKE-CACHE-ACCESS'> 'Disposable response storage'
            connect proxy.cacheAccess to cache.access;
        doc /* External client/source references are roles relative to this service, not
            composition or authority over those systems. Connections express typed structural
            access, not firewall permission, directional item flow or always-on Tier 0 dependency. */
    }
}
