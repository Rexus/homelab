package HomelabTierOwnership {
    item def TierRepositoryScope {
        attribute tier : HomelabLogicalArchitecture::TierKind;
    }
    item def ReusableAutomationCode;
    item def <'HL-TIER-OWNERSHIP-GUIDE'> RepositoryOwnership {
        doc /* These repository responsibilities are classified by potential impact.
            Source: docs/08-reference/capabilities/02-organization/01-tier-ownership.md.
            The authorized state writer and protected guest baseline remain requirements of
            HomelabSystemSpecification. Network placement is governed by HomelabNetworkPolicy. */

        item <'HL-TIER-OWNERSHIP-2'> 'Tier 2 / edge and workloads' : TierRepositoryScope {
            attribute :>> tier = HomelabLogicalArchitecture::TierKind::tier2;
            doc /* Owns workload resources and state */
        }
        item <'HL-TIER-OWNERSHIP-1'> 'Tier 1 / shared platform' : TierRepositoryScope {
            attribute :>> tier = HomelabLogicalArchitecture::TierKind::tier1;
            doc /* Owns platform resources and state */
        }
        item <'HL-TIER-OWNERSHIP-0'> 'Tier 0 / infrastructure and trust' : TierRepositoryScope {
            attribute :>> tier = HomelabLogicalArchitecture::TierKind::tier0;
            doc /* Owns protected resources and state */
        }
        item <'HL-TIER-OWNERSHIP-SHARED'> 'Shared execution code' : ReusableAutomationCode {
            doc /* No tier inventory or state ownership */
        }
    }

    item <'HL-TIER-OWNERSHIP-REFERENCE'> 'Homelab repository ownership reference' : RepositoryOwnership {
        doc /* Reuses the defined tier and Shared roles for Homelab design references.
            Site repositories and private state remain with their actual owners. */
    }

    dependency <'HL-TIER-OWNERSHIP-STATE'>
        from RepositoryOwnership to HomelabSystemSpecification::changeStateCustody;
    dependency <'HL-TIER-OWNERSHIP-BASELINE'>
        from RepositoryOwnership to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-TIER-OWNERSHIP-SHARED-NEED'>
        from RepositoryOwnership::'Shared execution code' to HomelabConcept::operationalNeeds;
}
