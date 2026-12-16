package PlatformFunctionalArchitecture {
    private import ScalarValues::Boolean;

    action def <'HL-BEHAVIOR-PLATFORM-PROTECTION'> VmGroupProtection {
        doc /* Resolve the consumer's whole VM group against approved placement and
            available physical hosts. Refuse an incomplete or co-located plan. After
            provisioning, Tier 0 enrolls the existing identities, applies the group
            rule and reads back effective supervision and actual placements. Reconcile
            on each change. Withhold a protected handoff until all checks pass.
            Requalification alone permits inspection, never a new infrastructure write. */
    }
    action <'HL-FN-PLATFORM-PROTECT-VMS'> protectVmGroup : VmGroupProtection;
    allocation <'HL-ALLOC-PROTECT-VMS'> 'Group protection' allocate protectVmGroup
        to HomelabLogicalArchitecture::context.homelab.'Shared platform';
    dependency <'HL-FN-PROTECTION-OBLIGATION'> from protectVmGroup to PlatformRequirements::protectVmGroup;
    dependency <'HL-FN-PROTECTION-PLAN'> from protectVmGroup to HomelabChangeFunctionalArchitecture::changeCapacity;
    dependency <'HL-FN-PROTECTION-PROVIDER'> from protectVmGroup
        to PlatformProductArchitecture::ProxmoxVirtualization::protectedGroups;

    action def <'HL-BEHAVIOR-PLATFORM-GUEST'> TemplateGuestProvisioning {
        doc /* Detail the template-based creation path within the guarded capacity change.
            The protected writer retains that change's proposal, decision and original state.
            A request alone supplies neither an approval nor a finding about its source. */
        in item proposal : HomelabChangeFunctionalArchitecture::ChangeProposal;
        in attribute permitted : Boolean;
        action checkSelection {
            out item qualifiedSource : HomelabChangeFunctionalArchitecture::ArtifactReference;
            out attribute profileAccepted : Boolean;
            out attribute fullCopy[0..1] : Boolean;
            out attribute providersReady : Boolean;
            doc /* Resolve the exact source and effective copy mode before any write.
                Check compatibility with the protected profile. Confirm placement, capacity,
                backing and network eligibility for this guest against commissioned providers. */
        }
        attribute mayCreate : Boolean = permitted and checkSelection.profileAccepted and
            checkSelection.providersReady and checkSelection.qualifiedSource.identity != "" and
            checkSelection.qualifiedSource.identity == proposal.proposalDetails.artifactIdentity and
            (if SequenceFunctions::size(checkSelection.fullCopy) == 1 ?
                checkSelection.fullCopy else false);
        action withholdCreation {
            doc /* Keep prior state and disks. Return the reason through the scoped change
                outcome. A denied change never reaches the provider write path. */
        }
        action copyBootDisk {
            doc /* Create a guest-owned copy on the selected backing. Retain the approved
                source identity as provenance. Attach any separately selected data disks
                through their own creation or reuse path. */
        }
        action attachGuestNetwork {
            doc /* Connect the guest interface to the prepared attachment. Permission to
                reach a particular listener requires its own effective rule. */
        }
        action startGuest {
            doc /* Apply authorized per-machine initialization and fresh identity, then
                start from the guest's own boot disk. */
        }
        action inspectGuest {
            out attribute currentEvidence : Boolean;
            out attribute identityMatches : Boolean;
            out attribute placementMatches : Boolean;
            out attribute disksMatch : Boolean;
            out attribute attachmentMatches : Boolean;
            out attribute profileMatches : Boolean;
            out attribute confirmed : Boolean = PlatformRequirements::GuestHandoffAllowed(
                currentEvidence, identityMatches, placementMatches, disksMatch,
                attachmentMatches, profileMatches);
            doc /* Compare provider and guest observations to the same approved operation,
                original state and guest key. Require current findings for every selected
                device and profile setting. Missing, stale or conflicting evidence leaves
                currentEvidence false. Only a verified match supplies a positive finding. */
        }
        action releaseGuest {
            doc /* Return the confirmed identity and scoped status to the authorized
                configuration path. Guest configuration and service readiness follow separately. */
        }
        action holdForReconciliation {
            doc /* Preserve the original bindings and partial result. Resolve discrepancies
                before retrying. A failed check gives no authority to replace or delete. */
        }
        first start then checkSelection;
        first checkSelection;
        if mayCreate then copyBootDisk;
        else withholdCreation;
        first copyBootDisk then attachGuestNetwork;
        first attachGuestNetwork then startGuest;
        first startGuest then inspectGuest;
        first inspectGuest;
        if inspectGuest.confirmed then releaseGuest;
        else holdForReconciliation;
    }

    action <'HL-FN-PLATFORM-GUEST'> provisionTemplateGuest : TemplateGuestProvisioning {
        in item :>> proposal = HomelabChangeFunctionalArchitecture::changeCapacity.proposal;
        in attribute :>> permitted = HomelabChangeFunctionalArchitecture::changeCapacity.permitted;
    }
    allocation <'HL-ALLOC-PLATFORM-GUEST'> 'Guest creation' allocate provisionTemplateGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform';
    allocation <'HL-ALLOC-PLATFORM-SELECTION'> allocate provisionTemplateGuest.checkSelection
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-COPY'> allocate provisionTemplateGuest.copyBootDisk
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest storage';
    allocation <'HL-ALLOC-PLATFORM-ATTACH'> allocate provisionTemplateGuest.attachGuestNetwork
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Guest network';
    allocation <'HL-ALLOC-PLATFORM-START'> allocate provisionTemplateGuest.startGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
    allocation <'HL-ALLOC-PLATFORM-READBACK'> allocate provisionTemplateGuest.inspectGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-REFUSE'> allocate provisionTemplateGuest.withholdCreation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-RELEASE'> allocate provisionTemplateGuest.releaseGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-HOLD'> allocate provisionTemplateGuest.holdForReconciliation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;

    dependency <'HL-PLATFORM-GUEST-COPY-RULE'> from provisionTemplateGuest::copyBootDisk
        to PlatformRequirements::independentTemplateClone;
    dependency <'HL-PLATFORM-GUEST-SECURITY'> from provisionTemplateGuest::checkSelection
        to HomelabSystemSpecification::protectedGuestBaseline;
    dependency <'HL-PLATFORM-GUEST-NETWORK'> from provisionTemplateGuest::attachGuestNetwork
        to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-PLATFORM-GUEST-HANDOFF'> from provisionTemplateGuest::inspectGuest
        to PlatformRequirements::confirmedGuestHandoff;
    dependency <'HL-PLATFORM-GUEST-STATE'> from provisionTemplateGuest::holdForReconciliation
        to HomelabSystemSpecification::changeStateCustody;
}
