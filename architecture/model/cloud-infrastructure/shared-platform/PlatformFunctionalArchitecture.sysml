package PlatformFunctionalArchitecture {
    private import HomelabRecoveryRequirements::AssessRestoration;
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabChangeFunctionalArchitecture::AcceptedState;
    private import HomelabChangeFunctionalArchitecture::ChangeProposal;
    private import HomelabChangeFunctionalArchitecture::GuardedChange;
    private import PlatformLogicalArchitecture::TemplateDerivedGuest;
    private import PlatformLogicalArchitecture::TemplateRevision;
    private import HomelabLogicalArchitecture::TierKind;

    private import ScalarValues::Integer;
    private import PlatformRequirements::CapacityScope;
    private import HomelabRecoveryRequirements::FailureRestorationPlan;

    action def <'HL-FN-TEMPLATE-TRIAL'> QualifyTemplate {
        in item candidate : HomelabChangeFunctionalArchitecture::CandidateArtifact;
        in attribute observedRevision : String;
        in attribute evidenceCurrent : Boolean;
        in attribute profileVerified : Boolean;
        in attribute independentBoot : Boolean;
        in attribute managementConfirmed : Boolean;
        in attribute recoveryReady : Boolean;
        out item reviewed : TemplateRevision;
        bind reviewed.source = candidate;
        out attribute passed : Boolean = PlatformRequirements::TemplateQualified(
            candidate.identity, observedRevision, evidenceCurrent, profileVerified,
            independentBoot, managementConfirmed, recoveryReady);
        doc /* Match independently observed image, plan and effective device settings to
            the candidate. Verify protected settings, unique identity, a full clone booting
            its own disk and the management response. Confirm retained recovery inputs.
            Unknown findings fail. Trial authority does not admit production clones. */
    }

    action def <'HL-FN-QUALIFIED-PUBLICATION'> QualifiedTemplatePublication
            specializes HomelabChangeFunctionalArchitecture::PlatformBaselinePublication {
        in item proposal : ChangeProposal :>> GuardedChange::proposal;
        in item currentState : AcceptedState :>> GuardedChange::currentState;
        ref action trial : QualifyTemplate;
        bind proposal.artifact = trial.reviewed;
        attribute operationReady : Boolean :>> GuardedChange::operationReady =
            trial.passed and currentState.owningTier == TierKind::tier0 and
            trial.reviewed.identity != "" and trial.reviewed.securityProfileRevision != "" and
            trial.reviewed.securityProfileRevision == proposal.proposalDetails.securityProfileRevision;
        ref item published[0..1] : TemplateRevision =
            if SequenceFunctions::size(GuardedChange::newlyCommittedState) == 1 ? trial.reviewed else null;
        doc /* Qualify before admitting the exact publication under Tier 0 authority.
            A failed or interrupted attempt emits no active revision. Preserve prior
            records. Withdraw eligibility before overwriting a source. Requalify a
            replacement or rollback through the same gate. No guest update is implied. */
    }

    item def <'HL-GUEST-TEMPLATE-ORIGIN'> TemplateOriginCheck specializes GuestProvisioningInputs::GuestKeyedRecord {
        attribute approvedSelection : String;
        attribute requestedRevision : String;
        attribute createsGuest : Boolean;
        ref item recorded : TemplateRevision;
        attribute approvalActive : Boolean;
        attribute allowed : Boolean = GuestProvisioningInputs::GuestKeyedRecord::logicalHostKey != "" and
            approvedSelection != "" and
            recorded.securityProfileRevision != "" and PlatformRequirements::TemplateSourceAllowed(
                createsGuest, requestedRevision, recorded.identity, approvalActive);
        doc /* One key in the exact authorized selection of guest revisions. Resolve a
            new source from active approval. For a retained guest use the recorded birth
            revision of that key and VM identity. A group can contain both cases. */
    }

    action def <'HL-FN-DELEGATE-TEMPLATE'> DelegateTemplateCapacity
            specializes HomelabChangeFunctionalArchitecture::CapacityChange {
        in item proposal : ChangeProposal :>> GuardedChange::proposal;
        in item currentState : AcceptedState :>> GuardedChange::currentState;
        attribute consumer : TierKind;
        attribute authorizedScope : String;
        attribute policyAllowsPlan : Boolean;
        attribute planStillExact : Boolean;
        attribute protectedWriter : Boolean;
        attribute exclusiveState : Boolean;
        attribute unusedExecution : Boolean;
        ref item origins[1..*] : TemplateOriginCheck;
        attribute operationReady : Boolean :>> GuardedChange::operationReady =
            PlatformRequirements::DelegatedWriteAllowed(
                consumer, currentState.owningTier, authorizedScope, currentState.scopeIdentity,
                policyAllowsPlan, planStillExact, protectedWriter, exclusiveState, unusedExecution) and
            origins->ControlFunctions::forAll {
                in origin : TemplateOriginCheck;
                origin.allowed and origin.approvedSelection == proposal.artifact.identity and
                    origin.recorded.securityProfileRevision == proposal.proposalDetails.securityProfileRevision
            };
        doc /* The protected writer resolves the grant, policy and original state independently
            of the request. Check the entire planned scope and each selected guest at apply.
            Any creation needs active approval. For a retained guest verify original provenance
            and reject replacement, source mutation and destructive changes. Check signed-off
            code, inputs, exact plan, quotas and placement again under exclusion. An already
            consumed grant cannot write again. Reconcile an uncertain result before a fresh
            authorization. The decision supplies neither guest handoff nor HA qualification. */
    }
    dependency <'HL-FN-DELEGATED-SCOPE'> from DelegateTemplateCapacity to PlatformRequirements::boundedDelegation;
    dependency <'HL-FN-DELEGATED-SOURCE'> from DelegateTemplateCapacity to QualifiedTemplatePublication::published;
    dependency <'HL-FN-TEMPLATE-TRIAL-OBLIGATION'> from QualifyTemplate
        to HomelabSystemSpecification::reusableGuestTemplates;

    item def DestinationBudget {
        attribute capacity : Integer;
        attribute reserved : Integer;
        attribute demand : Integer[0..*] ordered nonunique;
        attribute fits : Boolean = PlatformConfiguration::ResourceBudgetFits(capacity, reserved, demand);
        doc /* One resource at one destination in consistent units. Include all retained
            and concurrently assigned demand exactly once. Preserve protected reserves. */
    }
    item def VotingEvidence {
        attribute configuredVotes : Integer;
        attribute requiredVotes : Integer;
        attribute availableVotes : Integer;
        attribute retained : Boolean = PlatformConfiguration::QuorumRetained(
            configuredVotes, requiredVotes, availableVotes);
        doc /* One actual voting domain. Preserve its configured denominator and any
            stricter threshold. Credit only votes reachable in this scenario, including
            a witness only where its authority and reachability are qualified. */
    }
    item def PlacementEvidence {
        ref part drained[0..1] : PlatformProductArchitecture::ProxmoxHostRuntime;
        ref part failed[0..*] : PlatformProductArchitecture::ProxmoxHostRuntime;
        ref part surviving[0..*] : PlatformProductArchitecture::ProxmoxHostRuntime;
        doc Scope /* Partition the selection by runtime identity. An evacuated host is
            excluded for every subsequent failure in this window. A recovery destination
            must survive this case. Measure service before crediting any restart. */
        item resources[1..*] : DestinationBudget;
        item votingDomains[1..*] : VotingEvidence;
        item replicatedPools[0..*] : PlatformConfiguration::ReplicaEvidence;
        attribute completeScope : Boolean;
        attribute eligibleAssignments : Boolean;
        attribute peersSeparated : Boolean;
        attribute storageQualified : Boolean;
        attribute networkQualified : Boolean;
        attribute accepted : Boolean = PlatformConfiguration::CombinedPlacementAllowed(
            completeScope, eligibleAssignments, peersSeparated,
            resources->ControlFunctions::forAll { in budget : DestinationBudget; budget.fits },
            votingDomains->ControlFunctions::forAll { in votes : VotingEvidence; votes.retained },
            storageQualified and replicatedPools->ControlFunctions::forAll {
                in pool : PlatformConfiguration::ReplicaEvidence; pool.fits
            }, networkQualified);
        doc /* One common assignment of all affected guests for this case. Keep surviving
            guests in place. Check each eligible destination, resource and voting domain
            on the same assignment. Verify disk access, replica and I/O floors, required
            devices, guest attachments and permitted service paths. For completeScope
            include every replicated backing once, with its own surviving host set.
            Keep the original absent set for manager coverage, votes and I/O. For
            the rebuild check consider each possible first failed member to return.
            Keep every other missing host out. Measure management continuity over
            the whole incident independently of surviving daemon placement. */
    }
    action def AssessCombinedCapacity {
        in part topology : PlatformConfiguration::DeploymentTopology;
        in item restoration : FailureRestorationPlan;
        in attribute restorationApproved : Boolean;
        bind restoration.sla = topology.policy.agreement;
        in item observations[0..*] : PlatformConfiguration::HostReading;
        in item storageReadings[0..*] : PlatformConfiguration::StorageReading;
        doc Discovery /* For an instrumented inventory, compare one fresh observation per
            selected physical host with its approved hardware and storage assignments.
            Withhold exactMembership on missing or conflicting observations. Resolve
            every contributing capacity before evaluating placement. When storage
            qualification is selected, include every local budget, shared free space
            and any required rebuild budget in the coverage check. */
        in item scenarios[1..*] : PlacementEvidence;
        in attribute exactMembership : Boolean;
        in attribute allCasesCovered : Boolean;
        out attribute admissible : Boolean = exactMembership and allCasesCovered and
            HomelabRecoveryRequirements::PlanReady(restorationApproved, restoration) and
            storageReadings->ControlFunctions::forAll {
                in reading : PlatformConfiguration::StorageReading; reading.fits
            } and
            PlatformConfiguration::TopologyAllowed(topology.maintenance,
                topology.approvedHosts, topology.configuration.hostCount) and
            scenarios->ControlFunctions::forAll {
                in scenario : PlacementEvidence;
                scenario.accepted and PlatformConfiguration::OutagePopulation(
                    topology.approvedHosts, topology.maintenance,
                    SequenceFunctions::size(scenario.drained), SequenceFunctions::size(scenario.failed),
                    topology.policy.agreement.requiredHostLosses, SequenceFunctions::size(scenario.surviving),
                    topology.policy.minimumOnlineHosts) and
                topology.runtimes.hosts->ControlFunctions::forAll {
                    in runtimeMember : PlatformProductArchitecture::ProxmoxHostRuntime;
                    (SequenceFunctions::includes(scenario.drained, runtimeMember) or
                     SequenceFunctions::includes(scenario.failed, runtimeMember) or
                     SequenceFunctions::includes(scenario.surviving, runtimeMember))
                }
            };
        doc Coverage /* Reconcile the approved physical hosts, runtimes, assignments and
            complete workload inventory to one revision. Include healthy placement and
            every combination through the SLA host-loss budget. For maintenance, choose a safe
            evacuation per target and use that same placement for all remaining loss sets. Check the surviving
            function before crediting any required restart. Refuse missing cases, mixed
            revisions and unknown inputs. Re-evaluate observed changes independently. */
    }
    action <'HL-FN-PLATFORM-COMBINED-CAPACITY'> assessCombinedCapacity : AssessCombinedCapacity;
    allocation <'HL-ALLOC-COMBINED-CAPACITY'> allocate assessCombinedCapacity
        to HomelabLogicalArchitecture::Homelab::'Shared platform'::Control;
    dependency <'HL-COMBINED-OBLIGATION'> 'Admission criteria' from assessCombinedCapacity
        to PlatformRequirements::combinedCapacity;
    dependency <'HL-COMBINED-SELECTION'> 'Selected topology' from assessCombinedCapacity
        to PlatformConfiguration::DeploymentTopology;
    dependency <'HL-COMBINED-SCREEN'> 'Joint placement' from assessCombinedCapacity
        to PlatformConfiguration::CombinedPlacementAllowed;
    dependency <'HL-COMBINED-BUDGET'> 'Per destination' from assessCombinedCapacity
        to PlatformConfiguration::ResourceBudgetFits;
    dependency <'HL-COMBINED-VOTES'> 'Per voting domain' from assessCombinedCapacity
        to PlatformConfiguration::QuorumRetained;
    dependency <'HL-ADMISSION-INVENTORY'> from assessCombinedCapacity to PlatformConfiguration::HostCapacityMatches;
    dependency <'HL-ADMISSION-TOTAL'> from assessCombinedCapacity to PlatformConfiguration::TotalCommitment;
    dependency <'HL-ADMISSION-RAM'> from assessCombinedCapacity to PlatformConfiguration::UnsharedCapacity;
    dependency <'HL-ADMISSION-CPU'> from assessCombinedCapacity to PlatformConfiguration::CpuCapacity;
    dependency <'HL-ADMISSION-CEPH'> from assessCombinedCapacity to PlatformConfiguration::ReplicatedCapacity;
    dependency <'HL-ADMISSION-REBUILD'> from assessCombinedCapacity to PlatformConfiguration::RebuildCapacity;
    dependency <'HL-ADMISSION-RETURN'> from assessCombinedCapacity to PlatformConfiguration::RebuildAtMilestone;
    dependency <'HL-ADMISSION-MANAGERS'> from assessCombinedCapacity to PlatformConfiguration::ManagerRetained;
    dependency <'HL-ADMISSION-RENEWAL'> from assessCombinedCapacity to PlatformConfiguration::ProtectionRenewed;
    dependency <'HL-COMBINED-ADMISSION'> 'Protected pool admission' from DelegateTemplateCapacity
        to assessCombinedCapacity;
    dependency <'HL-COMBINED-DRAIN'> 'Drain plan' from MaintainHost::preflight to assessCombinedCapacity;
    dependency <'HL-COMBINED-RETURN'> 'Reassess observed placement' from MaintainHost::reviewResume
        to assessCombinedCapacity;
    dependency <'HL-COMBINED-RECHECK'> 'Protected groups sharing a pool' from VmGroupProtection::requalify
        to assessCombinedCapacity;

    item def CapacityReadback {
        attribute ready : Integer;
        attribute eligibleHosts : Integer;
        attribute currentExactMembership : Boolean;
        attribute placementConfirmed : Boolean;
        attribute providersHealthy : Boolean;
        attribute safeguardsConfirmed : Boolean;
        doc /* One fresh observation of the whole selection. Match every identity to
            the approved population. Check placement, backing, networks and usable
            capacity. Check recoverability of an individual guest, effective supervision
            and separation of a protected group, or independent hosts, quorum and state
            for an HA cluster. Unknown or stale inputs cannot give positive findings. */
    }
    action def CheckCapacity {
        in attribute scope : CapacityScope;
        in attribute selected : Integer;
        in item observed : CapacityReadback;
        out attribute qualified : Boolean = PlatformRequirements::CapacityQualified(
            scope, selected, observed.ready, observed.eligibleHosts, observed.currentExactMembership,
            observed.placementConfirmed, observed.providersHealthy, observed.safeguardsConfirmed);
    }

    action def <'HL-BEHAVIOR-HOST-MAINTENANCE'> MaintainHost {
        in attribute selectedCount : Integer;
        ref part units[selectedCount] : PlatformProductArchitecture::ProxmoxHostRuntime;
        in attribute maintenanceTarget : String;
        in item plan : FailureRestorationPlan;
        in attribute planApproved : Boolean;
        in attribute changeAuthorized : Boolean;
        in attribute drainPlanQualified : Boolean;
        doc /* One named host per change. Qualify the current selection and model the
            whole drain before moving anything. Require a safe path for every workload,
            including non-migratable guests. Check service probes, restoration plans,
            quorum, storage, network and concurrent capacity with that host absent and
            for each further host loss covered by the retained HA claim. */
        action preflight : CheckCapacity {
            in attribute :>> scope = CapacityScope::haHosts;
            in attribute :>> selected = selectedCount;
        }
        action deferWork {
            doc /* Preserve the current selection. Report the missing authority or evidence. */
        }
        action drainHost {
            doc /* Block new placement on the target. Move workloads only as authorized.
                Preserve peer separation and active HA supervision throughout. */
        }
        action checkDrain : CheckCapacity {
            in attribute :>> scope = CapacityScope::haHosts;
            in attribute :>> selected = selectedCount - 1;
            doc /* Read back the exact remaining hosts and workloads. Confirm the target
                is evacuated and excluded. Recheck the plan's safety conditions against
                actual placement without changing any configured voting threshold. */
        }
        action serviceHost {
            in attribute unexpectedHostLoss : Boolean;
            in attribute protectionMaintained : Boolean;
            doc /* Monitor the drained selection. An unexpected host loss interrupts
                planned work immediately, even when other services are still available. */
        }
        action <'HL-MAINT-SUSPEND'> suspendWork {
            in attribute failedHost : String;
            out attribute remaining : Integer = selectedCount - 2;
            doc /* Hold the target out of placement. Withdraw the previous qualification,
                identify the other failed host and record the original SLA event. */
        }
        action assessDeadlines : AssessRestoration {
            in item :>> plan = MaintainHost::plan;
            in attribute :>> approvedPlanAndSla = planApproved;
            doc /* For each affected service, keep both milestones running through holds
                and retries. Preserve earlier misses independently of operational recovery. */
        }
        action assessIncident {
            in attribute survivingPathVerified : Boolean;
            in attribute recoveryAuthorized : Boolean;
            in attribute safePathConfirmed : Boolean;
            out attribute serviceContinues : Boolean =
                PlatformRequirements::SurvivorPath(suspendWork.remaining, survivingPathVerified);
            out attribute safe : Boolean = PlatformRequirements::RepairAllowed(
                HomelabRecoveryRequirements::PlanReady(planApproved, plan),
                recoveryAuthorized, safePathConfirmed);
            doc /* Verify survivor quorum and service independently. Escalate an unsafe
                path. The maintenance approval grants no repair authority. */
        }
        action <'HL-MAINT-RESTORE-FAILED'> restoreFailedHost {
            in attribute returnedHost : String;
            doc /* Prioritize the unexpectedly failed host. Reconcile fencing, state
                and membership. If service did not continue, execute the authorized
                recovery procedure and verify the function independently of rejoin. */
        }
        action checkRecoveredPool : CheckCapacity {
            in attribute :>> scope = CapacityScope::haHosts;
            in attribute :>> selected = selectedCount - 1;
            doc /* Require the exact drained selection, current quorum, placement,
                storage, network and state catch-up including the recovered host. */
        }
        action reviewResume {
            in attribute targetExcluded : Boolean;
            in attribute servicesConfirmed : Boolean;
            in attribute renewedAuthority : Boolean;
            out attribute permitted : Boolean = PlatformRequirements::MaintenanceResumeAllowed(
                maintenanceTarget, suspendWork.failedHost, restoreFailedHost.returnedHost,
                targetExcluded, checkRecoveredPool.qualified, servicesConfirmed, renewedAuthority);
        }
        action returnTarget {
            doc /* After completing planned work, verify the original target's health,
                rejoin and state catch-up before releasing it for placement. */
        }
        action requalify : CheckCapacity {
            in attribute :>> scope = CapacityScope::haHosts;
            in attribute :>> selected = selectedCount;
            doc /* Require full membership, current protection and service confirmation
                after any return moves. A new target requires a fresh preflight. */
        }
        action completeWindow;
        action holdRollout {
            doc /* Block further maintenance and escalate. Continue any open incident
                under its approved plan. Reconcile changed scope under fresh authority. */
        }
        first start then preflight;
        first preflight;
        then decide;
        if (changeAuthorized and drainPlanQualified and maintenanceTarget != "" and preflight.qualified and
            HomelabRecoveryRequirements::PlanReady(planApproved, plan) and
            HomelabRecoveryRequirements::HostMaintenancePopulation(selectedCount)) then drainHost;
        else deferWork;
        first drainHost then checkDrain;
        first checkDrain;
        then decide;
        if (checkDrain.qualified) then workAllowed;
        else blocked;
        merge workAllowed;
        then serviceHost;
        first serviceHost;
        then decide;
        if (serviceHost.unexpectedHostLoss) then suspendWork;
        if (not serviceHost.unexpectedHostLoss and serviceHost.protectionMaintained) then returnTarget;
        else blocked;
        first suspendWork then assessDeadlines;
        first suspendWork then assessIncident;
        first assessIncident;
        then decide;
        if (assessIncident.safe and suspendWork.failedHost != "" and
            suspendWork.failedHost != maintenanceTarget) then restoreFailedHost;
        else blocked;
        first restoreFailedHost then checkRecoveredPool;
        first checkRecoveredPool then reviewResume;
        first reviewResume;
        then decide;
        if (reviewResume.permitted) then workAllowed;
        else blocked;
        first returnTarget then requalify;
        first requalify;
        then decide;
        if (requalify.qualified) then completeWindow;
        else blocked;
        merge blocked;
        then holdRollout;
    }
    action <'HL-FN-HOST-MAINTENANCE'> maintainHostCapacity : MaintainHost {
        in attribute :>> selectedCount = FourHostMaintenance::configuration.hostCount;
        ref part :>> units = FourHostMaintenance::runtimes.hosts;
    }
    allocation <'HL-ALLOC-HOST-MAINTENANCE'> 'Drain' allocate maintainHostCapacity
        to FourHostMaintenance::runtimes;
    dependency <'HL-FN-HOST-MAINTENANCE-RULE'> 'Maintain HA' from maintainHostCapacity
        to HomelabRecoveryRequirements::hostMaintenance;
    dependency <'HL-MAINTENANCE-DRAIN-ASSESSMENT'> 'Check the same evacuation across all losses'
        from maintainHostCapacity to assessCombinedCapacity;
    dependency <'HL-FN-HOST-MAINTENANCE-MOVE'> 'When moving a running guest'
        from MaintainHost::drainHost to PlatformAvailabilityScenarios::'Planned live VM migration';
    dependency <'HL-FN-HOST-MAINTENANCE-GROUPS'> from MaintainHost::checkDrain to VmGroupProtection;
    dependency <'HL-FN-HOST-MAINTENANCE-RETURN'> from MaintainHost::requalify
        to PlatformAvailabilityScenarios::PostRejoinPlacementQualification;
    dependency <'HL-FN-HOST-MAINTENANCE-INCIDENT'> 'Unexpected host loss'
        from MaintainHost::suspendWork to CapacityProtection::recordLoss;
    dependency <'HL-FN-HOST-MAINTENANCE-REPAIR'> from MaintainHost::restoreFailedHost
        to CapacityProtection::restoreCapacity;
    dependency <'HL-FN-HOST-MAINTENANCE-SLA'> from MaintainHost::assessDeadlines
        to HomelabRecoveryRequirements::failureRestoration;

    action def <'HL-BEHAVIOR-CAPACITY'> CapacityProtection {
        doc /* Review one selected population and one affected service per failure.
            Apply the same checks to a new selection and after each change. An incident
            withdraws the previous claim. A recovered single guest remains standalone.
            Requalification is inspection only. It never authorizes a repair or change. */
        attribute scope : CapacityScope;
        attribute selectedCount : Integer;
        ref part units[selectedCount];
        attribute changePermitted : Boolean;
        in item plan : FailureRestorationPlan;
        in attribute planApproved : Boolean;
        attribute unitLost : Boolean;
        action <'HL-CAP-ELIGIBILITY'> checkEligibility {
            in attribute eligibleHosts : Integer;
            in attribute completePlacement : Boolean;
            out attribute allowed : Boolean = changePermitted and completePlacement and
                HomelabRecoveryRequirements::PlanReady(planApproved, plan) and
                PlatformRequirements::CapacityFits(scope, selectedCount, eligibleHosts);
            doc /* Require the owner, procedure, probes and applicable SLA before
                accepting coverage. Check all intended identities, independent destinations
                and providers against the authorized request before any change. */
        }
        action <'HL-CAP-REFUSE'> refuseChange {
            doc /* Keep the accepted selection. Record unresolved placement, scope or plan. */
        }
        action <'HL-CAP-ESTABLISH'> establishCapacity {
            doc /* Apply only the accepted selection through its authorized writer.
                Reconcile existing identities and the required protection mechanisms. */
        }
        action <'HL-CAP-INITIAL'> verifySelection : CheckCapacity {
            in attribute :>> scope = CapacityProtection::scope;
            in attribute :>> selected = selectedCount;
        }
        action <'HL-CAP-MAINTAIN'> maintainSelection {
            doc /* Retain only the verified level while the evidence remains current.
                Reassess the complete selection after any change or loss of coverage. */
        }
        action <'HL-CAP-WITHHOLD'> withholdClaim {
            doc /* Preserve observations and reconcile drift before a new handoff. */
        }
        action <'HL-CAP-LOSS'> recordLoss {
            out attribute remaining : Integer = selectedCount - 1;
            out attribute redundantPopulation : Boolean =
                HomelabRecoveryRequirements::RedundantPopulation(remaining);
            out attribute haPopulation : Boolean = scope == CapacityScope::haHosts and
                HomelabRecoveryRequirements::HighAvailabilityPopulation(remaining);
            doc /* On loss of any one selected unit record the incident origin and
                withdraw the original qualification. These are structural upper bounds.
                Determine all actual affected units and services before using a survivor.
                Reopen the assessment for correlated loss or a change in failure scope. */
        }
        action <'HL-CAP-SURVIVORS'> assessSurvivors {
            in attribute survivingPathVerified : Boolean;
            out attribute serviceContinues : Boolean =
                PlatformRequirements::SurvivorPath(recordLoss.remaining, survivingPathVerified);
            doc /* The owner tests the agreed function through independent survivors
                before any repair. Record denial and integrity checks. An unconfirmed
                path gives no continuity credit, even after later service restoration. */
        }
        action <'HL-CAP-ROUTE'> assessRecovery {
            in attribute recoveryAuthorized : Boolean;
            in attribute safePathConfirmed : Boolean;
            out attribute safe : Boolean = PlatformRequirements::RepairAllowed(
                planApproved, recoveryAuthorized, safePathConfirmed);
            doc /* Confirm independent inputs, ownership and the specific approved path.
                An unsafe alternate restart does not preclude separately authorized repair
                in place. Recheck on each retry. Preserve the incident clock. */
        }
        action <'HL-CAP-ESCALATE'> escalate {
            doc /* Keep the affected capacity out of service. Retain the original
                bindings and escalate under the plan. Keep probing both milestones. */
        }
        action <'HL-CAP-SERVICE'> restoreService {
            doc /* Execute the authorized service recovery path when the function
                cannot be confirmed on survivors. Reconcile uncertain state first.
                A sole guest can require its own capacity to return before this probe. */
        }
        action <'HL-CAP-REPAIR'> restoreCapacity {
            doc /* Repair or rejoin the missing capacity under the selected authority,
                including when the service survived. Preserve safe placement. Do not
                repeat a repair already made to restore service. */
        }
        action <'HL-CAP-RECHECK'> requalify : CheckCapacity {
            in attribute :>> scope = CapacityProtection::scope;
            in attribute :>> selected = selectedCount;
        }
        action <'HL-CAP-RETURN'> confirmReturn {
            doc /* Reinstate only the selected capacity claim. This does not close
                the historical SLA verdict or prove continuity through survivors. */
        }
        action <'HL-CAP-CLOCKS'> assessDeadlines : AssessRestoration {
            in item :>> plan = CapacityProtection::plan;
            in attribute :>> approvedPlanAndSla = planApproved;
            doc /* Run from the loss onward including while blocked. The owner supplies
                the first verified service finding. Tier 0 supplies the first positive
                requalification of this selection. Retain these records across retries. */
        }

        first start then checkEligibility;
        first checkEligibility;
        then decide;
        if (checkEligibility.allowed) then establishCapacity;
        else //* No writer handoff */ refuseChange;
        first establishCapacity then verifySelection;
        first verifySelection;
        then decide;
        if (verifySelection.qualified) then maintainSelection;
        else //* Incomplete readback */ withholdClaim;
        first maintainSelection;
        if unitLost then recordLoss;
        first recordLoss then assessSurvivors;
        first recordLoss then assessDeadlines;
        first assessSurvivors then assessRecovery;
        first assessRecovery;
        then decide;
        if (assessRecovery.safe and assessSurvivors.serviceContinues) then capacityRepairDue;
        if (assessRecovery.safe and not assessSurvivors.serviceContinues) then restoreService;
        else //* Unsafe or unauthorized */ blocked;
        first restoreService then capacityRepairDue;
        merge capacityRepairDue;
        then restoreCapacity;
        first restoreCapacity then requalify;
        first requalify;
        then decide;
        if (requalify.qualified) then confirmReturn;
        else //* Protection remains degraded */ blocked;
        merge blocked;
        then escalate;

        dependency <'HL-CAP-REFUSAL'> 'Ineligible' from refuseChange to checkEligibility;
        dependency <'HL-CAP-SELECTION'> 'Admitted' from establishCapacity to checkEligibility;
        dependency <'HL-CAP-READBACK'> 'Actual state' from verifySelection to establishCapacity;
        dependency <'HL-CAP-HOLD'> 'Unconfirmed' from withholdClaim to verifySelection;
        dependency <'HL-CAP-VALID'> 'Confirmed' from maintainSelection to verifySelection;
        dependency <'HL-CAP-BASELINE'> 'Prior selection' from recordLoss to maintainSelection;
        dependency <'HL-CAP-SURVIVING'> 'Remaining units' from assessSurvivors to recordLoss;
        dependency <'HL-CAP-IMPACT'> 'Service finding' from assessRecovery to assessSurvivors;
        dependency <'HL-CAP-BLOCKED'> 'Blocked' from escalate to assessRecovery;
        dependency <'HL-CAP-SERVICE-ROUTE'> 'If needed' from restoreService to assessRecovery;
        dependency <'HL-CAP-CAPACITY-ROUTE'> 'Safe path' from restoreCapacity to assessRecovery;
        dependency <'HL-CAP-REPAIRED'> 'Fresh readback' from requalify to restoreCapacity;
        dependency <'HL-CAP-REINSTATED'> 'Qualified' from confirmReturn to requalify;
        dependency <'HL-CAP-INCOMPLETE'> 'Still degraded' from escalate to requalify;
        dependency <'HL-CAP-ORIGIN'> 'One start event' from assessDeadlines to recordLoss;
    }

    action def <'HL-BEHAVIOR-PLATFORM-PROTECTION'> VmGroupProtection specializes CapacityProtection {
        ref action request : HomelabChangeFunctionalArchitecture::CapacityChange;
        ref part group : ProxmoxHaBehavior::KeepSeparateRule;
        attribute :>> scope = CapacityScope::separatedGroup;
        ref part service : HomelabRecoveryRequirements::VmBackedService;
        attribute :>> selectedCount = service.memberCount;
        assert constraint { service.requireVmRedundancy and selectedCount == group.resourceCount }
        ref part :>> units = group.resources;
        attribute platformWriterAuthorized : Boolean;
        attribute :>> changePermitted = PlatformRequirements::GroupChangeAllowed(
            request.permitted, platformWriterAuthorized);
        doc Placement /* Derive candidates from the requested membership and eligible
            physical hosts. Apply separation within each function. Multiple functions
            can share a host. Compare balanced candidates only after meeting the hard
            constraints. Check concurrent recovery demand across groups for every loss
            before claiming the missing members can restart on the remaining hosts. */
        doc /* Verify the Tier 0 writer's authority for this exact group, rule and
            operation separately from the consumer's capacity request. Requalification
            needs no writer. Tier 0 enrolls the existing VMIDs and applies the group rule. Verify
            the full membership, actual supervision and separate physical placements
            after creation, movement, restart and repair. Keep an unplaceable VM down. */
    }
    action <'HL-FN-PLATFORM-PROTECT-VMS'> protectVmGroup : VmGroupProtection {
        ref action :>> request = HomelabChangeFunctionalArchitecture::changeCapacity;
    }
    allocation <'HL-ALLOC-PROTECT-VMS'> 'Group protection' allocate protectVmGroup
        to HomelabLogicalArchitecture::context.homelab.'Shared platform';
    dependency <'HL-FN-PROTECTION-OBLIGATION'> 'Enforce membership'
        from protectVmGroup to PlatformRequirements::protectVmGroup;
    dependency <'HL-FN-PROTECTION-PLAN'> 'Group scope' from protectVmGroup to HomelabChangeFunctionalArchitecture::changeCapacity;
    dependency <'HL-FN-PROTECTION-PROVIDER'> from protectVmGroup
        to PlatformProductArchitecture::ProxmoxVirtualization::protectedGroups;

    allocation <'HL-ALLOC-CAP-ADMIT'> allocate protectVmGroup.checkEligibility
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-CAP-REPAIR'> allocate protectVmGroup.restoreCapacity
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
    allocation <'HL-ALLOC-CAP-VERIFY'> allocate protectVmGroup.requalify
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-CAP-SERVICE'> allocate protectVmGroup.assessSurvivors
        to HomelabLogicalArchitecture::context.'Service owners';
    dependency <'HL-CAP-PATH-AUTHORITY'> from CapacityProtection::assessRecovery
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-CAP-OBLIGATION'> from CapacityProtection::assessDeadlines
        to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-CAP-CONTINUITY-EVIDENCE'> 'Before repair'
        from CapacityProtection::assessDeadlines::checkService to CapacityProtection::assessSurvivors;
    dependency <'HL-CAP-SERVICE-EVIDENCE'> 'When continuity was lost'
        from CapacityProtection::assessDeadlines::checkService to CapacityProtection::restoreService;
    dependency <'HL-CAP-RETURN-EVIDENCE'> 'First positive readback'
        from CapacityProtection::assessDeadlines::checkProtection to CapacityProtection::requalify;
    dependency <'HL-CAP-PEER-PATH'> from VmGroupProtection::assessSurvivors
        to PlatformAvailabilityScenarios::'Fail over to running application members';
    dependency <'HL-CAP-RESTART-ROUTE'> 'Only for a restart elsewhere' from VmGroupProtection::assessRecovery
        to ProxmoxHaBehavior::originalGuestRestartElsewherePermitted;
    dependency <'HL-CAP-SEPARATION-CHECK'> from VmGroupProtection::requalify
        to ProxmoxHaBehavior::resourceRulePlacementQualified;
    dependency <'HL-CAP-SUPERVISION-CHECK'> from VmGroupProtection::requalify
        to ProxmoxHaBehavior::restoredProtectionQualified;

    item def GuestOperationRecord specializes GuestProvisioningInputs::GuestKeyedRecord {
        attribute changeIdentity : String;
        doc /* One exact capacity operation and one logical host key within that scope.
            Several guests can share a plan. None can share another guest's result. */
    }
    item def GuestComparison specializes GuestOperationRecord {
        attribute current : Boolean;
        attribute identityMatches : Boolean;
        attribute disksMatch : Boolean;
        attribute attachmentMatches : Boolean;
        attribute profileMatches : Boolean;
        doc /* The observer independently records which change and key the findings cover.
            A missing, stale or inconsistent observation yields current = false. An unknown
            comparison cannot yield a match. Keep actual observations with the site. */
    }
    item def <'HL-GUEST-OBSERVATION'> GuestObservation specializes GuestComparison {
        doc /* Independently check the devices, interface and effective profile inside the guest. */
    }
    item def <'HL-PROVIDER-OBSERVATION'> ProviderObservation specializes GuestComparison {
        attribute placementMatches : Boolean;
        doc /* Physical placement and the backing chain require provider observations. */
    }
    item def <'HL-GUEST-CONFIGURATION-RELEASE'> ConfigurationRelease specializes GuestOperationRecord {
        ref part target : TemplateDerivedGuest;
        doc /* Scoped permission for initial guest configuration only. No writer credentials,
            state contents, group qualification or service verdict cross this boundary. */
    }

    action def <'HL-BEHAVIOR-PLATFORM-GUEST'> TemplateGuestProvisioning {
        doc /* Detail the template-based creation path within the guarded capacity change.
            The protected writer retains that change's proposal, decision and original state.
            A request alone supplies neither an approval nor a finding about its source. */
        ref action request : HomelabChangeFunctionalArchitecture::CapacityChange;
        in part guest : TemplateDerivedGuest;
        in attribute guestKey : String;
        in item proposal : ChangeProposal = request.proposal;
        in attribute permitted : Boolean = request.permitted;
        in item currentState : AcceptedState = request.currentState;
        attribute operationIdentity : String = proposal.proposalDetails.proposedChangeIdentity;
        action <'HL-GUEST-CHECK-SELECTION'> checkSelection {
            in item candidate : ChangeProposal = TemplateGuestProvisioning::proposal;
            in attribute key : String = TemplateGuestProvisioning::guestKey;
            out item origin : TemplateOriginCheck;
            out attribute keyInScope : Boolean;
            out attribute profileAccepted : Boolean;
            out attribute fullCopy[0..1] : Boolean;
            out attribute providersReady : Boolean;
            doc /* Check the key against the complete reviewed guest selection in this
                operation. Resolve the exact source and effective copy mode before any write.
                Check compatibility with the protected profile. Confirm placement, capacity,
                backing and network eligibility for this guest against commissioned providers. */
        }
        attribute mayCreate : Boolean = PlatformRequirements::GuestCreationAllowed(
            permitted and operationIdentity != "" and guestKey != "" and checkSelection.keyInScope,
            checkSelection.profileAccepted and guest.fullClone and checkSelection.origin.createsGuest and
                checkSelection.origin.allowed and checkSelection.origin.logicalHostKey == guestKey and
                checkSelection.origin.approvedSelection == proposal.proposalDetails.artifactIdentity and
                checkSelection.origin.recorded.securityProfileRevision == proposal.proposalDetails.securityProfileRevision,
            checkSelection.providersReady,
            checkSelection.origin.recorded.identity, checkSelection.origin.requestedRevision,
            checkSelection.fullCopy);
        action <'HL-GUEST-WITHHOLD-CREATION'> withholdCreation {
            out item retainedState : AcceptedState = TemplateGuestProvisioning::currentState;
            doc /* Keep prior state and disks. Return the reason through the scoped change
                outcome. A denied change never reaches the provider write path. */
        }
        action <'HL-GUEST-COPY-BOOT-DISK'> copyBootDisk {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item sourceImage : TemplateRevision =
                TemplateGuestProvisioning::checkSelection.origin.recorded;
            bind target.birthRevision = sourceImage;
            doc /* Create a guest-owned copy on the selected backing. Retain the approved
                source identity as provenance. Attach any separately selected data disks
                through their own creation or reuse path. */
        }
        action <'HL-GUEST-ATTACH-NETWORK'> attachGuestNetwork {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            doc /* Connect the guest interface to the prepared attachment. Permission to
                reach a particular listener requires its own effective rule. */
        }
        action <'HL-GUEST-START'> startGuest {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            doc /* Apply authorized per-machine initialization and fresh identity, then
                start from the guest's own boot disk. */
        }
        action <'HL-GUEST-OBSERVE-PROVIDER'> observeProvider {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item approved : ChangeProposal = TemplateGuestProvisioning::proposal;
            out item result : ProviderObservation;
            doc /* Compare the effective VM identity, host, volume backing, attachment and
                protected settings against the reviewed request after startup. */
        }
        action <'HL-GUEST-OBSERVE-GUEST'> observeGuest {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item approved : ChangeProposal = TemplateGuestProvisioning::proposal;
            out item result : GuestObservation;
            doc /* Independently inspect guest identity, visible disks, network configuration
                and the guest-visible effects of the protected boot profile. */
        }
        action <'HL-GUEST-INSPECT'> inspectGuest {
            in item provider : ProviderObservation;
            in item observed : GuestObservation;
            out attribute currentEvidence : Boolean =
                PlatformRequirements::GuestEvidenceCurrent(operationIdentity, guestKey,
                    provider.changeIdentity, provider.logicalHostKey, provider.current) and
                PlatformRequirements::GuestEvidenceCurrent(operationIdentity, guestKey,
                    observed.changeIdentity, observed.logicalHostKey, observed.current);
            out attribute identityMatches : Boolean = provider.identityMatches and observed.identityMatches;
            out attribute placementMatches : Boolean = provider.placementMatches;
            out attribute disksMatch : Boolean = provider.disksMatch and observed.disksMatch;
            out attribute attachmentMatches : Boolean = provider.attachmentMatches and observed.attachmentMatches;
            out attribute profileMatches : Boolean = provider.profileMatches and observed.profileMatches;
            out attribute confirmed : Boolean = PlatformRequirements::GuestHandoffAllowed(
                currentEvidence, identityMatches, placementMatches, disksMatch,
                attachmentMatches, profileMatches);
            doc /* Compare provider and guest observations to the same approved operation,
                original state and guest key. Require current findings for every selected
                device and profile setting. Missing, stale or conflicting evidence leaves
                currentEvidence false. Only a verified match supplies a positive finding. */
        }
        flow <'HL-GUEST-PROVIDER-FINDINGS'> of ProviderObservation
            from observeProvider.result to inspectGuest.provider;
        flow <'HL-GUEST-OS-FINDINGS'> of GuestObservation
            from observeGuest.result to inspectGuest.observed;
        action <'HL-GUEST-RELEASE'> releaseGuest {
            out item permission : ConfigurationRelease;
        }
        bind releaseGuest.permission.changeIdentity = operationIdentity;
        bind releaseGuest.permission.logicalHostKey = guestKey;
        bind releaseGuest.permission.target = guest;
        action <'HL-GUEST-CONFIGURATION'> handoffToConfiguration {
            in item permission : ConfigurationRelease;
            doc /* The consuming tier can configure this exact guest under the scoped
                release. Recheck observations before a retry. The Linux deployment
                checkpoint alone cannot issue this permission. */
        }
        flow <'HL-GUEST-RELEASE-FLOW'> of ConfigurationRelease
            from releaseGuest.permission to handoffToConfiguration.permission;
        out item released[0..1] : ConfigurationRelease = if mayCreate ?
            (if inspectGuest.confirmed ? releaseGuest.permission else null) else null;
        action <'HL-GUEST-HOLD'> holdForReconciliation {
            in item original : AcceptedState = TemplateGuestProvisioning::currentState;
            in item attempted : ChangeProposal = TemplateGuestProvisioning::proposal;
            in item provider : ProviderObservation = TemplateGuestProvisioning::inspectGuest.provider;
            in item observed : GuestObservation = TemplateGuestProvisioning::inspectGuest.observed;
            out item retainedState : AcceptedState = original;
            doc /* Preserve the original bindings and partial result. Resolve discrepancies
                before retrying. A failed check gives no authority to replace or delete. */
        }
        first start then checkSelection;
        first checkSelection;
        if mayCreate then copyBootDisk;
        else //* Denied before any write */ withholdCreation;
        first copyBootDisk then attachGuestNetwork;
        first attachGuestNetwork then startGuest;
        first startGuest then observeProvider;
        first observeProvider then observeGuest;
        first observeGuest then inspectGuest;
        first inspectGuest;
        if (inspectGuest.confirmed) then releaseGuest;
        else //* Created but unconfirmed */ holdForReconciliation;
        first releaseGuest then handoffToConfiguration;

        dependency <'HL-GUEST-SOURCE-FOR-COPY'> 'Qualified source' from copyBootDisk to checkSelection;
        dependency <'HL-GUEST-CREATION-REFUSAL'> 'Failed selection' from withholdCreation to checkSelection;
        dependency <'HL-GUEST-BOOT-MEDIA'> 'Independent boot disk' from startGuest to copyBootDisk;
        dependency <'HL-GUEST-START-NIC'> 'Attached NIC' from startGuest to attachGuestNetwork;
        dependency <'HL-GUEST-POST-START-PROVIDER'> 'Deployed VM' from observeProvider to startGuest;
        dependency <'HL-GUEST-POST-START-OS'> 'Booted OS' from observeGuest to startGuest;
        dependency <'HL-GUEST-INSPECT-PROVIDER'> 'Provider findings' from inspectGuest to observeProvider;
        dependency <'HL-GUEST-INSPECT-OS'> 'Guest findings' from inspectGuest to observeGuest;
        dependency <'HL-GUEST-ACCEPTED'> 'Complete match' from releaseGuest to inspectGuest;
        dependency <'HL-GUEST-UNRESOLVED'> 'Missing or conflicting' from holdForReconciliation to inspectGuest;
        dependency <'HL-GUEST-CONFIGURATION-INPUT'> 'Scoped release' from handoffToConfiguration to releaseGuest;
    }

    action <'HL-FN-PLATFORM-GUEST'> provisionTemplateGuest : TemplateGuestProvisioning {
        ref action :>> request = HomelabChangeFunctionalArchitecture::changeCapacity;
    }
    dependency <'HL-FN-GUEST-PLAN'> 'Guest scope' from provisionTemplateGuest
        to HomelabChangeFunctionalArchitecture::changeCapacity;
    allocation <'HL-ALLOC-PLATFORM-GUEST'> 'Guest creation' allocate provisionTemplateGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform';
    allocation <'HL-ALLOC-PLATFORM-SELECTION'> allocate provisionTemplateGuest.checkSelection
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-COPY'> allocate provisionTemplateGuest.copyBootDisk
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage';
    allocation <'HL-ALLOC-PLATFORM-ATTACH'> allocate provisionTemplateGuest.attachGuestNetwork
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest network';
    allocation <'HL-ALLOC-PLATFORM-START'> allocate provisionTemplateGuest.startGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
    allocation <'HL-ALLOC-PLATFORM-PROVIDER-OBSERVATION'> allocate provisionTemplateGuest.observeProvider
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
    allocation <'HL-ALLOC-PLATFORM-GUEST-OBSERVATION'> allocate provisionTemplateGuest.observeGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-READBACK'> allocate provisionTemplateGuest.inspectGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-REFUSE'> allocate provisionTemplateGuest.withholdCreation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-RELEASE'> allocate provisionTemplateGuest.releaseGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-HOLD'> allocate provisionTemplateGuest.holdForReconciliation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-CONFIGURATION'> allocate provisionTemplateGuest.handoffToConfiguration
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    dependency <'HL-PLATFORM-GUEST-LINUX-CONFIGURATION'> 'Initial delegated configuration only'
        from GuestProvisioningInputs::TierAnsibleGuestConfiguration
        to provisionTemplateGuest::handoffToConfiguration {
        doc /* Intended condition for a new template VM. At ed05068 shared/scripts/deploy.sh
            checks an apply context on the saved-plan path and starts the configuration recipe.
            The wrapper does not implement this independent release check. */
    }

    dependency <'HL-PLATFORM-GUEST-COPY-RULE'> from provisionTemplateGuest::copyBootDisk
        to PlatformRequirements::independentTemplateClone;
    dependency <'HL-PLATFORM-GUEST-PUBLISHED'> from provisionTemplateGuest::checkSelection
        to QualifiedTemplatePublication::published;
    dependency <'HL-PLATFORM-GUEST-SECURITY'> from provisionTemplateGuest::checkSelection
        to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-PLATFORM-GUEST-NETWORK'> from provisionTemplateGuest::attachGuestNetwork
        to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-PLATFORM-GUEST-HANDOFF'> from provisionTemplateGuest::inspectGuest
        to PlatformRequirements::confirmedGuestHandoff;
    dependency <'HL-PLATFORM-GUEST-STATE'> from provisionTemplateGuest::holdForReconciliation
        to HomelabSystemSpecification::changeStateCustody;
}
