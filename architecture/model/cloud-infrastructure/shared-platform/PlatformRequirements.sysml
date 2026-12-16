package PlatformRequirements {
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
