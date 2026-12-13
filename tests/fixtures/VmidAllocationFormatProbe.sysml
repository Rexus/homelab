package VmidAllocationFormatProbe {
    private import ScalarValues::Integer;
    private import HomelabLogicalArchitecture::TierKind;
    private import HomelabVmidAllocationReference::*;

    calc def Prove {
        return scenarioMask : Integer =
            (if composeGuestVmid(2, 2, 3) == 2203 and guestVmidMatchesPublishedFormat(2203, 2, 2, 3) ? 1 else 0) +
            (if guestVmidMatchesPublishedFormat(100, 0, 1, 0) and
                guestVmidMatchesPublishedFormat(199, 0, 1, 99) ? 2 else 0) +
            (if not guestVmidMatchesPublishedFormat(99, 0, 0, 99) and
                not guestVmidMatchesPublishedFormat(1001, 1, 0, 1) and
                not guestVmidMatchesPublishedFormat(2001, 2, 0, 1) and
                not guestVmidMatchesPublishedFormat(3001, 3, 0, 1) and
                not guestVmidMatchesPublishedFormat(4001, 4, 0, 1) ? 4 else 0) +
            (if not guestVmidMatchesPublishedFormat(5100, 5, 1, 0) and
                not guestVmidMatchesPublishedFormat(8100, 8, 1, 0) ? 8 else 0) +
            (if not guestVmidMatchesPublishedFormat(2303, 2, 2, 3) ? 16 else 0) +
            (if not guestVmidMatchesPublishedFormat(2199, 2, 2, -1) and
                not guestVmidMatchesPublishedFormat(2300, 2, 2, 100) ? 32 else 0) +
            (if not guestVmidMatchesPublishedFormat(3000, 2, 10, 0) and
                not guestVmidMatchesPublishedFormat(-900, -1, 1, 0) ? 64 else 0) +
            (if guestVmidMatchesPublishedFormat(2700, 2, 7, 0) and
                guestVmidMatchesPublishedFormat(4999, 4, 9, 99) and
                guestCategoryNeedsOtherReservedReview(7) and guestCategoryNeedsOtherReservedReview(8) and
                guestCategoryNeedsOtherReservedReview(9) ? 128 else 0) +
            (if not guestCategoryNeedsOtherReservedReview(0) and not guestCategoryNeedsOtherReservedReview(6) and
                not guestCategoryNeedsOtherReservedReview(10) ? 256 else 0) +
            (if guestGroupMatchesReferenceOwner(0, TierKind::tier0) and
                guestGroupMatchesReferenceOwner(1, TierKind::tier1) and
                guestGroupMatchesReferenceOwner(2, TierKind::tier2) ? 512 else 0) +
            (if guestGroupMatchesReferenceOwner(3, TierKind::tier2) and
                guestGroupMatchesReferenceOwner(4, TierKind::tier2) ? 1024 else 0) +
            (if not guestGroupMatchesReferenceOwner(3, TierKind::tier1) and
                not guestGroupMatchesReferenceOwner(4, TierKind::tier0) and
                not guestGroupMatchesReferenceOwner(9, TierKind::tier0) ? 2048 else 0) +
            (if isNewTemplateCatalogVmid(9000) and isNewTemplateCatalogVmid(9999) and
                not guestVmidMatchesPublishedFormat(9101, 9, 1, 1) ? 4096 else 0) +
            (if not isNewTemplateCatalogVmid(8999) and not isNewTemplateCatalogVmid(10000) ? 8192 else 0);
    }
}
