package OperationsVisibilityVerificationCases {
    verification <'HL-VC-OPS-INDEPENDENT-RESPONSE'> assessIndependentResponse {
        subject detector : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health';
        ref part producer[0..1] : ProtectedLogProducerRealization::IssuerJournalProducer =
            ProtectedLogProducerRealization::'Authenticated producer and reader paths'.'ca-1-os';
        ref part receiver : IndependentOperationsProductArchitecture::SyslogNgReceiver =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'log-1 (syslog-ng)';
        ref action assessment : OperationsVisibilityFunctionalArchitecture::AssessIndependentResponse =
            OperationsVisibilityFunctionalArchitecture::checkIndependentResponse;
        objective { verify OperationsVisibilityRequirements::independentResponse; }
        doc Setup /* In an authorized isolated run enroll the issuer OS stream. Confirm
            source identity and fresh progress at the receiver before starting. Agree
            source and heartbeat windows separately. Confirm independent credentials,
            delivery route, named recipient and the plan for each affected service. */
        doc Method /* Without Tier 1 or ordinary sign-on, let an expected source marker
            expire while the detector remains healthy. Separately lose the detector,
            then the heartbeat transport. Require the external observer to report lost
            liveness in each case. Test delivery failure and withheld acknowledgment.
            Do not attribute an unobserved event to a specific failing component. */
        doc Acceptance /* Record matched notice, recipient delivery, acknowledgment and
            recovery for each incident. Verify new receiver progress or a new heartbeat
            and a working target check, as applicable. Preserve each missed deadline.
            A green monitor, an archive timer or an empty queue cannot prove receipt.
            The synthetic decision cases in tests/fixtures/OperationsVisibilityProbe.sysml
            establish no actual alert delivery, service recovery or write durability. */
    }
    dependency <'HL-OPS-RESPONSE-NOTICE'> from assessIndependentResponse
        to HomelabTrustAndEvidenceVerification::assessIndependentHealthNotification;
    dependency <'HL-OPS-RESPONSE-ENROLLMENT'> from assessIndependentResponse
        to HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff;
    dependency <'HL-OPS-RESPONSE-SLA'> from assessIndependentResponse
        to HomelabRecoveryVerificationCases::assessFailureRestoration;

    verification <'HL-VC-OPS-WORKLOAD-VISIBILITY'> assessWorkloadVisibility {
        subject telemetry : HomelabCapabilityArchitecture::OperationalTelemetry =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry';
        ref part source : ObservabilityProductArchitecture::LabTelemetryPlacement =
            ObservabilityProductArchitecture::'Lab scoped telemetry export';
        ref action assessment : OperationsVisibilityFunctionalArchitecture::AssessWorkloadVisibility =
            OperationsVisibilityFunctionalArchitecture::checkWorkloadVisibility;
        objective { verify OperationsVisibilityRequirements::scopedVisibility; }
        doc Method /* Select the Services KaaS reference and the Lab producer. Correlate
            a unique signal through the queue and gateway to an authorized result.
            Reject a foreign scope. Verify replay after a bounded gateway interruption.
            Check only the approved evidence fields on a separately enrolled projection.
            Deny the reader access to originals and retention control. */
        doc Acceptance /* Keep signal identity, reader decision, measured replay and
            query result. For a selected application alert additionally verify delivery,
            acknowledgment and clearance against the same incident. Without a selected
            route, report query coverage only. A dedicated VM route needs its own run. */
    }
    dependency <'HL-OPS-VISIBILITY-TRANSPORT'> from assessWorkloadVisibility
        to ObservabilityProductArchitecture::assessScopedWorkloadHandoff;
    dependency <'HL-OPS-VISIBILITY-PROFILE'> from assessWorkloadVisibility
        to ObservabilityDeploymentProfiles::assessObservabilityProfile;
    dependency <'HL-OPS-VISIBILITY-AUTHORITY'> from assessWorkloadVisibility
        to HomelabTrustAndEvidenceVerification::assessEvidenceAuthority;
    dependency <'HL-OPS-VISIBILITY-SLA'> from assessWorkloadVisibility
        to HomelabRecoveryVerificationCases::assessFailureRestoration;

    case <'HL-VAL-OPS-VISIBILITY'> validateOperationsVisibility {
        subject operations : HomelabCapabilityArchitecture::OperationsAndRecovery =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can each role determine what is known, who responds, when to
                escalate and whether the affected service has recovered? */
        }
        doc Decision /* Present source silence, a lost detector and a delayed Lab signal.
            Ask the operator to identify the independent response path without central
            sign-on. Ask the owner to distinguish a recovered query from a delivered
            alert and an approved copy from an original. Retain each role's judgment,
            evidence and unresolved needs separately from technical verdicts. */
    }
    dependency <'HL-OPS-VAL-HEALTH'> from validateOperationsVisibility to assessIndependentResponse;
    dependency <'HL-OPS-VAL-WORKLOAD'> from validateOperationsVisibility to assessWorkloadVisibility;
    dependency <'HL-OPS-VAL-INTENT'> from validateOperationsVisibility to OperationsVisibilityUseCases::respondToSilence;
    dependency <'HL-OPS-VAL-SCOPE'> from validateOperationsVisibility to OperationsVisibilityUseCases::diagnoseWorkload;
}
