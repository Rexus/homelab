package HomelabVerificationCases {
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
        doc /* The owner reviews the usefulness of shared updates, guest provisioning and
            independent recovery. Record residual risks and the decision per scenario.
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
    dependency <'HL-VALIDATION-INDEPENDENCE'> 'Review evidence'
        from 'Stakeholder validation plan' to assessTier0Independence;
}
