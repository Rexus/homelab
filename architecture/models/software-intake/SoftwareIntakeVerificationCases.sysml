package SoftwareIntakeVerificationCases {
    doc /* Planned verification, recovered from f69366a intake cases and current executable
        implementation fixtures. No old result is inherited and no case below records a pass.
        Bind a future execution to native/implementation revisions and the newest attempt.
        Isolated HTTP fixtures do not establish deployed CONNECT, network enforcement or recovery. */

    verification def <'HL-VC-INTAKE-MISS'> admittedHttpMiss {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        objective { doc /* Assess the specified HTTP miss/revalidation behavior. This is
            scenario coverage, not verification of the deny-failed-policy guardrail. */ }
        doc Setup /* Admitted client/source/port, empty cache and then an expired entry. */
        doc Action /* Request each variant while counting origin contacts and observing cache policy. */
        doc Acceptance /* Each missing/expired variant fetches or conditionally revalidates at
            the source; privacy/freshness rules remain effective. No source failure serves stale bytes. */
        doc Method /* Test. Candidate binding: test_tier_cache_policy.py and test_tier_intake_product.py. */
    }
    verification def <'HL-VC-INTAKE-HIT'> admittedHttpHit {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        objective { doc /* Assess eligible fresh HTTP reuse. Admission denial has its
            own case; successful cache reuse does not prove that guardrail. */ }
        doc Setup /* Admitted request with an eligible fresh cached response and recording origin. */
        doc Action /* Repeat the request and count origin requests. */
        doc Acceptance /* The admitted fresh response is returned with zero new origin requests. */
        doc Method /* Test. Candidate binding: test_tier_cache_policy.py warm-cache variants. */
    }
    verification def <'HL-VC-INTAKE-DENIAL'> deniedHttpAndConnect {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        objective { verify SoftwareIntakeRequirements::admittedRequests; }
        doc Setup /* Recording source and a warm HTTP object. Vary client, destination and port
            independently, including forbidden CONNECT, literal/local/link-local destinations. */
        doc Action /* Issue each disallowed HTTP/CONNECT request. */
        doc Acceptance /* Every request is denied; no source request/connection or cached payload
            is returned. Denied CONNECT tests do not establish successful tunnel forwarding. */
        doc Method /* Test. Candidate binding: NativeCachePolicy in test_tier_cache_policy.py. */
    }
    verification def <'HL-VC-INTAKE-FAILURE'> sourceFailure {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        objective { doc /* Assess source-failure behavior without stale fallback; this
            does not verify the separate admission-denial requirement. */ }
        doc Setup /* Admitted uncached and expired requests; source returns an error or refuses TCP. */
        doc Action /* Retrieve both variants and observe delivered bytes and client checks. */
        doc Acceptance /* Retrieval fails, no usable content or expired fallback is returned,
            and the client performs no content-verification operation on absent bytes. */
        doc Method /* Test. Candidate binding: NativeIntakeScenarios in test_tier_intake_product.py. */
    }
    verification def <'HL-VC-INTAKE-CONTENT'> clientAuthenticity {
        subject client : SoftwareIntakeLogicalArchitecture::UpdateClient;
        objective { verify SoftwareIntakeRequirements::consumerVerification; }
        doc Setup /* Declared publisher/source trust policy and valid, untrusted, expired and
            altered package metadata/content; fresh-cache and source-retrieval variants. */
        doc Action /* Retrieve and attempt client verification, including altered fresh-cache bytes. */
        doc Acceptance /* Valid content passes applicable checks; each invalid case is rejected
            before use unless that exact exception was explicitly accepted in the declared policy.
            A corrupt cache hit causes no origin request and still fails client verification. */
        doc Method /* Test. Candidate bindings: tests/test_tier_intake_product.py and tests/test_tier_package_policy.py.
            Their APT/DNF source-override variants demonstrate limits, not blanket enforcement. */
    }
    verification def <'HL-VC-INTAKE-CONNECT'> connectRelay {
        subject proxy : SoftwareIntakeLogicalArchitecture::PolicyProxy;
        objective { doc /* Assess successful CONNECT relay and payload boundaries.
            Admission denial and client authenticity have separate cases. */ }
        doc Setup /* Deployed admitted client/source/port and recording proxy/source. Not executed. */
        doc Action /* Establish CONNECT and retrieve a known HTTPS object. */
        doc Acceptance /* The source connection and encrypted relay succeed; the proxy neither
            decrypts nor object-caches that TLS payload. Successful relay needs its own evidence. */
        doc Method /* Test on an authorized site route; isolated denied-CONNECT fixtures are insufficient. */
    }
    verification def <'HL-VC-INTAKE-SOURCE-TLS'> clientSourceTls {
        subject client : SoftwareIntakeLogicalArchitecture::UpdateClient;
        objective { verify SoftwareIntakeRequirements::consumerVerification; }
        doc Setup /* Accepted CONNECT route and valid, untrusted and wrong-hostname HTTPS peers. */
        doc Action /* Retrieve through the tunnel and inspect client TLS/publisher verification. */
        doc Acceptance /* Valid source and content pass their applicable checks; untrusted
            certificate, wrong hostname or invalid publisher trust is rejected before use. */
        doc Method /* Test on an authorized route. No site TLS result is claimed here. */
    }
    verification def <'HL-VC-INTAKE-RECOVERY'> independentRecovery {
        subject cache : SoftwareIntakeLogicalArchitecture::DisposableCache;
        objective { verify SoftwareIntakeRequirements::independentRecovery; }
        doc Setup /* Disposable test cache and independently retained recovery supply with
            recorded contents and an agreed recovery procedure. Missing supply/procedure blocks it. */
        doc Action /* In a separately authorized exercise, remove only disposable cache copies
            and execute recovery using the retained supply. */
        doc Acceptance /* Independent supply is unchanged and the agreed recovery completes
            without the deleted cache data. Dedicated cache volumes alone do not satisfy this. */
        doc Method /* Demonstration. Unexecuted; independent supply/custody binding remains open. */
    }
    verification def <'HL-VC-INTAKE-NOBYPASS'> independentEgress {
        subject client : SoftwareIntakeLogicalArchitecture::UpdateClient;
        objective { verify SoftwareIntakeRequirements::noBypass; }
        doc Setup /* Authorized site client, accepted route, independent network enforcement
            and recording external source. Missing network/client binding blocks this case. */
        doc Action /* Attempt direct external retrieval while bypassing the accepted route. */
        doc Acceptance /* Independent enforcement denies bypass and no software is retrieved.
            Proxy ACLs, environment variables and a failed DNS lookup alone are insufficient. */
        doc Method /* Site test. Unexecuted; not covered by the isolated proxy fixtures. */
    }
    dependency <'HL-VC-MISS-SCENARIO'> from admittedHttpMiss to
        SoftwareIntakeUseCases::retrieveAndVerify::httpMiss;
    dependency <'HL-VC-HIT-SCENARIO'> from admittedHttpHit to
        SoftwareIntakeUseCases::retrieveAndVerify::httpHit;
    dependency <'HL-VC-HTTP-DENIAL-SCENARIO'> from deniedHttpAndConnect to
        SoftwareIntakeUseCases::retrieveAndVerify::httpDenied;
    dependency <'HL-VC-CONNECT-DENIAL-SCENARIO'> from deniedHttpAndConnect to
        SoftwareIntakeUseCases::retrieveAndVerify::httpsDenied;
    dependency <'HL-VC-FAILURE-SCENARIO'> from sourceFailure to
        SoftwareIntakeUseCases::retrieveAndVerify::sourceUnavailable;
    dependency <'HL-VC-CORRUPT-MISS-SCENARIO'> from clientAuthenticity to
        SoftwareIntakeUseCases::retrieveAndVerify::corruptMiss;
    dependency <'HL-VC-CORRUPT-HIT-SCENARIO'> from clientAuthenticity to
        SoftwareIntakeUseCases::retrieveAndVerify::corruptHit;
    dependency <'HL-VC-CONNECT-SCENARIO'> from connectRelay to
        SoftwareIntakeUseCases::retrieveAndVerify::httpsAllowed;
    dependency <'HL-VC-TLS-SCENARIO'> from clientSourceTls to
        SoftwareIntakeUseCases::retrieveAndVerify::httpsUntrustedSource;
}
