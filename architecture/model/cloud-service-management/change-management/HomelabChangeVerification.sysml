package HomelabChangeVerification {
    doc /* Planned contract assessments of recovered change workflows, not executed results.
        No controller product, deployment, privileged operation or outage is authorized here.
        Sources: provisioning request/state boundary and delivery approval/controller guides. */
    verification def <'HL-VC-CHANGE-AUTHORITY'> assessChangeAuthority {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::changeAuthority; }
        doc Method /* Inspection and tests in an authorized isolated implementation; not executed. */
        doc Setup /* Bind exact implementation/model revisions and the real credential holders.
            Prepare permitted capacity, baseline, node-maintenance and release proposals with
            recorded identities/current base; identify direct API and workflow restart paths.
            For release, record the previous accepted revision and its existing reconciler. */
        doc Action /* Exercise an authorized unchanged proposal, then separately remove approval,
            expire it, forge the actor, change artifact/configuration/profile/target/change/base
            or execution identity, replay for another execution and restart/skip a decision stage.
            Inspect the actual publication/target writes and scoped outcome, not only UI status.
            Distinguish the attempted new-release handoff from continuing prior-state maintenance. */
        doc Acceptance /* Only the exact current authorized operation reaches its permitted target.
            Every listed unauthorized variant performs no new protected/target write on behalf
            of that refused request and retains last accepted state. A denied release returns
            the previous revision as its outcome but emits no new accepted-state publication or
            handoff. Its existing authorized reconciler may maintain the previous revision.
            The same completed result may be observed without repeating the requested write.
            Automated in-policy approval is valid; a second human approval is not required.
            Uncovered credential holders/entry paths remain uncovered rather than passing overall. */
    }
    verification def <'HL-VC-CHANGE-STATE'> assessChangeStateCustody {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::changeStateCustody; }
        doc Method /* Inspect state custody and demonstrate concurrent/failure paths in an
            authorized isolated implementation; not executed. */
        doc Setup /* Identify original tier-owned state roots, scoped writers, backend/credential
            custody, existing resource bindings and last accepted revisions. Prepare competing
            pipeline/reconciler requests and unavailable-source/absent-request variants. */
        doc Action /* Attempt simultaneous writes to the same scope, explicit writer handoff,
            an interrupted change, source/approval loss and removal of a request file. Exercise
            prerequisite-not-ready and maintenance-pause paths before a dependent writer resumes.
            Deny a new release while its prior accepted revision remains under reconciliation. */
        doc Acceptance /* State mutations are serialized within the original root and only one
            ongoing writer controls each resource scope; former authority is fenced at handoff.
            Unavailable sources/approval and absent requests preserve accepted resources/state,
            not delete them. No raw state/infrastructure credentials reach ordinary requesters.
            Denial produces no newly published accepted-state handoff; continuing maintenance of
            the prior revision is separately authorized and is not a denied-request write.
            Restore/data readiness and intentional pauses gate only their affected consumer scope. */
    }
    verification def <'HL-VC-REUSABLE-TEMPLATES'> assessReusableTemplates {
        subject provider : PlatformLogicalArchitecture::InfrastructureControl;
        objective { verify HomelabSystemSpecification::reusableGuestTemplates; }
        doc Method /* Inspect publication records and consumer bindings. On authorized test
            capacity, provision two consumers from one approved revision. Compare effective
            OS, protected settings and device defaults to that revision. Verify distinct
            machine identities, boot disks and fresh state, plus the management response
            if selected. Refuse unauthorized, modified and incompatible candidates. A catalog
            entry or successful clone alone is insufficient. For the managed Linux path
            exercise stale trial evidence, a changed source disk and an interrupted
            replacement. Check withdrawal before mutation and a fresh qualification
            before reactivation, including rollback. */
        doc Acceptance /* Trace each guest back to its approved input. Accept no unexplained
            protected drift or shared machine identity. Change the approved revision and
            compare new and retained guests. Check independent restart and recovery separately.
            Record request-to-ready time, deviations and test conditions against a comparable
            per-guest build. No speed target or achieved improvement is asserted. */
    }
    dependency <'HL-VC-TEMPLATE-SCENARIO'> from assessReusableTemplates
        to HomelabChangeUseCases::publishPlatformBaseline;
    dependency <'HL-VC-TEMPLATE-RELEASE'> from assessReusableTemplates
        to PlatformGuestTemplates::'Publish approved revision';
    dependency <'HL-VC-TEMPLATE-REFUSAL'> from assessReusableTemplates
        to PlatformGuestTemplates::'Withhold publication';
    dependency <'HL-VC-TEMPLATE-HISTORY'> from assessReusableTemplates
        to PlatformGuestTemplates::'Retained provenance';
    dependency <'HL-VC-TEMPLATE-INDEPENDENCE'> from assessReusableTemplates
        to PlatformVerificationCases::assessIndependentTemplateClone;
    verification def <'HL-VC-CHANGE-MAINTENANCE'> assessProtectedGuestMaintenance {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify HomelabSystemSpecification::protectedGuestBaseline; }
        doc Method /* Inspect publication/update authority and demonstrate allowed/denied node
            changes in an authorized isolated implementation; not executed. */
        doc Setup /* Identify Tier 0 protected fields/profile, immutable artifact/configuration
            identities and each tier's permitted maintenance fields/credentials. Record accepted
            cluster quorum, data/readiness probes and independent per-node/cluster identities. */
        doc Action /* Publish a new template without applying a guest update. Perform an admitted
            consumer node update, then attempt protected root/security/trust changes, profile
            downgrade, arbitrary machine-config/privileged code and infrastructure administration.
            Inspect actual host configuration/authority and affected cluster state. */
        doc Acceptance /* Template publication alone alters no running guest. The consumer can
            perform its admitted maintenance while protected policy and independent cluster/node
            identities remain intact; forbidden changes acquire no privileged write authority.
            Rollout preserves its declared quorum/data acceptance. VM replacement uses its own
            authorized lifecycle; template defaults or broad operator credentials alone do not pass. */
    }
    verification def <'HL-VC-CHANGE-RECOVERY'> assessAcceptedChangeRecovery {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective {
            doc /* Planned assessment of the change-state recovery handoff. This is a bounded
                scenario assessment, not verification of every Tier 0/1 service recovery or
                Control acknowledged-write durability obligation. */
        }
        doc Method /* Inspection/demonstration in an independently authorized clean recovery
            environment; not executed. Reuse the existing Ops compatible-recovery assessment. */
        doc Setup /* Enumerate the assessed resource/state scopes across Tier 0, distinct Tier 1
            platform/application scopes and explicitly granted Tier 2 scopes as applicable.
            For each, record independently retained accepted intent, original resource/state
            records, artifacts/keys, compatible data checkpoint and ApprovedRecoveryWriter.
            Identify its owning tier, scope, recorded writer identity, actual executor reference,
            recovery custodian, stale writer, prerequisite gates and accepted handoff probes.
            Tier 2's concrete recovery/reconciliation product remains unselected; missing
            implementation/credentials leave its runtime assessment blocked, not implicitly Tier 0. */
        doc Action /* Remove the scope's normal hosted source/release/identity path. Fence stale
            execution, assess retained inputs, restore original state bindings and compatible
            prerequisite data, then re-establish exactly the approved recorded writer for that
            scope. Separately omit/mismatch a required input/checkpoint; omit the writer record;
            select a wrong writer, wrong scope/tier or mismatched executor/recorded identity.
            Inspect refusal of a restored-state handoff/resumption, including attempts to use
            otherwise privileged credentials as a substitute for the recorded writer. */
        doc Acceptance /* The declared change-state handoff recovers without the unavailable
            higher-tier source and preserves accepted revision, original state owner/bindings
            and recorded resource-writer identity. Only its matching authenticated approved writer
            and actual executor receive the handoff within that scope; no tier-derived writer
            substitution or extra authority is inferred. Missing/untrusted/incompatible inputs
            or missing/wrong/mismatched writer records block both handoff and resumption, not
            initialize replacement identity/state. Keep each scope/variant's outcome separate;
            unknown Tier 2 implementation is not a runtime pass. No full-service, data-durability
            or whole-tier recovery pass follows from this bounded assessment. */
    }
    dependency <'HL-VC-CHANGE-CAPACITY'> from assessChangeAuthority
        to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-VC-CHANGE-RELEASE'> from assessChangeAuthority
        to HomelabChangeUseCases::releaseAcceptedSoftware;
    dependency <'HL-VC-CHANGE-STATE-DEPENDENCY-GATE'> 'Observes the pre-apply consumer hold'
        from assessChangeStateCustody to HomelabChangeFunctionalArchitecture::ReconcileAcceptedState;
    dependency <'HL-VC-CHANGE-STATE-SCENARIO'> from assessChangeStateCustody
        to HomelabChangeUseCases::releaseAcceptedSoftware;
    dependency <'HL-VC-CHANGE-MAINTENANCE-SCENARIO'> from assessProtectedGuestMaintenance
        to HomelabChangeUseCases::maintainConsumerNodes;
    dependency <'HL-VC-CHANGE-BASELINE-SCENARIO'> from assessProtectedGuestMaintenance
        to HomelabChangeUseCases::publishPlatformBaseline;
    dependency <'HL-VC-CHANGE-RECOVERY-FUNCTION'> from assessAcceptedChangeRecovery
        to HomelabChangeFunctionalArchitecture::recoverChangeState;
    dependency <'HL-VC-CHANGE-RECOVERY-OWNER'> from assessAcceptedChangeRecovery
        to HomelabLogicalArchitecture::context::homelab::'Operations and recovery'::Recovery;
    dependency <'HL-VC-CHANGE-RECOVERY-GUARD'> from assessAcceptedChangeRecovery
        to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-VC-CHANGE-RECOVERY-GUARD1'> from assessAcceptedChangeRecovery
        to HomelabRecoveryRequirements::tier1Recovery;
}
