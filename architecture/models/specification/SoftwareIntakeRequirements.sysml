package SoftwareIntakeRequirements {
    doc /* Four recovered guardrails from f69366a SoftwareIntakeLogicalDesign.sysml
        (REQ-policy, REQ-integrity, REQ-custody, REQ-egress). They retain intended obligations,
        not historical satisfaction assertions or test verdicts. Current implementation sources
        below support bounded repository observations; no deployed fulfillment is asserted. */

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
    dependency <'HL-INTAKE-PROXY-OBLIGATION'> from
        SoftwareIntakeLogicalArchitecture::PolicyProxy to admittedRequests;
    dependency <'HL-INTAKE-CLIENT-OBLIGATION'> from
        SoftwareIntakeLogicalArchitecture::UpdateClient to consumerVerification;
    dependency <'HL-INTAKE-CACHE-OBLIGATION'> from
        SoftwareIntakeLogicalArchitecture::DisposableCache to independentRecovery;
    dependency <'HL-INTAKE-EGRESS-OBLIGATION'> from
        SoftwareIntakeLogicalArchitecture::UpdateClient to noBypass;
    dependency <'HL-INTAKE-ENFORCEMENT-RESPONSIBILITY'> 'Independent enforcement responsibility'
        from PlatformLogicalArchitecture::PlatformServices::'Network enforcement' to noBypass;
}
