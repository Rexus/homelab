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
        doc SourceStatus /* Source-backed intended purpose: README.md and docs/reference/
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
            Source: docs/reference/capabilities/01-background/01-principles.md. */
        doc SharedExecution /* Reusing execution tooling does not transfer tier inventory,
            resource state or writer authority. Protected template and security baselines
            remain Tier 0-owned. Shared identity, trust and evidence interfaces do not grant
            administration of their providers. Sources: docs/reference/capabilities/
            02-organization/01-tier-ownership.md and 02-organization/README.md. */
        doc SourceStatus /* Intended operating concerns from the tier-ownership, identity,
            provisioning, release-authorization and operations guides. This concern frames the
            existing native contracts; it does not assert their implementation or verification. */
    }
    dependency <'HL-NEED-ROUTE-ADMISSION'> 'Scoped connection admission'
        from operationalNeeds to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-NEED-REUSE'> 'Conserve upstream bandwidth'
        from operationalNeeds to SoftwareIntakeRequirements::avoidRepeatDownload;
    dependency <'HL-NEED-MAINTENANCE'> 'Approved updates'
        from operationalNeeds to HomelabSystemSpecification::maintainSoftware;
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

package HomelabCloudReference {
    doc /* Homelab interpretation. Dependencies point from the design or scenario under
        review to the reference concept it uses. They give a starting point for assessment
        without asserting satisfaction, commissioning or a NIST service classification. */
    item def ReferenceConcept;
    item <'HL-NIST-BASIS'> 'NIST cloud reference' : ReferenceConcept {
        doc Sources /* NIST SP 800-145, The NIST Definition of Cloud Computing (2011), section 2
            https://doi.org/10.6028/NIST.SP.800-145
            NIST SP 500-292, NIST Cloud Computing Reference Architecture (2011), sections 2 and 3
            https://doi.org/10.6028/NIST.SP.500-292
            NIST SP 500-322, Evaluation of Cloud Computing Services Based on NIST SP 800-145 (2018)
            https://doi.org/10.6028/NIST.SP.500-322 */
        doc Assessment /* Evaluate a specific offering against all five characteristics before
            classifying it. Establish who controls the application, execution environment and
            infrastructure at that interface. Product names and tier positions cannot decide this. */
        item <'HL-NIST-PRIVATE'> 'Private cloud' : ReferenceConcept {
            doc /* Target exclusive use by multiple consumers in one organization. Community,
                public and hybrid deployments are unselected. An external supplier alone
                does not establish a hybrid cloud. */
        }
        item <'HL-NIST-SELF'> 'On-demand self-service' : ReferenceConcept {
            doc /* Can a consumer obtain allowed capacity without provider staff intervention? */
        }
        item <'HL-NIST-ACCESS'> 'Broad network access' : ReferenceConcept {
            doc /* Check standard access mechanisms across the intended client types. */
        }
        item <'HL-NIST-POOL'> 'Resource pooling' : ReferenceConcept {
            doc /* Check dynamic assignment and reassignment across consumers sharing resources. */
        }
        item <'HL-NIST-ELASTIC'> 'Rapid elasticity' : ReferenceConcept {
            doc /* Test timely growth and release against demand. Resizing alone is insufficient. */
        }
        item <'HL-NIST-MEASURE'> 'Measured service' : ReferenceConcept {
            doc /* Check automated metering, control and usage reporting to both parties.
                Operational health monitoring alone leaves this open. */
        }
        item <'HL-NIST-IAAS'> IaaS : ReferenceConcept {
            doc /* Compare a guest offering where the consumer controls the OS and software. */
        }
        item <'HL-NIST-PAAS'> PaaS : ReferenceConcept {
            doc /* Compare deployment of consumer applications on a provider-managed platform.
                KaaS can expose different control boundaries depending on the offering. */
        }
        item <'HL-NIST-SAAS'> SaaS : ReferenceConcept {
            doc /* Compare use of a provider-operated application with limited user settings. */
        }
        item <'HL-NIST-CONSUMER'> 'Cloud consumer' : ReferenceConcept;
        item <'HL-NIST-PROVIDER'> 'Cloud provider' : ReferenceConcept;
        item <'HL-NIST-BROKER'> 'Cloud broker' : ReferenceConcept;
        item <'HL-NIST-AUDITOR'> 'Cloud auditor' : ReferenceConcept;
        item <'HL-NIST-CARRIER'> 'Cloud carrier' : ReferenceConcept;
        doc Roles /* Service owners consume capacity and administrators act for the operating
            organization. Broker, independent auditor and carrier assignments remain open.
            A publisher, an audit log or an Internet connection cannot establish those roles. */
        item <'HL-NIST-SERVICE'> 'Service layer' : ReferenceConcept;
        item <'HL-NIST-CONTROL'> 'Resource abstraction and control layer' : ReferenceConcept;
        item <'HL-NIST-PHYSICAL'> 'Physical resource layer' : ReferenceConcept;
        item <'HL-NIST-MANAGEMENT'> 'Cloud service management' : ReferenceConcept;
        item <'HL-NIST-SECURITY'> Security : ReferenceConcept;
        item <'HL-NIST-PRIVACY'> Privacy : ReferenceConcept;
        doc Scope /* Orchestration spans the three provider layers. Management supports their
            lifecycle. Security and privacy cut across them. Review data collection, access,
            disclosure and retention separately from connection admission and authorization.
            Facility coverage, privacy assessment and service qualification remain open. */
    }

    dependency <'HL-NIST-APPLICABILITY'> 'Guided by'
        from HomelabConcept::operationalPurpose to 'NIST cloud reference';
    dependency <'HL-MAP-PRIVATE'> from HomelabConcept::operationalPurpose
        to 'NIST cloud reference'::'Private cloud';
    dependency <'HL-MAP-SELF'> from PlatformLogicalArchitecture::'Delegated provisioning'
        to 'NIST cloud reference'::'On-demand self-service';
    dependency <'HL-MAP-ACCESS'> from HomelabServiceAccess::accessPublishedService
        to 'NIST cloud reference'::'Broad network access';
    dependency <'HL-MAP-POOL'> from HomelabLogicalArchitecture::Homelab::'Shared platform'
        to 'NIST cloud reference'::'Resource pooling';
    dependency <'HL-MAP-ELASTIC'> from HomelabChangeUseCases::changeDesiredCapacity
        to 'NIST cloud reference'::'Rapid elasticity';
    dependency <'HL-MAP-MEASURE'> from HomelabConcept::operationalPurpose
        to 'NIST cloud reference'::'Measured service';
    dependency <'HL-MAP-IAAS'> from PlatformUseCases::provisionTemplateGuest
        to 'NIST cloud reference'::IaaS;
    dependency <'HL-MAP-PAAS'> from HomelabLogicalArchitecture::KubernetesService
        to 'NIST cloud reference'::PaaS;
    dependency <'HL-MAP-SAAS'> from HomelabLogicalArchitecture::Homelab::Applications
        to 'NIST cloud reference'::SaaS;
    dependency <'HL-MAP-CONSUMER'> from HomelabLogicalArchitecture::context::'Service owners'
        to 'NIST cloud reference'::'Cloud consumer';
    dependency <'HL-MAP-PROVIDER'> from HomelabLogicalArchitecture::context::Administrators
        to 'NIST cloud reference'::'Cloud provider';
    dependency <'HL-MAP-SERVICE'> from HomelabServiceAccess::accessPublishedService
        to 'NIST cloud reference'::'Service layer';
    dependency <'HL-MAP-CONTROL'> from PlatformLogicalArchitecture::PlatformServices
        to 'NIST cloud reference'::'Resource abstraction and control layer';
    dependency <'HL-MAP-PHYSICAL'> from HomelabLogicalArchitecture::Homelab::Hardware
        to 'NIST cloud reference'::'Physical resource layer';
    dependency <'HL-MAP-MANAGE'> from HomelabLogicalArchitecture::Homelab::'Operations and recovery'
        to 'NIST cloud reference'::'Cloud service management';
    dependency <'HL-MAP-BOOTSTRAP'> from BootstrapUseCases::prepareBootstrap
        to 'NIST cloud reference'::'Cloud service management';
    dependency <'HL-MAP-SECURITY'> from HomelabServiceAccess::serviceAccessBoundary
        to 'NIST cloud reference'::Security;
    dependency <'HL-MAP-PRIVACY'> from HomelabLogicalArchitecture::Homelab::'Operations and recovery'::'Protected logging'
        to 'NIST cloud reference'::Privacy;
}
