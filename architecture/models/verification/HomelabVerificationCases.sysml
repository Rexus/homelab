package HomelabVerificationCases {
    verification def <'HL-VC-FOUNDATION'> assessFoundationBootstrap {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective {
            doc /* Assess the commissionFoundation scenario's authorized connected and offline
                variants. This is planned scenario assessment, not native verify of a use case
                or an assertion that all system recovery requirements have been met. */
        }
        doc Method /* Demonstration and inspection in an authorized isolated environment;
            not executed. Keep first commissioning distinct from recovery of existing state. */
        doc Setup /* Record model/implementation revisions, selected host and clean target,
            accepted network/time/resolution providers, SSH/console/API trust, independent
            retained inputs, state ownership and agreed Foundation handoff probes. Prepare
            approved connected and verified offline acquisition variants. Missing inputs or
            undefined acceptance probes leave the corresponding variant blocked. */
        doc Action /* Exercise commissioning and recovery using the selected procedures.
            For each applicable variant, establish independent resolution/time and recovery
            access, acquire the accepted tooling/input set, and retain the original state
            bindings during restoration. Record every external dependency and temporary access.
            Exercise loss of the normal hosted acquisition/identity path only as authorized;
            inspect refusal when required trust or retained recovery inputs are absent. */
        doc Acceptance /* The declared Foundation handoff probes succeed using only the accepted
            variant's inputs and access. Existing state/identity is preserved where restoration
            requires it; no implicit new state owner, unapproved bypass or missing prerequisite
            is credited as success. Record connected and offline outcomes separately. A failed,
            skipped, interrupted or unobserved variant does not pass; review any inapplicable
            variant explicitly rather than crediting it as a pass. */
    }
    dependency <'HL-VC-FOUNDATION-SCENARIO'> 'Foundation scenario assessment coverage'
        from assessFoundationBootstrap to HomelabSystemSpecification::commissionFoundation;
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
    dependency <'HL-VC-SCENARIO'> 'Validation scenario coverage'
        from assessTier0Independence to HomelabSystemSpecification::maintainSoftware;
    doc /* Validation intent: the owner walks context -> overall -> intake -> implementation and
        assesses whether the model explains the real maintenance/recovery task. This dependency
        records coverage, not a native verify relationship to a use case and not validation evidence. */
}
