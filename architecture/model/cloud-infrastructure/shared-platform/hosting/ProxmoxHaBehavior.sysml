package ProxmoxHaBehavior {
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import IdentityProductArchitecture::FreeIpaMember;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

    doc /* Platform owns the Proxmox HA settings and Tier 0 enforces them. A consumer
        identifies all VMs serving one protected function. The platform supplies a rule
        for that group. These selections specify intent without asserting live state. */

    enum def RequestedGuestState {
        enum started;
        enum stopped;
        enum disabled;
        enum ignored;
    }
    enum def ObservedProtectionState {
        enum standby;
        enum armed;
        enum disarming;
        enum disarmed;
    }
    enum def AlternateRestartCause {
        enum sourceHostUnreachable;
        enum failedStartOnReachableHost;
    }
    enum def ClusterDisarmMode {
        enum freeze;
        enum ignore;
        doc /* Freeze preserves current resource state and suspends HA requests. Ignore
            suspends tracking and allows separately authorized manual guest management. */
    }

    calc def <'HL-HA-AUTOMATIC-START'> automaticStartInScope {
        in enrolled : Boolean;
        in requestedState : RequestedGuestState;
        in protection : ObservedProtectionState;
        in quorate : Boolean;
        return permitted : Boolean = enrolled and requestedState == RequestedGuestState::started and
            protection == ObservedProtectionState::armed and quorate;
        doc /* This gate concerns an automatic guest start within the accepted armed path.
            A stopped resource can retain HA control of its ownership on node failure. Disabled
            can clear an HA error while retaining its node. Ignored leaves supervision inactive. */
    }

    calc def <'HL-HA-LOCAL-RETRY'> localFailedStartRetryPermitted {
        in automaticStartAllowed : Boolean;
        in observedFailedStart : Boolean;
        in localOwnerConfirmed : Boolean;
        in localAttemptsRemaining : Integer;
        return permitted : Boolean = automaticStartAllowed and observedFailedStart and
            localOwnerConfirmed and localAttemptsRemaining > 0;
    }

    calc def <'HL-HA-ALTERNATE-RESTART'> originalGuestRestartElsewherePermitted {
        in automaticStartAllowed : Boolean;
        in cause : AlternateRestartCause;
        in oldHostFenced : Boolean;
        in originalExecutionReleased : Boolean;
        in localAttemptsRemaining : Integer;
        in relocationAttemptsRemaining : Integer;
        in targetEligibleAndHasCapacity : Boolean;
        in completeOriginalGuestResourcesAccessible : Boolean;
        return permitted : Boolean = automaticStartAllowed and targetEligibleAndHasCapacity and
            completeOriginalGuestResourcesAccessible and
            (if cause == AlternateRestartCause::sourceHostUnreachable ? oldHostFenced else
                originalExecutionReleased and localAttemptsRemaining == 0 and relocationAttemptsRemaining > 0);
        doc /* For an unreachable source it is unsafe to infer fencing from its loss of contact.
            Check actual fence/ownership evidence before booting the same guest and original
            required resources. A failed start with a reachable source uses its bounded local
            and relocation retry policy and requires a safe transfer of ownership. Check actual
            affinity, capacity, every disk and required network/device. With no eligible target,
            recovery waits. An initial transfer after confirmed fencing uses no failed-start retry
            budget. If that transfer fails to start the guest, evaluate the failed-start policy.
            This gate establishes neither writer recovery nor data durability. */
    }

    calc def <'HL-HA-FAILED-START-EXHAUSTION'> failedStartAttemptsExhausted {
        in observedFailedStart : Boolean;
        in localAttemptsRemaining : Integer;
        in relocationAttemptsRemaining : Integer;
        return exhausted : Boolean = observedFailedStart and localAttemptsRemaining == 0 and
            relocationAttemptsRemaining == 0;
        doc /* Failed starts use the selected resource retry policy. Exhaustion requires repair and
            a safe single-instance check. Retry counts do not measure fence timeout, outage or site
            recovery point. Proxmox resets relocation attempts after a successful start. */
    }

    calc def <'HL-HA-DISARMED-MAINTENANCE'> clusterMaintenanceWindowPermitted {
        in protection : ObservedProtectionState;
        in activeHaWorkCompleted : Boolean;
        in onlineHaWatchdogsReleased : Boolean;
        in independentConsoleReady : Boolean;
        return permitted : Boolean = protection == ObservedProtectionState::disarmed and
            activeHaWorkCompleted and onlineHaWatchdogsReleased and independentConsoleReady;
        doc /* A cluster-wide maintenance request starts no work until disarm is observed.
            Automatic fencing and guest recovery are suspended throughout this window. Record
            offline nodes separately and verify their handling when they return. */
    }

    calc def <'HL-HA-REARM-PREREQUISITES'> rearmPrerequisitesMet {
        in quorumHealthy : Boolean;
        in storageHealthy : Boolean;
        in networkConnectivityHealthy : Boolean;
        return permitted : Boolean = quorumHealthy and storageHealthy and networkConnectivityHealthy;
    }

    calc def <'HL-HA-PROTECTION-RESTORED'> restoredProtectionQualified {
        in rearmPrerequisitesAccepted : Boolean;
        in protection : ObservedProtectionState;
        in resourceAndLocalManagerReadbackAccepted : Boolean;
        return qualified : Boolean = rearmPrerequisitesAccepted and protection == ObservedProtectionState::armed and
            resourceAndLocalManagerReadbackAccepted;
        doc /* Verify effective protection after rearm. Retained per-node maintenance flags are
            recorded separately and their release remains explicit. */
    }

    part def ProxmoxHaReference;
    part <'HL-PROXMOX-HA-REFERENCE'> 'Proxmox HA reference operating boundary' : ProxmoxHaReference {
        ref part <'HL-PROXMOX-HA-PLATFORM'> 'Selected virtualization baseline'
            : PlatformProductArchitecture::ProxmoxVirtualization = PlatformProductArchitecture::virtualization;
        ref part <'HL-PROXMOX-HA-RECOVERY-CONSOLE'> 'Independent approved console route'
            : HomelabLogicalArchitecture::Administrator =
                HomelabFoundationReference::'Foundation bootstrap reference'.'Privileged workstation · console / recovery';
        doc Ownership /* Existing resource enrollment, requested state and retry limits are Tier 0
            desired inputs. The operator owns maintenance scope, cluster arm/disarm and controller
            evidence. The accepted case keeps guest identity, physical host roles and the tier's
            state writer. It does not duplicate provisioning or the full-clone VMID cutover. */
        doc Placement /* For the accepted three-host voter distribution, two members of each KaaS
            can remain on survivors. An unavailable third can wait for an eligible host or repair.
            No policy here relaxes physical separation or requires a third restart on an occupied
            host. CPU/RAM, storage, network and capability recovery still require qualification. */
    }

    verification def <'HL-VC-PROXMOX-HA-BOUNDARY'> assessProxmoxHaControlBoundary {
        subject reference : ProxmoxHaReference = 'Proxmox HA reference operating boundary';
        objective { doc /* Assess safe guest restart versus continued operation under one host loss,
            plus controlled cluster-wide maintenance. */ }
        doc Method /* Planned, separately authorized runtime inspection and isolated fault trial.
            Native predicate evaluation can screen input combinations before a live test. */
        doc Setup /* Record actual cluster/software version, enrolled guest owner and requested
            state, eligible hosts, all required resources, retry limits, recovery console and
            controller status. Validate watchdog/fence evidence independently of reachability. */
        doc Action /* Distinguish a responsive failed start with local or relocation attempts from
            an unreachable host. Check missing fence, insufficient capacity or a missing original
            resource leaves restart blocked. Where permitted, verify one instance of the same guest,
            data access and application health. Separately observe disarming while a worker is
            active, watchdog release, independent console, recovered infrastructure and armed readback. */
        doc Acceptance /* Record retry exhaustion and repair, waiting for eligibility, and
            measured application recovery separately. Cluster-wide disarm acceptance records the
            protection gap, watchdog release and effective rearm. Record node maintenance and
            controlled evacuation independently. No outcome closes the KaaS or Control data cases
            without their own quorum, application, durability and acknowledgment evidence. */
    }

    dependency <'HL-PROXMOX-HA-SELECTED-BASELINE'> 'Physical host distribution under assessment'
        from 'Proxmox HA reference operating boundary' to ThreeHostBaseline::configuration;
    dependency <'HL-PROXMOX-HA-KAAS-EVIDENCE'> 'Inspect guest transfer when selected'
        from HomelabRecoveryVerificationCases::assessKaasHostLoss to assessProxmoxHaControlBoundary;
    dependency <'HL-PROXMOX-HA-DURABILITY-EVIDENCE'> 'Assess original-guest fencing when selected'
        from HomelabRecoveryVerificationCases::assessControlHostLossWrites to assessProxmoxHaControlBoundary;

    part <'HL-HA-DIRECTORY-INITIAL'> 'Illustrative directory placement before failure' {
        doc /* Starting placement in the foundation Proxmox failover guide. The illustrative
            names pve01, pve02 and pve03 refer to the modeled host slots A, B and C. The running
            directory pair uses separate physical hosts under an accepted Keep Separate rule.
            The third host is an eligible recovery reserve in this scenario, conditional on
            available capacity and access to the complete original guest resources. The example
            assumes independently qualified mobile disk backing. It does not configure or
            establish actual site placements, storage, HA enrollment or readiness. */
        ref part <'HL-HA-DIRECTORY-INITIAL-HOST-A'> 'pve01 · initial host'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve01;
        ref part <'HL-HA-DIRECTORY-INITIAL-HOST-B'> 'pve02 · initial host'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve02;
        ref part <'HL-HA-DIRECTORY-INITIAL-HOST-C'> 'pve03 · recovery capacity'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve03;
        ref part <'HL-HA-DIRECTORY-INITIAL-IDM-1'> 'idm-1 · running'
            : FreeIpaMember = IdentityProductArchitecture::'Identity deployment reference'.'idm-1 · FreeIPA primary';
        ref part <'HL-HA-DIRECTORY-INITIAL-IDM-2'> 'idm-2 · running'
            : FreeIpaMember = IdentityProductArchitecture::'Identity deployment reference'.'idm-2 · FreeIPA CA replica';

        allocation <'HL-HA-DIRECTORY-INITIAL-PRIMARY'> 'Initial primary placement' allocate
            'idm-1 · running' to 'pve01 · initial host';
        allocation <'HL-HA-DIRECTORY-INITIAL-REPLICA'> 'Initial replica placement' allocate
            'idm-2 · running' to 'pve02 · initial host';
    }
    dependency <'HL-HA-DIRECTORY-INITIAL-SEPARATION'> 'Checks enrolled pair separation'
        from 'Illustrative directory placement before failure' to resourceRulePlacementQualified;
    dependency <'HL-HA-DIRECTORY-INITIAL-TO-RECOVERY'> 'Uses the illustrative starting placement'
        from 'Illustrative directory placement after fenced restart'
        to 'Illustrative directory placement before failure';

    part <'HL-HA-DIRECTORY-POST-FENCE'> 'Illustrative directory placement after fenced restart' {
        doc /* Conditional example from the foundation Proxmox failover guide. The guide
            names pve01, pve02 and pve03. This picture uses the modeled host slots A, B and C
            for those illustrative labels. Their original runtime-to-physical allocation stays
            with the platform model. Neither the site host names nor the placements below are
            commissioning records. */
        doc Scenario /* Assume a confirmed pve01 fence in a quorate cluster, continued service
            of the original idm-2 at pve02, and an accepted Keep Separate rule. pve03 has spare
            eligible capacity, the entire original idm-1 guest resource set including its
            required disks, network and devices, and ownership to restart the same VMID.
            This example uses a separately qualified mobile storage profile; the local guest
            disk starter does not establish that premise. Directory recovery, replication and
            client acceptance remain separate checks after restart. */
        ref part <'HL-HA-DIRECTORY-HOST-A'> 'pve01 · unavailable and fenced'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve01;
        ref part <'HL-HA-DIRECTORY-HOST-B'> 'pve02 · survivor'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve02;
        ref part <'HL-HA-DIRECTORY-HOST-C'> 'pve03 · eligible target'
            : ProxmoxHostRuntime = PlatformProductArchitecture::virtualization.pve03;
        ref part <'HL-HA-DIRECTORY-IDM-1'> 'Original idm-1 · restarted'
            : FreeIpaMember = IdentityProductArchitecture::'Identity deployment reference'.'idm-1 · FreeIPA primary';
        ref part <'HL-HA-DIRECTORY-IDM-2'> 'Original idm-2 · continues running'
            : FreeIpaMember = IdentityProductArchitecture::'Identity deployment reference'.'idm-2 · FreeIPA CA replica';

        allocation <'HL-HA-DIRECTORY-SURVIVES'> 'Continues on the survivor' allocate
            'Original idm-2 · continues running' to 'pve02 · survivor';
        allocation <'HL-HA-DIRECTORY-RESTARTS'> 'Restarts after fencing' allocate
            'Original idm-1 · restarted' to 'pve03 · eligible target';
    }
    dependency <'HL-HA-DIRECTORY-SCENARIO'> 'Illustrates the fenced restart case'
        from 'Illustrative directory placement after fenced restart'
        to PlatformAvailabilityScenarios::'Fenced restart of original VM';
    dependency <'HL-HA-DIRECTORY-PLACEMENT-CHECK'> 'Requires independent target qualification'
        from 'Illustrative directory placement after fenced restart'
        to PlatformAvailabilityScenarios::assessEligibleDestination;
    dependency <'HL-HA-DIRECTORY-LIVE-CHECK'> 'Separately checks actual fencing and single-instance restart'
        from 'Illustrative directory placement after fenced restart' to assessProxmoxHaControlBoundary;


    calc def <'HL-HA-MAINTENANCE-TRACE-QUALIFIED'> qualifiedClusterHaMaintenanceTrace {
        in initialProtection : ObservedProtectionState;
        in maintenanceProtection : ObservedProtectionState;
        in activeHaWorkCompleted : Boolean;
        in onlineHaWatchdogsReleased : Boolean;
        in independentConsoleReady : Boolean;
        in quorumHealthy : Boolean;
        in storageHealthy : Boolean;
        in networkConnectivityHealthy : Boolean;
        in finalProtection : ObservedProtectionState;
        in resourceAndLocalManagerReadbackAccepted : Boolean;

        attribute maintenanceEntryAccepted : Boolean = clusterMaintenanceWindowPermitted(
            maintenanceProtection, activeHaWorkCompleted, onlineHaWatchdogsReleased, independentConsoleReady);
        attribute healthyRearmAuthorized : Boolean = rearmPrerequisitesMet(
            quorumHealthy, storageHealthy, networkConnectivityHealthy);
        return qualified : Boolean = initialProtection == ObservedProtectionState::armed and
            maintenanceEntryAccepted and restoredProtectionQualified(
                healthyRearmAuthorized, finalProtection, resourceAndLocalManagerReadbackAccepted);
    }

    action def <'HL-HA-MAINTENANCE-ACCEPTANCE-PATH'> QualifyClusterHaMaintenancePath {
        doc /* The qualified path of a planned disarm and rearm exercise. The sequence orders
            acceptance checkpoints. It does not execute controller operations or describe
            the controller's transitions when a guard fails. A failed gate holds the relevant
            step open under the operator procedure. Confirm the installed version supports the
            selected HA controls and record state observations independently. */
        action <'HL-HA-MAINTENANCE-REQUEST'> 'Request disarm' {
            doc /* Start with armed protection and an approved maintenance window. Use the
                separately selected freeze or ignore mode. */
        }
        action <'HL-HA-MAINTENANCE-ENTRY'> 'Confirm disarm and release' {
            doc /* Observe disarmed, active work complete, online watchdogs released and
                independent console access ready. */
        }
        action <'HL-HA-MAINTENANCE-WORK'> 'Complete authorized work' {
            doc /* Perform the approved work during the qualified disarmed window.
                Automatic fencing and guest recovery are suspended. */
        }
        action <'HL-HA-MAINTENANCE-REARM'> 'Verify health and request arm' {
            doc /* Check healthy quorum, storage and network connectivity before
                requesting arm. */
        }
        action <'HL-HA-MAINTENANCE-READBACK'> 'Verify armed protection' {
            doc /* Observe armed and confirm resource and local manager readback.
                Track retained node-maintenance flags separately. */
        }

        succession <'HL-HA-MAINTENANCE-REQUEST-THEN-ENTRY'> requestThenEntry
            first 'Request disarm' then 'Confirm disarm and release';
        succession <'HL-HA-MAINTENANCE-ENTRY-THEN-WORK'> entryThenWork
            first 'Confirm disarm and release' then 'Complete authorized work';
        succession <'HL-HA-MAINTENANCE-WORK-THEN-REARM'> workThenRearm
            first 'Complete authorized work' then 'Verify health and request arm';
        succession <'HL-HA-MAINTENANCE-REARM-THEN-READBACK'> rearmThenReadback
            first 'Verify health and request arm' then 'Verify armed protection';
    }
    dependency <'HL-HA-MAINTENANCE-ENTRY-CRITERIA'> 'Uses the existing disarm acceptance gate'
        from QualifyClusterHaMaintenancePath::'Confirm disarm and release' to clusterMaintenanceWindowPermitted;
    dependency <'HL-HA-MAINTENANCE-REARM-CRITERIA'> 'Uses the existing rearm prerequisite gate'
        from QualifyClusterHaMaintenancePath::'Verify health and request arm' to rearmPrerequisitesMet;
    dependency <'HL-HA-MAINTENANCE-READBACK-CRITERIA'> 'Uses the existing armed readback gate'
        from QualifyClusterHaMaintenancePath::'Verify armed protection' to restoredProtectionQualified;
    dependency <'HL-HA-MAINTENANCE-CASE-TRACE'> 'Qualified path of the planned operating-window assessment'
        from QualifyClusterHaMaintenancePath to assessProxmoxHaControlBoundary;
    dependency <'HL-HA-MAINTENANCE-TRACE-CHECK'> 'Requires a qualified observed trace'
        from QualifyClusterHaMaintenancePath to qualifiedClusterHaMaintenanceTrace;

    enum def PlacementAffinity {
        enum positive;
        enum negative;
    }

    constraint def <'HL-HA-SEPARATE-GROUP-FITS'> SeparateGroupFits {
        in attribute resourceCount : Integer;
        in attribute eligibleHostCount : Integer;
        HomelabRecoveryRequirements::RedundantPopulation(resourceCount) and
            resourceCount <= eligibleHostCount
    }
    constraint def <'HL-HA-RULE-SETTINGS'> RequiredGroupSettings {
        in attribute enrolled : Boolean;
        in attribute requestedState : RequestedGuestState;
        in attribute enabled : Boolean;
        in attribute affinity : PlacementAffinity;
        enrolled and requestedState == RequestedGuestState::started and
            enabled and affinity == PlacementAffinity::negative
    }
    part def <'HL-HA-KEEP-SEPARATE'> KeepSeparateRule {
        ref part supervisor : ProxmoxHaReference = 'Proxmox HA reference operating boundary';
        attribute resourceCount : Integer;
        ref part resources[resourceCount] : PlatformProductArchitecture::ProxmoxVm;
        attribute enrollmentRequired : Boolean = true;
        attribute affinity : PlacementAffinity = PlacementAffinity::negative;
        attribute enabled : Boolean = true;
        attribute requestedState : RequestedGuestState = RequestedGuestState::started;
        assert constraint { HomelabRecoveryRequirements::RedundantPopulation(resourceCount) }
        assert constraint { RequiredGroupSettings(enrollmentRequired, requestedState, enabled, affinity) }
        doc /* One enabled Proxmox VE 9 resource-affinity rule over all selected HA
            resources. Tier 0 enrolls their existing VMIDs with requested state started.
            Negative resource affinity is mandatory. A node preference cannot replace
            it. Count eligible physical hosts for the group, then check every actual
            member and destination. Concurrent groups may share a host. These settings
            describe the protected state. Withhold protection during a maintenance
            exception, degraded membership or missing readback until requalified. */
    }
    dependency <'HL-HA-KEEP-SEPARATE-CAPACITY'> from KeepSeparateRule to SeparateGroupFits;
    dependency <'HL-HA-KEEP-SEPARATE-QUALIFY'> from KeepSeparateRule to resourceRulePlacementQualified;
    dependency <'HL-HA-KEEP-SEPARATE-RESTART'> from KeepSeparateRule to originalGuestRestartElsewherePermitted;

    calc def <'HL-HA-NODE-AFFINITY-LIMIT'> nodeRulePermitsTarget {
        in applicableRuleConfirmed : Boolean;
        in affinity : PlacementAffinity;
        in strict : Boolean;
        in targetIsListed : Boolean;
        return permitted : Boolean = applicableRuleConfirmed and
            (not strict or (if affinity == PlacementAffinity::positive ? targetIsListed else not targetIsListed));
        doc /* Applies to one verified enabled node rule. A strict positive rule permits only listed
            nodes. A strict negative rule excludes listed nodes. Non-strict rules permit fallback.
            Other rules, affinity priorities, resources, capacity and safe ownership still constrain
            eligible targets. The current IaC module manages preferred or restricted positive lists.
            Record an enabled negative rule and its operator-managed lifecycle separately. */
    }

    calc def <'HL-HA-NODE-AFFINITY-PREFERENCE'> nodeRulePrefersTarget {
        in applicableRuleConfirmed : Boolean;
        in affinity : PlacementAffinity;
        in targetIsListed : Boolean;
        return preferred : Boolean = applicableRuleConfirmed and
            (if affinity == PlacementAffinity::positive ? targetIsListed else not targetIsListed);
        doc /* Classifies a target under the confirmed rule. Numeric priority orders the preferred
            positive nodes. Negative rules use no node priorities. Verify current controller
            decisions and a permitted fallback separately from this rule classification. */
    }

    calc def <'HL-HA-RESOURCE-AFFINITY-LIMIT'> resourceRulePlacementQualified {
        in applicableRuleConfirmed : Boolean;
        in affinity : PlacementAffinity;
        in allSelectedResourceHostsObserved : Boolean;
        in selectedResourcesShareOneHost : Boolean;
        in selectedResourcesOnDistinctHosts : Boolean;
        return qualified : Boolean = applicableRuleConfirmed and allSelectedResourceHostsObserved and
            (if affinity == PlacementAffinity::positive ? selectedResourcesShareOneHost
                else selectedResourcesOnDistinctHosts);
        doc /* A positive resource rule keeps selected guests together. A negative resource rule
            keeps them on distinct physical hosts. Resource affinity applies as a mandatory
            constraint. The caller supplies observed membership and controller rule state.
            Document blocked placement when the constraints or available resources prevent it. */
    }

    calc def <'HL-HA-FENCED-RESTART-READBACK'> fencedRestartReadbackQualified {
        in priorSafeRestartQualified : Boolean;
        in controllerAssignsOriginalVmidToQualifiedTarget : Boolean;
        in localManagerReportsOriginalGuestRunning : Boolean;
        in originalVmidRunningCount : Integer;
        return qualified : Boolean = priorSafeRestartQualified and
            controllerAssignsOriginalVmidToQualifiedTarget and localManagerReportsOriginalGuestRunning and
            originalVmidRunningCount == 1;
        doc /* The controller assignment and the target's execution readback must name the same
            enrolled VMID and qualified target. Record fresh observations after the restart.
            The independent client probe and application writer and data checks qualify service recovery. */
    }

    verification def <'HL-VC-HA-FENCED-RESTART-READBACK'> assessFencedRestartReadback {
        subject reference : ProxmoxHaReference = 'Proxmox HA reference operating boundary';
        objective {
            doc /* Demonstrate observed controller ownership and target execution of the original guest
                after a qualified fenced restart, then exercise the separate service recovery checks. */
        }
        doc Method /* Planned. Record the original VMID, enrollment and source. After confirmed fence
            and eligible placement, compare fresh CRM service assignment, target LRM state and
            runtime inventory. Require the same original VMID on the assigned target and a single
            active instance. Trace the proposed conflicting or stale readback to a withheld result.
            Observe the independent client probe and any required writer/data checks separately. */
    }
    dependency <'HL-HA-FENCED-RESTART-READBACK-PREDICATE'> 'Uses the controller and target readback condition'
        from assessFencedRestartReadback to fencedRestartReadbackQualified;
    dependency <'HL-HA-FENCED-RESTART-READBACK-CONTROL'> 'Qualifies the reported guest recovery in the HA exercise'
        from assessProxmoxHaControlBoundary to assessFencedRestartReadback;
}
