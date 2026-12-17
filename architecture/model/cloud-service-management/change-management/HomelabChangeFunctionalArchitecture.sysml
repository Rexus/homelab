package HomelabChangeFunctionalArchitecture {
    doc /* Accepted change-authority contracts recovered from docs/reference/capabilities/
        04-hosting/02-provisioning.md and 10-delivery/{README,02-controllers,04-approval-controls}.md,
        plus owner clarification on 2026-12-05. These are intended functions and information
        contracts, not selected controller products, executed actions or deployed enforcement. */

    enum def ChangeKind { enum capacity; enum platformBaseline; enum consumerMaintenance; enum release; }
    item def ReviewedSource { attribute revision : ScalarValues::String; }
    item def ArtifactReference { attribute identity : ScalarValues::String; }
    item def CandidateArtifact specializes ArtifactReference;
    item def PublishedArtifact specializes ArtifactReference {
        doc /* Immutable publication identity after the publication path's applicable checks.
            Publication, source authentication and scanning do not authorize a target release. */
    }
    item def DesiredCapacity {
        attribute cpuCount[0..1] : ScalarValues::Integer;
        attribute memoryBytes[0..1] : ScalarValues::Integer;
        attribute storageBytes[0..1] : ScalarValues::Integer;
        attribute nodeCount[0..1] : ScalarValues::Integer;
        doc /* Requested changes, not selected values. The target's delegated profiles, quotas,
            topology and protected reserves determine admission; no universal limits are invented.
            Replacement, retirement and destructive shrink require explicit lifecycle authorization. */
    }
    item def ChangeBinding {
        attribute kind : ChangeKind;
        attribute requesterIdentity : ScalarValues::String;
        attribute artifactIdentity : ScalarValues::String;
        attribute configurationRevision : ScalarValues::String;
        attribute securityProfileRevision : ScalarValues::String;
        attribute targetIdentity : ScalarValues::String;
        attribute proposedChangeIdentity : ScalarValues::String;
        attribute executionIdentity : ScalarValues::String;
        attribute acceptedBaseRevision : ScalarValues::String;
        doc /* Stable identities of the exact proposal, including its complete operation/payload.
            A capacity change identifies the selected image and full requested capacity change;
            an image format alone does not determine whether it is a template, node or workload.
            These are references, not credentials or a claim that a particular digest protocol exists. */
    }
    item def ChangeProposal {
        item proposalDetails : ChangeBinding;
        ref item artifact : ArtifactReference;
        item capacity[0..1] : DesiredCapacity;
        bind artifact.identity = proposalDetails.artifactIdentity;
    }
    item def ChangeDecision {
        item authorizedBinding : ChangeBinding;
        attribute granted : ScalarValues::Boolean;
        attribute current : ScalarValues::Boolean;
        attribute authenticated : ScalarValues::Boolean;
        attribute scopePermitted : ScalarValues::Boolean;
        attribute protectedBaselinePolicyRespected : ScalarValues::Boolean;
        doc /* A decision's captured proposal identity, rather than a mutable UI approval flag.
            The credential holder checks actual authenticated identity, policy, expiry and
            requested scope. The model selects no expiry duration or two-person approval rule.
            Non-baseline operations preserve the selected mandatory security/root baseline.
            Tier 0 platform-baseline authoring may revise it only under explicit profile-authoring
            authority; every operation must respect its applicable protected-baseline policy.
            An in-policy automated decision is allowed; routine capacity needs no separate
            manual Tier 0 sizing approval. Untrusted request data cannot assert these findings. */
    }
    item def AcceptedState {
        attribute revision : ScalarValues::String;
        attribute owningTier : HomelabLogicalArchitecture::TierKind;
        attribute scopeIdentity : ScalarValues::String;
        attribute stateOwnerIdentity : ScalarValues::String;
        attribute resourceWriterIdentity : ScalarValues::String;
        item acceptedChange[0..1] : ChangeBinding;
        doc /* Tier-owned definitions and original resource/state bindings. Protected execution
            retains backend custody and serializes writes; source hosting is not the only copy.
            The resource's ongoing writer is distinct from the requester or a general CI job. */
    }
    item def ApprovedRecoveryWriter {
        attribute owningTier : HomelabLogicalArchitecture::TierKind;
        attribute scopeIdentity : ScalarValues::String;
        attribute stateOwnerIdentity : ScalarValues::String;
        attribute writerIdentity : ScalarValues::String;
        attribute authorized : ScalarValues::Boolean;
        ref part executor[0..1];
        doc /* Independently verified authority record for the original resource/state scope.
            The verifier checks the actual executor and current grant. Missing or unverified
            authority yields authorized=false. Control and Tier 1 keep distinct scoped writers.
            Tier 2 uses its scoped writer, including a Tier 1 executor only with the explicit
            grant. Owning tier identifies the state scope; writer placement and product are
            selected per scope. Delegated VM execution remains with Infrastructure Control. */
    }
    item def ChangeOutcome {
        ref item proposal[0..1] : ChangeProposal;
        ref item resultingState : AcceptedState;
        doc /* Scoped outcome/revision evidence. Return no infrastructure tokens, raw plans or
            protected state. A completed-operation retry may observe the same authorized result;
            it must not reuse a decision for a new execution, payload, target or accepted base. */
    }

    action def AssessChangeAuthority {
        in item proposal : ChangeProposal;
        in item currentState : AcceptedState;
        out item decision : ChangeDecision;
        doc /* At the write-credential boundary, inspect the actual proposal and authenticated
            decision against current accepted state. Hold the appropriate state/write exclusion
            through application, or recheck before writing. Missing/expired approval and changed
            proposal/base are denied, including direct API calls and restarted workflow stages. */
    }
    action def ApplyAcceptedChange {
        in item proposal : ChangeProposal;
        in item decision : ChangeDecision;
        in item currentState : AcceptedState;
        out item outcome : ChangeOutcome;
        out attribute newRevisionCommitted : ScalarValues::Boolean;
        bind outcome.proposal = proposal;
        bind outcome.resultingState.owningTier = currentState.owningTier;
        bind outcome.resultingState.scopeIdentity = currentState.scopeIdentity;
        bind outcome.resultingState.stateOwnerIdentity = currentState.stateOwnerIdentity;
        bind outcome.resultingState.acceptedChange = proposal.proposalDetails;
        doc /* Apply only the admitted operation using the scope's existing state and authorized
            writer. Serialize state mutations and fence a former writer before an explicit
            writer handoff. Persist accepted revision/resource bindings and sanitized outcome;
            set newRevisionCommitted only once the admitted new revision is recorded. An observed
            retry, failed application or approval alone does not publish an additional revision.
            Do not let an independent pipeline/reconciler compete for the same resources. */
    }
    action def RefuseChange {
        in item proposal : ChangeProposal;
        in item currentState : AcceptedState;
        out item outcome : ChangeOutcome;
        bind outcome.proposal = proposal;
        bind outcome.resultingState = currentState;
        doc /* Refuse the new write and preserve last accepted state/resources. An unavailable
            source/approval service or absent request is not deletion approval. Report a blocked
            or denied outcome; recording it does not grant infrastructure/state access. */
    }
    action def GuardedChange {
        in item proposal : ChangeProposal;
        in item currentState : AcceptedState;
        out item outcome : ChangeOutcome = if permitted ? apply.outcome else refuse.outcome;
        out item newlyCommittedState[0..1] : AcceptedState = if permitted ?
            (if apply.newRevisionCommitted ? apply.outcome.resultingState else null) else null;
        attribute expectedKind : ChangeKind;
        action assess : AssessChangeAuthority {
            in item :>> proposal = GuardedChange::proposal;
            in item :>> currentState = GuardedChange::currentState;
        }
        attribute operationReady : ScalarValues::Boolean default = true;
        attribute permitted : ScalarValues::Boolean =
            operationReady and assess.decision.granted and assess.decision.current and assess.decision.authenticated and
            assess.decision.scopePermitted and assess.decision.protectedBaselinePolicyRespected and
            proposal.proposalDetails.kind == expectedKind and
            proposal.proposalDetails.kind == assess.decision.authorizedBinding.kind and
            proposal.proposalDetails.requesterIdentity == assess.decision.authorizedBinding.requesterIdentity and
            proposal.proposalDetails.artifactIdentity == assess.decision.authorizedBinding.artifactIdentity and
            proposal.proposalDetails.configurationRevision == assess.decision.authorizedBinding.configurationRevision and
            proposal.proposalDetails.securityProfileRevision == assess.decision.authorizedBinding.securityProfileRevision and
            proposal.proposalDetails.targetIdentity == assess.decision.authorizedBinding.targetIdentity and
            proposal.proposalDetails.proposedChangeIdentity == assess.decision.authorizedBinding.proposedChangeIdentity and
            proposal.proposalDetails.executionIdentity == assess.decision.authorizedBinding.executionIdentity and
            proposal.proposalDetails.acceptedBaseRevision == assess.decision.authorizedBinding.acceptedBaseRevision and
            proposal.proposalDetails.acceptedBaseRevision == currentState.revision;
        action apply : ApplyAcceptedChange {
            in item :>> proposal = GuardedChange::proposal;
            in item :>> currentState = GuardedChange::currentState;
            in item :>> decision = GuardedChange::assess.decision;
        }
        action refuse : RefuseChange {
            in item :>> proposal = GuardedChange::proposal;
            in item :>> currentState = GuardedChange::currentState;
        }
        first start;
        then assess;
        then decide;
        if permitted then apply;
        else refuse;
        doc /* Typed decision/data and guarded alternative paths, not a simulator result.
            Authority findings remain external implementation obligations; unknown findings
            cannot be credited as permission. Specializations with additional preconditions
            redefine operationReady. None can bypass the common decision. Applying a change
            still needs data protection and qualified rollback/recovery procedures. */
    }
    action def CapacityChange specializes GuardedChange {
        attribute :>> expectedKind = ChangeKind::capacity;
    }
    action def PlatformBaselinePublication specializes GuardedChange {
        attribute :>> expectedKind = ChangeKind::platformBaseline;
        doc /* Tier 0 publishes the base template and mandatory security/trust/root settings.
            Preserve per-node/cluster identities; a reusable template embeds no shared node key.
            Publishing a template does not update or replace existing guests. */
    }
    action def <'HL-FN-MAINTENANCE'> ConsumerNodeMaintenance specializes GuardedChange {
        attribute :>> expectedKind = ChangeKind::consumerMaintenance;
        doc /* The consuming tier maintains its deployed cluster/nodes using approved immutable
            inputs, within Tier 0's protected baseline. It cannot change protected root/security
            fields or gain Proxmox/fabric credentials. Preserve independent cluster authority and
            quorum during rollout; VM replacement crosses the separate infrastructure lifecycle. */
    }
    action def ArtifactRelease specializes GuardedChange {
        attribute :>> expectedKind = ChangeKind::release;
        doc /* Only a newly committed revision leaves on newlyCommittedState. Denial returns the old
            revision on outcome and leaves publication unchanged, while existing reconciliation
            of the previous revision may continue under its own authority. The release writer
            publishes intent; the scoped reconciler owns runtime writes and credentials. */
    }
    action def BuildCandidate {
        in item source : ReviewedSource;
        out item artifact : CandidateArtifact;
    }
    action def VerifyAndPublishCandidate {
        in item candidate : CandidateArtifact;
        out item artifact : PublishedArtifact;
        doc /* Apply applicable authenticity, integrity, publication and quarantine gates.
            Neither source review nor successful publication selects an authorized target release. */
    }
    item def ReconciliationPrerequisiteFinding {
        attribute revision : ScalarValues::String;
        attribute scopeIdentity : ScalarValues::String;
        attribute activeWriterIdentity : ScalarValues::String;
        attribute scopedAuthorityAndPolicyVerified : ScalarValues::Boolean;
        attribute declaredDependenciesReady : ScalarValues::Boolean;
        attribute compatibleRestoreRequired : ScalarValues::Boolean;
        attribute acceptedCompatibleRestoreObserved : ScalarValues::Boolean;
        attribute intentionalPause : ScalarValues::Boolean;
        doc /* Observed for the requested reconciliation scope, revision and existing writer.
            The scope owner verifies complete prerequisite and lifecycle evidence. A caller
            claim or controller health alone supplies no restore or readiness finding. */
    }
    action def ReconcileAcceptedState {
        in item acceptedState : AcceptedState;
        out item outcome : ChangeOutcome;
        bind outcome.resultingState = acceptedState;
        action observePrerequisites {
            out item readiness[0..1] : ReconciliationPrerequisiteFinding;
            doc /* Read current desired state, declared dependency readiness, applicable restore
                acceptance, restricted writer and deliberate pause before touching the consumer. */
        }
        attribute readyToApply : ScalarValues::Boolean =
            if SequenceFunctions::size(observePrerequisites.readiness) == 1 ?
                (observePrerequisites.readiness.scopedAuthorityAndPolicyVerified and
                 observePrerequisites.readiness.declaredDependenciesReady and
                 observePrerequisites.readiness.revision == acceptedState.revision and
                 observePrerequisites.readiness.scopeIdentity == acceptedState.scopeIdentity and
                 observePrerequisites.readiness.activeWriterIdentity == acceptedState.resourceWriterIdentity and
                 not observePrerequisites.readiness.intentionalPause and
                 (not observePrerequisites.readiness.compatibleRestoreRequired or
                  observePrerequisites.readiness.acceptedCompatibleRestoreObserved)) else false;
        action applyOrCorrectDrift {
            doc /* The existing scoped writer may apply only the accepted revision. A separate
                outcome check observes the actual target and service compatibility. */
        }
        action holdDependentConsumer {
            doc /* Keep accepted intent and the existing scoped writer. Do not initialize empty
                replacement data, apply a dependent change or resume paused targets. Reobserve
                the prerequisites on a later authorized reconciliation attempt. */
        }
        first start;
        then observePrerequisites;
        then decide;
        if readyToApply then applyOrCorrectDrift;
        else holdDependentConsumer;
        doc /* Observe readiness under the owning tier's accepted contract. Readiness does not
            grant release authority. Source loss retains accepted state. Tier 0 uses its own
            independent protected reconciliation and credential scope. */
    }
    action def CheckRetainedChangeInputs {
        in item retainedState : AcceptedState;
        in item inputs : PlatformLogicalArchitecture::RetainedRecoveryInputs;
        out attribute compatible : ScalarValues::Boolean;
        doc /* Inspect independent, authorized code/artifacts, original state bindings and
            credentials against the selected compatible data/backup checkpoint. Missing material,
            an untrusted revision or incompatible state leaves recovery blocked, not initialized
            with a replacement identity. Broader dataset recovery uses the existing Ops contract. */
    }
    action def RestoreAcceptedChangeState {
        in item retainedState : AcceptedState;
        in item inputs : PlatformLogicalArchitecture::RetainedRecoveryInputs;
        out item restoredState : AcceptedState;
        bind restoredState.owningTier = retainedState.owningTier;
        bind restoredState.scopeIdentity = retainedState.scopeIdentity;
        bind restoredState.stateOwnerIdentity = retainedState.stateOwnerIdentity;
        bind restoredState.resourceWriterIdentity = retainedState.resourceWriterIdentity;
        bind restoredState.revision = retainedState.revision;
        bind restoredState.acceptedChange = retainedState.acceptedChange;
        doc /* Restore the accepted intent and original resource/state bindings; restore/check
            compatible prerequisite data separately before allowing its consumer writer. Fence
            stale executions, preserve intentional pauses, and establish exactly one scoped writer.
            Restoring intent is not proof of complete data recovery or acknowledged-write durability. */
    }
    action def RecoverAcceptedChangeState {
        in item retainedState : AcceptedState;
        in item inputs : PlatformLogicalArchitecture::RetainedRecoveryInputs;
        in item approvedWriter : ApprovedRecoveryWriter;
        out item restoredState[0..1] : AcceptedState =
            if canResume ? restore.restoredState else null;
        attribute canResume : ScalarValues::Boolean = check.compatible and approvedWriter.authorized and
            SequenceFunctions::size(approvedWriter.executor) == 1 and
            approvedWriter.owningTier == retainedState.owningTier and
            approvedWriter.scopeIdentity == retainedState.scopeIdentity and
            approvedWriter.stateOwnerIdentity == retainedState.stateOwnerIdentity and
            approvedWriter.writerIdentity == retainedState.resourceWriterIdentity;
        action check : CheckRetainedChangeInputs {
            in item :>> retainedState = RecoverAcceptedChangeState::retainedState;
            in item :>> inputs = RecoverAcceptedChangeState::inputs;
        }
        action restore : RestoreAcceptedChangeState {
            in item :>> retainedState = RecoverAcceptedChangeState::retainedState;
            in item :>> inputs = RecoverAcceptedChangeState::inputs;
        }
        action blocked { action reportMissingOrIncompatibleInputsOrWriter; }
        first start;
        then action fenceStaleExecution;
        then check;
        then decide;
        if canResume then restore;
        else blocked;
    }

    action <'HL-FN-CAPACITY'> changeCapacity : CapacityChange;
    action <'HL-FN-BASELINE'> publishPlatformBaseline : PlatformBaselinePublication;
    action <'HL-FN-MAINTENANCE-LAB'> maintainLabNodes : ConsumerNodeMaintenance;
    action <'HL-FN-MAINTENANCE-SERVICES'> maintainServicesNodes : ConsumerNodeMaintenance;
    action <'HL-FN-MAINTENANCE-CONTROL'> maintainControlNodes : ConsumerNodeMaintenance;
    action <'HL-FN-BUILD-CANDIDATE'> buildCandidate : BuildCandidate;
    action <'HL-FN-PUBLISH-CANDIDATE'> publishCandidate : VerifyAndPublishCandidate;
    action <'HL-FN-RELEASE'> releaseChange : ArtifactRelease;
    action <'HL-FN-RECONCILE'> reconcileAcceptedState : ReconcileAcceptedState;
    action <'HL-FN-CHANGE-RECOVERY'> recoverChangeState : RecoverAcceptedChangeState;
    action <'HL-FN-CONTROL-RECONCILE'> resumeProtectedAcceptedState : ReconcileAcceptedState;
    action <'HL-FN-RESUME-APPROVED-WRITER'> resumeApprovedWriter : ReconcileAcceptedState;
    flow <'HL-CHANGE-CANDIDATE-FLOW'> of CandidateArtifact
        from buildCandidate.artifact to publishCandidate.candidate;
    flow <'HL-CHANGE-PUBLISHED-FLOW'> of PublishedArtifact
        from publishCandidate.artifact to releaseChange.proposal.artifact;
    flow <'HL-CHANGE-ACCEPTED-FLOW'> of AcceptedState
        from releaseChange.newlyCommittedState to reconcileAcceptedState.acceptedState;
    flow <'HL-CHANGE-RECOVERED-FLOW'> of AcceptedState
        from recoverChangeState.restoredState to resumeApprovedWriter.acceptedState;

    allocation <'HL-ALLOC-CAPACITY'> allocate changeCapacity
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-BASELINE'> 'Baseline publication' allocate publishPlatformBaseline
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-MAINTENANCE-LAB'> allocate maintainLabNodes
        to HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    allocation <'HL-ALLOC-MAINTENANCE-SERVICES'> allocate maintainServicesNodes
        to HomelabLogicalArchitecture::context.homelab.'Services KaaS';
    allocation <'HL-ALLOC-MAINTENANCE-CONTROL'> allocate maintainControlNodes
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    allocation <'HL-ALLOC-CANDIDATE-BUILD'> allocate buildCandidate
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Build;
    allocation <'HL-ALLOC-CANDIDATE-PUBLICATION'> allocate publishCandidate
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Publication;
    allocation <'HL-ALLOC-CHANGE-RELEASE'> allocate releaseChange
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release;
    allocation <'HL-ALLOC-CHANGE-RECONCILE'> allocate reconcileAcceptedState
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation;
    allocation <'HL-ALLOC-CHANGE-RECOVERY'> allocate recoverChangeState
        to HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Recovery;
    allocation <'HL-ALLOC-CONTROL-RECONCILE'> allocate resumeProtectedAcceptedState
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-RESUME-APPROVED-WRITER'> allocate resumeApprovedWriter
        to recoverChangeState.approvedWriter.executor;
    dependency <'HL-CHANGE-INTAKE-INPUT'> 'Controlled acquisition when needed'
        from publishCandidate to SoftwareIntakeFunctionalArchitecture::provideControlledSoftware;
    dependency <'HL-CHANGE-BASELINE-RECOVERY'> 'Independent baseline publication inputs'
        from publishPlatformBaseline to HomelabLogicalArchitecture::context::'Management computer';
}
