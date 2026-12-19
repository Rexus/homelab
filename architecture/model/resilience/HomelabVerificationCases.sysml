package HomelabVerificationCases {
    private import HomelabChangeVerification::assessChangeAuthority;
    private import HomelabRecoveryVerificationCases::assessTier0Recovery;
    private import HomelabRecoveryVerificationCases::assessTier1Recovery;

    verification def <'HL-VC-TIER-INDEPENDENCE'> assessLowerTierOperation {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::lowerTierOperation; }
        doc Setup /* For each commissioned Tier 0 and Tier 1 service, record its tier owner,
            accepted probes and window, credentials, resolution, time, startup, data and
            administrative paths. Include transitive providers and retained state. */
        doc Action /* Inspect each path for a mandatory higher-tier input. Under separate
            authorization on an isolated installation, withhold Tier 2 for Tier 1 and both
            higher tiers for Tier 0. Exercise normal use, an authorized administration operation
            and startup separately. Observe calls, results and state throughout each variant. */
        doc Acceptance /* Each selected probe meets its agreed criterion without a required
            higher-tier response or loss of lower-tier authority or state. A required higher-tier
            input fails that path. Missing scope, observation or approval leaves it open.
            Report each service and variant separately. Site demonstration pending. */
    }
    dependency <'HL-VC-REBUILD-TIER'> from assessLowerTierOperation
        to HomelabSystemSpecification::rebuildHigherTier;
    dependency <'HL-VC-OPERATING-INPUTS'> from assessLowerTierOperation
        to HomelabSystemSpecification::IndependentLowerTierInputs;
    dependency <'HL-VC-OPERATING-SUPPLY'> 'Software acquisition loss'
        from assessLowerTierOperation to SoftwareIntakeVerificationCases::assessWithheldIntake;
    verification def <'HL-VC-SOLUTION-RIGHTS'> reviewSolutionUseRights {
        subject project : SYSMOD::Project = HomelabProject::project;
        objective { verify HomelabSystemSpecification::solutionUseRights; }
        doc Method /* Inspect the selected version, edition, required features and dependency
            terms against the organization's use, size and distribution model. Record source,
            date, conditions, obligations and reviewer at the selection. */
        doc Acceptance /* Each required path has recorded commercial permission for this
            scope without mandatory fees. Reject a personal-only or paid-only required path.
            Missing terms or unresolved obligations leave selection open. Review pending. */
    }
    verification def <'HL-VC-TIER0-INDEPENDENCE'> assessTier0Independence {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::tier0Independence; }
        doc Method /* Test, at a commissioned non-production site. Not executed. */
        doc Setup /* Record baseline/model/configuration revisions and accepted Identity probes.
            Tier 0 commissioned; retained software/recovery material independently available.
            Agree the loss window and authorization before isolating Tier 2. */
        doc Action /* Establish baseline Identity operation. Isolate Software Intake in Tier 2;
            repeat the accepted Identity probes and observe software retrieval attempts.
            Restore connectivity and record the newest attempt even if interrupted. */
        doc Acceptance /* Existing Tier 0 Identity probes succeed throughout the agreed window
            with no retrieval from Tier 2. Any failure, missing observation, skipped probe or
            unagreed probe/window leaves this case incomplete. */
    }
    dependency <'HL-VC-SCENARIO'> 'Scenario coverage'
        from assessTier0Independence to HomelabSystemSpecification::maintainSoftware;
    doc /* Validation intent: the owner walks context -> overall -> intake -> implementation and
        assesses whether the model explains the real maintenance/recovery task. This dependency
        records coverage, not a native verify relationship to a use case and not validation evidence. */

    item <'HL-VALIDATION-PLAN'> 'Stakeholder validation plan' {
        doc /* The owner reviews commissioning, shared updates, guest provisioning,
            trust, evidence, incident response and independent recovery with the people
            performing each task. Record residual risks and the decision per scenario.
            Verification results inform this review without making the stakeholder decision.
            See docs/engineering/verification.md#stakeholder-validation. */
    }
    dependency <'HL-VALIDATION-PURPOSE'> 'Intended use' from 'Stakeholder validation plan'
        to HomelabConcept::operationalNeeds;
    dependency <'HL-VALIDATION-INTAKE'> from 'Stakeholder validation plan'
        to SoftwareIntakeVerificationCases::validateSharedUpdates;
    dependency <'HL-VALIDATION-PLATFORM'> from 'Stakeholder validation plan'
        to PlatformVerificationCases::validateGuestProvisioning;
    dependency <'HL-VALIDATION-FOUNDATION'> from 'Stakeholder validation plan'
        to FoundationVerificationCases::validateFoundationRecovery;
    dependency <'HL-VALIDATION-TRUST-LOGGING'> from 'Stakeholder validation plan'
        to HomelabTrustAndEvidenceVerification::validateTrustLoggingHandoff;
    dependency <'HL-VALIDATION-OPERATIONS'> from 'Stakeholder validation plan'
        to OperationsVisibilityVerificationCases::validateOperationsVisibility;
    dependency <'HL-VALIDATION-CLUSTERS'> from 'Stakeholder validation plan'
        to KubernetesVerificationCases::validateClusterHandoff;
    dependency <'HL-VALIDATION-IDENTITY'> from 'Stakeholder validation plan'
        to IdentityVerificationCases::validateIdentityAccess;
    dependency <'HL-VALIDATION-SECRETS'> from 'Stakeholder validation plan'
        to HomelabSecretAccess::validateSecretLifecycle;
    dependency <'HL-VALIDATION-APPLICATION'> from 'Stakeholder validation plan'
        to DeliveryVerificationCases::validateApplicationHandoff;
    dependency <'HL-VALIDATION-INDEPENDENCE'> 'Review evidence'
        from 'Stakeholder validation plan' to assessTier0Independence;

    constraint def <'HL-SERVICE-LIFECYCLE-CRITERION'> ServiceLifecycleCovered {
        in tier : HomelabLogicalArchitecture::TierKind;
        in service : ScalarValues::String;
        in observedService : ScalarValues::String;
        in baseline : ScalarValues::String;
        in observedBaseline : ScalarValues::String;
        in complete : ScalarValues::Boolean;
        in needsTier1 : ScalarValues::Boolean;
        in needsTier2 : ScalarValues::Boolean;
        in operating : ScalarValues::Boolean;
        in started : ScalarValues::Boolean;
        in controlledChange : ScalarValues::Boolean;
        in originalState : ScalarValues::Boolean;
        in restored : ScalarValues::Boolean;
        in requalified : ScalarValues::Boolean;
        doc /* One commissioned lower-tier service and selected baseline. Take the union
            of mandatory providers across the four paths, including indirect providers.
            Optional acquisitions may wait. A working endpoint cannot qualify a cold
            start, change, independent recovery or restoration of protection. */
        service != "" and service == observedService and baseline != "" and baseline == observedBaseline and
            HomelabSystemSpecification::IndependentLowerTierInputs(tier, complete, needsTier1, needsTier2)
            and operating and started and controlledChange and originalState and restored and requalified
    }

    verification <'HL-VC-SERVICE-LIFECYCLE'> reviewServiceLifecycle {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify HomelabSystemSpecification::lowerTierOperation; }
        doc Method /* Start with the commissioned service population for each selected tier.
            Resolve required providers for use, cold start, authorized administration and
            independent recovery. Reconcile all attempts with one approved baseline per
            service. Check the newest attempt even after a failure or interrupted change.
            Record unavailable evidence as open. Review a higher-tier release separately
            to check its effect on shared providers. Do not treat it as a required input. */
        doc Acceptance /* Keep each requirement verdict. Withhold coverage for missing
            services, changed scope, failed probes, forbidden dependencies or missed SLA
            milestones. Recovery must return service and requalify protection. Site
            exercises require separate authorization. Owner validation remains separate. */
    }
    dependency <'HL-LIFECYCLE-DECISION'> from reviewServiceLifecycle to ServiceLifecycleCovered;
    dependency <'HL-LIFECYCLE-SCENARIO'> from reviewServiceLifecycle to HomelabSystemSpecification::rebuildHigherTier;
    dependency <'HL-LIFECYCLE-DEADLINES'> from reviewServiceLifecycle to HomelabRecoveryVerificationCases::assessFailureRestoration;
    dependency <'HL-LIFECYCLE-CUSTODY'> from reviewServiceLifecycle to HomelabChangeVerification::assessAcceptedChangeRecovery;
    dependency <'HL-LIFECYCLE-OBSERVE'> from reviewServiceLifecycle to OperationsVisibilityVerificationCases::assessIndependentResponse;

    verification <'HL-VC-REVIEW-USE'> reviewOperations : assessLowerTierOperation {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
    }
    dependency <'HL-REVIEW-USE'> 'Operation' from reviewServiceLifecycle to reviewOperations;
    dependency <'HL-REVIEW-ROUTE'> 'Route' from reviewOperations
        to ServiceRouteVerificationCases::assessServiceRoute;
    dependency <'HL-REVIEW-APP'> 'Service' from reviewOperations
        to ControlApplicationsVerificationCases::assessApplicationService;

    verification <'HL-VC-REVIEW-CHANGE'> reviewAuthority : assessChangeAuthority {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
    }
    dependency <'HL-REVIEW-CHANGE'> 'Change' from reviewServiceLifecycle to reviewAuthority;
    dependency <'HL-REVIEW-STATE'> 'State' from reviewAuthority
        to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-REVIEW-RELEASE'> 'Release' from reviewAuthority
        to DeliveryVerificationCases::assessApplicationHandoff;

    verification <'HL-VC-REVIEW-CONTROL'> reviewControlRestore : assessTier0Recovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
    }
    dependency <'HL-REVIEW-CONTROL'> 'Tier 0' from reviewServiceLifecycle to reviewControlRestore;
    dependency <'HL-REVIEW-ID'> 'Identity' from reviewControlRestore
        to PersistenceRecoveryVerificationCases::checkKeycloakRecovery;
    dependency <'HL-REVIEW-INVENTORY'> 'Inventory' from reviewControlRestore
        to PersistenceRecoveryVerificationCases::checkNetBoxRecovery;

    verification <'HL-VC-REVIEW-SHARED'> reviewSharedRestore : assessTier1Recovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
    }
    dependency <'HL-REVIEW-SHARED'> 'Tier 1' from reviewServiceLifecycle to reviewSharedRestore;
    dependency <'HL-REVIEW-COPY'> 'Data' from reviewSharedRestore
        to GitLabDataBackupRealization::assessGitLabComponentCopy;
    dependency <'HL-REVIEW-SET'> 'Inputs' from reviewSharedRestore
        to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;

    dependency <'HL-VALIDATION-LIFECYCLE'> from 'Stakeholder validation plan' to reviewServiceLifecycle;
    dependency <'HL-VALIDATION-ROUTE'> from 'Stakeholder validation plan'
        to ServiceRouteVerificationCases::validateServiceRoute;
    dependency <'HL-VALIDATION-PERSISTENCE'> from 'Stakeholder validation plan'
        to PersistenceRecoveryVerificationCases::validatePersistenceRecovery;
    dependency <'HL-VALIDATION-CONTROL-APPLICATIONS'> from 'Stakeholder validation plan'
        to ControlApplicationsVerificationCases::validateApplicationService;
}
