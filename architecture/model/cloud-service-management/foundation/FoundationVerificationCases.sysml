package FoundationVerificationCases {
    verification def <'HL-VC-FOUNDATION'> assessFoundationBootstrap {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { verify FoundationRequirements::qualifiedFoundationHandoff; }
        doc Method /* Demonstration and inspection in an authorized isolated environment.
            Keep first commissioning distinct from recovery of existing state. Planned only. */
        doc Setup /* Record model/implementation revisions, selected host and clean target,
            accepted network/time/resolution providers, SSH/console/API trust, independent
            retained inputs, state ownership and the Foundation ready checklist in
            docs/deployment/foundation/README.md. Prepare
            approved connected and verified offline acquisition variants. Missing inputs or
            undefined acceptance probes leave the corresponding variant blocked. */
        doc Action /* Exercise commissioning and recovery using the selected procedures.
            For each applicable variant, establish independent resolution/time and recovery
            access, acquire the accepted tooling/input set, and retain the original state
            bindings during restoration. Record every external dependency and temporary access.
            Exercise loss of the normal hosted acquisition/identity path only as authorized;
            inspect refusal when required trust or retained recovery inputs are absent. */
        doc Handoff /* Evaluate the same FoundationHandoffAllowed decision for the reference
            installation and the verified Intake path. Supply the selected route's findings.
            Withhold that route's evidence while supplying the other route's evidence.
            Neither route may substitute for the selected one. Retain the protected access,
            host security and bootstrap results, including exceptions and independent access.
            Record the approved revision and template VMID used for a disposable full clone,
            then read the selected Linux VMID independently from Shared. Check the revised
            selection against its own qualification if the default changes. Keep the VMID
            fixed and substitute another approved revision, omit revision evidence or withdraw
            approval. Each must block handoff until the selected revision has its own current
            successful trial and approval. The earlier manual boot-1 source can differ.
            Repeat with an approved existing execution host. */
        doc State /* Run the first installation with an independently checked empty scope,
            an approved single writer and a disposable restore rehearsal. Then use an
            established scope with the same writer and the retained original lineage.
            Reject a missing original presented as a fresh root, contradictory histories,
            stale observations and evidence from another root or another attempt. */
        doc Refusal /* Exercise a different Shared VMID, an unqualified clone, a missing guest
            restore result and a missing applicable state recovery result separately. Each
            prevents entry to Stage 1. A successful backup job alone cannot pass either
            recovery check. Record the restored guest checks and original writer bindings
            separately. Operator evidence and authorization remain outside the predicate. */
        doc Acceptance /* The declared Foundation handoff probes succeed using only the accepted
            variant's inputs and access. Existing state/identity is preserved where restoration
            requires it. No implicit new state owner, unapproved bypass or missing prerequisite
            is credited as success. Record connected and offline outcomes separately. A failed,
            skipped, interrupted or unobserved variant does not pass. Review any inapplicable
            variant explicitly rather than crediting it as a pass. */
    }
    dependency <'HL-VC-FOUNDATION-SCENARIO'> 'Foundation scenario assessment coverage'
        from assessFoundationBootstrap to FoundationUseCases::commissionFoundation;
    dependency <'HL-VC-FOUNDATION-HANDOFF'> from assessFoundationBootstrap
        to FoundationFunctionalArchitecture::AssessFoundationHandoff;
    dependency <'HL-VC-FOUNDATION-BOOTSTRAP'> from assessFoundationBootstrap
        to BootstrapVerificationCases::assessBootstrapAccess;
    dependency <'HL-VC-FOUNDATION-NETWORK'> from assessFoundationBootstrap
        to FoundationNetworkCommissioning::assessNetworkCommissioning;
    dependency <'HL-VC-FOUNDATION-TEMPLATE'> from assessFoundationBootstrap
        to HomelabChangeVerification::assessReusableTemplates;
    dependency <'HL-VC-FOUNDATION-GUEST-RESTORE'> from assessFoundationBootstrap
        to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-VC-FOUNDATION-WRITER'> from assessFoundationBootstrap
        to HomelabChangeVerification::assessAcceptedChangeRecovery;

    case <'HL-VAL-FOUNDATION'> validateFoundationRecovery {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor reviewer : SYSMOD::ExtendedStakeholder = HomelabConcept::owner;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            FoundationLogicalArchitecture::commissioning.administrator;
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the administrator regain control when the usual execution host and
                hosted sources are unavailable, without depending on the service being restored? */
        }
        doc Scenario /* Walk the approved recovery procedure with the operator. On separately
            authorized representative equipment start from an independent host and retained
            inputs. Ask the operator to identify the original state and writer, decide when
            to stop for an incomplete recovery set and resume with the correct set. */
        doc Decision /* The owner reviews the operator's decisions, actual dependencies and
            resulting control of the original resources. Accept only if the operator can
            restore control and judge readiness without an undocumented workaround, a second
            writer or the failed path. Record gaps, conditions and the decision per route.
            A walkthrough can inform design review. Operational validation remains planned. */
    }
    dependency <'HL-VAL-FOUNDATION-SCENARIO'> from validateFoundationRecovery
        to FoundationUseCases::commissionFoundation;
    dependency <'HL-VAL-FOUNDATION-CHECKS'> from validateFoundationRecovery to assessFoundationBootstrap;
}
