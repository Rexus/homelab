package PlatformUseCases {
    doc /* Platform supplies virtual execution, disk access, network attachment and
        protected infrastructure control. The consuming tier chooses capacity within
        its approved scope and retains workload and data ownership. Tier 0 publishes
        baselines and enforces the resource and privilege limits. The same provider
        can support an individual guest or a protected group. */

    use case <'HL-UC-PLATFORM-TOPOLOGY'> selectTopology : SYSMOD::SystemUseCase {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Select the host pool and determine whether all workloads can
            share it under the requested operating and failure conditions. */ }
        ref action assessment : PlatformFunctionalArchitecture::AssessCombinedCapacity =
            PlatformFunctionalArchitecture::assessCombinedCapacity;
        doc Scenario /* The operator selects ordinary HA or HA during maintenance and
            the approved host population. Service owners identify affected workloads,
            demand and protection obligations. Check the planned deployment and all
            required outages together. Compare each fixed evacuation with every
            subsequent loss. On interruption keep the target excluded and trace the
            failed members to the approved restoration plan. Keep storage management
            available throughout. Recheck full rebuild capacity at first safe host
            return before resuming the interrupted window. Recheck observed placement
            after any change. */
        doc Comparison /* Before choosing a maintenance topology, hold the workload,
            failure budget, restoration targets and replication obligations fixed.
            Compare distinct physical populations. Evaluate a different replica count
            as a separate alternative. Identify the smallest passing population tested
            for each policy or report that none passed. Keep the approved selection
            until a separate change is authorized. */
        doc Inventory /* The operator records hardware once per approved server, reviews
            inventory changes and collects independent read-only observations before and
            after a change. A replacement needs review even when the node name is reused.
            Trace each disk class through the selected datastore to the physical media.
            Reassess current free space and the required capacity to recover lost copies. */
        doc Refusal /* Defer the change or withhold the protection claim if a selection
            differs, any scenario fails or evidence is incomplete. A larger inventory
            requires an approved selection before it can count toward this deployment. */
    }
    dependency <'HL-TOPOLOGY-CHANGE'> from selectTopology to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-TOPOLOGY-MAINTENANCE'> 'For a planned drain' from selectTopology
        to HomelabSystemSpecification::maintainHost;

    use case <'HL-UC-PLATFORM-GUEST'> provisionTemplateGuest : SYSMOD::SystemUseCase {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Obtain a guest from an approved template within the consuming
            tier's scope. Keep infrastructure credentials and protected settings with Tier 0. */ }
        ref action creation : PlatformFunctionalArchitecture::TemplateGuestProvisioning =
            PlatformFunctionalArchitecture::provisionTemplateGuest;
        doc Scenario /* A service owner requests new capacity against the current accepted
            revision. Infrastructure control checks the exact target, image, security profile
            and capacity. The platform creates an independent guest, checks its identity,
            disks and attachment, then returns the scoped result for guest configuration.
            Lab and Services may request their own capacity. Tier 0 retains execution authority.
            The consuming tier configures the guest and checks its service separately. */
        doc Alternatives /* A denied request makes no change. An unknown or linked copy mode
            blocks creation. If the observed guest differs from the accepted request, withhold
            handoff and reconcile against the original state before retrying. Publication of a
            successor alone neither rebuilds the guest nor authorizes a workload change. */
        doc Scope /* This is the creation branch of a capacity change. The first manual
            bootstrap guest has its own procedure and shares the independent-copy obligation.
            Sources: docs/reference/capabilities/04-hosting/02-provisioning.md and
            docs/deployment/foundation/README.md. Delegated enforcement remains open. */
    }
    dependency <'HL-PLATFORM-GUEST-CAPACITY'> 'Create within an authorized capacity change'
        from provisionTemplateGuest to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-PLATFORM-GUEST-BASELINE'> 'Use a previously qualified revision'
        from provisionTemplateGuest to HomelabChangeUseCases::publishPlatformBaseline;
    dependency <'HL-PLATFORM-GUEST-REQUEST'> 'Capacity request'
        from provisionTemplateGuest to HomelabLogicalArchitecture::context::'Service owners';

    use case <'HL-UC-PLATFORM-PROTECTION'> maintainProtectedCapacity : SYSMOD::SystemUseCase {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective { doc /* Keep a protected VM group on independent hosts when the
            service owner changes capacity or the operator moves a member. */ }
        ref action protection : PlatformFunctionalArchitecture::VmGroupProtection =
            PlatformFunctionalArchitecture::protectVmGroup;
        doc Scenario /* The owner identifies all VMs serving one protected function.
            Before changing the group, Tier 0 checks the full intended population against
            the eligible physical hosts. After an authorized change it checks the actual
            membership, supervision and placement. The owner checks the surviving service
            path and the applicable quorum, state and capacity limits. */
        doc ConcurrentGroups /* For multiple functions, compute eligible placements
            across the shared host pool. Keep each group's peers apart. Evaluate every
            permitted host loss against all affected groups together. Check the surviving
            function before considering how to restore the missing members. */
        doc Alternatives /* Refuse an incomplete plan or an ineligible move. Withhold
            protection on observed drift until the complete group is requalified.
            A standalone guest can use the service endpoint without a group claim. */
    }
    dependency <'HL-PLATFORM-PROTECTION-CHANGE'> from maintainProtectedCapacity
        to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-PLATFORM-PROTECTION-MOVE'> 'When moving a running guest'
        from maintainProtectedCapacity to PlatformAvailabilityScenarios::'Planned live VM migration';
    dependency <'HL-PLATFORM-PROTECTION-ROSTER'> 'Complete group membership'
        from maintainProtectedCapacity to HomelabLogicalArchitecture::context::'Service owners';
    dependency <'HL-PLATFORM-PROTECTION-PLACEMENT'> 'Placement check'
        from maintainProtectedCapacity to HomelabLogicalArchitecture::context::Administrators;

    use case <'HL-UC-PLATFORM-RESTORE'> restoreProtectedCapacity : SYSMOD::SystemUseCase {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective { doc /* Regain the selected capacity after one VM or physical host fails
            while preserving the original guests, their data and their owning state. */ }
        ref action requalify : PlatformFunctionalArchitecture::VmGroupProtection =
            PlatformFunctionalArchitecture::protectVmGroup;
        doc Scenario /* Tier 0 reassesses surviving capacity and reports the degraded
            protection. The owner checks service on surviving members. For an enrolled
            guest, the operator confirms fencing and an eligible destination with all
            original resources before accepting a restart. After repair and rejoin,
            confirm the full group and record service return and restored protection
            separately against each affected service's approved plan and SLA. */
        doc Alternatives /* Missing fencing, an inaccessible local disk or no separate
            destination blocks restart elsewhere. Retain the original bindings and
            escalate through the restoration plan. Never co-locate members to clear
            the degraded state. Replacement requires separate authorization. */
    }
    dependency <'HL-PLATFORM-RESTORE-HOSTS'> 'Host population'
        from PlatformProductArchitecture::recoverHostCapacity to restoreProtectedCapacity;
    dependency <'HL-PLATFORM-RESTORE-SCOPE'> from restoreProtectedCapacity
        to HomelabSystemSpecification::continueAfterHostLoss;
    dependency <'HL-PLATFORM-RESTORE-RESTART'> 'Conditional recovery of the original guest'
        from restoreProtectedCapacity to PlatformAvailabilityScenarios::'Fenced restart of original VM';
    dependency <'HL-PLATFORM-RESTORE-SERVICE'> 'Separate consumer assessment'
        from restoreProtectedCapacity to PlatformAvailabilityScenarios::'Fail over to running application members';
    dependency <'HL-PLATFORM-RESTORE-SLA'> from restoreProtectedCapacity
        to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-PLATFORM-RESTORE-USABILITY'> 'Surviving service check'
        from restoreProtectedCapacity to HomelabLogicalArchitecture::context::'Service owners';
    dependency <'HL-PLATFORM-RESTORE-ELIGIBILITY'> 'Restart eligibility'
        from restoreProtectedCapacity to HomelabLogicalArchitecture::context::Administrators;
}
