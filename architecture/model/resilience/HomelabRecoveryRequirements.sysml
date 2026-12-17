package HomelabRecoveryRequirements {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;

    constraint def <'HL-REDUNDANT-POPULATION'> RedundantPopulation {
        in attribute independentUnits : Integer;
        independentUnits >= 2
    }
    constraint def <'HL-HA-POPULATION'> HighAvailabilityPopulation {
        in attribute independentHosts : Integer;
        RedundantPopulation(independentHosts - 1)
    }
    constraint def <'HL-HOST-MAINTENANCE-POPULATION'> HostMaintenancePopulation {
        in attribute hostCount : Integer;
        HighAvailabilityPopulation(hostCount - 1)
    }
    constraint def <'HL-ONE-LOSS-MARGIN'> CanLoseOneUnit {
        in attribute availableUnits : Integer;
        in attribute requiredSurvivors : Integer;
        in attribute survivingPathsQualified : Boolean;
        RedundantPopulation(availableUnits) and requiredSurvivors >= 1 and
            availableUnits - 1 >= requiredSurvivors and survivingPathsQualified
    }
    requirement <'HL-REQ-REDUNDANT-SERVICE'> redundantService : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* For a deployment selected as redundant, Homelab shall retain or restore
                the agreed function within its SLA after losing any one unit of the stated
                kind. Provide at least two independent units at that boundary. */
        }
        doc Scope /* Owner decision 2026-12-15. Count VMs for VM failure, independent hosts
            for host failure. Check each failure against capacity, shared dependencies,
            quorum, authority and durable state. The minimum alone cannot qualify service. */
    }
    constraint def <'HL-VM-DEPLOYMENT-ALLOWED'> VmDeploymentAllowed {
        in attribute memberCount : Integer;
        in attribute requireVmRedundancy : Boolean;
        memberCount >= 1 and (not requireVmRedundancy or RedundantPopulation(memberCount))
    }
    part def <'HL-VM-BACKED-SERVICE'> VmBackedService {
        attribute memberCount : Integer;
        attribute requireVmRedundancy : Boolean;
        assert constraint { VmDeploymentAllowed(memberCount, requireVmRedundancy) }
        doc /* Count distinct VMs providing the same function in this service group.
            A stateful selection may need more survivors than this structural floor. */
    }
    requirement <'HL-REQ-VM-LOSS'> vmLoss : SYSMOD::ExtendedRequirement {
        subject service : VmBackedService;
        require constraint {
            doc /* A service selected for VM redundancy shall provide at least two eligible
                VMs and a path to the agreed function through surviving VMs after loss of
                any one VM, without first repairing that VM. Preserve the service's
                authorization, quorum, state and integrity constraints. */
        }
        doc Scope /* Apply once per redundant function. Count the enforcing providers,
            not the total VMs in a subsystem. Verify service return and restored protection
            under failureRestoration for every selection, including standalone service. */
    }
    dependency <'HL-VM-LOSS-ORIGIN'> 'Derived from VM loss scenario'
        from vmLoss to HomelabSystemSpecification::continueAfterVmLoss;
    dependency <'HL-VM-LOSS-REDUNDANCY'> from vmLoss to redundantService;
    dependency <'HL-VM-LOSS-COUNT'> from vmLoss to VmDeploymentAllowed;
    dependency <'HL-VM-LOSS-PLAN'> from vmLoss to failureRestoration;
    requirement <'HL-REQ-VM-HOST-SEPARATION'> separateVmHosts : SYSMOD::ExtendedRequirement {
        subject service : VmBackedService;
        require constraint {
            doc /* Each VM-backed function claiming redundancy or high availability
                shall place at most one member per physical host. Enforce this on creation, movement, restart and
                repair so one host loss removes at most one member. Keep an unplaceable
                member out of service and restore protection under the approved SLA. */
        }
        doc Scope /* Count the members of this function. Independent placement alone
            cannot establish surviving service, storage access or capacity for restart. */
    }
    dependency <'HL-VM-SEPARATION-ORIGIN'> from separateVmHosts
        to HomelabSystemSpecification::continueAfterHostLoss;
    dependency <'HL-VM-SEPARATION-LOSS'> from separateVmHosts to vmLoss;
    dependency <'HL-VM-SEPARATION-PLAN'> from separateVmHosts to failureRestoration;
    requirement <'HL-REQ-HOST-HA'> hostHighAvailability : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* The selected HA cluster shall start with at least three independent
                physical hosts. Following loss of any one, keep at least two independent
                hosts and meet the agreed degraded service, safety and restoration criteria. */
        }
        doc Degradation /* Three to two leaves the redundant host population. Withdraw HA
            status. Reassess remaining protection for each service. Two of three voters
            can still form quorum but have no further voter loss margin. Never reduce
            the quorum or promise a second failure. Requalify before declaring HA again. */
    }
    dependency <'HL-HA-MINIMUM'> from hostHighAvailability to HighAvailabilityPopulation;
    dependency <'HL-REDUNDANT-MARGIN'> from redundantService to CanLoseOneUnit;
    dependency <'HL-HA-HOST-SCENARIO'> from HomelabSystemSpecification::continueAfterHostLoss to hostHighAvailability;
    dependency <'HL-HA-CONTROL'> from hostHighAvailability to controlWriteDurability;
    dependency <'HL-HA-KAAS'> from hostHighAvailability to kaasHostLoss;

    requirement <'HL-REQ-HOST-MAINTENANCE'> hostMaintenance : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall support planned maintenance of any one physical host
                while retaining HA on the remaining hosts. Admit a drain only from a
                qualified selection of at least four independent eligible hosts. Confirm
                the remaining HA protection before taking the host offline and while
                planned work proceeds. Requalify the full selection before another drain. */
        }
        require constraint {
            doc /* On unexpected loss of a second host, Homelab shall suspend planned
                work, withdraw the previous qualification and invoke each affected
                service's approved SLA restoration plan. Prioritize safe recovery of the
                failed host while keeping the maintenance target excluded. Resume the
                same window only with fresh authority, confirmed service and verified HA
                for the entire drained selection including the returned host. Escalate
                unresolved recovery and preserve the original incident clocks. */
        }
        doc Rationale /* Three hosts meet the HA population floor. Draining one of three
            would deliberately leave only two. Count the host under maintenance once
            within the selected population, with no dedicated spare or further increment
            for larger pools. The fault is an interruption, never a planned second
            drain. For N selected hosts, assess N−2 survivors and restore N−1 before
            resuming. At four, two survivors meet only the redundancy population floor.
            Continued operation and quorum require independent evidence. */
        doc Evidence /* Check every affected service and provider with the target excluded.
            Preserve the selected single-host loss guarantees on that placement. Count
            voters, data replicas and workload capacity independently. Refuse work on
            missing or adverse evidence. A population check alone cannot establish HA. */
    }
    dependency <'HL-HOST-MAINTENANCE-ORIGIN'> from hostMaintenance to HomelabSystemSpecification::maintainHost;
    dependency <'HL-HOST-MAINTENANCE-MINIMUM'> from hostMaintenance to HostMaintenancePopulation;
    dependency <'HL-HOST-MAINTENANCE-HA'> 'Retain HA during work' from hostMaintenance to hostHighAvailability;
    dependency <'HL-HOST-MAINTENANCE-RESTORE'> 'Interrupted window' from hostMaintenance to failureRestoration;

    item def <'HL-RESTORATION-SLA'> RestorationSla {
        attribute revision : String;
        attribute startEvent : String;
        attribute serviceDeadlineSeconds : Integer;
        attribute protectionDeadlineSeconds : Integer;
        doc /* The governing SLA sets both elapsed limits from the same clock origin.
            When it specifies one deadline for full restoration, apply it to both checks.
            Use the agreed normal state even for a standalone deployment. */
    }
    item def <'HL-RESTORATION-PLAN'> FailureRestorationPlan {
        attribute scenario : String;
        attribute affectedService : String;
        attribute responsibleOwner : String;
        attribute procedure : String;
        attribute serviceProbe : String;
        attribute protectionProbe : String;
        ref item sla : RestorationSla;
        doc /* One plan per failure and affected service. Identify the authorized repair or
            restore path, independent inputs, safe degraded state and escalation in the
            procedure. Resolve targets from the approved SLA revision for this service. */
    }
    dependency <'HL-SLA-PLAN-TERMS'> 'Approved limits' from FailureRestorationPlan to RestorationSla;
    constraint def <'HL-SLA-PLAN-READY'> PlanReady {
        in attribute approved : Boolean;
        in item plan : FailureRestorationPlan;
        approved and plan.scenario != "" and plan.affectedService != "" and
            plan.responsibleOwner != "" and plan.procedure != "" and
            plan.serviceProbe != "" and plan.protectionProbe != "" and
            plan.sla.revision != "" and plan.sla.startEvent != "" and
            plan.sla.serviceDeadlineSeconds >= 0 and plan.sla.protectionDeadlineSeconds >= 0
    }
    constraint def <'HL-RESTORATION-WITHIN-SLA'> MeetsRestorationSla {
        in attribute approvedPlanAndSla : Boolean;
        in attribute serviceVerified : Boolean;
        in attribute protectionVerified : Boolean;
        in attribute serviceElapsedSeconds : Integer;
        in attribute protectionElapsedSeconds : Integer;
        in item sla[0..1] : RestorationSla;
        approvedPlanAndSla and serviceVerified and protectionVerified and
            serviceElapsedSeconds >= 0 and protectionElapsedSeconds >= 0 and
            (if SequenceFunctions::size(sla) == 1 ?
                (serviceElapsedSeconds <= sla.serviceDeadlineSeconds and
                 protectionElapsedSeconds <= sla.protectionDeadlineSeconds)
             else false)
    }
    enum def <'HL-SLA-VERDICT'> RestorationVerdict {
        enum open;
        enum met;
        enum missed;
    }
    item def <'HL-SLA-MILESTONE-EVIDENCE'> MilestoneEvidence {
        attribute startEventIdentity : String;
        attribute affectedService : String;
        attribute slaRevision : String;
        attribute probe : String;
        attribute verified : Boolean;
        attribute elapsedSeconds : Integer;
        attribute stillOutstanding : Boolean;
        attribute priorMiss : Boolean;
        doc /* One probe for one affected service and one actual failure. Identify the
            same incident start in both records. A verified time is the first confirmed
            completion, including continuous service only when proven. Still outstanding
            requires positive evidence that completion has not occurred through the
            current observation. Missing evidence sets neither flag. Retain a proven miss
            for this milestone, event and SLA revision across subsequent repairs. */
    }
    constraint def EvidenceMatchesPlan {
        in item finding : MilestoneEvidence;
        in item plan : FailureRestorationPlan;
        in attribute incident : String;
        in attribute expectedProbe : String;
        expectedProbe != "" and finding.probe == expectedProbe and
            finding.startEventIdentity == incident and finding.affectedService == plan.affectedService and
            finding.slaRevision == plan.sla.revision
    }
    calc def <'HL-SLA-MILESTONE-VERDICT'> MilestoneVerdict {
        in attribute approvedPlanAndSla : Boolean;
        in attribute deadlineSeconds : Integer;
        in attribute verified : Boolean;
        in attribute elapsedSeconds : Integer;
        in attribute stillOutstanding : Boolean;
        in attribute clockSeconds : Integer;
        in attribute priorMiss : Boolean;
        attribute completionConfirmed : Boolean = verified and not stillOutstanding and
            elapsedSeconds >= 0 and elapsedSeconds <= clockSeconds;
        return result : RestorationVerdict =
            if not approvedPlanAndSla or deadlineSeconds < 0 ? RestorationVerdict::open
            else (if priorMiss or (completionConfirmed and elapsedSeconds > deadlineSeconds) or
                (stillOutstanding and not verified and clockSeconds > deadlineSeconds) ? RestorationVerdict::missed
            else (if completionConfirmed ? RestorationVerdict::met else RestorationVerdict::open));
    }
    calc def <'HL-SLA-JOINT-VERDICT'> JointVerdict {
        in attribute service : RestorationVerdict;
        in attribute protection : RestorationVerdict;
        in attribute meetsBoth : Boolean;
        return result : RestorationVerdict =
            if service == RestorationVerdict::missed or protection == RestorationVerdict::missed ?
                RestorationVerdict::missed
            else (if meetsBoth and service == RestorationVerdict::met and protection == RestorationVerdict::met ?
                RestorationVerdict::met
            else RestorationVerdict::open);
    }
    action def <'HL-BEHAVIOR-RESTORATION'> AssessRestoration {
        doc /* Assess one failure and service under one approved plan. The SLA defines
            what starts both clocks. The incident record identifies that event and the
            current elapsed seconds from it. Check each outcome independently. A later
            assessment of service health or protection cannot change a proven SLA miss. */
        in item plan : FailureRestorationPlan;
        in attribute approvedPlanAndSla : Boolean;
        in attribute startEventIdentity : String;
        in attribute clockSeconds : Integer;
        in item <'HL-SLA-SERVICE-EVIDENCE'> service : MilestoneEvidence;
        in item <'HL-SLA-PROTECTION-EVIDENCE'> protection : MilestoneEvidence;
        attribute scopeApproved : Boolean = approvedPlanAndSla and plan.scenario != "" and
            plan.affectedService != "" and plan.responsibleOwner != "" and plan.procedure != "" and
            plan.sla.revision != "" and plan.sla.startEvent != "" and startEventIdentity != "";
        action <'HL-SLA-SERVICE-CHECK'> checkService {
            in item finding : MilestoneEvidence = AssessRestoration::service;
            out attribute result : RestorationVerdict = MilestoneVerdict(
                scopeApproved and EvidenceMatchesPlan(finding, plan, startEventIdentity, plan.serviceProbe),
                plan.sla.serviceDeadlineSeconds, finding.verified, finding.elapsedSeconds,
                finding.stillOutstanding, clockSeconds, finding.priorMiss);
        }
        action <'HL-SLA-PROTECTION-CHECK'> checkProtection {
            in item finding : MilestoneEvidence = AssessRestoration::protection;
            out attribute result : RestorationVerdict = MilestoneVerdict(
                scopeApproved and EvidenceMatchesPlan(finding, plan, startEventIdentity, plan.protectionProbe),
                plan.sla.protectionDeadlineSeconds, finding.verified, finding.elapsedSeconds,
                finding.stillOutstanding, clockSeconds, finding.priorMiss);
        }
        out attribute serviceVerdict : RestorationVerdict = checkService.result;
        out attribute protectionVerdict : RestorationVerdict = checkProtection.result;
        action <'HL-SLA-JOINT-CHECK'> combine {
            attribute meetsBoth : Boolean = MeetsRestorationSla(scopeApproved,
                service.verified, protection.verified, service.elapsedSeconds,
                protection.elapsedSeconds, plan.sla);
            out attribute result : RestorationVerdict =
                JointVerdict(serviceVerdict, protectionVerdict, meetsBoth);
        }
        out attribute verdict : RestorationVerdict = combine.result;
        dependency <'HL-SLA-SERVICE-PLAN'> 'Service target' from checkService to FailureRestorationPlan;
        dependency <'HL-SLA-PROTECTION-PLAN'> 'Protection target' from checkProtection to FailureRestorationPlan;
        dependency <'HL-SLA-SERVICE-PROBE'> 'Service probe' from checkService to service;
        dependency <'HL-SLA-PROTECTION-PROBE'> 'Protection probe' from checkProtection to protection;
        dependency <'HL-SLA-SERVICE-RESULT'> 'Service result' from combine to checkService;
        dependency <'HL-SLA-PROTECTION-RESULT'> 'Protection result' from combine to checkProtection;
        dependency <'HL-SLA-JOINT-LIMITS'> 'Both within limits' from combine to MeetsRestorationSla;
    }
    requirement <'HL-REQ-FAILURE-RESTORATION'> failureRestoration : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Before accepting any failure scenario, Homelab shall have an approved
                restoration plan and applicable SLA for every affected service. Return
                service and restore the selected protection level by their SLA deadlines.
                Include standalone service failure, successful failover and degraded states. */
        }
        doc Source /* Owner decision 2026-12-15. Missing plans, targets, probes or evidence
            leave acceptance open. A missed deadline fails the assessment. Record newly
            discovered failures and require plans before accepting their coverage. */
    }
    dependency <'HL-PLAN-CRITERIA'> 'Plan per failure' from failureRestoration to FailureRestorationPlan;
    dependency <'HL-REDUNDANT-RETURN'> from redundantService to failureRestoration;
    dependency <'HL-HA-RETURN'> from hostHighAvailability to failureRestoration;
    doc /* Intended recovery guardrails retained from the existing dependency rule at
        docs/reference/capabilities/02-organization/01-tier-ownership.md. They were missing from the
        first foundation's narrower Identity/intake operating case. Owner-reviewed host-loss
        and Control durability obligations were added on 2026-12-05. No numeric RTO, inventory,
        satisfaction assertion or executed recovery verdict is invented here. */
    requirement <'HL-REQ-TIER0-RECOVERY'> tier0Recovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Homelab shall support recovery of its commissioned Tier 0 services without
                relying on Tier 1 or Tier 2 services. */
        }
        doc Status /* Inherited intended obligation. Per-service recovery procedures, independent
            inputs and acceptance observations remain to be commissioned for a site. */
    }
    requirement <'HL-REQ-TIER1-RECOVERY'> tier1Recovery : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Homelab shall support recovery of its commissioned Tier 1 services without
                relying on Tier 2 services. */
        }
        doc Status /* Inherited intended obligation; site coverage is not yet demonstrated. */
    }
    requirement <'HL-REQ-CONTROL-WRITES'> controlWriteDurability : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Following failure of any one physical host from the accepted healthy
                configured topology, Homelab shall preserve every successfully acknowledged
                persistent Control write, including writes acknowledged during the resulting
                degraded operation until repair. If required durability cannot be established,
                Homelab shall not acknowledge the write as successful. */
        }
        doc Scope /* Control means commissioned Tier 0 persistent control services and their
            authoritative datasets, including but not limited to Control KaaS-hosted PostgreSQL
            and secrets. Loss of acknowledged writes is zero for this single-host failure
            boundary. Independent backups cover different faults; simultaneous additional
            failures, corruption and site loss require their own assessed recovery contracts. */
        doc SourceStatus /* Explicit owner decision, 2026-12-05; accepted to-be obligation.
            HomelabControlWriteCoverage identifies the reference dataset owners and success
            boundaries. The actual commissioned inventory, implementation and site evidence
            remain to be qualified. No satisfaction or runtime verdict. */
    }
    requirement <'HL-REQ-CONTROL-AUDIT-RECEIPT'> controlAuditReceipt : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* For a persistent Control write classified by its owning policy as audit-required,
                Homelab shall acknowledge success only after the operation itself meets
                controlWriteDurability and the acknowledging service verifies the independent
                Tier 0 logging receipt for that operation's committed terminal outcome.
                The receipt shall identify the protected original and attest to durable acceptance
                under the same one-host-loss boundary, including the permitted degraded state. */
        }
        doc Scope /* Bind the durable operation outcome to its pending audit evidence in the
            same protected change or through a qualified reconciliation path that recovers the
            exact terminal evidence after a crash. A timeout is uncertain; resolve the same
            operation and event without applying the mutation again.
            An intent, local audit queue, transport acknowledgment or retention checkpoint is
            not the independent terminal-outcome receipt. Service-specific audit classifications
            and the implementation of persistent correlation remain to be qualified. */
        doc Timing /* A short pause for these writes during logging failover is acceptable.
            A pending receipt yields a pending/retryable or reconciled uncertain outcome without
            a success acknowledgment. The owner accepted this boundary on 2026-12-06.
            The timing limit, protocol, storage product and runtime evidence remain open. */
    }
    constraint def <'HL-CONTROL-AUDIT-SUCCESS-GATE'> AuditRequiredControlSuccess {
        in attribute stateDurabilityVerified : ScalarValues::Boolean;
        in attribute receiptAuthorityVerified : ScalarValues::Boolean;
        in attribute operationIdentity : ScalarValues::String;
        in attribute terminalEventIdentity : ScalarValues::String;
        in attribute terminalContentIdentity : ScalarValues::String;
        in attribute expectedProducerIdentity : ScalarValues::String;
        in attribute expectedScopeIdentity : ScalarValues::String;
        in item receipt[0..1] : HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;
        doc /* True permits success. Derive the expected identities from the service's durable
            terminal outcome and the configured independent logging scope. Assessment inputs
            come from the acknowledging boundary's state and receipt verification, including
            trusted authority and qualified acceptance, rather than caller claims.
            An absent, unverified or unrelated receipt leaves success blocked. */

        stateDurabilityVerified and receiptAuthorityVerified and
            (if SequenceFunctions::size(receipt) == 1 ?
                (receipt.operationIdentity == operationIdentity and
                    receipt.eventIdentity == terminalEventIdentity and
                    receipt.contentIdentity == terminalContentIdentity and
                    receipt.authenticatedProducerIdentity == expectedProducerIdentity and
                    receipt.receiverScopeIdentity == expectedScopeIdentity)
                else false)
    }
    requirement <'HL-REQ-KAAS-HOST-LOSS'> kaasHostLoss : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Following failure of any one shared physical host, Homelab shall retain
                or restore the accepted API/control functions of Lab, Services and Control
                KaaS with a surviving quorum in each selected cluster configuration until repair. */
        }
        doc Baseline /* ThreeHostBaseline selects three members per KaaS on three distinct
            hosts and permits two surviving members until repair. Other configurations must
            meet the same any-one-host-loss obligation; changing counts does not waive it. */
        doc Timing /* For Control, the owner accepts a few minutes of automatic failover interruption;
            an exact maximum duration and per-service functional probes remain to be agreed.
            Do not invent a numeric deadline or claim a timing pass. This does not promise
            continuous availability of every workload. Planned host maintenance has its
            own admission criteria. */
        doc SourceStatus /* Accepted owner direction, 2026-12-05. Placement, surviving capacity,
            endpoints and failure observations remain unverified. */
    }
    requirement <'HL-REQ-CONTROL-LAB-INDEPENDENCE'> controlLabIndependence : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* During unavailability of Lab KaaS and its hosted services, Homelab shall
                retain operation and recovery capability of its commissioned Control services
                without using Lab execution, state, software retrieval or startup credentials. */
        }
        doc Scope /* Shared Proxmox, storage and network providers remain available in this
            scenario. Logical Lab loss is distinct from failure of every shared physical host.
            Controlled intake interfaces and planned update supply remain permitted. */
        doc SourceStatus /* Explicit owner decision, 2026-12-05. Site service probes and failure
            window remain open; the narrower Identity/intake guardrail remains unchanged. */
    }
    dependency <'HL-RECOVERY-GUARD0'> 'Tier 0 recovery responsibility'
        from HomelabCapabilityArchitecture::OperationsAndRecovery::Recovery to tier0Recovery;
    dependency <'HL-RECOVERY-GUARD1'> 'Tier 1 recovery responsibility'
        from HomelabCapabilityArchitecture::OperationsAndRecovery::Recovery to tier1Recovery;
    dependency <'HL-DURABILITY-PLATFORM'> 'Shared platform durability responsibility'
        from HomelabLogicalArchitecture::Homelab::'Shared platform' to controlWriteDurability;
    dependency <'HL-CONTROL-AUDIT-DURABILITY'> 'Audit-required writes also preserve committed state'
        from controlAuditReceipt to controlWriteDurability;
    dependency <'HL-CONTROL-AUDIT-GATE-CONTRACT'> 'Correlated durable success predicate'
        from controlAuditReceipt to AuditRequiredControlSuccess;
    dependency <'HL-CONTROL-LAB-GUARD'> 'Control independence responsibility'
        from HomelabLogicalArchitecture::Homelab::'Control KaaS' to controlLabIndependence;
}
