package PlatformFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabChangeFunctionalArchitecture::AcceptedState;
    private import HomelabChangeFunctionalArchitecture::ChangeProposal;
    private import PlatformLogicalArchitecture::TemplateDerivedGuest;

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
    dependency <'HL-FN-PROTECTION-OBLIGATION'> 'Enforce membership'
        from protectVmGroup to PlatformRequirements::protectVmGroup;
    dependency <'HL-FN-PROTECTION-PLAN'> from protectVmGroup to HomelabChangeFunctionalArchitecture::changeCapacity;
    dependency <'HL-FN-PROTECTION-PROVIDER'> from protectVmGroup
        to PlatformProductArchitecture::ProxmoxVirtualization::protectedGroups;

    item def GuestOperationRecord specializes GuestProvisioningInputs::GuestKeyedRecord {
        attribute changeIdentity : String;
        doc /* One exact capacity operation and one logical host key within that scope.
            Several guests can share a plan. None can share another guest's result. */
    }
    item def GuestComparison specializes GuestOperationRecord {
        attribute current : Boolean;
        attribute identityMatches : Boolean;
        attribute disksMatch : Boolean;
        attribute attachmentMatches : Boolean;
        attribute profileMatches : Boolean;
        doc /* The observer independently records which change and key the findings cover.
            A missing, stale or inconsistent observation yields current = false. An unknown
            comparison cannot yield a match. Keep actual observations with the site. */
    }
    item def <'HL-GUEST-OBSERVATION'> GuestObservation specializes GuestComparison {
        doc /* Independently check the devices, interface and effective profile inside the guest. */
    }
    item def <'HL-PROVIDER-OBSERVATION'> ProviderObservation specializes GuestComparison {
        attribute placementMatches : Boolean;
        doc /* Physical placement and the backing chain require provider observations. */
    }
    item def <'HL-GUEST-CONFIGURATION-RELEASE'> ConfigurationRelease specializes GuestOperationRecord {
        ref part target : TemplateDerivedGuest;
        doc /* Scoped permission for initial guest configuration only. No writer credentials,
            state contents, group qualification or service verdict cross this boundary. */
    }

    action def <'HL-BEHAVIOR-PLATFORM-GUEST'> TemplateGuestProvisioning {
        doc /* Detail the template-based creation path within the guarded capacity change.
            The protected writer retains that change's proposal, decision and original state.
            A request alone supplies neither an approval nor a finding about its source. */
        ref action request : HomelabChangeFunctionalArchitecture::CapacityChange;
        in part guest : TemplateDerivedGuest;
        in attribute guestKey : String;
        in item proposal : ChangeProposal = request.proposal;
        in attribute permitted : Boolean = request.permitted;
        in item currentState : AcceptedState = request.currentState;
        attribute operationIdentity : String = proposal.proposalDetails.proposedChangeIdentity;
        action <'HL-GUEST-CHECK-SELECTION'> checkSelection {
            in item candidate : ChangeProposal = TemplateGuestProvisioning::proposal;
            in attribute key : String = TemplateGuestProvisioning::guestKey;
            out item qualifiedSource : HomelabChangeFunctionalArchitecture::ArtifactReference;
            out attribute keyInScope : Boolean;
            out attribute profileAccepted : Boolean;
            out attribute fullCopy[0..1] : Boolean;
            out attribute providersReady : Boolean;
            doc /* Check the key against the complete reviewed guest selection in this
                operation. Resolve the exact source and effective copy mode before any write.
                Check compatibility with the protected profile. Confirm placement, capacity,
                backing and network eligibility for this guest against commissioned providers. */
        }
        attribute mayCreate : Boolean = PlatformRequirements::GuestCreationAllowed(
            permitted and operationIdentity != "" and guestKey != "" and checkSelection.keyInScope,
            checkSelection.profileAccepted and guest.fullClone, checkSelection.providersReady,
            checkSelection.qualifiedSource.identity, proposal.proposalDetails.artifactIdentity,
            checkSelection.fullCopy);
        action <'HL-GUEST-WITHHOLD-CREATION'> withholdCreation {
            out item retainedState : AcceptedState = TemplateGuestProvisioning::currentState;
            doc /* Keep prior state and disks. Return the reason through the scoped change
                outcome. A denied change never reaches the provider write path. */
        }
        action <'HL-GUEST-COPY-BOOT-DISK'> copyBootDisk {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item sourceImage : HomelabChangeFunctionalArchitecture::ArtifactReference =
                TemplateGuestProvisioning::checkSelection.qualifiedSource;
            doc /* Create a guest-owned copy on the selected backing. Retain the approved
                source identity as provenance. Attach any separately selected data disks
                through their own creation or reuse path. */
        }
        action <'HL-GUEST-ATTACH-NETWORK'> attachGuestNetwork {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            doc /* Connect the guest interface to the prepared attachment. Permission to
                reach a particular listener requires its own effective rule. */
        }
        action <'HL-GUEST-START'> startGuest {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            doc /* Apply authorized per-machine initialization and fresh identity, then
                start from the guest's own boot disk. */
        }
        action <'HL-GUEST-OBSERVE-PROVIDER'> observeProvider {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item approved : ChangeProposal = TemplateGuestProvisioning::proposal;
            out item result : ProviderObservation;
            doc /* Compare the effective VM identity, host, volume backing, attachment and
                protected settings against the reviewed request after startup. */
        }
        action <'HL-GUEST-OBSERVE-GUEST'> observeGuest {
            in part target : TemplateDerivedGuest = TemplateGuestProvisioning::guest;
            in item approved : ChangeProposal = TemplateGuestProvisioning::proposal;
            out item result : GuestObservation;
            doc /* Independently inspect guest identity, visible disks, network configuration
                and the guest-visible effects of the protected boot profile. */
        }
        action <'HL-GUEST-INSPECT'> inspectGuest {
            in item provider : ProviderObservation;
            in item observed : GuestObservation;
            out attribute currentEvidence : Boolean =
                PlatformRequirements::GuestEvidenceCurrent(operationIdentity, guestKey,
                    provider.changeIdentity, provider.logicalHostKey, provider.current) and
                PlatformRequirements::GuestEvidenceCurrent(operationIdentity, guestKey,
                    observed.changeIdentity, observed.logicalHostKey, observed.current);
            out attribute identityMatches : Boolean = provider.identityMatches and observed.identityMatches;
            out attribute placementMatches : Boolean = provider.placementMatches;
            out attribute disksMatch : Boolean = provider.disksMatch and observed.disksMatch;
            out attribute attachmentMatches : Boolean = provider.attachmentMatches and observed.attachmentMatches;
            out attribute profileMatches : Boolean = provider.profileMatches and observed.profileMatches;
            out attribute confirmed : Boolean = PlatformRequirements::GuestHandoffAllowed(
                currentEvidence, identityMatches, placementMatches, disksMatch,
                attachmentMatches, profileMatches);
            doc /* Compare provider and guest observations to the same approved operation,
                original state and guest key. Require current findings for every selected
                device and profile setting. Missing, stale or conflicting evidence leaves
                currentEvidence false. Only a verified match supplies a positive finding. */
        }
        flow <'HL-GUEST-PROVIDER-FINDINGS'> of ProviderObservation
            from observeProvider.result to inspectGuest.provider;
        flow <'HL-GUEST-OS-FINDINGS'> of GuestObservation
            from observeGuest.result to inspectGuest.observed;
        action <'HL-GUEST-RELEASE'> releaseGuest {
            out item permission : ConfigurationRelease;
        }
        bind releaseGuest.permission.changeIdentity = operationIdentity;
        bind releaseGuest.permission.logicalHostKey = guestKey;
        bind releaseGuest.permission.target = guest;
        action <'HL-GUEST-CONFIGURATION'> handoffToConfiguration {
            in item permission : ConfigurationRelease;
            doc /* The consuming tier can configure this exact guest under the scoped
                release. Recheck observations before a retry. The Linux deployment
                checkpoint alone cannot issue this permission. */
        }
        flow <'HL-GUEST-RELEASE-FLOW'> of ConfigurationRelease
            from releaseGuest.permission to handoffToConfiguration.permission;
        out item released[0..1] : ConfigurationRelease = if mayCreate ?
            (if inspectGuest.confirmed ? releaseGuest.permission else null) else null;
        action <'HL-GUEST-HOLD'> holdForReconciliation {
            in item original : AcceptedState = TemplateGuestProvisioning::currentState;
            in item attempted : ChangeProposal = TemplateGuestProvisioning::proposal;
            in item provider : ProviderObservation = TemplateGuestProvisioning::inspectGuest.provider;
            in item observed : GuestObservation = TemplateGuestProvisioning::inspectGuest.observed;
            out item retainedState : AcceptedState = original;
            doc /* Preserve the original bindings and partial result. Resolve discrepancies
                before retrying. A failed check gives no authority to replace or delete. */
        }
        first start then checkSelection;
        first checkSelection;
        if mayCreate then copyBootDisk;
        else //* Denied before any write */ withholdCreation;
        first copyBootDisk then attachGuestNetwork;
        first attachGuestNetwork then startGuest;
        first startGuest then observeProvider;
        first observeProvider then observeGuest;
        first observeGuest then inspectGuest;
        first inspectGuest;
        if (inspectGuest.confirmed) then releaseGuest;
        else //* Created but unconfirmed */ holdForReconciliation;
        first releaseGuest then handoffToConfiguration;

        dependency <'HL-GUEST-SOURCE-FOR-COPY'> 'Qualified source' from copyBootDisk to checkSelection;
        dependency <'HL-GUEST-CREATION-REFUSAL'> 'Failed selection' from withholdCreation to checkSelection;
        dependency <'HL-GUEST-BOOT-MEDIA'> 'Independent boot disk' from startGuest to copyBootDisk;
        dependency <'HL-GUEST-START-NIC'> 'Attached NIC' from startGuest to attachGuestNetwork;
        dependency <'HL-GUEST-POST-START-PROVIDER'> 'Deployed VM' from observeProvider to startGuest;
        dependency <'HL-GUEST-POST-START-OS'> 'Booted OS' from observeGuest to startGuest;
        dependency <'HL-GUEST-INSPECT-PROVIDER'> 'Provider findings' from inspectGuest to observeProvider;
        dependency <'HL-GUEST-INSPECT-OS'> 'Guest findings' from inspectGuest to observeGuest;
        dependency <'HL-GUEST-ACCEPTED'> 'Complete match' from releaseGuest to inspectGuest;
        dependency <'HL-GUEST-UNRESOLVED'> 'Missing or conflicting' from holdForReconciliation to inspectGuest;
        dependency <'HL-GUEST-CONFIGURATION-INPUT'> 'Scoped release' from handoffToConfiguration to releaseGuest;
    }

    action <'HL-FN-PLATFORM-GUEST'> provisionTemplateGuest : TemplateGuestProvisioning {
        ref action :>> request = HomelabChangeFunctionalArchitecture::changeCapacity;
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
    allocation <'HL-ALLOC-PLATFORM-PROVIDER-OBSERVATION'> allocate provisionTemplateGuest.observeProvider
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
    allocation <'HL-ALLOC-PLATFORM-GUEST-OBSERVATION'> allocate provisionTemplateGuest.observeGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-READBACK'> allocate provisionTemplateGuest.inspectGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-REFUSE'> allocate provisionTemplateGuest.withholdCreation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-RELEASE'> allocate provisionTemplateGuest.releaseGuest
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-HOLD'> allocate provisionTemplateGuest.holdForReconciliation
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    allocation <'HL-ALLOC-PLATFORM-CONFIGURATION'> allocate provisionTemplateGuest.handoffToConfiguration
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    dependency <'HL-PLATFORM-GUEST-LINUX-CONFIGURATION'> 'Initial delegated configuration only'
        from GuestProvisioningInputs::TierAnsibleGuestConfiguration
        to provisionTemplateGuest::handoffToConfiguration {
        doc /* Intended condition for a new template VM. At ed05068 shared/scripts/deploy.sh
            checks an apply context on the saved-plan path and starts the configuration recipe.
            The wrapper does not implement this independent release check. */
    }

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
