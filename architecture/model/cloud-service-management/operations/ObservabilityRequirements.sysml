package ObservabilityRequirements {
    requirement <'HL-REQ-OBS-COMPLETE-READ'> completeRead : SYSMOD::ExtendedRequirement {
        subject service : HomelabCapabilityArchitecture::OperationalTelemetry;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Operational telemetry shall offer a result as complete only through a reader
                authorized for the source and a path with verified coverage of the requested
                interval. Exclude every unqualified read target until catch-up is demonstrated. */
        }
    }
    dependency <'HL-OBS-READ-NEED'> from completeRead to ObservabilityUseCases::restoreReliableQueries;
    dependency <'HL-OBS-READ-VISIBILITY'> from completeRead to OperationsVisibilityRequirements::scopedVisibility;
    dependency <'HL-OBS-READ-RESTORATION'> from completeRead to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-OBS-READ-INDEPENDENCE'> from completeRead to HomelabSystemSpecification::lowerTierOperation;

    requirement <'HL-REQ-OBS-SEARCH-COPY'> restrictedCopy : SYSMOD::ExtendedRequirement {
        subject service : HomelabCapabilityArchitecture::OperationalTelemetry;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Operational telemetry shall accept a protected-log projection only with
                current source approval, approved fields and an enforced restricted destination.
                No search reader shall gain access to originals or control of their retention. */
        }
    }
    dependency <'HL-OBS-COPY-NEED'> from restrictedCopy to ObservabilityUseCases::changeSearchScope;
    dependency <'HL-OBS-COPY-VISIBILITY'> from restrictedCopy to OperationsVisibilityRequirements::scopedVisibility;
    dependency <'HL-OBS-COPY-CONTRACT'> from restrictedCopy
        to HomelabTrustAndEvidenceContracts::ApprovedEvidenceProjection;
}
