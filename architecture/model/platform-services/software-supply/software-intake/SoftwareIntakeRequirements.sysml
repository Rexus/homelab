package SoftwareIntakeRequirements {
    requirement <'HL-REQ-CACHE-LISTENER'> stableCacheListener : SYSMOD::ExtendedRequirement {
        subject service : SoftwareIntakeProductArchitecture::CacheService;
        require constraint {
            doc /* The selected cache shall expose one stable VIP to approved clients
                for every supported population. Only one eligible owner shall serve
                that address in normal operation or after recovery. Keep the same
                client endpoint through owner transfer or standalone repair. */
        }
        doc Scope /* Owner decision 2026-12-15. A single member keeps the VIP but
            requires repair after loss. It cannot satisfy the redundant deployment target.
            No shared cache contents, host survival or simultaneous traffic split is implied. */
    }
    dependency <'HL-INTAKE-REDUNDANCY'> 'Redundant from 2 VMs'
        from stableCacheListener to HomelabRecoveryRequirements::vmLoss;
    doc /* The owner added a bandwidth obligation to the four guardrails recovered from
        f69366a SoftwareIntakeLogicalDesign.sysml (REQ-policy, REQ-integrity, REQ-custody,
        REQ-egress). The source observations below establish no deployed fulfillment. */

    requirement <'HL-REQ-INTAKE-ADMISSION'> admittedRequests : SYSMOD::ExtendedRequirement {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        require constraint {
            doc /* The policy proxy shall deny retrieval requests that fail the accepted
                client, destination or port policy before returning cached content or
                contacting the external source. */
        }
        doc Provenance /* Recovered REQ-policy and admission-before-cache behavior. Observed:
            tier-2/ansible/roles/cache_proxy/templates/squid.conf.j2 ACL order and preflight.yml
            scoped networks/domains. Tests: test_tier_cache_policy.py denial and warm-cache
            variants. Tests were not executed as part of this semantic capture. */
    }
    requirement <'HL-REQ-INTAKE-REUSE'> avoidRepeatDownload : SYSMOD::ExtendedRequirement {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* When an admitted HTTP GET matches a fresh response available for shared
                reuse without revalidation, the policy proxy shall return that representation
                without another upstream request. */
        }
        doc Rationale /* Owner direction, 2026-12-13. Repeated downloads by different hosts
            compete for limited Internet bandwidth. The November SC-http-hit scenario supplies
            an observable criterion. There is no agreed site traffic or cache hit-rate target. */
        doc Scope /* Match the requested representation, including any Vary fields. Respect
            request and response cache directives. A private, expired, evicted or differently
            keyed response cannot qualify. CONNECT stays opaque. Clients still verify each
            artifact before use. The proxy does not hold the recovery copy. */
    }
    requirement <'HL-REQ-INTAKE-INTEGRITY'> consumerVerification : SYSMOD::ExtendedRequirement {
        subject client : SoftwareIntakeLogicalArchitecture::UpdateClient;
        require constraint {
            doc /* The update client shall accept retrieved software for use only after the
                applicable source and publisher authenticity checks succeed; HTTPS retrieval
                shall retain client-to-source TLS authentication through CONNECT. */
        }
        doc Provenance /* Recovered REQ-integrity. Shared baseline package_policy.yml and
            apt-package-policy.conf.j2 configure signature, freshness and TLS defaults.
            Source-specific APT trusted=yes and DNF repository overrides can weaken them;
            test_tier_package_policy.py deliberately exercises those exceptions. Defaults do
            not establish site enforcement or every client's publisher/TLS verification. */
    }
    requirement <'HL-REQ-INTAKE-RECOVERY'> independentRecovery : SYSMOD::ExtendedRequirement {
        subject cache : SoftwareIntakeLogicalArchitecture::DisposableCache;
        require constraint {
            doc /* The disposable cache shall keep the effects of losing its rebuildable
                data isolated from the independently retained recovery supply. */
        }
        doc Status /* Recovered REQ-custody; unresolved external supply/custody and recovery
            procedure. Dedicated cache data volumes are implemented, but storage separation
            is insufficient evidence of independent recovery. No satisfaction is asserted. */
    }
    requirement <'HL-REQ-INTAKE-NOBYPASS'> noBypass : SYSMOD::ExtendedRequirement {
        subject client : SoftwareIntakeLogicalArchitecture::UpdateClient;
        require constraint {
            doc /* The update client shall be unable to retrieve external software through
                a route that bypasses the independently enforced egress policy. */
        }
        doc Status /* Recovered REQ-egress; independent deployed network enforcement and its
            binding to actual clients remain unverified. Proxy settings and Squid admission
            do not prevent direct egress. cache_proxy/tasks/firewall.yml opens proxy/VRRP
            ingress; it is not the independent no-bypass implementation. No satisfaction. */
    }
    ref part <'HL-INTAKE-OBLIGATION-PROXY'> 'Policy proxy' : SoftwareIntakeLogicalArchitecture::PolicyProxy =
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    ref part <'HL-INTAKE-OBLIGATION-CLIENT'> 'Update client' : SoftwareIntakeLogicalArchitecture::UpdateClient =
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients;
    ref part <'HL-INTAKE-OBLIGATION-CACHE'> 'Disposable cache' : SoftwareIntakeLogicalArchitecture::DisposableCache =
        HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache;
    ref part <'HL-INTAKE-OBLIGATION-NETWORK'> 'Network enforcement' : PlatformLogicalArchitecture::NetworkPolicyEnforcement =
        HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement';

    dependency <'HL-INTAKE-PROXY-OBLIGATION'> 'Admit before cache or source' from 'Policy proxy' to admittedRequests;
    dependency <'HL-INTAKE-REUSE-OBLIGATION'> 'Avoid repeat downloads' from 'Policy proxy' to avoidRepeatDownload;
    dependency <'HL-INTAKE-CLIENT-OBLIGATION'> 'Verify source and publisher' from 'Update client' to consumerVerification;
    dependency <'HL-INTAKE-CACHE-OBLIGATION'> 'Recover without cached data' from 'Disposable cache' to independentRecovery;
    dependency <'HL-INTAKE-EGRESS-OBLIGATION'> 'Use approved egress' from 'Update client' to noBypass;
    dependency <'HL-INTAKE-ENFORCEMENT-RESPONSIBILITY'> 'Independent enforcement responsibility'
        from 'Network enforcement' to noBypass;
}
