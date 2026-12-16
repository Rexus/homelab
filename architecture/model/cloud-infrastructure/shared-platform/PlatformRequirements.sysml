package PlatformRequirements {
    private import ScalarValues::Boolean;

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
    dependency <'HL-PLATFORM-HANDOFF-ORIGIN'> from confirmedGuestHandoff
        to PlatformUseCases::provisionTemplateGuest;
    dependency <'HL-PLATFORM-HANDOFF-AUTHORITY'> from confirmedGuestHandoff
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-PLATFORM-HANDOFF-STATE'> from confirmedGuestHandoff
        to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-PLATFORM-HANDOFF-CRITERIA'> from confirmedGuestHandoff to GuestHandoffAllowed;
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
            A standalone VM can retain its endpoint without claiming this protection.
            HA also requires the cluster, service and restoration checks. */
    }
    dependency <'HL-PLATFORM-PROTECTION-ORIGIN'> from protectVmGroup
        to HomelabRecoveryRequirements::separateVmHosts;
    dependency <'HL-PLATFORM-PROTECTION-HA'> from protectVmGroup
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
}
