package ObservabilityVerificationCases {
    private import ObservabilityLogicalArchitecture::telemetry;
    private import HomelabCapabilityArchitecture::OperationalTelemetry;
    private import HomelabLogicalArchitecture::context;

    verification <'HL-VC-OBS-RESTORE-READS'> assessQueryRecovery {
        subject service : OperationalTelemetry = telemetry;
        ref action assessment : ObservabilityFunctionalArchitecture::AssessReadWindow =
            ObservabilityFunctionalArchitecture::assessReadWindow;
        objective { verify ObservabilityRequirements::completeRead; }
        doc Setup /* Bind one deployed profile, an enrolled source, two reader scopes,
            a known signal sequence, clock, query interval and one reviewed read set.
            Record owner, SLA, restoration plan and accepted data policy for each store. */
        doc Method /* In an authorized exercise interrupt one write path, then recover
            a reachable but lagging member. Keep it excluded. Test a missing interior
            sample, partial index or wrong source in addition to late and early bounds.
            Confirm scoped API denials. Verify the queue replay and per-copy coverage,
            then authorize routing and repeat the queries through the effective endpoints. */
        doc Acceptance /* Withhold complete results for every unqualified target. Record
            coverage before and after each change. Recover selected state on a clean target
            or demonstrate the accepted rebuild path, including any lost interval.
            Preserve separate service and protection times and all missed deadlines.
            During central loss check independent target alerts and detector loss outside
            ordinary sign-on. Each profile needs its own exercise. */
        doc Binding /* Stage 8 step 15 and docs/operations/06-resilience/observability.md.
            Check Kubernetes claims, read membership, search quorum and dashboard state
            against the applied revision. A Grafana database backup cannot recover
            metric history or an index. OperationsVisibilityProbe.sysml exercises only
            decision predicates. Plans, fixtures and role preflight leave site evidence open. */
    }
    dependency <'HL-OBS-VERIFY-ROUTING'> from assessQueryRecovery
        to ObservabilityDeploymentProfiles::assessObservabilityProfile;
    dependency <'HL-OBS-VERIFY-QUERY'> from assessQueryRecovery
        to OperationsVisibilityVerificationCases::assessWorkloadVisibility;
    dependency <'HL-OBS-VERIFY-INDEPENDENCE'> from assessQueryRecovery
        to OperationsVisibilityVerificationCases::assessIndependentResponse;
    dependency <'HL-OBS-VERIFY-RESTORATION'> from assessQueryRecovery
        to HomelabRecoveryVerificationCases::assessFailureRestoration;

    verification <'HL-VC-OBS-RESTRICTED-COPY'> assessSearchScope {
        subject service : OperationalTelemetry = telemetry;
        ref action assessment : ObservabilityFunctionalArchitecture::AssessProjection =
            ObservabilityFunctionalArchitecture::assessProjection;
        objective { verify ObservabilityRequirements::restrictedCopy; }
        doc Method /* Start disabled. For Stage 8 step 14b enroll one authorized source
            with distinguishable allowed and excluded fields. Check exporter identity,
            TLS admission, destination enforcement and direct API policy. Attempt an
            unapproved field and a different index. Withdraw approval and repeat admission. */
        doc Acceptance /* Require only the approved records in the restricted index.
            Confirm no intake after withdrawal, no reverse archive access and no mutation
            of originals or retention when rebuilding a disposable search index.
            An unselected integration needs demonstrated denial and gives no positive
            export verdict. A missing check leaves the selected scope open. */
    }
    dependency <'HL-OBS-VERIFY-AUTHORITY'> from assessSearchScope
        to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
    dependency <'HL-OBS-VERIFY-EXPORT'> from assessSearchScope
        to ObservabilityProductArchitecture::'Approved Tier 0 telemetry exports';

    case <'HL-VAL-OBS-READS'> validateQueryUse {
        subject service : OperationalTelemetry = telemetry;
        actor operator : HomelabLogicalArchitecture::Administrator = context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner distinguish a real absence of events from a coverage
                gap, and can the operator safely select the next recovery action? */
        }
        doc Decision /* Show an interrupted read, recovered history and a redacted
            record. Have the owner explain what each result establishes and identify
            where to request original evidence. Have the operator justify re-admission
            or continued exclusion. Record both judgments and unresolved needs apart
            from the technical findings. */
    }
    dependency <'HL-OBS-VALIDATE-QUERY'> from validateQueryUse to ObservabilityUseCases::restoreReliableQueries;
    dependency <'HL-OBS-VALIDATE-SCOPE'> from validateQueryUse to ObservabilityUseCases::changeSearchScope;
    dependency <'HL-OBS-VALIDATE-COVERAGE'> from validateQueryUse to assessQueryRecovery;
    dependency <'HL-OBS-VALIDATE-AUTHORITY'> from validateQueryUse to assessSearchScope;
}
