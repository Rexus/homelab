package HomelabChangeUseCases {
    doc /* Source-recovered intended workflows: docs/reference/capabilities/04-hosting/
        02-provisioning.md and 10-delivery/{README,02-controllers,04-approval-controls}.md;
        current owner capacity/security clarification, 2026-12-05. Actors are human roles outside
        the Homelab subject; its existing platform/cluster/delivery parts own the functions.
        No new provisioning controller, quotas, sizes or commissioned execution is selected. */

    use case <'HL-UC-CAPACITY'> changeDesiredCapacity : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor workloadOwner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        ref action workflow : HomelabChangeFunctionalArchitecture::CapacityChange =
            HomelabChangeFunctionalArchitecture::changeCapacity;
        doc Goal /* Create or resize permitted VM/node capacity from the consuming tier's desired
            definitions, without granting host/fabric administration or protected state access. */
        doc Scenario /* The owner identifies target, requested capacity, approved template/profile
            and exact desired revision. Tier 0 admits the operation within delegated profiles,
            quotas, topology/availability constraints and protected reserves. Protected execution
            uses the existing tier-owned state root and accepted code, serializes writes, applies
            only the admitted operation and returns scoped status. Routine in-policy changes may
            run automatically; no separate Tier 0 operator sizing decision is required. */
        doc Alternatives /* Changed/out-of-policy/unauthenticated requests are denied without
            altering last accepted state. A missing request is not retirement approval. Replacement,
            destructive shrink and retirement need explicit lifecycle/data-protection authorization.
            Tier 0 checks the exact plan again on the protected write path. An interrupted or
            consumed execution cannot simply be replayed. Reconcile the original state first. */
    }
    use case <'HL-UC-PLATFORM-BASELINE'> publishPlatformBaseline : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor platformOperator : HomelabLogicalArchitecture::Administrator;
        ref action workflow : HomelabChangeFunctionalArchitecture::PlatformBaselinePublication =
            HomelabChangeFunctionalArchitecture::publishPlatformBaseline;
        doc Goal /* Publish the Tier 0-owned base template and mandatory security/trust/root
            profile as identified inputs for consumers. Keep independent publication/recovery. */
        doc Scenario /* Select accepted source/artifacts and protected execution, build/check the
            candidate, authorize its exact image/profile/configuration identity and publish the
            accepted revision/catalog reference. Remove staged per-node secrets/identities before
            reuse; new guests retain their own identities. Retain original publication records
            and independently usable tooling/inputs without requiring hosted CI or the built guest. */
        doc Alternatives /* Unapproved or altered candidates cannot gain approval. Prefer a new
            source for a successor. Disable a source before authorized in-place replacement.
            Keep the original provenance. A rollback must pass the same qualification.
            Template publication alone changes no deployed guest. Existing Packer/immutable_template/
            template_refresh workflows are source owners, not evidence of protected-field enforcement. */
    }
    use case <'HL-UC-NODE-MAINTENANCE'> maintainConsumerNodes : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor clusterOwner : HomelabLogicalArchitecture::Administrator;
        ref action lab : HomelabChangeFunctionalArchitecture::ConsumerNodeMaintenance =
            HomelabChangeFunctionalArchitecture::maintainLabNodes;
        ref action services : HomelabChangeFunctionalArchitecture::ConsumerNodeMaintenance =
            HomelabChangeFunctionalArchitecture::maintainServicesNodes;
        ref action control : HomelabChangeFunctionalArchitecture::ConsumerNodeMaintenance =
            HomelabChangeFunctionalArchitecture::maintainControlNodes;
        doc Goal /* Each consuming tier maintains its deployed cluster/nodes using approved
            immutable Intake/Delivery inputs while preserving Tier 0's mandatory baseline. */
        doc Scenario /* Select the exact admitted artifact, permitted configuration/profile,
            target and accepted base. The tier's scoped writer checks update authority and
            prerequisites, coordinates the node rollout with quorum/data protection, observes
            resulting health/revision and records outcomes. Lab and Services own their Kubernetes
            lifecycle; protected infrastructure VM execution remains with Tier 0. */
        doc Alternatives /* A consumer cannot change protected root/security/trust fields, choose
            arbitrary privileged code or gain fabric credentials. Unavailable acquisition pauses
            new updates without stopping existing Control; retained recovery inputs remain usable.
            Replacing a VM is a separate authorized infrastructure lifecycle operation. Current
            broad Talos machine_config_patches/operator outputs do not implement this narrower gate. */
    }
    use case <'HL-UC-RELEASE'> releaseAcceptedSoftware : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor releaseOwner : HomelabLogicalArchitecture::Administrator;
        ref action workflow : HomelabChangeFunctionalArchitecture::ArtifactRelease =
            HomelabChangeFunctionalArchitecture::releaseChange;
        ref action reconciliation : HomelabChangeFunctionalArchitecture::ReconcileAcceptedState =
            HomelabChangeFunctionalArchitecture::reconcileAcceptedState;
        ref action recovery : HomelabChangeFunctionalArchitecture::RecoverAcceptedChangeState =
            HomelabChangeFunctionalArchitecture::recoverChangeState;
        doc Goal /* Move reviewed candidates through publication to one exact authorized target
            change, then maintain accepted runtime state using its one scoped ongoing writer. */
        doc Scenario /* Build a candidate from reviewed source; apply the publication path's
            verification/quarantine gates. Present the artifact, configuration/profile, target,
            proposed change, execution identity and current base. The credential holder enforces
            the actual authorized decision, publishes the newly accepted state only on permission,
            and the scoped reconciler
            gates prerequisites/data readiness before applying and observing the target revision.
            Source access, a cache hit, successful scanning and publication are not release approval. */
        doc Alternatives /* Deny missing/expired/changed/replayed decisions, including direct API
            calls or workflow-stage restart. A retry may observe the same completed result, never
            another execution. A denied outcome returns the last accepted revision for status;
            it emits no new accepted-state publication or handoff. The already authorized
            reconciler may continue maintaining the previous revision through its existing scope.
            Source/approval loss preserves last accepted state and intentional pauses. Tier 1
            does not acquire Tier 0 runtime/state credentials; Control retains its own path. */
        doc Recovery /* For each selected resource/state scope, use independently retained accepted
            intent, original state bindings, artifacts/keys and compatible prerequisite data.
            Fence stale executions, then resume only through the authenticated approved writer
            recorded for that scope. Its owning tier, scope, recorded writer identity and actual
            executor reference must agree with the restored record; tier membership or possession
            of broader credentials alone does not grant that writer's authority. Missing, wrong
            or mismatched writer records block the restored-state handoff and resumption. An
            approved writer replacement requires its own explicit fenced handoff, not a silent
            fallback to Tier 0. Tier 1 platform/application scopes retain distinct writers;
            explicit Tier 2 scope grants remain possible. Tier 2's concrete recovery/reconciliation
            product is unselected; the logical writer contract does not claim an implementation. */
    }
    dependency <'HL-CHANGE-CAPACITY-GUARD'> from changeDesiredCapacity
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CHANGE-RELEASE-GUARD'> from releaseAcceptedSoftware
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CHANGE-STATE-GUARD'> from releaseAcceptedSoftware
        to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-CHANGE-MAINTENANCE-GUARD'> from maintainConsumerNodes
        to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-CHANGE-MAINTENANCE-SCENARIO'> from maintainConsumerNodes
        to HomelabSystemSpecification::maintainSoftware;
    dependency <'HL-CHANGE-BOOTSTRAP-HANDOFF'> from publishPlatformBaseline
        to FoundationUseCases::commissionFoundation;
}
