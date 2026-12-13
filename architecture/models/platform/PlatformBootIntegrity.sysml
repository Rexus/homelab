package PlatformBootIntegrity {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;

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
    part def GuestFirmwareState {
        doc /* One guest's mutable EFI variables and enrolled firmware trust state. A selected
            VM retains its own state with the compatible recovery set for its boot boundary. */
    }
    abstract part def MachineTpm {
        ref item machine : BootBoundary;
        attribute identity : String;
        doc /* An exact host or guest TPM identity. This device does not imply a volume has
            been enrolled and does not provide the PKI issuer's signing-key interface. */
    }
    part def PhysicalTpm specializes MachineTpm {
        ref item :>> machine : PhysicalHostBootBoundary;
    }
    part def VirtualTpm specializes MachineTpm {
        ref item :>> machine : GuestBootBoundary;
        doc /* Guest-specific state supplied and protected within the hypervisor trust boundary. */
    }

    item def EnrolledFirmwareTrust {
        ref item machine : BootBoundary;
        attribute identity : String;
        doc /* This machine's enrolled UEFI signing authorities, including its applicable
            denial/revocation state. The identity names public trust data. */
    }
    item def SignedBootComponents {
        attribute identity : String;
        doc /* The exact signed startup chain for the selected platform and release. It
            identifies the loader and kernel or OS image used on that path. */
    }

    item def SignedBootAttempt {
        ref item boundary : BootBoundary;
        ref item firmwareTrust : EnrolledFirmwareTrust;
        ref item signedComponents : SignedBootComponents;
        attribute artifactIdentity : String = signedComponents.identity;
        attribute enrolledTrustIdentity : String = firmwareTrust.identity;
    }
    calc def <'HL-CALC-BOOT-ADMISSION'> bootAdmissionPermits {
        in machine : String;
        in trustMachine : String;
        in trustIdentity : String;
        in signedComponents : String;
        in trustAccepted : Boolean;
        in signatureVerified : Boolean;
        in verificationEnforced : Boolean;
        return permitted : Boolean = machine != "" and machine == trustMachine and
            trustIdentity != "" and signedComponents != "" and trustAccepted and
            signatureVerified and verificationEnforced;
    }

    item def BootAdmission {
        ref item attempt : SignedBootAttempt;
        attribute trustCurrentAndAccepted : ScalarValues::Boolean;
        attribute exactArtifactSignatureVerified : ScalarValues::Boolean;
        attribute bootVerificationEnforced : ScalarValues::Boolean;
        attribute permitted : Boolean = bootAdmissionPermits(attempt.boundary.identity,
            attempt.firmwareTrust.machine.identity, attempt.enrolledTrustIdentity, attempt.artifactIdentity,
            trustCurrentAndAccepted, exactArtifactSignatureVerified, bootVerificationEnforced);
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

    item def OsStartupQualification {
        ref item admission : BootAdmission;
        attribute startupPermitted : Boolean = admission.permitted;
        attribute installedDiskColdBootObserved : Boolean;
        doc /* An untrusted chain is refused before execution. Permission records the guard
            outcome; a successful installed-disk cold boot needs independent observation. */
    }

    part def EnrolledEncryptedVolume {
        ref item machine : BootBoundary;
        ref part enrolledTpm : MachineTpm;
        attribute identity : String;
        attribute enrolledPolicyIdentity : String;
        doc /* Available when a volume was selected and enrolled under an approved policy.
            This describes its TPM binding. The owning storage provider supplies backing. */
    }

    item def EnrolledVolumeUnlockRequest {
        ref item bootAdmission : BootAdmission;
        ref part volume : EnrolledEncryptedVolume;
        ref part presentedTpm : MachineTpm;
        attribute volumeIdentity : String = volume.identity;
        attribute tpmIdentity : String = presentedTpm.identity;
        attribute enrolledPolicyIdentity : String = volume.enrolledPolicyIdentity;
        doc /* This request applies only to a volume with an accepted machine-bound enrollment.
            The three identities and the boot boundary identify the qualified unlock subject.
            A present TPM, on either host or guest, does not select or prove enrollment. */
    }
    calc def <'HL-CALC-ENROLLED-UNLOCK'> enrolledUnlockPermits {
        in bootMachine : String;
        in volumeMachine : String;
        in enrolledTpmMachine : String;
        in presentedTpmMachine : String;
        in volume : String;
        in enrolledTpm : String;
        in presentedTpm : String;
        in enrolledPolicy : String;
        in bootPermitted : Boolean;
        in observedMachineVolumeAndTpmMatch : Boolean;
        in policySatisfied : Boolean;
        return permitted : Boolean = bootMachine != "" and bootMachine == volumeMachine and
            bootMachine == enrolledTpmMachine and bootMachine == presentedTpmMachine and
            volume != "" and enrolledTpm != "" and
            enrolledTpm == presentedTpm and enrolledPolicy != "" and bootPermitted and
            observedMachineVolumeAndTpmMatch and policySatisfied;
    }

    item def EnrolledVolumeUnlockFinding {
        ref item request : EnrolledVolumeUnlockRequest;
        attribute machineVolumeAndTpmMatch : ScalarValues::Boolean;
        attribute enrolledPolicySatisfied : ScalarValues::Boolean;
        attribute permitted : Boolean = enrolledUnlockPermits(
            request.bootAdmission.attempt.boundary.identity, request.volume.machine.identity,
            request.volume.enrolledTpm.machine.identity, request.presentedTpm.machine.identity, request.volumeIdentity,
            request.volume.enrolledTpm.identity, request.tpmIdentity, request.enrolledPolicyIdentity,
            request.bootAdmission.permitted, machineVolumeAndTpmMatch, enrolledPolicySatisfied);
        doc /* Refusal blocks automatic unlock and leaves the separately authorized recovery
            path available. The model stores no signing keys, unlock secrets or PCR choices. */
    }
    action def AssessEnrolledVolumeUnlock {
        in item request : EnrolledVolumeUnlockRequest;
        out item decision : EnrolledVolumeUnlockFinding;
        bind decision.request = request;
    }
    action <'HL-FN-ENROLLED-VOLUME-UNLOCK'> assessEnrolledVolumeUnlock : AssessEnrolledVolumeUnlock;

    item def BootStateRecoverySet specializes HomelabTrustAndEvidenceContracts::CompatibleRecoverySet {
        item osAndData : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material;
        item firmwareState[0..1] : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material;
        item tpmState[0..1] : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material;
        doc /* Restore OS and data in their original context. Retain EFI variables and TPM
            state when present on the selected machine, together with independently usable
            recovery access. Missing required state leaves qualification open. */
    }

    calc def <'HL-CALC-BOOT-RECOVERY'> originalBootRecoveryAccepted {
        in originalMachine : String;
        in restoredMachine : String;
        in restoredBootPermitted : Boolean;
        in originalBootStatePreserved : Boolean;
        in independentAccessVerified : Boolean;
        in dataAndUnlockChecksPassed : Boolean;
        return accepted : Boolean = originalMachine != "" and originalMachine == restoredMachine and
            restoredBootPermitted and originalBootStatePreserved and independentAccessVerified and
            dataAndUnlockChecksPassed;
    }

    item def KeyRecoveryMaterial specializes HomelabTrustAndEvidenceContracts::RecoveryMaterial {
        ref part provider : HomelabCapabilityArchitecture::KeyProtection;
        doc /* Separately controlled reference to the selected provider's original wrapped
            key material and recovery credentials where applicable. This item carries no
            secret values and does not place the provider's recovery at the offline root. */
    }

    item def BootRecoveryAssessment {
        ref item originalBoundary : BootBoundary;
        ref item recoverySet : BootStateRecoverySet;
        ref item restoredBoot : BootAdmission;
        attribute originalBootStatePreserved : ScalarValues::Boolean;
        attribute independentRecoveryAccessVerified : ScalarValues::Boolean;
        attribute requiredDataAndUnlockChecksPassed : ScalarValues::Boolean;
        attribute accepted : Boolean = originalBootRecoveryAccepted(originalBoundary.identity,
            restoredBoot.attempt.boundary.identity, restoredBoot.permitted, originalBootStatePreserved,
            independentRecoveryAccessVerified, requiredDataAndUnlockChecksPassed);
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
    dependency <'HL-BOOT-BASELINE-PUBLICATION'> 'Protects signed boot profiles when published'
        from HomelabChangeFunctionalArchitecture::publishPlatformBaseline to bootIntegrity;
    dependency <'HL-BOOT-PROXMOX-HOST-OBLIGATION'> 'Applicable host boot integrity obligation'
        from PlatformProductArchitecture::ProxmoxHostRuntime to bootIntegrity;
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
    dependency <'HL-VC-BOOT-ADMISSION-SCOPE'> from assessBootIntegrity to assessSignedBoot;
    dependency <'HL-VC-BOOT-UNLOCK-SCOPE'> from assessBootIntegrity to assessEnrolledVolumeUnlock;

    part <'HL-BOOT-PROTECTION-REVIEW'> bootProtectionReview {
        ref item attempt : SignedBootAttempt = assessSignedBoot.attempt;
        ref item <'HL-BOOT-REVIEW-FIRMWARE'> 'UEFI trust' : EnrolledFirmwareTrust = attempt.firmwareTrust {
            doc /* Enrolled signing authorities and revocation state for this machine. */
        }
        ref item <'HL-BOOT-REVIEW-COMPONENTS'> 'Signed boot components' : SignedBootComponents = attempt.signedComponents {
            doc /* Exact loader and kernel or OS image for the selected boot chain. */
        }
        item <'HL-BOOT-REVIEW-STARTUP'> 'OS startup' : OsStartupQualification {
            ref item :>> admission = assessSignedBoot.decision;
            doc /* Admit the verified chain. Refuse an untrusted chain before execution. */
        }
        ref part <'HL-BOOT-REVIEW-VOLUME'> 'Encrypted volume, when enrolled'[0..1] : EnrolledEncryptedVolume =
            assessEnrolledVolumeUnlock.request.volume {
                doc /* Selected data volume and its accepted unlock policy. */
            }
        ref part <'HL-BOOT-REVIEW-TPM'> 'Machine TPM, physical or virtual'[0..1] : MachineTpm =
            'Encrypted volume, when enrolled'.enrolledTpm {
                doc /* The exact TPM selected by the volume's enrollment. */
            }
        ref item recovery : BootRecoveryAssessment;
        ref item <'HL-BOOT-REVIEW-RUNTIME-RECOVERY'> 'Runtime recovery set' : BootStateRecoverySet =
            recovery.recoverySet {
                doc /* OS and data, plus applicable EFI and TPM state. */
            }
        item <'HL-BOOT-REVIEW-KEY-RECOVERY'> 'Original provider key recovery' : KeyRecoveryMaterial {
            ref part :>> provider = HomelabRuntimeTrust::runtimeTrust.'Key provider / HSM option';
            doc /* Wrapped original key material and separate recovery credentials when applicable. */
        }

        dependency <'HL-BOOT-REVIEW-VERIFY'> 'Requires firmware verification'
            from 'Signed boot components' to 'UEFI trust';
        dependency <'HL-BOOT-REVIEW-ADMIT'> 'Requires an admitted chain'
            from 'OS startup' to 'Signed boot components';
        dependency <'HL-BOOT-REVIEW-SERVICE-VOLUME'> 'Uses enrolled storage when selected'
            from HomelabRuntimeTrust::runtimeTrust::'Service TLS endpoint' to 'Encrypted volume, when enrolled';
        dependency <'HL-BOOT-REVIEW-VOLUME-TPM'> 'Uses the machine-bound enrollment'
            from 'Encrypted volume, when enrolled' to 'Machine TPM, physical or virtual';
        doc /* The review uses symbolic inputs to existing boot, unlock, TLS and recovery
            contracts. No production host, enrolled volume, provider key or result is selected. */
    }

    doc ImplementationProvenance /* Physical hosts: docs/03-deployment/foundation/proxmox/
        step-11-host-security.md. Generic Linux VM provisioning and native inspection:
        tier-0/terraform/modules/vm/main.tf and shared/ansible/roles/guest_boot_security/tasks/.
        The signed Talos NoCloud path and optional enrolled STATE/EPHEMERAL are represented
        by tier-0/terraform/deployments/kubernetes/secure-boot.tf and
        shared/scripts/talos-boot-security.py. These are implementation and probe bindings. */
}
