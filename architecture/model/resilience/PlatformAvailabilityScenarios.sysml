package PlatformAvailabilityScenarios {
    private import ScalarValues::Boolean;
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::Homelab;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import ProxmoxHaBehavior::ProxmoxHaReference;

    dependency <'HL-DEG-PUBLISHER'> 'Sole publisher'
        from SoftwareIntakeProductArchitecture::recoverPublisher
        to SoftwareIntakeProductArchitecture::'Verified publication reference'::'intake-1';
    dependency <'HL-DEG-CACHE'> 'Both VM identities'
        from SoftwareIntakeProductArchitecture::protectCachePair
        to SoftwareIntakeProductArchitecture::referenceExample;
    dependency <'HL-DEG-HOSTS'> 'Physical domains'
        from PlatformProductArchitecture::recoverHostCapacity to PlatformProductArchitecture::virtualization;
    dependency <'HL-DEG-TEST-PUBLISHER'> 'Fresh publication'
        from SoftwareIntakeVerificationCases::checkPublisherRestoration
        to SoftwareIntakeProductArchitecture::recoverPublisher;
    dependency <'HL-DEG-TEST-CACHE'> 'Survivor path'
        from SoftwareIntakeVerificationCases::assessCacheVmLoss
        to SoftwareIntakeProductArchitecture::protectCachePair;
    dependency <'HL-DEG-TEST-HOSTS'> 'Each service'
        from ThreeHostBaseline::checkHostLoss to PlatformProductArchitecture::recoverHostCapacity;

    enum def PostRejoinSchedulerMode {
        enum basic;
        enum staticLoad;
        enum dynamicLoad;
    }
    item def PreferredHostReturnEvidence {
        attribute resourceFailbackReadBackEnabled : Boolean;
        attribute effectiveHigherPriorityTargetAvailable : Boolean;
        attribute candidate : Boolean = resourceFailbackReadBackEnabled and
            effectiveHigherPriorityTargetAvailable;
        doc /* The selected resource permits priority failback and has an available target
            with a higher priority in its effective positive node affinity rule. If node
            and resource affinity are combined, the accepted single priority class
            provides no priority difference for this rule to act on. */
    }
    item def AutomaticLoadRebalanceEvidence {
        attribute providerSupportsPeriodicRebalance : Boolean;
        attribute mode : PostRejoinSchedulerMode;
        attribute clusterRebalanceReadBackEnabled : Boolean;
        attribute resourceAndPositivePeersAllowRebalance : Boolean;
        attribute imbalanceHeldForConfiguredRounds : Boolean;
        attribute predictedImprovementMeetsConfiguredMargin : Boolean;
        attribute candidate : Boolean = providerSupportsPeriodicRebalance and
            (mode == PostRejoinSchedulerMode::staticLoad or mode == PostRejoinSchedulerMode::dynamicLoad) and
            clusterRebalanceReadBackEnabled and resourceAndPositivePeersAllowRebalance and
            imbalanceHeldForConfiguredRounds and predictedImprovementMeetsConfiguredMargin;
        doc /* Periodic CRS balancing depends on effective cluster settings and the resource's
            flag, including its positive-affinity peers. Thresholds, rounds and expected
            improvement remain in Proxmox configuration and controller evidence. Rebalance
            on Start and rule-triggered scheduling are separate provider paths. */
    }
    item def PostRejoinMobilityEvidence {
        attribute approvedPolicyReadBack : Boolean;
        attribute quorateHaAndExactlyOneRunningSource : Boolean;
        attribute destinationHealthyAndReleasedForPlacement : Boolean;
        attribute effectiveAffinityResourcesAndCapacityAccepted : Boolean;
        attribute canQualifyMove : Boolean = approvedPolicyReadBack and quorateHaAndExactlyOneRunningSource and
            destinationHealthyAndReleasedForPlacement and effectiveAffinityResourcesAndCapacityAccepted;
        doc /* A repaired destination remains in maintenance until the operator qualifies it.
            Read effective affinity and separation, CPU and memory headroom, every required
            disk, network and device. An allowed destination and running source make live
            migration possible under the existing qualified migration contract. */
    }
    item def PostRejoinPlacementQualification {
        item priority : PreferredHostReturnEvidence;
        item load : AutomaticLoadRebalanceEvidence;
        item mobility : PostRejoinMobilityEvidence;
        attribute priorityMoveCandidate : Boolean = priority.candidate and mobility.canQualifyMove;
        attribute loadMoveCandidate : Boolean = load.candidate and mobility.canQualifyMove;
        doc /* Use independent policy selections and effective readback for the enrolled
            running resource, without choosing a baseline setting or reproducing CRS.
            Returning guests displaced by node maintenance or orderly shutdown may be a
            separate cause. Disabling either policy does not fence other movement causes. */
    }

    part <'HL-AVAILABILITY-REFERENCE'> 'Platform availability mechanisms' {
        item <'HL-AVAILABILITY-POST-REJOIN'> 'Post-rejoin placement qualification' : PostRejoinPlacementQualification {
            item <'HL-AVAILABILITY-PRIORITY-FAILBACK'> 'Preferred-host failback' : PreferredHostReturnEvidence
                :>> PostRejoinPlacementQualification::priority {
                doc /* A higher-priority node is available and the enrolled resource permits failback. */
            }
            item <'HL-AVAILABILITY-PERIODIC-REBALANCE'> 'Periodic CRS rebalancing' : AutomaticLoadRebalanceEvidence
                :>> PostRejoinPlacementQualification::load {
                doc /* Sustained imbalance qualifies and the cluster and affected resources allow rebalancing. */
            }
            item <'HL-AVAILABILITY-MOBILITY'> 'Qualified migration destination' : PostRejoinMobilityEvidence
                :>> PostRejoinPlacementQualification::mobility {
                doc /* The healthy destination is released for placement and meets affinity and live migration requirements. */
            }
            dependency <'HL-AVAILABILITY-FAILBACK-ELIGIBILITY'> 'Check failback eligibility'
                from 'Preferred-host failback' to 'Qualified migration destination';
            dependency <'HL-AVAILABILITY-REBALANCE-ELIGIBILITY'> 'Check rebalance eligibility'
                from 'Periodic CRS rebalancing' to 'Qualified migration destination';
        }

        ref part <'HL-AVAILABILITY-PLATFORM'> 'Shared Proxmox virtualization' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-AVAILABILITY-HA'> 'Original guest restart authority' : ProxmoxHaReference =
            ProxmoxHaBehavior::'Proxmox HA reference operating boundary';
        ref part <'HL-AVAILABILITY-CONTROL'> 'Control KaaS survivors' : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        doc /* These are independent recovery and continuity mechanisms. A deployed
            service may combine them. The case selects which physical and service
            boundaries apply and retains distinct evidence for each. */
    }

    use case <'HL-UC-AVAILABILITY-LIVE-MIGRATION'> 'Planned live VM migration' : SYSMOD::SystemUseCase {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : Administrator;
        doc Scenario /* From a healthy running source, choose an authorized and eligible
            destination with compatible CPU, disks, devices, network and capacity.
            Transfer live execution, then switch the one logical VM to the destination.
            Its VMID and owner state are retained. Measure endpoint and data behavior
            during the transfer and verify exactly one active instance afterward. */
        doc Refusal /* Defer the move when a required resource or safe placement is
            unavailable. Select a separate planned procedure for guests that cannot move. */
    }

    use case <'HL-UC-AVAILABILITY-FENCED-RESTART'> 'Fenced restart of original VM' : SYSMOD::SystemUseCase {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        doc Scenario /* After source host loss, establish safe ownership by confirmed
            fencing and verify an eligible survivor with original resources and capacity.
            Boot the existing guest, recover its application, then exercise client retry.
            The former guest's volatile execution state is unavailable after host loss. */
        doc Refusal /* A missing fence, missing resource or unavailable eligible target
            leaves the restart blocked. Existing Proxmox HA state and retry rules apply. */
    }

    use case <'HL-UC-AVAILABILITY-APPLICATION-FAILOVER'> 'Fail over to running application members' : SYSMOD::SystemUseCase {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        doc Scenario /* Select eligible already-running members through the owning
            service's routing or election. Preserve the service's quorum, safe writer,
            durability and applicable independent receipt. A guest may remain running
            while one hosted application fails. One remaining service quorum can
            operate while an original VM is repaired or remains ineligible for restart. */
        doc Outcomes /* Measure each service's accepted interruption and client retries.
            Report degraded membership until repair and rejoin. Preserve refusal when
            quorum, state or writer authority is insufficient. */
    }

    dependency <'HL-AVAILABILITY-LIVE-PROVIDER'> 'Transfers one running guest'
        from 'Planned live VM migration' to 'Platform availability mechanisms'::'Shared Proxmox virtualization';
    dependency <'HL-AVAILABILITY-RESTART-PROVIDER'> 'Needs fencing and original resources'
        from 'Fenced restart of original VM' to 'Platform availability mechanisms'::'Original guest restart authority';
    dependency <'HL-AVAILABILITY-APP-PROVIDER'> 'Example uses the surviving Control role'
        from 'Fail over to running application members' to 'Platform availability mechanisms'::'Control KaaS survivors';
    dependency <'HL-AVAILABILITY-RESTART-CASE'> 'Inspect the existing HA supervision boundary'
        from 'Fenced restart of original VM' to ProxmoxHaBehavior::assessProxmoxHaControlBoundary;
    dependency <'HL-AVAILABILITY-APP-SCENARIO'> 'Follows the accepted one-host-loss case'
        from 'Fail over to running application members' to HomelabSystemSpecification::continueAfterHostLoss;
    dependency <'HL-AVAILABILITY-APP-CASE'> 'Uses existing KaaS survivor verification'
        from 'Fail over to running application members' to HomelabRecoveryVerificationCases::assessKaasHostLoss;
    dependency <'HL-AVAILABILITY-APP-WRITES'> 'Uses existing Control write verification'
        from 'Fail over to running application members' to HomelabRecoveryVerificationCases::assessControlHostLossWrites;
    dependency <'HL-AVAILABILITY-APP-RECEIPT'> 'Uses applicable independent evidence verification'
        from 'Fail over to running application members' to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;

    verification def <'HL-VC-AVAILABILITY-LIVE-MIGRATION'> assessPlannedLiveMigration {
        subject system : Homelab = HomelabLogicalArchitecture::context.homelab;
        objective { doc /* Demonstrate the selected migration retains one known guest and its service. */ }
        doc Acceptance /* Planned authorized exercise. Record the original VMID,
            tier writer, eligibility, required disks, network and compatible devices.
            Check actual live transfer before destination acceptance. Compare VMID,
            active instances, expected service and data access, and the owning state
            and preview after the move. Refuse an unavailable destination condition.
            Record measured disruption against the chosen service's acceptance criteria. */
    }
    dependency <'HL-AVAILABILITY-LIVE-CASE'> 'Checks live transfer and retained state'
        from assessPlannedLiveMigration to 'Planned live VM migration';
    dependency <'HL-AVAILABILITY-LIVE-STATE-CASE'> 'Uses existing state custody verification'
        from assessPlannedLiveMigration to HomelabChangeVerification::assessChangeStateCustody;

    verification def <'HL-VC-AVAILABILITY-TARGET-ELIGIBILITY'> assessEligibleDestination {
        subject reference = 'Platform availability mechanisms';
        objective { doc /* Check provider policy, original resources and accepted placement
            together before declaring a destination eligible. */ }
        doc Methods /* Planned. Trace the target Tier 0 rule from proxmox_ha_rules as
            managed or recorded GUI policy. Compare enabled/controller readback, actual
            resource membership, allowed nodes and host-level placement. A positive
            preference may allow fallback. A strict node rule or resource-separation
            rule restricts the eligible set. Record any unmanaged exclusion separately. */
        doc Acceptance /* Compare the intended target with observed available disks,
            required devices, network and actual capacity. Exercise positive preference and fallback, strict positive refusal,
            soft negative avoidance with permitted fallback, and strict negative exclusion.
            Read back a positive resource group on one physical host and the selected negative
            same-cluster voter rule on distinct physical hosts. Exercise a disabled or conflicting
            rule. Record confirmation of the controller's effective rule and observed placement.
            In the selected three-on-three layout, two survivors may operate while a
            third guest has no permitted target. Physical placement and qualified
            application quorum remain separate observations. */
    }
    verification def <'HL-VC-AVAILABILITY-POST-REJOIN'> assessPostRejoinPlacementPolicy {
        subject reference = 'Platform availability mechanisms';
        objective { doc /* Verify the selected authority for post-repair movement and effective
            policy separately from a fenced restart and from application failover. */ }
        doc Method /* Planned, authorized isolated cluster assessment. Record installed
            versions, policy decisions, native status and rules, resource failback and
            auto-rebalance flags and cluster CRS settings. Exercise higher-priority return
            with failback enabled and disabled, then eligible periodic CRS with distinct
            cluster and resource flags and actual sustained imbalance. Refuse ineligible
            moves for either trigger. Record maintenance or shutdown return separately.
            Review task reason, one original running VMID, correct host, retained state,
            service availability and provider preview. Avoid deriving application or data
            assurance from a migration alone. */
    }
    dependency <'HL-AVAILABILITY-POST-REJOIN-POLICY'> 'Tests the selected observer policy'
        from assessPostRejoinPlacementPolicy to 'Platform availability mechanisms'::'Post-rejoin placement qualification';
    dependency <'HL-AVAILABILITY-POST-REJOIN-TARGET'> 'Reuses the effective affinity and capacity check'
        from assessPostRejoinPlacementPolicy to assessEligibleDestination;
    dependency <'HL-AVAILABILITY-POST-REJOIN-LIVE'> 'Reuses single VM and live service evidence'
        from assessPostRejoinPlacementPolicy to assessPlannedLiveMigration;

    dependency <'HL-AVAILABILITY-LIVE-TARGET'> 'Check compatible and permitted destination'
        from assessPlannedLiveMigration to assessEligibleDestination;
    dependency <'HL-AVAILABILITY-HA-TARGET'> 'Qualifies the eligible target input'
        from ProxmoxHaBehavior::assessProxmoxHaControlBoundary to assessEligibleDestination;

    part <'HL-AVAILABILITY-LIVE-CONTEXT'> 'Live migration inputs' {
        ref part originalGuest : PlatformProductArchitecture::LinuxVirtualGuest;
        ref part sourceHost : PlatformProductArchitecture::ProxmoxHostRuntime;
        ref part targetHost : PlatformProductArchitecture::ProxmoxHostRuntime;
        doc /* One original Linux guest and two distinct runtime hosts backed by physical
            equipment. Resolve the original VMID, hosts and original resources from the
            authorized exercise. This illustrative behavior selects no site guest or host. */
    }

    action def <'HL-AVAILABILITY-LIVE-PHASES'> QualifyPlannedLiveMigration {
        doc /* Qualified path for a live-migratable guest. Each phase concerns the one
            original guest in the exercise; the destination stages incoming execution. */
        action <'HL-AVAILABILITY-LIVE-BEFORE'> '1. Original VM running on source' {
            doc /* Record the running guest and VMID. Check authorization, host compatibility,
                disks, devices, network and spare target capacity before copying. */
        }
        action <'HL-AVAILABILITY-LIVE-DURING'> '2. Transfer while source runs' {
            doc /* Copy execution state to the target while the source VM runs. During
                handover the original VM switches hosts; no service replica is created. */
        }
        action <'HL-AVAILABILITY-LIVE-AFTER'> '3. Same VM runs on target' {
            doc /* Observe one active VM, the same VMID, data access, retained owning-tier
                state and measured endpoint interruption. A rejected target leaves the VM in place. */
        }
        succession <'HL-AVAILABILITY-LIVE-START-TRANSFER'> authorizeThenTransfer
            first '1. Original VM running on source' then '2. Transfer while source runs';
        succession <'HL-AVAILABILITY-LIVE-END-TRANSFER'> transferThenAccept
            first '2. Transfer while source runs' then '3. Same VM runs on target';
    }

    action def <'HL-AVAILABILITY-RESTART-PHASES'> QualifyFencedGuestRestart {
        doc /* Successful host-loss path for an enrolled original guest. Loss of
            reachability alone never permits another instance. Where prerequisites fail,
            the existing HA boundary blocks the restart until safe placement is possible. */
        action <'HL-AVAILABILITY-RESTART-BEFORE'> '1. Original VM on the source host' {
            doc /* Record its VMID, ownership, enrollment and required persistent
                resources before the source becomes unreachable. */
        }
        action <'HL-AVAILABILITY-RESTART-DURING'> '2. Confirm fence and resources' {
            doc /* Observe confirmed fencing and quorate HA. Accept an eligible survivor
                with spare capacity and access to every original disk, device and network. */
        }
        action <'HL-AVAILABILITY-RESTART-AFTER'> '3. Cold-start the same VM' {
            doc /* Boot one instance of the original VM from its existing disks. Volatile
                execution is lost. Verify service recovery, data access and client retry. */
        }
        succession <'HL-AVAILABILITY-RESTART-CHECK'> loseSourceThenQualify
            first '1. Original VM on the source host' then '2. Confirm fence and resources';
        succession <'HL-AVAILABILITY-RESTART-BOOT'> qualifyThenBoot
            first '2. Confirm fence and resources' then '3. Cold-start the same VM';
    }

    action def <'HL-AVAILABILITY-APP-PHASES'> QualifySurvivingApplicationPath {
        doc /* Example with the existing private Control API and the selected three-host
            Control members. The original comparison shows two members for readability.
            The third member remains part of the actual quorum check. */
        action <'HL-AVAILABILITY-APP-BEFORE'> '1. Independent members running' {
            doc /* Record the service endpoint and the already-running members on separate
                hosts. Check the starting client path and healthy voting membership. */
        }
        action <'HL-AVAILABILITY-APP-DURING'> '2. Member A becomes unavailable' {
            doc /* Qualify surviving members, quorum and a healthy endpoint backend.
                A process can fail while its VM runs. Refuse unsafe authority or writes. */
        }
        action <'HL-AVAILABILITY-APP-AFTER'> '3. Requests reach a survivor' {
            doc /* Route or retry through the same endpoint to an already-running healthy
                backend. Observe interruption and degraded operation through repair/rejoin.
                Apply separate durable-write and independent audit receipt criteria. */
        }
        succession <'HL-AVAILABILITY-APP-LOSE-MEMBER'> loseMemberThenQualify
            first '1. Independent members running' then '2. Member A becomes unavailable';
        succession <'HL-AVAILABILITY-APP-USE-SURVIVOR'> qualifyThenServe
            first '2. Member A becomes unavailable' then '3. Requests reach a survivor';
    }

    dependency <'HL-AVAILABILITY-LIVE-ACTION'> 'Has a qualified live transfer path'
        from 'Planned live VM migration' to QualifyPlannedLiveMigration;
    dependency <'HL-AVAILABILITY-LIVE-INPUTS'> 'Follows one original guest and two qualified hosts'
        from QualifyPlannedLiveMigration to 'Live migration inputs';
    dependency <'HL-AVAILABILITY-LIVE-PHYSICAL'> 'Selects host runtimes with physical placements'
        from 'Live migration inputs' to PlatformProductArchitecture::virtualization;
    dependency <'HL-AVAILABILITY-LIVE-TARGET-CHECK'> 'Read back target eligibility before transfer'
        from QualifyPlannedLiveMigration::'1. Original VM running on source' to assessEligibleDestination;
    dependency <'HL-AVAILABILITY-LIVE-ACCEPT'> 'Check original guest identity, endpoint and retained state'
        from QualifyPlannedLiveMigration::'3. Same VM runs on target' to assessPlannedLiveMigration;

    dependency <'HL-AVAILABILITY-RESTART-ACTION'> 'Has a qualified fenced restart path'
        from 'Fenced restart of original VM' to QualifyFencedGuestRestart;
    dependency <'HL-AVAILABILITY-RESTART-FENCE-CHECK'> 'Apply existing HA authorization and safe ownership'
        from QualifyFencedGuestRestart::'2. Confirm fence and resources'
        to ProxmoxHaBehavior::originalGuestRestartElsewherePermitted;
    dependency <'HL-AVAILABILITY-RESTART-TARGET-CHECK'> 'Verify actual affinity, original resources and capacity'
        from QualifyFencedGuestRestart::'2. Confirm fence and resources' to assessEligibleDestination;
    dependency <'HL-AVAILABILITY-RESTART-ORIGINAL'> 'Illustrates the qualified restart with the original guest and host slots'
        from ProxmoxHaBehavior::'Illustrative directory placement after fenced restart'
        to QualifyFencedGuestRestart;
    dependency <'HL-AVAILABILITY-RESTART-DISK'> 'Restarts with the illustrative original guest disk'
        from ProxmoxHaBehavior::'Illustrative directory placement after fenced restart'::'Original idm-1 · restarted'
        to IdentityProductArchitecture::'Identity deployment reference'::'idm-1 · FreeIPA primary'::'scsi0 · OS and directory state';
    dependency <'HL-AVAILABILITY-RESTART-ACCEPT'> 'Check actual fencing, one original VM and recovered service'
        from QualifyFencedGuestRestart::'3. Cold-start the same VM' to ProxmoxHaBehavior::assessProxmoxHaControlBoundary;

    dependency <'HL-AVAILABILITY-APP-ACTION'> 'Has a qualified survivor path'
        from 'Fail over to running application members' to QualifySurvivingApplicationPath;
    dependency <'HL-AVAILABILITY-APP-MEMBERS'> 'Trace selected members to their physical placements'
        from QualifySurvivingApplicationPath::'1. Independent members running'
        to HomelabLogicalArchitecture::context::homelab::'Control KaaS';
    dependency <'HL-AVAILABILITY-APP-LOSS'> 'Illustrate loss of the selected member A'
        from QualifySurvivingApplicationPath::'2. Member A becomes unavailable'
        to HomelabLogicalArchitecture::context::homelab::'Control KaaS'::memberA;
    dependency <'HL-AVAILABILITY-APP-ENDPOINT'> 'Follow existing private VIP gateways to the Control API'
        from QualifySurvivingApplicationPath::'3. Requests reach a survivor'
        to HomelabPrivateApiEndpoint::'Private Control API reference';
    dependency <'HL-AVAILABILITY-APP-SURVIVOR-B'> 'A running backend on a surviving host'
        from QualifySurvivingApplicationPath::'3. Requests reach a survivor'
        to HomelabLogicalArchitecture::context::homelab::'Control KaaS'::memberB;
    dependency <'HL-AVAILABILITY-APP-SURVIVOR-C'> 'Second surviving voter for quorum'
        from QualifySurvivingApplicationPath::'2. Member A becomes unavailable'
        to HomelabLogicalArchitecture::context::homelab::'Control KaaS'::memberC;
    dependency <'HL-AVAILABILITY-APP-ACCEPT'> 'Test quorum, surviving API and degraded operation'
        from QualifySurvivingApplicationPath::'3. Requests reach a survivor'
        to HomelabRecoveryVerificationCases::assessKaasHostLoss;

    dependency <'HL-AVAILABILITY-NODE-RULE-LIMIT'> 'Checks mandatory node limits and fallback'
        from assessEligibleDestination to ProxmoxHaBehavior::nodeRulePermitsTarget;
    dependency <'HL-AVAILABILITY-NODE-RULE-PREFERENCE'> 'Checks preferred and avoided placement'
        from assessEligibleDestination to ProxmoxHaBehavior::nodeRulePrefersTarget;
    dependency <'HL-AVAILABILITY-RESOURCE-RULE-LIMIT'> 'Checks keep-together and keep-separate constraints'
        from assessEligibleDestination to ProxmoxHaBehavior::resourceRulePlacementQualified;
    dependency <'HL-AVAILABILITY-RESTART-HA-READBACK'> 'Confirms assignment and target execution of the same VMID'
        from QualifyFencedGuestRestart::'3. Cold-start the same VM' to ProxmoxHaBehavior::assessFencedRestartReadback;
}
