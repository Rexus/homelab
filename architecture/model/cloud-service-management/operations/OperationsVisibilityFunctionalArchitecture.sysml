package OperationsVisibilityFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

    constraint def <'HL-OPS-CLASSIFY-SILENCE'> ClassifySilence {
        in attribute sourceOverdue : Boolean;
        in attribute detectorOverdue : Boolean;
        in attribute sourceAlert : Boolean;
        in attribute missedHeartbeat : Boolean;
        doc /* One observation window. Losing the detector invalidates a new conclusion
            about the source. Keep earlier independent source findings in their own windows.
            A missed heartbeat leaves the cause open, including a delivery path failure. */
        missedHeartbeat == detectorOverdue and
            sourceAlert == (sourceOverdue and not detectorOverdue)
    }

    constraint def <'HL-OPS-INDEPENDENT-RESPONSE'> IndependentResponse {
        in attribute sourceOverdue : Boolean;
        in attribute detectorOverdue : Boolean;
        in attribute sourceAlert : Boolean;
        in attribute missedHeartbeat : Boolean;
        in attribute tierOneUnavailable : Boolean;
        in attribute ssoUnavailable : Boolean;
        in attribute independentRoute : Boolean;
        in attribute delivered : Boolean;
        in attribute acknowledged : Boolean;
        in attribute recovered : Boolean;
        in attribute elapsedSeconds : Integer;
        in attribute deadlineSeconds : Integer;
        doc /* This case requires a fault during simultaneous loss of ordinary telemetry and
            sign-on. Use the affected service's approved clock and accountable owner. Test
            source and detector separately. The route includes the observer, credentials,
            delivery and operator access. Check actual transitive dependencies separately. */
        ClassifySilence(sourceOverdue, detectorOverdue, sourceAlert, missedHeartbeat) and
            (sourceAlert or missedHeartbeat) and tierOneUnavailable and ssoUnavailable and
            independentRoute and delivered and acknowledged and recovered and
            elapsedSeconds >= 0 and elapsedSeconds <= deadlineSeconds
    }

    constraint def <'HL-OPS-WORKLOAD-VISIBILITY'> WorkloadVisibility {
        in attribute signalMatched : Boolean;
        in attribute scopedQuery : Boolean;
        in attribute crossScopeDenied : Boolean;
        in attribute replayVerified : Boolean;
        in attribute notificationSelected : Boolean;
        in attribute delivered : Boolean;
        in attribute acknowledged : Boolean;
        in attribute recovered : Boolean;
        doc /* Check one enrolled workload after interrupted export. The owner selects the
            notification obligation before the run. Without it this qualifies only the
            query and recovery path. An operator acknowledgment conveys no audit authority. */
        signalMatched and scopedQuery and crossScopeDenied and replayVerified and
            (not notificationSelected or (delivered and acknowledged and recovered))
    }

    action def <'HL-FN-OPS-FRESHNESS'> CheckExpectedProgress {
        in attribute ageSeconds : Integer;
        in attribute allowedSeconds : Integer;
        in attribute identityAndClockVerified : Boolean;
        out attribute usable : Boolean = identityAndClockVerified and ageSeconds >= 0 and allowedSeconds >= 0;
        out attribute overdue : Boolean = usable and ageSeconds > allowedSeconds;
        doc /* One commissioned periodic source, using the last verified progress time
            and the inclusive age limit for this watch. An unverified clock or missing
            baseline leaves the finding unusable. */
    }

    action def <'HL-FN-OPS-HEALTH'> AssessIndependentResponse {
        in item plan : HomelabRecoveryRequirements::FailureRestorationPlan;
        in attribute planApproved : Boolean;
        action sourceProgress : CheckExpectedProgress;
        action detectorLiveness : CheckExpectedProgress;
        in attribute sourceAlert : Boolean;
        in attribute missedHeartbeat : Boolean;
        in attribute tierOneUnavailable : Boolean;
        in attribute ssoUnavailable : Boolean;
        in attribute independentRoute : Boolean;
        in attribute delivered : Boolean;
        in attribute acknowledged : Boolean;
        in attribute recovered : Boolean;
        in attribute elapsedSeconds : Integer;
        attribute deadlineSeconds : Integer = plan.sla.protectionDeadlineSeconds;
        out attribute passed : Boolean = HomelabRecoveryRequirements::PlanReady(planApproved, plan) and
            detectorLiveness.usable and (detectorLiveness.overdue or sourceProgress.usable) and
            IndependentResponse(sourceProgress.overdue, detectorLiveness.overdue,
                sourceAlert, missedHeartbeat, tierOneUnavailable, ssoUnavailable, independentRoute,
                delivered, acknowledged, recovered, elapsedSeconds, deadlineSeconds);
        doc /* Compare last expected receiver progress with its approved freshness window.
            Compare detector liveness independently against the observer's own deadline.
            Confirm the correct recipient, acknowledgment and restored positive progress
            in the same incident. Time full coverage here. The common restoration
            assessment retains both service and protection milestones and prior misses.
            Unknown inputs leave the assessment open. */
    }
    action <'HL-FN-OPS-CHECK-ALERT'> checkIndependentResponse : AssessIndependentResponse;

    action def <'HL-FN-OPS-WORKLOAD'> AssessWorkloadVisibility {
        in attribute signalMatched : Boolean;
        in attribute scopedQuery : Boolean;
        in attribute crossScopeDenied : Boolean;
        in attribute replayVerified : Boolean;
        in attribute notificationSelected : Boolean;
        in attribute delivered : Boolean;
        in attribute acknowledged : Boolean;
        in attribute recovered : Boolean;
        out attribute passed : Boolean = WorkloadVisibility(signalMatched, scopedQuery,
            crossScopeDenied, replayVerified, notificationSelected, delivered, acknowledged, recovered);
        doc /* Correlate an authorized emission with the signal returned by the permitted
            query, check the denied reader and compare the replay with the agreed loss
            budget. If selected, follow the alert through acknowledgment and clearance. */
    }
    action <'HL-FN-OPS-CHECK-SIGNAL'> checkWorkloadVisibility : AssessWorkloadVisibility;
}
