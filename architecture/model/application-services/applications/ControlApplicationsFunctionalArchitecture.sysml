package ControlApplicationsFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;

    constraint def <'HL-CTRL-APPLICATION-READY'> ApplicationServiceReady {
        in expectedTarget : String;
        in observedTarget : String;
        in approvedRevision : String;
        in observedRevision : String;
        in authorizedChange : Boolean;
        in setupComplete : Boolean;
        in evidenceCurrent : Boolean;
        in providersVerified : Boolean;
        in operationConfirmed : Boolean;
        in refusalConfirmed : Boolean;
        in refusedEffectAbsent : Boolean;
        in recordsProtected : Boolean;
        in independentStart : Boolean;
        in recoveryQualified : Boolean;
        expectedTarget != "" and expectedTarget == observedTarget and
            approvedRevision != "" and approvedRevision == observedRevision and
            authorizedChange and setupComplete and evidenceCurrent and providersVerified and
            operationConfirmed and refusalConfirmed and refusedEffectAbsent and
            recordsProtected and independentStart and recoveryQualified
    }

    action def <'HL-FN-CONTROL-APPLICATION'> CheckApplicationService {
        ref part selection : ControlApplicationsLogicalArchitecture::ApplicationOperationScope;
        in attribute expectedTarget : String;
        in attribute observedTarget : String;
        in attribute approvedRevision : String;
        in attribute observedRevision : String;
        in attribute authorizedChange : Boolean;
        in attribute setupComplete : Boolean;
        in attribute evidenceCurrent : Boolean;
        in attribute providersVerified : Boolean;
        in attribute operationConfirmed : Boolean;
        in attribute refusalConfirmed : Boolean;
        in attribute refusedEffectAbsent : Boolean;
        in attribute recordsProtected : Boolean;
        in attribute independentStart : Boolean;
        in attribute recoveryQualified : Boolean;
        out attribute passed : Boolean = ApplicationServiceReady(expectedTarget, observedTarget,
            approvedRevision, observedRevision, authorizedChange, setupComplete, evidenceCurrent,
            providersVerified, operationConfirmed, refusalConfirmed, refusedEffectAbsent,
            recordsProtected, independentStart, recoveryQualified);
        doc /* Bind target to the accepted cluster, namespace and service. Check the
            approved writer, base, configuration and observed release together.
            Use only current findings for this operation. Compare correct data and
            authorization independently. A client timeout cannot establish refusal.
            Recheck prior permissions and protection after recovery. Missing evidence
            withholds handoff. A technical pass still requires the owner's decision. */
    }
    dependency <'HL-CTRL-APPLICATION-OPERATION'> 'Check service' from ControlApplicationsUseCases::operateApplication
        to CheckApplicationService;
}
