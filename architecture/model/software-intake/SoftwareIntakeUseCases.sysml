package SoftwareIntakeUseCases {
    use case <'HL-UC-INTAKE-WITHHELD'> withholdIntake : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective { doc /* Keep lower-tier services under their own authority while a
            failed or suspect intake path is withheld. */ }
        doc Scenario /* Withdraw the suspect route. Observe each commissioned service
            using existing state, including startup and authorized administration.
            Hold new acquisition. An existing Tier 1 publication may remain readable
            under its policy. It cannot become the sole Tier 0 recovery source. */
        doc Restore /* If restoration requires software, the approved tier writer checks
            independent inputs against the selected target and version before use.
            Refuse missing evidence, incompatible material and any required higher-tier
            call. Rebuild under scope and recheck admission before resuming retrieval. */
    }
    dependency <'HL-INTAKE-WITHHELD-REBUILD'> from withholdIntake to HomelabSystemSpecification::rebuildHigherTier;
    dependency <'HL-INTAKE-WITHHELD-MAINTENANCE'> from withholdIntake to HomelabSystemSpecification::maintainSoftware;
    dependency <'HL-INTAKE-WITHHELD-CACHE'> from withholdIntake to SoftwareIntakeRequirements::independentRecovery;
    dependency <'HL-INTAKE-WITHHELD-TRUST'> from withholdIntake to SoftwareIntakeRequirements::consumerVerification;
    use case <'HL-UC-INTAKE-RETRIEVE'> retrieveAndVerify : SYSMOD::SystemUseCase {
        subject intake : SoftwareIntakeLogicalArchitecture::IntakeService =
            HomelabLogicalArchitecture::context.homelab.'Software Intake';
        actor client : SoftwareIntakeLogicalArchitecture::UpdateClient = intake.clients;
        actor source : SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource = intake.sources;
        objective {
            doc /* Receive admitted software through the accepted route or an explicit
                denial/error. The external client retains verification and update authority. */
        }
        doc Provenance /* Recovered UC-update and its HTTP/CONNECT alternatives from f69366a.
            These are specified scenarios, not tests or executed action performances. */
        ref action <'HL-SC-HTTP-MISS'> httpMiss : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* Empty/expired cache: admit, fetch or conditionally revalidate, respect
                freshness/privacy, return content, then authenticate it at the client. */
            attribute :>> admitted = true;
            attribute :>> eligibleFreshResponse = false;
            attribute :>> sourceAvailable = true;
            attribute :>> responseDelivered = true;
            attribute :>> contentVerified = true;
        }
        ref action <'HL-SC-HTTP-HIT'> httpHit : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* A second service requests the same representation while it is fresh
                and shareable. Admit the new request independently, return the stored
                response without an upstream request and verify it at the second client. */
            attribute :>> admitted = true;
            attribute :>> eligibleFreshResponse = true;
            attribute :>> responseDelivered = true;
            attribute :>> contentVerified = true;
        }
        ref action <'HL-SC-HTTP-DENIED'> httpDenied : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* A failed client/destination/port condition denies before cache reuse
                or source access, including for a URL already warm in cache. */
            attribute :>> admitted = false;
        }
        ref action <'HL-SC-HTTP-UNAVAILABLE'> sourceUnavailable : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* Uncached/expired request with source error or refused connection:
                return retrieval failure, no usable bytes and no stale fallback. */
            attribute :>> admitted = true;
            attribute :>> eligibleFreshResponse = false;
            attribute :>> sourceAvailable = false;
            attribute :>> responseDelivered = false;
        }
        ref action <'HL-SC-HTTP-CORRUPT-MISS'> corruptMiss : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* Newly retrieved bytes fail authenticated publisher metadata; reject before use. */
            attribute :>> admitted = true;
            attribute :>> eligibleFreshResponse = false;
            attribute :>> sourceAvailable = true;
            attribute :>> responseDelivered = true;
            attribute :>> contentVerified = false;
        }
        ref action <'HL-SC-HTTP-CORRUPT-HIT'> corruptHit : SoftwareIntakeFunctionalArchitecture::HttpRetrieval {
            doc /* Cached bytes fail authenticated publisher metadata; reject before use,
                even when no new source request occurs. */
            attribute :>> admitted = true;
            attribute :>> eligibleFreshResponse = true;
            attribute :>> responseDelivered = true;
            attribute :>> contentVerified = false;
        }
        ref action <'HL-SC-CONNECT-ALLOWED'> httpsAllowed : SoftwareIntakeFunctionalArchitecture::HttpsRetrieval {
            doc /* Admitted CONNECT, successful source-authenticated client TLS and
                publisher verification. No proxy payload inspection or object-cache hit. */
            attribute :>> admitted = true;
            attribute :>> transportEstablished = true;
            attribute :>> sourceAuthenticated = true;
            attribute :>> contentVerified = true;
        }
        ref action <'HL-SC-CONNECT-DENIED'> httpsDenied : SoftwareIntakeFunctionalArchitecture::HttpsRetrieval {
            attribute :>> admitted = false;
        }
        ref action <'HL-SC-CONNECT-UNTRUSTED'> httpsUntrustedSource : SoftwareIntakeFunctionalArchitecture::HttpsRetrieval {
            attribute :>> admitted = true;
            attribute :>> transportEstablished = true;
            attribute :>> sourceAuthenticated = false;
        }
    }
    use case <'HL-UC-BOOTSTRAP-CLONE'> cloneRepositoryOverHttps : SYSMOD::SystemUseCase {
        subject computer : HomelabLogicalArchitecture::ManagementComputer =
            HomelabLogicalArchitecture::context.'Management computer';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor intake : SoftwareIntakeLogicalArchitecture::IntakeService =
            HomelabLogicalArchitecture::context.homelab.'Software Intake';
        actor source : SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource;
        objective { doc /* Obtain a local checkout from an admitted HTTPS Git source.
            A successful clone does not approve the repository revision or its artifacts. */ }
        doc Scenario /* Recovered UC-clone from f69366a Hosting.sysml. On an existing
            management/bootstrap computer, the operator selects an approved URL and shell
            proxy. Git requests CONNECT through intake, authenticates the source TLS peer,
            and reports a checkout or failure. Denial, source/transport failure or TLS failure
            stops the clone. Initial offline bootstrap is a separate path. No new managed VM
            is specified, and no real Git/TLS execution is claimed by this scenario. */
    }
    dependency <'HL-INTAKE-MAINTENANCE-SCENARIO'> from retrieveAndVerify to
        HomelabSystemSpecification::maintainSoftware;
    dependency <'HL-INTAKE-RETRIEVAL-GUARDRAIL'> from retrieveAndVerify to
        SoftwareIntakeRequirements::admittedRequests;
    dependency <'HL-INTAKE-RETRIEVAL-REUSE'> 'Conserve upstream bandwidth'
        from retrieveAndVerify to SoftwareIntakeRequirements::avoidRepeatDownload;
    dependency <'HL-BOOTSTRAP-CONNECT-SCENARIO'> from cloneRepositoryOverHttps to
        retrieveAndVerify::httpsAllowed;

    dependency <'HL-INTAKE-RETRIEVAL-CLIENT-TRUST'> 'Client checks authenticity under its approved policy'
        from retrieveAndVerify to SoftwareIntakeRequirements::consumerVerification;
}
