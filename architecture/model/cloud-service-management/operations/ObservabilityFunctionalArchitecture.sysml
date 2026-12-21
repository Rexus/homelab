package ObservabilityFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

    constraint def <'HL-OBS-READ-ALLOWED'> CompleteReadAllowed {
        in attribute authorized : Boolean;
        in attribute sourceMatched : Boolean;
        in attribute requestedStart : Integer;
        in attribute requestedEnd : Integer;
        in attribute verifiedStart : Integer;
        in attribute verifiedEnd : Integer;
        in attribute unresolvedGaps : Integer;
        doc /* One target and one source on a common verified clock, inclusive bounds.
            Count gaps against expected source progress within the requested interval.
            First and last timestamps alone cannot establish continuity. */
        authorized and sourceMatched and verifiedStart <= requestedStart and
            requestedStart <= requestedEnd and requestedEnd <= verifiedEnd and unresolvedGaps == 0
    }

    action def AssessReadWindow {
        in item finding[0..1] : ObservabilityLogicalArchitecture::ReadWindowFinding;
        ref part queryPath : HomelabCapabilityArchitecture::CentralTelemetryAnalysis;
        out attribute eligible : Boolean = if finding === null ? false else (
            finding.assessedPath === queryPath and CompleteReadAllowed(finding.authorized,
                finding.sourceMatched, finding.requestedStart, finding.requestedEnd,
                finding.verifiedStart, finding.verifiedEnd, finding.unresolvedGaps));
        doc /* Recheck every configured read target after replay or a routing change.
            Omit the finding for stale, incomplete or uncorrelated observations. */
    }
    action <'HL-FN-OBS-READ-WINDOW'> assessReadWindow : AssessReadWindow {
        ref part :>> queryPath = ObservabilityLogicalArchitecture::queryAnalysis;
    }
    dependency <'HL-OBS-READ-RULE'> from assessReadWindow to ObservabilityRequirements::completeRead;

    constraint def <'HL-OBS-COPY-ALLOWED'> ProjectionAllowed {
        in attribute approvedNow : Boolean;
        in attribute fieldsWithinScope : Boolean;
        in attribute restrictedDestination : Boolean;
        in attribute originalsIsolated : Boolean;
        approvedNow and fieldsWithinScope and restrictedDestination and originalsIsolated
    }
    action def AssessProjection {
        in item candidate[0..1] : HomelabTrustAndEvidenceContracts::ApprovedEvidenceProjection;
        in attribute approvedNow : Boolean;
        in attribute fieldsWithinScope : Boolean;
        in attribute restrictedDestination : Boolean;
        in attribute originalsIsolated : Boolean;
        out attribute eligible : Boolean = if candidate === null ? false else
            ProjectionAllowed(approvedNow, fieldsWithinScope, restrictedDestination, originalsIsolated);
        doc /* A previously approved copy still needs current authorization to enter the
            selected scope. Refuse an absent copy and any unverified input. */
    }
    action <'HL-FN-OBS-ASSESS-COPY'> assessProjection : AssessProjection;
    dependency <'HL-OBS-COPY-RULE'> from assessProjection to ObservabilityRequirements::restrictedCopy;
}
