package OperationsVisibilityRequirements {
    requirement <'HL-REQ-OPS-INDEPENDENT-RESPONSE'> independentResponse : SYSMOD::ExtendedRequirement {
        subject detector : HomelabCapabilityArchitecture::IndependentHealth;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Tier 0 shall distinguish overdue progress at a monitored source from
                loss of detector liveness and deliver the applicable notice to the
                authorized recipient independently of Tier 1 and ordinary sign-on.
                Confirm operator acknowledgment and verified recovery within the
                approved restoration window for each affected path. */
        }
    }
    dependency <'HL-OPS-RESPONSE-ORIGIN'> from independentResponse to OperationsVisibilityUseCases::respondToSilence;
    dependency <'HL-OPS-RESPONSE-TIER'> from independentResponse to HomelabSystemSpecification::lowerTierOperation;
    dependency <'HL-OPS-RESPONSE-RESTORE'> from independentResponse to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-OPS-RESPONSE-VERDICT'> from independentResponse
        to OperationsVisibilityFunctionalArchitecture::IndependentResponse;

    requirement <'HL-REQ-OPS-WORKLOAD-VISIBILITY'> scopedVisibility : SYSMOD::ExtendedRequirement {
        subject telemetry : HomelabCapabilityArchitecture::OperationalTelemetry;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Tier 1 shall let the authorized owner query selected workload signals,
                deny other scopes and recover the signals within the agreed replay budget.
                A selected application alert shall reach its recipient with recorded
                acknowledgment and recovery. No query or alert grants authority over
                protected originals, independent critical alerts or retention. */
        }
    }
    dependency <'HL-OPS-VISIBILITY-ORIGIN'> from scopedVisibility to OperationsVisibilityUseCases::diagnoseWorkload;
    dependency <'HL-OPS-VISIBILITY-RESTORE'> from scopedVisibility to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-OPS-VISIBILITY-VERDICT'> from scopedVisibility
        to OperationsVisibilityFunctionalArchitecture::WorkloadVisibility;
}
