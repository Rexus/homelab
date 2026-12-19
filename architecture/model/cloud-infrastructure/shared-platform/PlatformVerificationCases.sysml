package PlatformVerificationCases {
    verification def <'HL-VC-PLATFORM-COMBINED-CAPACITY'> assessCombinedCapacity {
        subject control : PlatformLogicalArchitecture::InfrastructureControl;
        objective { verify PlatformRequirements::combinedCapacity; }
        doc Selection /* Check ordinary HA at three and maintenance at four. Reject
            maintenance at three. Compare a larger approved population with a mismatched
            plan, extra host and missing host. Resolve distinct runtime and physical
            identities. Vary workload counts, voter placement, storage and reserves
            independently of the host count. */
        doc Method /* Reconcile the complete plan, then fresh inventory. Enumerate
            every loss from healthy placement. For maintenance, enumerate each drain
            and every remaining loss from that same evacuation. Record all simultaneous
            destinations. Check CPU and memory separately, conflicting assignments,
            peer separation, actual votes, disk access, replication and network paths. */
        doc OutageEvidence /* Hold the drained runtime separate from failed members.
            Use that same absent set for every provider and the surviving workload.
            Record all independent refusals, even when the first lost quorum blocks
            admission. At four hosts check four ordinary losses, four drains and twelve
            ordered drain and failure pairs. At five check twenty pairs. A safe drain
            alone cannot authorize maintenance. Trace each failure to its approved SLA.
            Exercise the distinct service, first host return and protection milestones
            using observed evidence. Never start the failure clock for a planned drain. */
        doc TopologyComparison /* Compare four, five and six equal hosts with the same
            protected groups, SLA and reserves. Keep the two-copy I/O floor before
            recovery. Compare the selected pair with three independent managers.
            Reject both orders of losing the pair even on six hosts. With four
            copies and three managers check five hosts at first safe return and
            six for the stricter rebuild while down. Verify both logical space and
            physical headroom. Reject counting the drained member as repaired.
            Missing interval evidence leaves continuity open. A confirmed management
            break remains a miss after recovery. Validate usable management and the
            recovery procedure with the operator separately from placement checks. */
        doc Inventory /* Capture each host and the integrated storage cluster without
            changing either. Compare the approved node map, host UUIDs, distinct physical
            cores, usable memory, media and physical interfaces. Vary hardware per host.
            Reject a reused identity, moved OSD, changed pool, double-counted medium,
            stale sample or an omitted host. Repeat with new evidence after application.
            Verify cabling and actual recovery separately. */
        doc StorageQualification /* Resolve every local dataset and shared image store
            on each host. Trace OSD UUIDs and data, DB and WAL extents to approved disks.
            Reject a reused local medium, changed backing or overallocated device.
            Check the replicated rule and every clean placement group's up and acting
            hosts. Compare free space at and below the reserve boundary. Vary disk
            capacities and remove the largest free budgets for a required rebuild.
            Record remaining free space separately from full workload commitments.
            Recheck after change and before renewal. Measure actual recovery separately. */
        doc DiskSelection /* Compare omitted and explicit Linux classes, extra disk inheritance,
            direct overrides and the Talos node datastore with the planned and observed disks.
            Establish the actual Ceph pool from the approved storage registration and
            compare it with observations. Reject a local fallback, generic shared backing,
            unknown pool or changed pool for the selected RBD datastore. Confirm
            explicit local disks stay local and remain accessible wherever recovery requires. */
        doc TemplateImport /* Verify Import content and the approved image on the publishing
            node, then check the template disk and cloned disk independently. Exercise the
            explicit node-local Import option without changing either disk selection. */
        doc CephDeployment /* Follow each approved Proxmox runtime to its own Ceph part.
            Compare per-host MON, MGR and OSD counts with the selected vectors, physical
            media, the MON map and manager status. Verify exactly one active manager and
            standby eligibility on each other selected host. Refuse a missing, extra or
            colocated manager. Reassess monitor majority, replica availability and
            management independently after loss. Four monitors require three votes, so
            a drain plus a further host loss cannot be admitted for this selection. */
        doc Refusal /* Exercise individually feasible moves that compete for the same
            headroom, a failed voter after a drain, inaccessible backing, a missing
            attachment and stale or partial inventory. Refuse each affected claim.
            Add a second simultaneous loss and a distinct nonvoting host. Verify catalog
            overrides, counted VMIDs, no template demand, memory floor, CPU sharing limit,
            MON votes, OSD media and the minimum I/O and full rebuild budgets separately.
            Withhold renewal for an absent, stale or mismatched pool comparison, even if a
            summary flag is true. Time first host return separately from service and protection.
            Repeat after migration, repair and rejoin. Keep predictions separate from
            observed service continuity and timed recovery. */
    }
    dependency <'HL-COMBINED-CHECK'> 'Evaluate every case' from assessCombinedCapacity
        to PlatformFunctionalArchitecture::assessCombinedCapacity;
    dependency <'HL-COMBINED-HA-EXAMPLE'> 'Ordinary HA' from assessCombinedCapacity
        to ThreeHostBaseline::configuration;
    dependency <'HL-COMBINED-MAINT-EXAMPLE'> 'Planned maintenance' from assessCombinedCapacity
        to FourHostMaintenance::configuration;
    dependency <'HL-COMBINED-CEPH-CHECK'> from assessCombinedCapacity to FourHostMaintenance::storage;
    dependency <'HL-COMBINED-VM-DISK-CHECK'> from assessCombinedCapacity to PlatformProductArchitecture::defaultVmDisks;
    dependency <'HL-COMBINED-GROUP-CHECK'> from assessCombinedCapacity to assessProtectedVmGroup;
    dependency <'HL-COMBINED-MAINT-CHECK'> 'For a planned drain' from assessCombinedCapacity
        to HomelabRecoveryVerificationCases::assessHostMaintenance;
    case <'HL-VAL-PLATFORM-TOPOLOGY'> validateTopology {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can both roles choose a suitable operating mode and decide which
                services a proposed pool can sustain during change and recovery? */
        }
        doc Decision /* Compare a qualified pool, a shared bottleneck and changed
            inventory. Ask both roles to explain which change to defer and what would
            allow a retry. Record their decisions, reasons and unresolved needs apart
            from technical verdicts. */
    }
    dependency <'HL-COMBINED-VALIDATION'> 'Review findings' from validateTopology to assessCombinedCapacity;
    dependency <'HL-COMBINED-INTENT'> from validateTopology to PlatformUseCases::selectTopology;

    verification <'HL-VC-PLATFORM-DELEGATION'> assessDelegation {
        subject control : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        objective { verify PlatformRequirements::boundedDelegation; }
        doc Method /* Inspect the protected executor and separately test each writer in
            authorized isolation. Submit a protected group and a standalone guest
            through their own grants and original state. Compare reviewed and applied plans.
            Attempt a cross-tier grant, changed slot or plan, unqualified clone, protected
            setting change, quota breach, competing writer, interrupted apply and replay. */
        doc Acceptance /* Only the current authorized plan can write once. Refused requests
            preserve accepted bindings. Reconcile partial results before any retry. The
            requester sees only scoped status. Check infrastructure credentials and every
            bypass route separately. Missing observations leave the affected claim open. */
    }
    dependency <'HL-VC-DELEGATED-AUTHORITY'> from assessDelegation to HomelabChangeVerification::assessChangeAuthority;
    dependency <'HL-VC-DELEGATED-STATE'> from assessDelegation to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-VC-DELEGATED-OUTPUT'> from assessGuestHandoff to assessDelegation;
    dependency <'HL-VAL-PLATFORM-DELEGATION'> from validateGuestProvisioning to assessDelegation;

    verification def <'HL-VC-PLATFORM-GUEST-HANDOFF'> assessGuestHandoff {
        subject control : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        objective { verify PlatformRequirements::confirmedGuestHandoff; }
        doc Setup /* In an authorized isolated environment, retain the approved revision,
            guest key, selected profile, target and original writer and state bindings.
            Establish a matching provider inventory and an independent guest observation
            under the agreed freshness policy. */
        doc Method /* Compare guest and provider identities, actual host, boot and data
            disks and their backing, NIC attachment and effective protected settings to
            the approved selection. Exercise a match, then vary each result separately.
            For each source independently, substitute a stale record, another guest from
            the same operation and the same key from another operation. Withhold either
            source entirely. Inspect the release and original bindings on every branch. */
        doc Acceptance /* Only the complete match reaches the scoped configuration path.
            Withhold each mismatch or incomplete result and preserve partial state for
            reconciliation without automatically creating, replacing or deleting a guest.
            Confirm the sole release carries the requested change identity, guest key and
            target. Recheck corrected observations before releasing the same guest. Record
            refusal before creation and any failed service check separately. */
    }
    dependency <'HL-VC-PLATFORM-HANDOFF-DECISION'> from assessGuestHandoff
        to PlatformFunctionalArchitecture::provisionTemplateGuest::inspectGuest;
    dependency <'HL-VC-PLATFORM-HANDOFF-RELEASE'> from assessGuestHandoff
        to PlatformFunctionalArchitecture::provisionTemplateGuest::handoffToConfiguration;
    dependency <'HL-VC-PLATFORM-HANDOFF-HOLD'> from assessGuestHandoff
        to PlatformFunctionalArchitecture::provisionTemplateGuest::holdForReconciliation;
    dependency <'HL-VC-PLATFORM-HANDOFF-STATE'> from assessGuestHandoff
        to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-VC-PLATFORM-HANDOFF-LINUX'> 'Commissioning needs independent guest readback'
        from GuestProvisioningInputs::assessLinuxGuestDeploymentStateHandoff to assessGuestHandoff;

    verification def <'HL-VC-PLATFORM-VM-PROTECTION'> assessProtectedVmGroup {
        subject group : ProxmoxHaBehavior::KeepSeparateRule;
        objective { verify PlatformRequirements::protectVmGroup; }
        doc Setup /* Resolve the full population from the owning plan, its binding
            and the claimed function. Check distinct identities, eligible capacity
            and at most one member of each group per physical host.
            Inspect quorum, fencing and controller state. */
        doc Authority /* Withhold the HA write for a permitted guest request without
            current Tier 0 authority over the exact rule and resource set. Exercise the
            converse refusal and distinguish read-only inspection from either change. */
        doc Method /* Compare fresh provider placement and HA resource state with every
            planned VMID and one effective negative rule. Reject omitted, duplicate,
            extra, disabled, stale or conflicting entries, shared hosts and unknowns.
            Re-evaluate the entire group after moves, growth, replacement or repair. */
        doc MultipleGroups /* Use scripts/skyview/check_vm_pairs.py to generate a balanced
            placement from the independent host population. Exercise three two-member groups
            on three hosts, a larger population and an invalid placement. Remove each host
            in turn. Count remaining members per group before attempting any restart.
            With survivors fixed, require distinct spare slots for all concurrent restarts
            on eligible hosts away from peers. Reject a shared bottleneck even when the sum
            of spare slots looks sufficient. Compare two slots per host with three. */
        doc Limits /* The equal-slot example screens placement. For actual workloads,
            check demand, storage, network and device access, fencing, service and SLA
            separately. Balanced load alone establishes none of these. */
        doc Acceptance /* Record initial placement, effective protection, safe restart
            eligibility, surviving service and SLA restoration separately. Revoke
            protection on lost coverage. Leave the verdict open without current evidence. */
    }
    dependency <'HL-VC-PROTECTION-PATH'> 'Verify each loss' from assessProtectedVmGroup
        to PlatformFunctionalArchitecture::protectVmGroup;
    dependency <'HL-VC-PAIR-SPREAD'> from assessProtectedVmGroup to PlatformConfiguration::BalancedPairLoad;
    dependency <'HL-VC-PAIR-SEPARATION'> from assessProtectedVmGroup to PlatformConfiguration::SeparateVmPlacement;
    dependency <'HL-VC-PROTECTION-CONTROLLER'> from assessProtectedVmGroup
        to ProxmoxHaBehavior::assessProxmoxHaControlBoundary;
    dependency <'HL-VC-PROTECTION-PLACEMENT'> from assessProtectedVmGroup
        to ProxmoxHaBehavior::resourceRulePlacementQualified;
    dependency <'HL-VC-PROTECTION-VOTERS'> from HomelabRecoveryVerificationCases::assessKaasHostLoss
        to assessProtectedVmGroup;

    verification def <'HL-VC-INDEPENDENT-CLONE'> assessIndependentTemplateClone {
        subject guest : PlatformLogicalArchitecture::TemplateDerivedGuest;
        objective { verify PlatformRequirements::independentTemplateClone; }
        doc Method /* For each selected key trace the approved template revision to a full-copy request.
            Reject a key outside the reviewed operation, missing or different source identity,
            linked or unknown mode, an incompatible profile or an ineligible provider.
            Check denial by the change authority independently. Compare plans after selecting
            a successor. Existing keys must retain their disks without replacement or recopy.
            Verify each resulting disk identity and complete backing chain independently of the
            requested mode. On separately authorized isolated capacity, withdraw the original
            source, restart the existing guests and check retained data and service. Check a new
            clone uses the successor. Retain the versions, outputs and recovery evidence. */
        doc Acceptance /* Record creation, backing-chain inspection, restart and successor
            selection separately. A configuration value or a simulated plan alone leaves
            running disk independence open. Record a refused request against the original
            state and confirm that it created no guest and changed no existing disk. */
    }
    dependency <'HL-VC-CLONE-CREATION'> 'Exercise the creation branch'
        from assessIndependentTemplateClone to PlatformFunctionalArchitecture::provisionTemplateGuest;
    dependency <'HL-VC-CLONE-SCOPES'> 'Evaluate each applicable Linux selection'
        from assessIndependentTemplateClone to PlatformProductArchitecture::TemplateDerivedLinuxGuest {
        doc /* Apply independently to each selected guest and its own creation record.
            The issuer, directory, monitoring and logging guests may require different
            source qualifications. Check the original boot disk and retained service data
            before and after a successor. Restore from the owner's trusted recovery inputs.
            This check gives no provisioning authority to a consumer. */
    }
    dependency <'HL-VC-CLONE-REFUSAL'> 'Check unauthorized requests separately'
        from assessIndependentTemplateClone to HomelabChangeVerification::assessChangeAuthority;

    case <'HL-VAL-PLATFORM'> validateGuestProvisioning {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor reviewer : SYSMOD::ExtendedStakeholder = HomelabConcept::owner;
        actor requester : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can a service owner obtain usable capacity from a maintained baseline
                while Tier 0 retains infrastructure authority and existing services keep working? */
        }
        doc Scenario /* On an authorized representative installation, have the service owner
            request capacity after Tier 0 publishes a successor template. Exercise an inadmissible
            request and a corrected request. Configure the new guest within the consuming tier.
            Compare the existing service and its retained data before and after the change. */
        doc Decision /* The service owner must be able to understand the refusal and use the
            new guest without obtaining host privileges or rebuilding the protected baseline.
            The Homelab owner reviews service continuity, exceptions and both users' observations.
            Record their assessment and any unresolved need. No site decision is claimed. */
    }
    dependency <'HL-VAL-PLATFORM-SCENARIO'> from validateGuestProvisioning
        to PlatformUseCases::provisionTemplateGuest;
    dependency <'HL-VAL-PLATFORM-HANDOFF'> from validateGuestProvisioning to assessGuestHandoff;
    dependency <'HL-VAL-PLATFORM-CLONES'> from validateGuestProvisioning to assessIndependentTemplateClone;
    dependency <'HL-VAL-PLATFORM-PROTECTION'> from validateGuestProvisioning to assessProtectedVmGroup;
    dependency <'HL-VAL-PLATFORM-PUBLICATION'> from validateGuestProvisioning
        to HomelabChangeVerification::assessReusableTemplates;

    case <'HL-VAL-PROTECTED-CAPACITY'> validateProtectedCapacity {
        subject platform : HomelabLogicalArchitecture::SharedPlatformService =
            HomelabLogicalArchitecture::context.homelab.'Shared platform';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can both roles tell which service remains usable after a host loss,
                which recovery action is safe and when protection has returned? */
        }
        doc Scenario /* Walk through an accepted placement and an ineligible move.
            For a separately authorized exercise, compare a group with an eligible
            spare to one with no separate restart target. Have the service owner probe
            the surviving function while the operator checks the original guest, reports
            degraded capacity and follows the approved repair or escalation path. */
        doc Examples /* Compare loss of a standalone guest, a single peer and each
            physical host. Identify which function can continue before
            repair and what evidence would restore each claim. Repeat with a blocked
            restart and a technically successful return after an SLA miss. */
        doc Decision /* Record whether each participant can identify safe next actions,
            outstanding risks and the two SLA milestones. Retain their reasons and any
            unresolved needs separately from the technical results. A walkthrough alone
            leaves operational acceptance open. */
    }
    dependency <'HL-VAL-CAP-HOSTS'> from validateProtectedCapacity to ThreeHostBaseline::checkRestoration;
    dependency <'HL-VAL-PROTECTION-CHANGE'> from validateProtectedCapacity
        to PlatformUseCases::maintainProtectedCapacity;
    dependency <'HL-VAL-PROTECTION-RESTORE'> from validateProtectedCapacity
        to PlatformUseCases::restoreProtectedCapacity;
    dependency <'HL-VAL-PROTECTION-GROUP'> from validateProtectedCapacity to assessProtectedVmGroup;
    dependency <'HL-VAL-PROTECTION-REJOIN'> from validateProtectedCapacity
        to PlatformAvailabilityScenarios::assessPostRejoinPlacementPolicy;
    dependency <'HL-VAL-PROTECTION-HOST'> 'For a selected HA cluster'
        from validateProtectedCapacity to HomelabRecoveryVerificationCases::assessHostDegradation;
    dependency <'HL-VAL-PROTECTION-SLA'> from validateProtectedCapacity
        to HomelabRecoveryVerificationCases::assessFailureRestoration;
}
