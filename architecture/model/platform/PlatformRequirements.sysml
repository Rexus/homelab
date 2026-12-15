package PlatformRequirements {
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
