package CryptographicTrustVerificationCases {
    private import HomelabRecoveryVerificationCases::assessFailureRestoration;

    verification def <'HL-VC-TRUST-ISSUER-READINESS'> assessIssuerReadiness {
        subject authority : HomelabCapabilityArchitecture::CertificateIssuance =
            CryptographicTrustLogicalArchitecture::issuer;
        objective { verify CryptographicTrustRequirements::independentIssuer; }
        doc Setup /* Planned inspection and separately authorized isolated trial. Trace
            ca-1 from the Tier 0 foundation inputs to a small Debian full clone with an
            approved template containing the QEMU guest agent. Check fresh virtual TPM
            state and a working guest agent channel. Verify static addressing on the
            prepared crypto VNet without a guest tag.
            Check explicit local boot and data disks, data mount UUID and database bind
            at /var/lib/mysql. Compare planned identities with actual provider and guest
            observations. Starter values alone establish no such observations. */
        doc Activation /* Verify the accepted infrastructure return, provider key and
            separate root custody. Restart without later services or higher tiers using
            independent administration, resolution and time. Recover the early journal
            and audit records. Exercise approved software and hardware examples in
            separate trials. Review only the selected provider at a particular site.
            Withhold the return or findings, substitute a sibling chain, issuer, provider
            or key, use empty fingerprints and withdraw each required finding in turn.
            Each adverse case must block release. */
        doc Acceptance /* Record readiness separately from the authorized enrollment,
            refusal, pending completion and independent peer verification results.
            Retain early records through evidence handoff. Require independent receipt
            evidence where applicable. A single local issuer gives no automatic failover
            or proof of acknowledged write durability. Record missing coverage explicitly. */
    }
    dependency <'HL-VC-TRUST-READINESS-SOLUTION'> from assessIssuerReadiness
        to CryptographicTrustProductArchitecture::'Certificate authority solution'::'OpenXPKI issuer';
    dependency <'HL-VC-TRUST-READINESS-GUEST'> from assessIssuerReadiness
        to HomelabIssuerProductArchitecture::'Infrastructure issuer reference'::'ca-1';
    dependency <'HL-VC-TRUST-READINESS-CLONE'> 'Image and clone' from assessIssuerReadiness
        to HomelabIssuerProductArchitecture::checkIssuerClone;
    dependency <'HL-VC-TRUST-READINESS-HANDOFF'> 'Guest checks' from assessIssuerReadiness
        to PlatformVerificationCases::assessGuestHandoff;
    dependency <'HL-VC-TRUST-READINESS-DECISION'> 'Check key, custody and startup' from assessIssuerReadiness
        to CryptographicTrustFunctionalArchitecture::assessActivation;
    dependency <'HL-VC-TRUST-READINESS-CHAIN'> 'Check the exact client path' from assessIssuerReadiness
        to HomelabInfrastructureTrustChain::assessInfrastructureTrustPath;
    dependency <'HL-VC-TRUST-READINESS-USE'> 'Service use' from assessIssuerReadiness
        to CryptographicTrustUseCases::useInfrastructureTrust;
    dependency <'HL-VC-TRUST-READINESS-WRITES'> from assessIssuerReadiness
        to HomelabControlWriteCoverage::'OpenXPKI issuer state';
    dependency <'HL-VC-TRUST-READINESS-RECEIPT'> from assessIssuerReadiness
        to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;
    dependency <'HL-VC-TRUST-READINESS-EVIDENCE'> 'Reconcile retained first issuer records'
        from HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff to assessIssuerReadiness;

    verification <'HL-VC-TRUST-ISSUER-RETURN'> checkIssuerRestoration :
        assessFailureRestoration {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        doc /* Plan each loss of the issuer guest, its data or signing provider with
            the responsible owner. In an authorized isolated recovery, check original
            serial and revocation history, writer exclusion and key access before release.
            Time service return at the first qualifying enrollment and applicable publication probes.
            Requalify the selected guest, custody, recovery set and repeatable recovery
            against the protection deadline. Use the same approved start event for both.
            Existing TLS sessions may continue while issuance is down. */
    }
    dependency <'HL-VC-TRUST-READINESS-SLA'> 'Time both milestones' from assessIssuerReadiness to checkIssuerRestoration;
    dependency <'HL-VC-TRUST-READINESS-RESTORE'> 'Original state' from checkIssuerRestoration
        to HomelabIssuerProductArchitecture::assessOriginalIssuerRecovery;
    dependency <'HL-VC-TRUST-READINESS-RECHECK'> from checkIssuerRestoration
        to CryptographicTrustFunctionalArchitecture::AssessIssuerActivation;

    case <'HL-VAL-TRUST-ISSUER-HANDOFF'> validateIssuerHandoff {
        subject authority : HomelabCapabilityArchitecture::CertificateIssuance =
            CryptographicTrustLogicalArchitecture::issuer;
        actor reviewer : SYSMOD::ExtendedStakeholder = HomelabConcept::owner;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the administrator commission, use and regain control of the same
                issuer while the root is offline and later services are unavailable? */
        }
        doc Decision /* Walk the approved, interrupted and recovered paths with the owner.
            Ask the administrator to identify what may leave custody, which pending work
            must wait and when the recovered writer may resume. Ask the owner to accept
            or reject the operating procedure, dependencies and recovery limits. Record
            that decision and any conditions separately from technical verdicts. */
    }
    dependency <'HL-VAL-TRUST-COMMISSION'> from validateIssuerHandoff to CryptographicTrustUseCases::commissionIssuer;
    dependency <'HL-VAL-TRUST-RECOVER'> from validateIssuerHandoff to CryptographicTrustUseCases::recoverIssuer;
    dependency <'HL-VAL-TRUST-READINESS'> from validateIssuerHandoff to assessIssuerReadiness;

    verification def <'HL-VC-TRUST-LEAF-LIFECYCLE'> assessLeafLifecycle {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify CryptographicTrustRequirements::leafLifecycle; }
        doc Method /* Planned controlled trial per consuming profile. For the service
            endpoint trace initial enrollment and renewal through distinct operations,
            exact approved requests, local key matches and real peer observations.
            Retry a pending commit without a second signing. Reject broader names,
            another predecessor, a reused operation, missing prior history and a
            failed cutover. Repeat on the logging producer through its own approval
            and bundle installation path. Keep independent verdicts for each client. */
        doc Withdrawal /* Check expiry and suspected compromise while renewal is
            blocked. Retain only a still-qualified prior identity. Revoke the approved
            serial and verify the same signed issuer CRL at the client. Substitute a
            different list, serial, issuer or test peer. Repeat with stale publication
            and a client ignoring the CRL. None may establish enforcement. Demonstrate
            rejection for revocation with an otherwise valid target and a working
            unrevoked control. Preserve the revocation throughout delivery repair. */
    }
    dependency <'HL-VC-CERT-RENEW'> from assessLeafLifecycle to CryptographicTrustFunctionalArchitecture::assessLeafChange;
    dependency <'HL-VC-CERT-REVOKE'> from assessLeafLifecycle
        to CryptographicTrustProductArchitecture::'Certificate lifecycle'::checkRevocation;
    dependency <'HL-VC-CERT-PATH'> from assessLeafLifecycle
        to HomelabInfrastructureTrustChain::assessInfrastructureTrustPath;
    dependency <'HL-VC-CERT-LOG'> from assessLeafLifecycle
        to HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff;
    dependency <'HL-CERT-LOG-WORKFLOW'> from CryptographicTrustProductArchitecture::'Certificate lifecycle'::'Logging producer'
        to HomelabCertificateEnrollment::loggingHandoff;

    verification def <'HL-VC-TRUST-RECEIPTS'> assessIssuerReceipts {
        subject authority : HomelabCapabilityArchitecture::CertificateIssuance =
            CryptographicTrustLogicalArchitecture::issuer;
        objective { verify CryptographicTrustRequirements::issuerReceipts; }
        doc Method /* Planned. Enumerate enrollment, renewal, revocation, recovery,
            administrative APIs and direct downloads independently. Verify each
            selected route and refusal of alternate writers and bypasses. Observe
            rollback before commit, then recover after commit and a lost reply.
            Require one owner mutation and its original event in one transaction.
            Match realm, issuing generation, workflow, serial, leaf and exact bytes.
            Reject a changed field, stale witness, replayed reply or changed status.
            Verify a fresh independent receipt before owner success or release.
            Reconcile without repeating signing, release or revocation. Confirm
            denial through CRL_ISSUANCE_PENDING and REVOKED, including a repeated
            request during a receipt outage. Check continued CRL publication and
            independently challenge the exact leaf at the enforcing client. */
        doc Validation /* Have the operator resolve an uncertain workflow without
            repeating it and show how clients reject the original. Record the owner's
            decision separately. A client enrollment exercise leaves issuer coverage open. */
    }
    dependency from assessIssuerReceipts to assessLeafLifecycle;
    dependency from assessIssuerReceipts to CryptographicTrustProductArchitecture::issuerOperations::trial;
    dependency from validateLeafLifecycle to assessIssuerReceipts;
    dependency from assessIssuerReceipts to ProtectedLoggingVerificationCases::assessSensitiveOperations;

    verification def <'HL-VC-TRUST-EVENTS'> assessIssuerEvents {
        subject authority : HomelabCapabilityArchitecture::CertificateIssuance =
            CryptographicTrustLogicalArchitecture::issuer;
        objective { verify CryptographicTrustRequirements::issuerEvents; }
        doc Method /* Planned. Select issuance, renewal and revocation outcomes from
            independent workflow history. Include refusal and pending decisions. Match
            each approved event ID, disposition, timestamp and application message to the
            original retained on log-1. Confirm the installed OpenXPKI audit appender,
            enrolled ca-1-audit origin and authorized receiver scope. Witness any mapping
            from native records. Preserve the early local handoff and replay findings. */
        doc Acceptance /* Withhold coverage for a journal substitute, ambiguous mapping,
            changed message, missing or repeated event, wrong stream or exposed secret.
            Recover the same pending request without signing again. Verify delivery,
            client rejection and any required durable receipt under their own cases. */
    }
    dependency <'HL-VC-TRUST-EVENT-FUNCTION'> from assessIssuerEvents
        to CryptographicTrustFunctionalArchitecture::reviewIssuerEvents;
    dependency <'HL-VC-TRUST-EVENT-LIFECYCLE'> from assessIssuerEvents to assessLeafLifecycle;
    dependency <'HL-VC-TRUST-EVENT-SOURCE'> from assessIssuerEvents to ProtectedLoggingVerificationCases::assessProducerContinuity;
    dependency <'HL-VC-TRUST-EVENT-EARLY'> from assessIssuerEvents to ProtectedLoggingVerificationCases::assessProtectedHandoff;
    dependency <'HL-VAL-TRUST-EVENTS'> from validateLeafLifecycle to assessIssuerEvents;

    case <'HL-VAL-TRUST-LEAF-LIFECYCLE'> validateLeafLifecycle {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = HomelabLogicalArchitecture::context.'Service owners';
        actor operator : HomelabLogicalArchitecture::Administrator = HomelabLogicalArchitecture::context.Administrators;
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the service owner and operator decide when to keep serving,
                withdraw an unsafe identity and return under a verified replacement? */
        }
        doc Decision /* Walk an interrupted renewal near expiry and a compromise with
            delayed publication. Identify each affected client, the safe stopping point
            and the evidence needed to resume. Ask the operator to locate the original
            and explain what a pending decision leaves open. Record owner acceptance
            or rejection of the interruption and recovery procedure separately from
            the technical trial. */
    }
    dependency <'HL-VAL-CERT-SCENARIO'> from validateLeafLifecycle to CryptographicTrustUseCases::replaceOrWithdrawLeaf;
    dependency <'HL-VAL-CERT-TRIAL'> from validateLeafLifecycle to assessLeafLifecycle;
}
