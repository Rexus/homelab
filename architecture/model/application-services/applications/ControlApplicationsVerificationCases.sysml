package ControlApplicationsVerificationCases {
    private import ControlApplicationsFunctionalArchitecture::CheckApplicationService;

    verification <'HL-VC-CONTROL-APPLICATION-SERVICE'> assessApplicationService {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action signIn : CheckApplicationService = ControlApplicationsProductArchitecture::checkFederation;
        ref action inventoryAccess : CheckApplicationService = ControlApplicationsProductArchitecture::checkInventory;
        ref action secretAccess : CheckApplicationService = ControlApplicationsProductArchitecture::checkCredentialAccess;
        ref action viewNamespace : CheckApplicationService = ControlApplicationsProductArchitecture::checkNamespaceRead;
        objective { verify ControlApplicationsRequirements::applicationService; }
        doc Method /* Evaluate each selected operation independently. For a known principal
            observe federation to the intended realm, a permitted inventory object and worker
            result, a scoped credential operation or a namespace read. Compare to the approved
            state and revision. Confirm refusal outside the selected client, object, path or
            namespace. Require evidence at the actual enforcer and correlate protected records.
            Do not carry results between services, runs or recovery points. */
        doc Recovery /* In authorized isolation recover the original service and state with
            retained credentials and inputs. Exercise cold startup without higher tiers.
            Verify withdrawn access stays closed. Compare service return and restored
            protection independently to the owner's approved recovery plan and SLA. */
        doc Evidence /* The ControlApplicationContracts tests cover selected role bindings,
            dependency order and templates. ApplicationServiceProbe tests the decision only.
            Neither establishes runtime access, data durability or recovery. */
    }
    dependency <'HL-CTRL-VC-ROUTE'> 'Service route' from assessApplicationService to ServiceRouteVerificationCases::assessServiceRoute;
    dependency <'HL-CTRL-VC-HUMAN'> 'Human grants' from assessApplicationService to IdentityVerificationCases::assessIdentityAccess;
    dependency <'HL-CTRL-VC-EVIDENCE'> 'Protected writes' from assessApplicationService to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;
    dependency <'HL-CTRL-VC-SLA'> 'Recovery deadlines' from assessApplicationService to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-CTRL-VC-START'> 'Independent startup' from assessApplicationService to HomelabVerificationCases::assessLowerTierOperation;

    case <'HL-VAL-CONTROL-APPLICATION-SERVICE'> validateApplicationService {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner complete the intended task and recognize a correct refusal?
                Can the operator identify the enforcer, stop a partial release and recover? */
        }
        doc Decision /* Record the owner's judgment for the intended use and the operator's
            recovery judgment separately from the technical result. */
    }
    dependency <'HL-CTRL-VAL-INTENT'> 'Task' from validateApplicationService to ControlApplicationsUseCases::operateApplication;
    dependency <'HL-CTRL-VAL-EVIDENCE'> 'Findings' from validateApplicationService to assessApplicationService;
}
