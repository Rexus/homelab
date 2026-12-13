package HomelabVmidAllocationReference {
    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabTierOwnership::TierRepositoryScope;
    private import Parts::Part;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

    calc def <'HL-VMID-GUEST-DIGITS'> composeGuestVmid {
        in groupDigit : Integer;
        in categoryDigit : Integer;
        in instanceSlot : Integer;
        return vmid : Integer = 1000 * groupDigit + 100 * categoryDigit + instanceSlot;
    }

    calc def <'HL-VMID-GUEST-FORMAT'> guestVmidMatchesPublishedFormat {
        in vmid : Integer;
        in groupDigit : Integer;
        in categoryDigit : Integer;
        in instanceSlot : Integer;
        return matches : Boolean = groupDigit >= 0 and groupDigit <= 4 and categoryDigit >= 1 and categoryDigit <= 9 and
            instanceSlot >= 0 and instanceSlot <= 99 and vmid == composeGuestVmid(groupDigit, categoryDigit, instanceSlot);
        doc /* Applies to a new VM or LXC guest. This is format only. Category zero is
            reserved in every guest group. Groups five through eight are reserved.
            Categories seven through nine retain the guide's Other / Reserved label.
            Their numeric format gives no authority to allocate a reserved entry. */
    }

    calc def <'HL-VMID-OTHER-RESERVED'> guestCategoryNeedsOtherReservedReview {
        in categoryDigit : Integer;
        return needsReview : Boolean = categoryDigit >= 7 and categoryDigit <= 9;
    }

    calc def <'HL-VMID-GUEST-TIER-OWNER'> guestGroupMatchesReferenceOwner {
        in groupDigit : Integer;
        in owningTier : TierKind;
        return matches : Boolean = (groupDigit == 0 and owningTier == TierKind::tier0) or
            (groupDigit == 1 and owningTier == TierKind::tier1) or
            (groupDigit >= 2 and groupDigit <= 4 and owningTier == TierKind::tier2);
        doc /* Tier 2 owns lab/development guests and ordinary client VMs under groups
            three and four. Privileged administration retains the authority classification
            of the systems controlled. A numerical allocation provisions no privilege. */
    }

    calc def <'HL-VMID-TEMPLATE-CATALOG-RANGE'> isNewTemplateCatalogVmid {
        in vmid : Integer;
        return matches : Boolean = vmid >= 9000 and vmid <= 9999;
        doc /* Tier 0 publishes templates and dedicated conversion builders. Within 9xxx
            the catalog allocates the ID. Its hundreds digit does not classify clones. */
    }

    item def NewGuestVmidCandidate {
        attribute groupDigit : Integer;
        attribute categoryDigit : Integer;
        attribute instanceSlot : Integer;
        attribute vmid : Integer = composeGuestVmid(groupDigit, categoryDigit, instanceSlot);
        attribute matchesPublishedFormat : Boolean =
            guestVmidMatchesPublishedFormat(vmid, groupDigit, categoryDigit, instanceSlot);
        attribute needsOtherReservedReview : Boolean = guestCategoryNeedsOtherReservedReview(categoryDigit);
        doc /* Tier-local Terraform inputs own the assigned guest ID. Host names and
            addresses belong to inventory. Use the guest's primary function for the
            category and verify the actual tier owner independently. */
    }
    item def NewTemplateCatalogVmid {
        attribute vmid : Integer;
        attribute matchesCatalogRange : Boolean = isNewTemplateCatalogVmid(vmid);
        doc /* Tier 0 owns new template and conversion-builder IDs. Shared stores
            approved consumer references to the catalog. */
    }
    item def RetainedVmidAssignment {
        attribute existingVmid : Integer;
        doc /* Retain the original managed or adopted VMID and its state. This includes
            earlier category-zero guests, local deviations and legacy template entries.
            A refresh of upstream starters never allocates a replacement for them. */
    }
    item def ClusterVmidReservationEvidence {
        attribute candidateVmid : Integer;
        doc /* Before a new assignment, reserve an unused ID in the target Proxmox
            cluster across VMs, containers, templates, environments and owning repositories.
            Collect the actual cluster and reservation evidence separately. A grammatical
            candidate can already be in use, including by a retained legacy identity. */
    }
    item def VmidAllocationReview;

    item <'HL-VMID-ALLOCATION-REFERENCE'> 'Proxmox VMID allocation reference' : VmidAllocationReview {
        ref item <'HL-VMID-ALLOCATION-GUEST'> 'New VM or LXC · T C NN' : NewGuestVmidCandidate;
        ref item <'HL-VMID-ALLOCATION-TEMPLATE'> 'New catalog allocation · 9xxx' : NewTemplateCatalogVmid;
        ref item <'HL-VMID-ALLOCATION-RETAINED'> 'Retain existing and adopted IDs' : RetainedVmidAssignment;
        ref item <'HL-VMID-ALLOCATION-RESERVATION'> 'Cluster-wide reservation evidence'
            : ClusterVmidReservationEvidence;
        ref item <'HL-VMID-ALLOCATION-TIER2'> 'Tier 2 · Lab and ordinary clients' : TierRepositoryScope =
            HomelabTierOwnership::'Homelab repository ownership reference'.'Tier 2 / edge and workloads';
        ref item <'HL-VMID-ALLOCATION-TIER0'> 'Tier 0 · Template publication' : TierRepositoryScope =
            HomelabTierOwnership::'Homelab repository ownership reference'.'Tier 0 / infrastructure and trust';
        ref part <'HL-VMID-ALLOCATION-CUTOVER'> 'Separately authorized VMID cutover' : Part =
            HomelabVmidCutoverReference::'Same-host VMID cutover';

        dependency <'HL-VMID-ALLOCATION-GUEST-OWNER'> 'Groups 3 and 4 retain Tier 2 ownership'
            from 'New VM or LXC · T C NN' to 'Tier 2 · Lab and ordinary clients';
        dependency <'HL-VMID-ALLOCATION-NEW-RESERVATION'> 'Check the target cluster'
            from 'New VM or LXC · T C NN' to 'Cluster-wide reservation evidence';
        dependency <'HL-VMID-ALLOCATION-TEMPLATE-OWNER'> 'Uses the Tier 0 catalog'
            from 'New catalog allocation · 9xxx' to 'Tier 0 · Template publication';
        dependency <'HL-VMID-ALLOCATION-CATALOG-RESERVATION'> 'Shares the cluster-wide ID space'
            from 'New catalog allocation · 9xxx' to 'Cluster-wide reservation evidence';
        dependency <'HL-VMID-ALLOCATION-LEGACY-RESERVATION'> 'Account for IDs already in use'
            from 'Cluster-wide reservation evidence' to 'Retain existing and adopted IDs';
        dependency <'HL-VMID-ALLOCATION-CHANGE-RESERVATION'> 'Replacement needs an approved free ID'
            from 'Separately authorized VMID cutover' to 'Cluster-wide reservation evidence';
        dependency <'HL-VMID-ALLOCATION-RETAIN-STATE'> 'Protect prior identity and state'
            from 'Separately authorized VMID cutover' to 'Retain existing and adopted IDs';
    }

    verification def <'HL-VC-VMID-ALLOCATION-FORMAT'> assessVmidAllocationFormat {
        subject allocationReference : VmidAllocationReview = 'Proxmox VMID allocation reference';
        objective { doc /* Verify the published new-allocation format and ownership boundaries. */ }
        doc Method /* Compare the VMID convention and catalog with the native predicates.
            Exercise the standard example, boundary instances, category zero across
            all guest groups, reserved groups and the independent catalog range.
            Check the lab/client authority and distinguish Other / Reserved values
            from an approved assignment. Live cluster uniqueness and reservation
            remain operator evidence; cutover uses its separate verification case. */
    }
    dependency <'HL-VMID-ALLOCATION-TRACE-CUTOVER'>
        from assessVmidAllocationFormat to HomelabVmidCutoverReference::assessVmidCutover;
    dependency <'HL-VMID-ALLOCATION-TRACE-DELEGATION'> 'Reference for tier-owned ID choices'
        from PlatformLogicalArchitecture::'Delegated provisioning' to 'Proxmox VMID allocation reference';
}
