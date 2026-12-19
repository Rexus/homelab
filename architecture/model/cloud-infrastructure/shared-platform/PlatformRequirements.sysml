package PlatformRequirements {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import ScalarValues::Integer;
    private import HomelabLogicalArchitecture::TierKind;

    constraint def <'HL-TEMPLATE-QUALIFIED'> TemplateQualified {
        in attribute candidate : String;
        in attribute observed : String;
        in attribute evidenceCurrent : Boolean;
        in attribute profileVerified : Boolean;
        in attribute independentBoot : Boolean;
        in attribute managementConfirmed : Boolean;
        in attribute recoveryReady : Boolean;
        candidate != "" and candidate == observed and evidenceCurrent and
            profileVerified and independentBoot and managementConfirmed and recoveryReady
    }

    constraint def <'HL-TEMPLATE-SOURCE-ALLOWED'> TemplateSourceAllowed {
        in attribute newClone : Boolean;
        in attribute requested : String;
        in attribute recorded : String;
        in attribute active : Boolean;
        requested != "" and requested == recorded and (not newClone or active)
    }

    constraint def <'HL-DELEGATED-WRITE-ALLOWED'> DelegatedWriteAllowed {
        in attribute consumer : TierKind;
        in attribute stateTier : TierKind;
        in attribute authorizedScope : String;
        in attribute stateScope : String;
        in attribute policyAllowsPlan : Boolean;
        in attribute planStillExact : Boolean;
        in attribute protectedWriter : Boolean;
        in attribute exclusiveState : Boolean;
        in attribute unusedExecution : Boolean;
        (consumer == TierKind::tier1 or consumer == TierKind::tier2) and consumer == stateTier and
            authorizedScope != "" and authorizedScope == stateScope and policyAllowsPlan and
            planStillExact and protectedWriter and exclusiveState and unusedExecution
    }

    requirement <'HL-REQ-PLATFORM-DELEGATION'> boundedDelegation : SYSMOD::ExtendedRequirement {
        subject control : PlatformLogicalArchitecture::InfrastructureControl;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Infrastructure Control shall limit delegated VM writes to the authenticated
                consumer's approved resources, profiles, quotas, topology and reserved capacity.
                Use reviewed code, the original tier-owned state and one protected writer.
                Recheck the authorized plan at execution. Return only scoped status. */
        }
        doc Source /* Refines the request boundary in docs/reference/capabilities/04-hosting/
            02-provisioning.md. In-policy sizing is a consumer choice. Changing the Tier 0
            baseline, replacing a guest or destroying its data requires separate authority. */
    }
    dependency <'HL-DELEGATION-REQUEST'> from boundedDelegation to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-DELEGATION-DECISION'> from boundedDelegation to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-DELEGATION-STATE'> from boundedDelegation to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-DELEGATION-BASELINE'> from boundedDelegation to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-DELEGATION-CHECK'> from boundedDelegation to DelegatedWriteAllowed;
    satisfy boundedDelegation by HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    dependency <'HL-TEMPLATE-TRIAL-CRITERIA'> from TemplateQualified
        to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-TEMPLATE-SOURCE-CRITERIA'> from TemplateSourceAllowed to independentTemplateClone;

    enum def CapacityScope {
        enum guest;
        enum separatedGroup;
        enum haHosts;
    }
    constraint def GroupChangeAllowed {
        in attribute requestPermitted : Boolean;
        in attribute platformWriterAuthorized : Boolean;
        requestPermitted and platformWriterAuthorized
    }
    constraint def <'HL-CAPACITY-FITS'> CapacityFits {
        in attribute scope : CapacityScope;
        in attribute units : Integer;
        in attribute eligibleHosts : Integer;
        if scope == CapacityScope::haHosts ?
            (HomelabRecoveryRequirements::HighAvailabilityPopulation(units) and units <= eligibleHosts)
        else if scope == CapacityScope::separatedGroup ?
            (HomelabRecoveryRequirements::VmDeploymentAllowed(units, true) and
                ProxmoxHaBehavior::SeparateGroupFits(units, eligibleHosts))
        else HomelabRecoveryRequirements::VmDeploymentAllowed(units, false) and eligibleHosts >= 1
    }
    constraint def <'HL-CAPACITY-QUALIFIED'> CapacityQualified {
        in attribute scope : CapacityScope;
        in attribute selected : Integer;
        in attribute ready : Integer;
        in attribute eligibleHosts : Integer;
        in attribute currentExactMembership : Boolean;
        in attribute placementConfirmed : Boolean;
        in attribute providersHealthy : Boolean;
        in attribute safeguardsConfirmed : Boolean;
        CapacityFits(scope, selected, eligibleHosts) and ready == selected and
            currentExactMembership and placementConfirmed and providersHealthy and safeguardsConfirmed
    }
    constraint def <'HL-CAPACITY-SURVIVORS'> SurvivorPath {
        in attribute remaining : Integer;
        in attribute pathVerified : Boolean;
        remaining > 0 and pathVerified
    }
    constraint def <'HL-CAPACITY-REPAIR-ALLOWED'> RepairAllowed {
        in attribute planApproved : Boolean;
        in attribute recoveryAuthorized : Boolean;
        in attribute safePathConfirmed : Boolean;
        planApproved and recoveryAuthorized and safePathConfirmed
    }

    constraint def <'HL-MAINTENANCE-RESUME-ALLOWED'> MaintenanceResumeAllowed {
        in attribute target : String;
        in attribute failed : String;
        in attribute returned : String;
        in attribute targetExcluded : Boolean;
        in attribute drainedPoolQualified : Boolean;
        in attribute servicesConfirmed : Boolean;
        in attribute renewedAuthority : Boolean;
        target != "" and failed != "" and failed != target and returned == failed and
            targetExcluded and drainedPoolQualified and servicesConfirmed and renewedAuthority
    }

    constraint def <'HL-PLATFORM-GUEST-CREATION-ALLOWED'> GuestCreationAllowed {
        in attribute permitted : Boolean;
        in attribute profileAccepted : Boolean;
        in attribute providersReady : Boolean;
        in attribute qualifiedIdentity : String;
        in attribute requestedIdentity : String;
        in attribute fullCopy[0..1] : Boolean;
        permitted and profileAccepted and providersReady and
            qualifiedIdentity != "" and qualifiedIdentity == requestedIdentity and
            (if SequenceFunctions::size(fullCopy) == 1 ? fullCopy else false)
    }

    constraint def <'HL-PLATFORM-GUEST-EVIDENCE-CURRENT'> GuestEvidenceCurrent {
        in attribute expectedChange : String;
        in attribute expectedKey : String;
        in attribute observedChange : String;
        in attribute observedKey : String;
        in attribute current : Boolean;
        current and expectedChange != "" and expectedKey != "" and
            observedChange == expectedChange and observedKey == expectedKey
    }

    requirement <'HL-REQ-PLATFORM-GUEST-HANDOFF'> confirmedGuestHandoff : SYSMOD::ExtendedRequirement {
        subject control : PlatformLogicalArchitecture::InfrastructureControl;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Infrastructure Control shall release a newly provisioned template guest
                for configuration only when current provider and guest observations confirm
                the authorized identity, placement, disk backing, network attachment and
                protected profile for that guest. */
        }
        doc Scope /* Apply per guest in the delegated creation path. A plan, an apply marker
            or a previously successful readback cannot establish the resulting guest.
            Foundation owns its initial commissioning decision. This handoff grants no
            traffic permission, service readiness verdict or group protection claim. */
        doc Source /* Refines the accepted inspectGuest decision in PlatformFunctionalArchitecture
            at dcb1f00 and the state boundary in docs/reference/capabilities/04-hosting/02-provisioning.md.
            Review the comparison inputs when a guest profile or provider changes. */
    }
    dependency <'HL-PLATFORM-HANDOFF-ORIGIN'> 'Before configuration' from confirmedGuestHandoff
        to PlatformUseCases::provisionTemplateGuest;
    dependency <'HL-PLATFORM-HANDOFF-AUTHORITY'> 'Authorized scope' from confirmedGuestHandoff
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-PLATFORM-HANDOFF-STATE'> 'Retain on mismatch' from confirmedGuestHandoff
        to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-PLATFORM-HANDOFF-CRITERIA'> from confirmedGuestHandoff to GuestHandoffAllowed;
    dependency <'HL-PLATFORM-HANDOFF-CURRENCY'> from confirmedGuestHandoff to GuestEvidenceCurrent;
    satisfy confirmedGuestHandoff by HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control {
        doc /* The selected control role guards the configuration handoff. Effective
            credential separation and site readback still need qualification. */
    }

    constraint def <'HL-PLATFORM-GUEST-HANDOFF-ALLOWED'> GuestHandoffAllowed {
        in attribute currentEvidence : Boolean;
        in attribute identityMatches : Boolean;
        in attribute placementMatches : Boolean;
        in attribute disksMatch : Boolean;
        in attribute attachmentMatches : Boolean;
        in attribute profileMatches : Boolean;
        currentEvidence and identityMatches and placementMatches and
            disksMatch and attachmentMatches and profileMatches
    }

    requirement <'HL-REQ-PLATFORM-COMBINED-CAPACITY'> combinedCapacity : SYSMOD::ExtendedRequirement {
        subject control : PlatformLogicalArchitecture::InfrastructureControl;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Infrastructure Control shall admit a deployment only for the approved
                host population and operating mode. Verify a simultaneous placement for
                all affected workloads within each destination's available resources.
                Reserve host overhead and agreed growth. Never overcommit RAM. Limit CPU
                sharing by the approved peak load and ratio ceiling. Check every loss set
                through the SLA budget, including every single host, and, for maintenance,
                each drain followed by each such set. Preserve required service, peer
                separation, voting, storage and network guarantees in each case. */
        }
        require constraint {
            doc /* For managed replicated storage, Infrastructure Control shall keep
                management available throughout each covered outage. Preserve the
                I/O floor and quorum before any repair. At the first safe return of a
                failed host within the SLA, require capacity to restore every copy
                with the maintenance target still excluded. A stricter selection may
                require this capacity before any host returns. */
        }
        doc Inventory /* When hardware discovery is selected, require an exact identity
            and device match for every approved server, its online physical core count
            and sufficient usable memory. Reconcile the deployed storage membership
            and backing independently. Reject stale or incomplete observations.
            For observed storage qualification, require the approved physical backing,
            complete replica placement on distinct hosts and free capacity for additional
            allocations and any required rebuild after retaining agreed headroom. */
        doc Scope /* Reassess the complete pool before change, against fresh inventory
            after change and before renewing a protection claim. Keep current service,
            required recovery capacity and SLA restoration decisions separate. */
    }
    dependency <'HL-COMBINED-NEED'> 'Selected operating mode' from combinedCapacity to PlatformUseCases::selectTopology;
    dependency <'HL-COMBINED-HA'> from combinedCapacity to HomelabRecoveryRequirements::hostHighAvailability;
    dependency <'HL-COMBINED-MAINTENANCE'> 'If selected' from combinedCapacity to HomelabRecoveryRequirements::hostMaintenance;
    dependency <'HL-COMBINED-PEERS'> from combinedCapacity to protectVmGroup;

    requirement <'HL-REQ-PLATFORM-COROSYNC'> redundantCorosync : SYSMOD::ExtendedRequirement {
        subject paths : ProxmoxHostNetworkRealization::SwitchedDualHostPaths;
        require constraint {
            doc /* Each switched cluster member shall run two configured Corosync links
                over distinct fabric and storage bonds with disjoint member NICs.
                Loss of either bond alone shall preserve peer reachability, cluster
                membership and quorum. Restore both links within the approved SLA. */
            paths.vmbr0.bridgePort != paths.vmbr1.bridgePort
        }
    }
    dependency <'HL-QUORUM-TOPOLOGY'> from redundantCorosync to PlatformUseCases::selectTopology;
    dependency <'HL-QUORUM-REDUNDANCY'> from redundantCorosync to HomelabRecoveryRequirements::redundantService;
    dependency <'HL-QUORUM-RESTORE'> from redundantCorosync to HomelabRecoveryRequirements::failureRestoration;

    requirement <'HL-REQ-PLATFORM-VM-PROTECTION'> protectVmGroup : SYSMOD::ExtendedRequirement {
        subject group : ProxmoxHaBehavior::KeepSeparateRule;
        require constraint {
            doc /* Before claiming redundancy or HA on Proxmox, the consuming owner
                shall identify every VM providing the protected function. Platform
                shall enroll exactly those VMIDs in HA with requested state started
                and enforce one enabled negative resource-affinity rule for the group.
                Verify distinct physical hosts before accepting or restoring protection. */
            ProxmoxHaBehavior::RequiredGroupSettings(group.enrollmentRequired,
                group.requestedState, group.enabled, group.affinity)
        }
        doc Scope /* Applies across tiers, guest operating systems and provisioning paths.
            Require the complete group at creation, scale, move, replacement and repair.
            If no separate target is eligible, keep the affected member unavailable.
            Apply the rule independently to each function. When claiming concurrent
            restart capacity after a host loss, account for all affected groups together.
            The same free resource cannot be credited to multiple simultaneous recoveries.
            A standalone VM can retain its endpoint without claiming this protection.
            HA also requires the cluster, service and restoration checks. */
    }
    dependency <'HL-PLATFORM-PROTECTION-ORIGIN'> 'Keep peers apart' from protectVmGroup
        to HomelabRecoveryRequirements::separateVmHosts;
    dependency <'HL-PLATFORM-PROTECTION-HA'> 'For HA clusters' from protectVmGroup
        to HomelabRecoveryRequirements::hostHighAvailability;
    dependency <'HL-PLATFORM-PROTECTION-KAAS'> from HomelabRecoveryRequirements::kaasHostLoss
        to protectVmGroup;

    requirement <'HL-REQ-INDEPENDENT-CLONE'> independentTemplateClone : SYSMOD::ExtendedRequirement {
        subject guest : PlatformLogicalArchitecture::TemplateDerivedGuest;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Provision each template-derived VM as a full clone. Reject linked clones.
                After creation the guest shall own its boot disk and run and restart without
                the source disk. An authorized update, replacement or retirement of that template
                shall leave existing guests and their data intact. Changing an existing guest
                requires a separate authorized operation. */
            guest.fullClone
        }
        doc Scope /* Owner decision 2026-12-15. Rebuilding a lost VM needs an approved source
            and a restoration plan. Disk independence does not guarantee independent hardware. */
    }
    dependency <'HL-CLONE-BASELINE-CHANGE'> 'Allows independent template updates'
        from HomelabChangeFunctionalArchitecture::publishPlatformBaseline to independentTemplateClone;
    dependency <'HL-CLONE-APPROVED-SOURCE'> 'Qualified reusable source'
        from independentTemplateClone to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-CLONE-CREATION-SCOPE'> 'Applies at creation'
        from independentTemplateClone to PlatformUseCases::provisionTemplateGuest;
    dependency <'HL-CLONE-CREATION-CRITERIA'> 'Full copy before the first write'
        from independentTemplateClone to GuestCreationAllowed;
}
