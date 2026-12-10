package PlatformBootIntegrity {
    doc /* Platform intent recovered from docs/08-reference/capabilities/04-hosting/01-runtime.md
        and docs/05-operations/01-hosting/guest-hardening.md. Approved boot artifacts, boot
        enforcement, optional machine-bound volume unlock and recovery are separate contracts.
        No commissioned instance, algorithm, TPM enrollment or observed result is selected. */

    item def BootBoundary {
        attribute identity : ScalarValues::String;
        doc /* Identifies one machine's boot boundary, accepted firmware trust and boot state.
            A physical host's boot approval does not attest or admit any attached guest. */
    }
    item def PhysicalHostBootBoundary specializes BootBoundary {
        ref part host : PlatformLogicalArchitecture::ServerEquipment;
    }
    item def GuestBootBoundary specializes BootBoundary {
        ref part execution : PlatformLogicalArchitecture::VirtualExecutionProvider;
        doc /* Identity identifies one guest supplied by the existing execution provider.
            Its EFI variables and selected virtual TPM state belong to that guest and share
            the hypervisor trust boundary. They are distinct from the host's hardware TPM. */
    }
    item def SignedBootAttempt {
        ref item boundary : BootBoundary;
        attribute artifactIdentity : ScalarValues::String;
        attribute enrolledTrustIdentity : ScalarValues::String;
    }
    item def BootAdmission {
        ref item attempt : SignedBootAttempt;
        attribute trustCurrentAndAccepted : ScalarValues::Boolean;
        attribute exactArtifactSignatureVerified : ScalarValues::Boolean;
        attribute bootVerificationEnforced : ScalarValues::Boolean;
        attribute permitted : ScalarValues::Boolean = trustCurrentAndAccepted and
            exactArtifactSignatureVerified and bootVerificationEnforced;
        doc /* Findings concern the exact machine, accepted trust and attempt. Setup mode or
            a bypass cannot yield verified admission. Artifact approval and firmware metadata
            alone do not establish enforced boot. Admission does not authorize service use. */
    }
    action def AssessSignedBoot {
        in item attempt : SignedBootAttempt;
        out item decision : BootAdmission;
        bind decision.attempt = attempt;
        doc /* The owning boot boundary admits the signed components only after verifying the
            admitted chain under the selected trust. Refuse an untrusted boot attempt before
            execution. An installed-disk cold boot and native observation assess enforcement. */
    }
    action <'HL-FN-SIGNED-BOOT'> assessSignedBoot : AssessSignedBoot;

    item def EnrolledVolumeUnlockRequest {
        ref item bootAdmission : BootAdmission;
        attribute volumeIdentity : ScalarValues::String;
        attribute tpmIdentity : ScalarValues::String;
        attribute enrolledPolicyIdentity : ScalarValues::String;
        doc /* This request applies only to a volume with an accepted machine-bound enrollment.
            The three identities and the boot boundary identify the qualified unlock subject.
            A present TPM, on either host or guest, does not select or prove enrollment. */
    }
    item def EnrolledVolumeUnlockFinding {
        ref item request : EnrolledVolumeUnlockRequest;
        attribute machineVolumeAndTpmMatch : ScalarValues::Boolean;
        attribute enrolledPolicySatisfied : ScalarValues::Boolean;
        attribute permitted : ScalarValues::Boolean = request.bootAdmission.permitted and
            machineVolumeAndTpmMatch and enrolledPolicySatisfied;
        doc /* Refusal blocks automatic unlock and leaves the separately authorized recovery
            path available. The model stores no signing keys, unlock secrets or PCR choices. */
    }
    action def AssessEnrolledVolumeUnlock {
        in item request : EnrolledVolumeUnlockRequest;
        out item decision : EnrolledVolumeUnlockFinding;
        bind decision.request = request;
    }
    action <'HL-FN-ENROLLED-VOLUME-UNLOCK'> assessEnrolledVolumeUnlock : AssessEnrolledVolumeUnlock;

    item def BootRecoveryAssessment {
        ref item originalBoundary : BootBoundary;
        ref item recoverySet : HomelabTrustAndEvidenceContracts::CompatibleRecoverySet;
        ref item restoredBoot : BootAdmission;
        attribute originalBootStatePreserved : ScalarValues::Boolean;
        attribute independentRecoveryAccessVerified : ScalarValues::Boolean;
        attribute requiredDataAndUnlockChecksPassed : ScalarValues::Boolean;
        attribute accepted : ScalarValues::Boolean =
            restoredBoot.attempt.boundary.identity == originalBoundary.identity and
            restoredBoot.permitted and originalBootStatePreserved and
            independentRecoveryAccessVerified and requiredDataAndUnlockChecksPassed;
        doc /* Coherent restore of an existing machine boundary. Include the approved boot
            artifacts, OS/data, applicable EFI variables, enrolled trust and TPM state, and
            independently usable recovery access. Verify service/data behavior on the isolated
            target. Rebuilding with a replacement machine identity is a separate, explicitly
            accepted procedure, not proof of restoring this boundary or preserving its TPM. */
    }
    dependency <'HL-BOOT-RECOVERY-SET'> 'Uses the existing compatible recovery contract'
        from BootRecoveryAssessment to HomelabTrustAndEvidenceContracts::CompatibleRecoverySet;

    requirement <'HL-REQ-BOOT-INTEGRITY'> bootIntegrity : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For a host or permanent guest with a selected signed-boot profile, verify
                the exact signed boot chain against that machine's current approved trust
                before admitting execution. Where a volume has accepted TPM enrollment, allow
                automatic unlock only under that machine's enrolled policy and retain a
                coherent recovery path independent of the affected runtime and TPM. */
        }
    }
    dependency <'HL-BOOT-REQUIREMENT-ADMISSION'> from bootIntegrity to assessSignedBoot;
    dependency <'HL-BOOT-REQUIREMENT-UNLOCK'> from bootIntegrity to assessEnrolledVolumeUnlock;

    verification def <'HL-VC-BOOT-INTEGRITY'> assessBootIntegrity {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify bootIntegrity; }
        doc Method /* Planned source/configuration inspection and controlled demonstration on
            approved isolated capacity. No site check was executed in this model. */
        doc Action /* Record the profile, exact boot artifacts and machine identity. On physical
            hosts and each selected guest profile, cold boot from the installed disk and
            observe native enforcement. Exercise refusal of an untrusted chain in an approved
            isolated test. For a selected TPM, verify the local identity, distinct guest state
            and enrolled volume behavior where applicable. Restore the coherent original
            context with independently retained access and recheck boot, unlock and service. */
        doc Acceptance /* Record host and guest outcomes separately. Fail missing enforcement,
            mismatched enrollment or unsupported recovery. Hardware/firmware capability, a
            Terraform plan and a detected TPM alone cannot pass the corresponding behavior. */
    }
    dependency <'HL-VC-BOOT-COMPATIBLE-RECOVERY'> from assessBootIntegrity
        to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;

    doc ImplementationProvenance /* Physical hosts: docs/03-deployment/foundation/proxmox/
        step-11-host-security.md. Generic Linux VM provisioning and native inspection:
        tier-0/terraform/modules/vm/main.tf and shared/ansible/roles/guest_boot_security/tasks/.
        The signed Talos NoCloud path and optional enrolled STATE/EPHEMERAL are represented
        by tier-0/terraform/deployments/kubernetes/secure-boot.tf and
        shared/scripts/talos-boot-security.py. These are implementation and probe bindings. */
}
