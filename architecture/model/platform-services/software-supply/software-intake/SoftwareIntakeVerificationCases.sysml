package SoftwareIntakeVerificationCases {
    private import HomelabRecoveryVerificationCases::assessFailureRestoration;
    case <'HL-INTAKE-CAPACITY-EXERCISE'> exerciseIntakeCapacity {
        subject intake : SoftwareIntakeLogicalArchitecture::IntakeService =
            HomelabLogicalArchitecture::context.homelab.'Software Intake';
        doc /* Apply the platform checks to two independent grants and state owners.
            Compare the Tier 2 cache pair with the Tier 1 publication worker. Retain the
            technical results separately from the owner and operator validation decision. */
    }
    dependency <'HL-VC-DELEGATED-CACHE'> from exerciseIntakeCapacity
        to SoftwareIntakeProductArchitecture::cacheCapacity;
    dependency <'HL-VC-DELEGATED-INTAKE'> from exerciseIntakeCapacity
        to SoftwareIntakeProductArchitecture::publicationCapacity;
    dependency <'HL-INTAKE-DELEGATION-CHECK'> from exerciseIntakeCapacity
        to PlatformVerificationCases::assessDelegation;
    dependency <'HL-INTAKE-CAPACITY-WALKTHROUGH'> from exerciseIntakeCapacity
        to PlatformVerificationCases::validateProtectedCapacity;
    dependency <'HL-VAL-CAP-PUBLISHER'> from exerciseIntakeCapacity to checkPublisherRestoration;
    dependency <'HL-VAL-CAP-CACHE'> from exerciseIntakeCapacity to assessCacheHostLoss;

    verification <'HL-VC-PUBLISHER-RETURN'> checkPublisherRestoration :
        assessFailureRestoration {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        doc WorkerTrial /* In an authorized trial establish a verified version, lose the
            sole worker and confirm that fresh publication stops. Check retained
            versions separately. Restore the authorized writer and /srv/intake
            attachment, mount and consistent discovery state from independent inputs. */
        doc WorkerReturn /* Prove a fresh accepted publication and refusal of a bad
            candidate without replacing approved content. Independently confirm the
            guest, backing, trusted inputs and repeatable recovery of the single worker.
            Compare both milestones to the applicable SLA. No alternate is claimed. */
    }
    dependency <'HL-VC-PUBLISHER-STATE'> from checkPublisherRestoration
        to SoftwareIntakeProductArchitecture::assessReferenceWorkerProvisioning;
    dependency <'HL-VC-PUBLISHER-PROBE'> from checkPublisherRestoration
        to SoftwareIntakeProductArchitecture::assessVerifiedIntakePublicationGate;

    verification def <'HL-VC-CACHE-VM-LOSS'> assessCacheVmLoss {
        subject service : SoftwareIntakeProductArchitecture::CacheService;
        objective {
            verify SoftwareIntakeRequirements::stableCacheListener;
            verify HomelabRecoveryRequirements::vmLoss;
        }
        doc Setup /* Resolve exact members, unique addresses, VIP, approved targets and
            per-failure plans. A standalone selection tests repair only. Reject one
            member with a redundancy target before deployment. */
        doc Network /* Match every NIC to external_edge. Require the active edge VNet on every
            eligible host with no extra guest tag. Check the guest address, subnet prefix,
            default route and effective resolvers. Verify the advertised VIP with its own
            prefix and resolve the service name to that address from an approved client.
            Record a direct-IP response separately. It cannot establish DNS acceptance. */
        doc Action /* In a separately authorized exercise start healthy for each trial.
            Lose each VM in turn, including the active owner and a standby. Observe the
            VIP from a client, record service return, repair the failed guest and
            requalify protection. In standalone mode restore the sole guest and VIP. */
        doc Acceptance /* No simultaneous VIP owners. Verify one owner at return,
            cold retrieval from an approved source, refusal of disallowed content
            and independent egress denial. Verify each repaired member and eligibility
            for takeover. Compare both elapsed times to the approved SLA. A listener
            check or stopping keepalived alone cannot demonstrate VM-loss recovery. */
    }
    dependency <'HL-VC-CACHE-VM-PLAN'> from assessCacheVmLoss
        to assessFailureRestoration;
    dependency <'HL-VC-CACHE-VM-CASE'> from assessCacheVmLoss
        to HomelabRecoveryVerificationCases::assessVmLoss;
    dependency <'HL-VC-CACHE-VM-REFERENCE'> from assessCacheVmLoss
        to SoftwareIntakeProductArchitecture::referenceExample;
    verification <'HL-VC-CACHE-HOST-LOSS'> assessCacheHostLoss {
        subject service : SoftwareIntakeProductArchitecture::HostSeparatedCacheService =
            SoftwareIntakeProductArchitecture::referenceExample;
        objective { verify HomelabRecoveryRequirements::separateVmHosts; }
        doc Setup /* Require a current Platform protection check for the complete
            cache group. Record the active VIP owner and the healthy standby. */
        doc Action /* With separate authorization, start healthy for each host-loss
            trial. Include owner and standby loss. At most one member may be lost.
            Prove service on the survivor through the original VIP before guest repair.
            Apply the VM-loss acceptance checks. Record the reduced protection. */
        doc Recovery /* Require quorum, confirmed fencing, a different eligible host,
            capacity, network and all original devices for restart elsewhere. With
            inaccessible local disks or no separate target, withhold restart and use
            the approved repair or rebuild path. Reconcile any replacement identity.
            Recheck rule, separation, one VIP owner and client access after moves and
            repair. Time service return and restored protection against the SLA. */
    }
    dependency <'HL-VC-CACHE-HOST-VM'> from assessCacheHostLoss to assessCacheVmLoss;
    verification <'HL-VC-CACHE-HOST-PROTECTION'> checkCacheProtection : PlatformVerificationCases::assessProtectedVmGroup {
        subject group : ProxmoxHaBehavior::KeepSeparateRule = SoftwareIntakeProductArchitecture::referenceExample.'Keep Separate';
    }
    dependency <'HL-VC-CACHE-HOST-RULE'> from assessCacheHostLoss to checkCacheProtection;
    dependency <'HL-VC-CACHE-HOST-TARGET'> from assessCacheHostLoss
        to PlatformAvailabilityScenarios::assessEligibleDestination;
    dependency <'HL-VC-CACHE-HOST-RESTART'> from assessCacheHostLoss
        to ProxmoxHaBehavior::assessFencedRestartReadback;
    doc /* Planned verification, recovered from f69366a intake cases and current executable
        implementation fixtures. No old result is inherited and no case below records a pass.
        Bind a future execution to native/implementation revisions and the newest attempt.
        Isolated HTTP fixtures do not establish deployed CONNECT, network enforcement or recovery. */

    verification def <'HL-VC-INTAKE-WITHHELD'> assessWithheldIntake {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::lowerTierOperation; }
        doc Scope /* The acquisition loss contribution only. Cover Identity on Tier 0
            and the selected publication reader on Tier 1 where commissioned. Full
            coverage requires every commissioned service and its other dependencies. */
        doc Setup /* Agree the participating services, target identities, probes and
            observation window. Establish existing state, permitted actions, attempted
            acquisition and blocked destinations. Use only separately authorized isolation. */
        doc Action /* Withhold Tier 2 from Tier 1 and both higher tiers from Tier 0.
            Test an existing identity transaction or authorized version read, service
            startup and a scoped administrative operation independently. Request a new
            download that requires the withheld route. Record all dependency calls. */
        doc Acceptance /* Each commissioned path succeeds within the agreed window
            without requiring a higher-tier input. New acquisition waits or fails without
            bypass, replacement of selected content or transfer of authority. After
            authorized rebuild, recheck both approved and denied requests, peer trust,
            consumer integrity and independent egress before restoring the route.
            Unknown observations leave the path open. No live result is asserted. */
    }
    dependency <'HL-VC-INTAKE-LOSS-CASE'> from assessWithheldIntake to SoftwareIntakeUseCases::withholdIntake;
    dependency <'HL-VC-INTAKE-LOSS-HOLD'> from assessWithheldIntake
        to SoftwareIntakeFunctionalArchitecture::'Defer new downloads';
    dependency <'HL-VC-INTAKE-LOSS-RESUME'> from assessWithheldIntake
        to SoftwareIntakeFunctionalArchitecture::'Recheck the rebuilt route';
    dependency <'HL-VC-INTAKE-LOSS-PUBLICATION'> from assessWithheldIntake
        to SoftwareIntakeProductArchitecture::assessVerifiedIntakePublicationGate;
    dependency <'HL-VC-INTAKE-RESTORE-QUALIFICATION'> from independentRecovery
        to SoftwareIntakeFunctionalArchitecture::'Check retained software';
    dependency <'HL-VC-INTAKE-RECOVER-CONTROL'> from independentRecovery
        to HomelabRecoveryVerificationCases::assessTier0Recovery;
    dependency <'HL-VC-INTAKE-RECOVER-SHARED'> from independentRecovery
        to HomelabRecoveryVerificationCases::assessTier1Recovery;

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
        objective { verify SoftwareIntakeRequirements::avoidRepeatDownload; }
        doc Setup /* Two admitted clients, one empty proxy and a recording upstream that
            serves a small public package with explicit freshness and distinct variants. */
        doc Action /* Fetch once. While fresh, repeat the same GET from the second client.
            Change a field named by Vary, then repeat that request. Count upstream requests
            and compare the payload returned to each client. */
        doc Acceptance /* One upstream request per distinct variant. Each matching repeat
            returns the original bytes with zero additional upstream requests. A different
            variant receives its own bytes. Check privacy and expiry with admittedHttpMiss,
            refusal with deniedHttpAndConnect and publisher trust with clientAuthenticity. */
        doc Method /* Isolated test. tests/test_tier_cache_policy.py, NativeCachePolicy
            test_source_policy and test_generated_policy exercise the same role template.
            To validate the operating benefit, compare upstream bytes for the same site
            update workload with cold and warm caches. Account for opaque traffic and member
            changes separately. The owner judges whether the measured savings suffice. */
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
        doc Action /* In a separately authorized exercise, remove only disposable cache copies.
            With the higher tiers excluded, qualify the selected compatible set against an
            independent required artifact list. Check absent material, mismatched target,
            revision and digest, untrusted tools, missing evidence and transitive dependencies.
            Refuse the affected restore before use in each negative case. Exercise the
            accepted recovery procedure with the complete matching set. */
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

    dependency <'HL-INTAKE-SQUID-DENIAL-CHECK'> 'Bounded source and rendered Squid policy check'
        from deniedHttpAndConnect to SoftwareIntakeProductArchitecture::SquidProxy;
    dependency <'HL-INTAKE-SQUID-REUSE-CHECK'> 'Cross-client reuse on a single warm member'
        from admittedHttpHit to SoftwareIntakeProductArchitecture::SquidProxy;
    dependency <'HL-INTAKE-SQUID-RELAY-CHECK'> 'Planned admitted relay check on selected Squid'
        from connectRelay to SoftwareIntakeProductArchitecture::SquidProxy;

    verification def <'HL-VC-BOOTSTRAP-HTTPS-CHECKOUT'> assessBootstrapRepositoryCheckout {
        subject computer : HomelabLogicalArchitecture::ManagementComputer =
            HomelabFoundationReference::'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH';
        objective {
            doc /* Assess the operator's Git checkout through the selected HTTPS Intake path.
                A successful fetch or checkout does not approve the software for execution. */
        }
        doc Method /* Planned demonstration and inspection. Take the checkout command from
            Foundation bootstrap Step 8 and qualify the effective route after Stage 1 Steps
            10–13. Use a new disposable workspace on the authorized bootstrap execution host.
            Initial scoped direct acquisition, SSH and offline bundle paths are separate. */
        doc Setup /* In the owning Tier 0 environment, identify the accepted bootstrap host
            and automation account, effective shell proxy and bypass inputs, allowed HTTPS
            repository route, approved source and its reviewed ref/revision. Obtain the expected
            object identity from the accepted review record before retrieval. Site endpoints,
            refs and trust inputs remain with their current owners. Missing accepted inputs
            leave the corresponding check pending. */
        doc Action /* Clone in the disposable workspace. Record actual CONNECT routing and
            client authentication of the source certificate and hostname. Read the resulting
            repository origin, selected ref and checked-out commit and compare them to the
            independent approval inputs. Exercise denial, transport failure and untrusted
            source TLS only in authorized isolated conditions. Do not initialize a collection
            or use the retrieved kit during the exercise. */
        doc Acceptance /* Record transport and checkout separately. The authorized checkout
            produces the reviewed commit through the accepted repository source and route.
            Denial, transport failure or failed peer authentication produces no accepted
            checkout. A source, ref or revision mismatch leaves the retrieved tree unaccepted.
            Evidence of CONNECT or valid TLS alone establishes no ref, revision or signer
            approval. Where the accepted policy requires a Git signature, retain proof of
            the selected object and signer with the independently approved trust inputs. */
        doc OpenDecision /* The current bootstrap guide does not select a signed Git commit
            or tag policy, signer authority, trust material or cryptographic verification
            procedure. Record the approved policy with the bootstrap owner before claiming
            signer assurance. No checkout or site result is recorded here. */
    }

    dependency <'HL-BOOTSTRAP-HTTPS-CHECKOUT-GOAL'> 'Assesses the operator checkout from the managed host'
        from assessBootstrapRepositoryCheckout to SoftwareIntakeUseCases::cloneRepositoryOverHttps;
    dependency <'HL-BOOTSTRAP-HTTPS-CHECKOUT-RELAY'> 'Separately checks the selected CONNECT relay'
        from assessBootstrapRepositoryCheckout to connectRelay;
    dependency <'HL-BOOTSTRAP-HTTPS-CHECKOUT-TLS'> 'Separately checks client source authentication'
        from assessBootstrapRepositoryCheckout to clientSourceTls;
    dependency <'HL-BOOTSTRAP-HTTPS-CHECKOUT-PROVENANCE'> 'Records the accepted source and actual revision'
        from assessBootstrapRepositoryCheckout
        to BootstrapProductArchitecture::'Bootstrap execution host realization'::'Versioned tool and image provenance';

    case <'HL-VAL-INTAKE'> validateSharedUpdates {
        subject intake : SoftwareIntakeLogicalArchitecture::IntakeService =
            HomelabLogicalArchitecture::context.homelab.'Software Intake';
        actor reviewer : SYSMOD::ExtendedStakeholder = HomelabConcept::owner;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Does the selected route make routine maintenance practical on the owner's
                constrained link while each client retains control of what it installs? */
        }
        doc Scenario /* Compare representative maintenance sessions with the operator. Include
            multiple clients, their actual mix of reusable responses and opaque tunnels, and
            a refusal. Record upstream traffic, completion, client checks and any manual bypass. */
        doc Decision /* Have the owner judge whether the observed benefit meets the local need
            without bypassing admission or client verification. Record the workload, comparison
            and decision. A warm-cache hit alone cannot establish that result. Planned only. */
    }
    dependency <'HL-VAL-INTAKE-SCENARIO'> from validateSharedUpdates to SoftwareIntakeUseCases::retrieveAndVerify;
    dependency <'HL-VAL-INTAKE-REUSE'> from validateSharedUpdates to admittedHttpHit;
    dependency <'HL-VAL-INTAKE-SOURCE'> from validateSharedUpdates to clientAuthenticity;
    dependency <'HL-VAL-INTAKE-REFUSAL'> from validateSharedUpdates to deniedHttpAndConnect;
}
