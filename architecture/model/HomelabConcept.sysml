package HomelabConcept {
    doc /* Source: explicit owner direction and repository operating/design guides, 2026-12-05.
        Engineering-project concerns and the operated system's purpose are distinct. Neither
        introduces invented performance thresholds or evidence of live operation. */
    part <'HL-OWNER'> owner : SYSMOD::ExtendedStakeholder {
        attribute :>> name = "Homelab owner";
        doc /* Homelab owner, acting as maintainer, architect, operator and learning user.
            One person may initially perform all roles. The organization can delegate
            service ownership without delegating platform or signing authority. */
    }
    concern <'HL-PROBLEM'> problemStatement : SYSMOD::ExtendedConcern {
        subject existingSystem : BrownfieldSystem = brownfield;
        stakeholder maintainer = owner;
        doc /* Existing deployment automation lacks one navigable, connected description of
            the overall intent and its relationship to implementation and evidence. */
    }
    concern <'HL-NEED'> stakeholderNeeds : SYSMOD::ExtendedConcern {
        subject existingSystem : BrownfieldSystem = brownfield;
        stakeholder maintainer = owner;
        frame problemStatement;
        doc /* Understand the overall system and its tiered capabilities; refine a capability,
            verify implementation against accepted intent, and publish the same design into guides. */
    }
    concern <'HL-OBJECTIVE'> systemObjectives : SYSMOD::ExtendedConcern {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        stakeholder maintainer = owner;
        frame stakeholderNeeds;
        doc /* Initial engineering acceptance: validate the complete native model and imports,
            publish repeatable context/overall views, and trace the tier-isolation guardrail
            to a verification case and implementation owners. Runtime acceptance remains open. */
    }
    concern <'HL-OPERATIONAL-PURPOSE'> operationalPurpose : SYSMOD::ExtendedConcern {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        stakeholder operatingOwner = owner;
        doc /* Operate shared IT for one organization, from a demanding home lab or small
            business to multiple teams using pooled capacity. Provide repeatable provisioning
            and scoped service interfaces for applications, development and lab work.
            Administrators can operate the first installation. Full consumer self-service,
            metering, elastic capacity and enterprise scale are not assumed. Keep infrastructure,
            trust, delivery and consuming workloads under explicit authority and state ownership.
            Selected external services may participate through explicit operating/recovery
            contracts; privately operated does not mean every provider must be installed here. */
        doc SourceStatus /* Source-backed intended purpose: README.md and docs/08-reference/
            capabilities/01-background/README.md, 01-background/01-principles.md and
            03-reference-platform.md, inherited from f69366a and reviewed 2026-12-05.
            Organization boundary and growth intent clarified by the owner on 2026-12-13.
            Site-specific service scope, capacity and accepted operating cost remain open. */
    }
    concern <'HL-OPERATIONAL-NEED'> operationalNeeds : SYSMOD::ExtendedConcern {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        stakeholder operatingOwner = owner;
        stakeholder serviceOwner = HomelabLogicalArchitecture::context.'Service owners';
        stakeholder user = HomelabLogicalArchitecture::context.Clients;
        frame operationalPurpose;
        doc LimitedBandwidth /* Repeated downloads of the same eligible update compete
            for a constrained Internet link. Reuse an admitted response when valid.
            Clients still verify what they consume. No bandwidth target was specified. */
        doc SupplyLoss /* An administrator may have to disconnect a suspect acquisition
            service while teams continue working. Keep the ability to use, start and
            administer commissioned lower-tier services. Defer new downloads. When a
            restore needs software, the authorized writer needs an independently usable
            copy for that target, with its approved identity and verification tools.
            A warm cache and the most recently advertised version cannot establish this. */
        doc /* Consume and maintain selected services without acquiring infrastructure or trust
            administration. Authorize protected changes at their real credential boundary;
            preserve authoritative state and protected evidence. Recover a service with compatible
            independently retained inputs when its normal runtime, identity or source service is
            unavailable. Shared physical resources do not merge tier/cluster authorities. */
        doc RequestBoundaries /* Admission constrains the exact connection. The resource owner
            verifies applicable identity and authorizes the operation separately. Retain the
            required access evidence at its owning boundary. Only a scoped audit-required
            Control write uses the qualified independent durable acknowledgment.
            Source: docs/08-reference/capabilities/01-background/01-principles.md. */
        doc SharedExecution /* Reusing execution tooling does not transfer tier inventory,
            resource state or writer authority. Protected template and security baselines
            remain Tier 0-owned. Shared identity, trust and evidence interfaces do not grant
            administration of their providers. Sources: docs/08-reference/capabilities/
            02-organization/01-tier-ownership.md and 02-organization/README.md. */
        doc SourceStatus /* Intended operating concerns from the tier-ownership, identity,
            provisioning, release-authorization and operations guides. This concern frames the
            existing native contracts; it does not assert their implementation or verification. */
    }
    dependency <'HL-NEED-ROUTE-ADMISSION'> 'Scoped connection admission'
        from operationalNeeds to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-NEED-REUSE'> 'Conserve upstream bandwidth'
        from operationalNeeds to SoftwareIntakeRequirements::avoidRepeatDownload;
    dependency <'HL-NEED-INTAKE-CONTINUITY'> 'Withhold suspect supply during a rebuild'
        from operationalNeeds to SoftwareIntakeUseCases::withholdIntake;
    dependency <'HL-NEED-CAPACITY'> 'Delegate capacity within the organization'
        from operationalNeeds to HomelabChangeUseCases::changeDesiredCapacity;
    dependency <'HL-NEED-SERVICE-USE'> 'Consume a protected service'
        from operationalNeeds to HomelabServiceAccess::accessPublishedService;
    dependency <'HL-NEED-OPERATION-AUTHORITY'> 'Resource-local access authorization'
        from operationalNeeds to HomelabServiceAccess::serviceAccessBoundary;
    dependency <'HL-NEED-QUALIFIED-EVIDENCE'> 'Scoped Control audit acknowledgment'
        from operationalNeeds to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-NEED-STATE-CUSTODY'> 'Tier-owned state and writer'
        from operationalNeeds to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-NEED-TEMPLATE-REUSE'> 'Repeatable, secure guest provisioning'
        from operationalNeeds to HomelabSystemSpecification::reusableGuestTemplates;
    dependency <'HL-NEED-GUEST-BASELINE'> 'Protected guest baseline'
        from operationalNeeds to HomelabSystemSpecification::protectedGuestBaseline;

    concern <'HL-OPERATIONAL-OBJECTIVE'> operationalObjectives : SYSMOD::ExtendedConcern {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        stakeholder operatingOwner = owner;
        frame operationalNeeds;
        doc /* Meet the accepted operating, authority, recovery and host-loss contracts for
            the selected baseline. Preserve identities and durable state through authorized
            changes; keep capacity choices separate from provider administration. The existing
            requirement/case owners define the actual obligations and assessment criteria.
            No commissioning, resilience, release-authorization or recovery verdict is claimed. */
    }
    dependency <'HL-OPERATIONAL-TIER0'> 'Operating independence objective'
        from operationalObjectives to HomelabSystemSpecification::tier0Independence;
    dependency <'HL-OPERATIONAL-TIERS'> 'Preserve lower tiers during rebuild'
        from operationalObjectives to HomelabSystemSpecification::rebuildHigherTier;
    dependency <'HL-OPERATIONAL-RECOVERY'> 'Independent recovery objective'
        from operationalObjectives to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-OPERATIONAL-RECOVERY-SHARED'> 'Recover shared services without Tier 2'
        from operationalObjectives to HomelabRecoveryRequirements::tier1Recovery;
    dependency <'HL-OPERATIONAL-WRITES'> 'Control durability objective'
        from operationalObjectives to HomelabRecoveryRequirements::controlWriteDurability;
    dependency <'HL-OPERATIONAL-HOST-LOSS'> 'Configured host-loss objective'
        from operationalObjectives to HomelabRecoveryRequirements::kaasHostLoss;
    dependency <'HL-OPERATIONAL-LAB-INDEPENDENCE'> 'Control authority independence objective'
        from operationalObjectives to HomelabRecoveryRequirements::controlLabIndependence;
    part def BrownfieldSystem {
        doc /* Repository-observed private-cloud kit. This type deliberately does not inherit
            to-be logical capabilities; their implementation parity is not established. */
    }
    part <'HL-BROWNFIELD'> brownfield : BrownfieldSystem {
        doc /* As-is repository observation at f69366a plus preserved local changes, not discovery
            of a live site. Packer/Terraform/Ansible, tier-local ownership, Proxmox and Talos
            workflows exist. Actual inventory, firewall enforcement, availability and recovery
            performance are unverified. See docs/engineering/legacy-migration.md. */
    }
    dependency <'HL-IDEA'> 'System idea addresses operating purpose'
        from HomelabLogicalArchitecture::context::homelab to operationalPurpose;
}
