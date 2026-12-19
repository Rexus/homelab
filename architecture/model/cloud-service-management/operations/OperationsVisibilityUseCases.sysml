package OperationsVisibilityUseCases {
    private import OperationsVisibilityFunctionalArchitecture::AssessIndependentResponse;
    private import OperationsVisibilityFunctionalArchitecture::AssessWorkloadVisibility;

    use case <'HL-UC-OPS-INDEPENDENT-RESPONSE'> respondToSilence : SYSMOD::SystemUseCase {
        subject detector : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective { doc /* Recognize lost visibility and obtain an accountable response
            while central observability and ordinary sign-on are unavailable. */ }
        ref action assessment : AssessIndependentResponse =
            OperationsVisibilityFunctionalArchitecture::checkIndependentResponse;
        doc Scenario /* Agree a monitored producer, receiving service, positive progress
            signal and freshness window. When progress is overdue but the detector is live,
            alert on the source path. If detector liveness is overdue, a separate observer
            reports that blind spot. The recipient acknowledges the incident, restores the
            affected path under its SLA and confirms new progress before closing it. */
        doc Alternatives /* A quiet source with no expected transmission gives no basis
            for an outage claim. Investigate missed heartbeats without assuming host loss.
            An unconfirmed delivery or missing acknowledgment leaves the response open. */
    }
    dependency <'HL-OPS-HEALTH-REBUILD'> from respondToSilence to HomelabSystemSpecification::rebuildHigherTier;

    use case <'HL-UC-OPS-WORKLOAD-VISIBILITY'> diagnoseWorkload : SYSMOD::SystemUseCase {
        subject telemetry : HomelabCapabilityArchitecture::OperationalTelemetry =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Operational telemetry';
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Identify and resolve a workload fault within the owner's scope. */ }
        ref action assessment : AssessWorkloadVisibility =
            OperationsVisibilityFunctionalArchitecture::checkWorkloadVisibility;
        doc Scenario /* Trace a selected source to a scoped query, account for the signal
            during a gateway outage and check the recovered result. With notifications
            selected, confirm the owner receives and acknowledges the fault and observes
            its resolution. Keep access to approved evidence projections separately scoped. */
    }
    dependency <'HL-OPS-WORKLOAD-LAB'> 'Lab example' from diagnoseWorkload
        to HomelabLabEnvironmentSpecification::useIsolatedLab;
}
