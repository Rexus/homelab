package HomelabIssuerProductArchitecture {
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabTrustAndEvidenceContracts::DedicatedAuthorityVmExecution;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
    private import HomelabTrustAndEvidenceContracts::PublicCaCertificate;
    private import HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::ProxmoxLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;

    part def OpenXPKIIssuer {
        doc /* Implements the infrastructure issuing authority, including admission, workflow
            state and leaf issuance. The accepted existing issuer key and published objects
            remain scoped separately from this installed service and from guest boot trust. */
    }
    part def IssuerDatabase;
    part def IssuerPublicWebEndpoint {
        doc /* The selected Apache configuration serves the configured public directory under
            its download path, subject to the configured publication-network rules. The source
            folder is separate from the key, original issuer and database folders. Effective host,
            path, access and reader checks remain site evidence. The role selects one colocated
            host for this reference. */
    }
    part def IssuerGuestOperatingSystem specializes ProxmoxLinuxGuestOperatingSystem {
        part openxpki : OpenXPKIIssuer;
        part database : IssuerDatabase;
        part publication : IssuerPublicWebEndpoint;
    }
    part def IssuerVirtualTpmState specializes PlatformBootIntegrity::VirtualTpm {
        doc /* Per-VM state for the fresh reference. This is separate from the host hardware TPM
            and from optional USB or other issuer signing providers. Absence of independent
            enforcement or volume enrollment evidence cannot be treated as a successful boot. */
    }
    item def IssuerGuestBootBoundary specializes PlatformBootIntegrity::GuestBootBoundary {
        ref part guest : LinuxVirtualGuest;
        ref part guestTpm[0..1] : IssuerVirtualTpmState;
    }

    item def ProtectedIssuerArchive specializes HomelabTrustAndEvidenceContracts::RecoveryMaterial {
        doc /* One quiesced, encrypted logical OpenXPKI recovery archive. It retains the
            MariaDB dump and current issuance, revocation and workflow history, immutable
            installed configuration and original package/configuration/schema binding,
            backed-up DataVault configuration, original public identity, signer metadata,
            and software/CLI key files where included by the accepted backend. It does not
            contain a device-internal private key or the SoftHSM2 native token directory. */
    }
    item def OriginalIssuerRecoverySet specializes HomelabTrustAndEvidenceContracts::CompatibleRecoverySet {
        item encryptedApplicationArchive : ProtectedIssuerArchive subsets material;
        item independentControllerAndCustodyInputs : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material {
            doc /* Independently accepted archive digest, expected issuer identity, compatible
                package artifacts, original controller credentials, portal TLS and recovery
                decryption authorization. A recovery set can span independently held inputs.
                Do not copy their payloads into the model, public record or guide. */
        }
        item originalProviderAccess : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material {
            doc /* Require the binding to the same usable signing identity. For a hardware
                path, validate the original accepted device/URI and public-key match without
                exporting the private key. A replacement provider follows the independently
                qualified migration path. A software file key is verified against the same
                issuer identity. Native SoftHSM2 recovery uses the separate stopped full-VM
                path with every data disk. */
        }
    }
    port def ProtectedIssuerArchiveOutput { out item archive[0..1] : ProtectedIssuerArchive; }
    port def ProtectedIssuerArchiveInput { in item archive[0..1] : ProtectedIssuerArchive; }

    part <'HL-ISSUER-PRODUCT-REFERENCE'> 'Infrastructure issuer reference' {
        ref part <'HL-ISSUER-PRODUCT-AUTHORITY'> 'Infrastructure issuing authority' : CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        ref part <'HL-ISSUER-PRODUCT-EXECUTION'> 'Dedicated issuer execution role' : DedicatedAuthorityVmExecution =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance'.execution;
        part <'HL-ISSUER-PRODUCT-VM'> 'ca-1' : TemplateDerivedLinuxGuest {
            ref item :>> sourceTemplate = 'Infrastructure issuer reference'.'Approved Debian 12 amd64 clone source';
            part <'HL-ISSUER-PRODUCT-OS'> 'Debian guest OS' : IssuerGuestOperatingSystem
                :>> PlatformProductArchitecture::LinuxVirtualGuest::linux {
                part <'HL-ISSUER-PRODUCT-QEMU-AGENT'> 'QEMU guest agent'[1] : QemuGuestAgent
                    :>> ProxmoxLinuxGuestOperatingSystem::'QEMU guest agent' {
                    doc /* Stage 2 ca-1 selects the approved Debian derivative with the package
                        added during image preparation. Guest-agent operation needs clone
                        qualification. */
                }
                part <'HL-ISSUER-PRODUCT-OPENXPKI'> 'OpenXPKI' : OpenXPKIIssuer
                    :>> IssuerGuestOperatingSystem::openxpki {
                    port issuerCertificateSupply : PublicTrustObjectOutput {
                        out item objects[0..*] : PublicCaCertificate :>> PublicTrustObjectOutput::objects;
                        doc /* The native CA publication workflow supplies the existing approved
                            issuer certificate. That public certificate was signed by the offline
                            root during a separate ceremony. */
                    }
                    port issuerCrlSupply : PublicTrustObjectOutput {
                        out item objects[0..*] : SignedCertificateRevocationList :>> PublicTrustObjectOutput::objects;
                        doc /* The native CRL workflow supplies the signed issuer CRL for the
                            approved infrastructure issuance identity and its revoked leaves. */
                    }
                }
                part <'HL-ISSUER-PRODUCT-DATABASE'> 'MariaDB' : IssuerDatabase
                    :>> IssuerGuestOperatingSystem::database;
                part <'HL-ISSUER-PRODUCT-PUBLICATION'> 'Apache public-object endpoint' : IssuerPublicWebEndpoint
                    :>> IssuerGuestOperatingSystem::publication;
            }
            part <'HL-ISSUER-PRODUCT-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink
                    :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
            }
            part <'HL-ISSUER-PRODUCT-BOOT-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk
                :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk;
            part <'HL-ISSUER-PRODUCT-DATA-DISK'> 'scsi1 · Issuer data disk' : VirtualGuestDisk {
                doc /* `/srv/openxpki` is the reference data mount. MariaDB uses the same dedicated
                    volume through its separately bound `/var/lib/mysql` runtime path. Storage
                    availability, backup and successful restore require their own qualification. */
            }
            part <'HL-ISSUER-PRODUCT-VTPM'> 'Guest vTPM state' : IssuerVirtualTpmState {
                ref item :>> machine = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
            }
        }
        item <'HL-ISSUER-PRODUCT-TEMPLATE'> 'Approved Debian 12 amd64 clone source' : LinuxScsiTemplate;
        item <'HL-ISSUER-PRODUCT-BOOT-BOUNDARY'> 'Boot boundary for ca-1' : IssuerGuestBootBoundary {
            ref part :>> guest = 'Infrastructure issuer reference'::'ca-1';
            ref part :>> guestTpm = 'Infrastructure issuer reference'::'ca-1'.'Guest vTPM state';
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            doc /* Fresh reference supplies a guest TPM. Secure Boot enforcement and machine-bound
                enrollment remain selected/observed as separate deployment acceptance evidence. */
        }
        ref part <'HL-ISSUER-PRODUCT-ENROLLED-VOLUME'> 'TPM-enrolled issuer volume'[0..1]
            : PlatformBootIntegrity::EnrolledEncryptedVolume {
            ref item :>> machine = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
            ref part :>> enrolledTpm = 'Infrastructure issuer reference'::'ca-1'.'Guest vTPM state';
            doc /* Present only after the site selects and enrolls a volume for machine-bound
                unlock. The fresh VM recipe provides the vTPM but leaves this selection open. */
        }
        item <'HL-ISSUER-PRODUCT-BOOT-ATTEMPT'> 'Signed boot attempt for ca-1' : PlatformBootIntegrity::SignedBootAttempt {
            ref item :>> boundary = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
        }
        ref part <'HL-ISSUER-PRODUCT-NETWORK'> 'Cryptographic services' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services' {
            port guests : GuestNetworkLink :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
        }
        ref part <'HL-ISSUER-PRODUCT-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-ISSUER-PRODUCT-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-ISSUER-PRODUCT-KEYS'> 'Accepted issuer key provider' : HomelabCapabilityArchitecture::KeyProtection =
            HomelabLogicalArchitecture::context.homelab.Trust.'Key protection';
        ref part <'HL-ISSUER-PRODUCT-PUBLIC-ROLE'> 'Public-object publication role'
            : HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication =
                HomelabLogicalArchitecture::context.homelab.Trust.'Trust-object publication';

        connection <'HL-ISSUER-PRODUCT-NETWORK-ATTACHMENT'> 'Attached to cryptographic services network'
            connect 'ca-1'.'VirtIO NIC'.attachment to 'Cryptographic services'.guests;
        dependency <'HL-ISSUER-PRODUCT-CLONE'> 'Derived from selected template'
            from 'ca-1'::'Debian guest OS' to 'Approved Debian 12 amd64 clone source';
        dependency <'HL-ISSUER-PRODUCT-AGENT-IMAGE'> 'Requires agent in approved Debian image'
            from 'ca-1'::'Debian guest OS'::'QEMU guest agent' to 'Approved Debian 12 amd64 clone source';
        dependency <'HL-ISSUER-PRODUCT-AGENT-CHANNEL'> 'Uses enabled Proxmox agent channel'
            from 'ca-1'::'Debian guest OS'::'QEMU guest agent' to 'Proxmox virtual execution';
        dependency <'HL-ISSUER-PRODUCT-VIRTUAL-EXECUTION'> 'Uses virtual execution'
            from 'ca-1' to 'Proxmox virtual execution';
        dependency <'HL-ISSUER-PRODUCT-OS-BACKING'> 'OS disk backing'
            from 'ca-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-ISSUER-PRODUCT-DATA-BACKING'> 'Issuer data disk backing'
            from 'ca-1'::'scsi1 · Issuer data disk' to 'Proxmox local guest disks';
        dependency <'HL-ISSUER-PRODUCT-ORIGINAL-STATE'> 'Retains original issuer and database state'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'ca-1'::'scsi1 · Issuer data disk';
        dependency <'HL-ISSUER-PRODUCT-DATABASE-STATE'> 'Database uses bound data directory'
            from 'ca-1'::'Debian guest OS'::'MariaDB' to 'ca-1'::'scsi1 · Issuer data disk';
        dependency <'HL-ISSUER-PRODUCT-USES-DATABASE'> 'Issuer workflow stores original state'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'ca-1'::'Debian guest OS'::'MariaDB';
        dependency <'HL-ISSUER-PRODUCT-SIGNING-KEY'> 'Uses original issuer signing identity'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'Accepted issuer key provider';
        allocation <'HL-ISSUER-PRODUCT-EXECUTION-ALLOCATION'> allocate 'Dedicated issuer execution role' to 'ca-1';
        allocation <'HL-ISSUER-PRODUCT-AUTHORITY-ALLOCATION'> allocate 'Infrastructure issuing authority'
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        allocation <'HL-ISSUER-PRODUCT-PUBLICATION-ALLOCATION'> allocate 'Public-object publication role'
            to 'ca-1'.'Debian guest OS'.'Apache public-object endpoint';
        flow <'HL-ISSUER-ROUTINE-CA-PUBLICATION'> 'Approved infrastructure issuer certificate' of PublicCaCertificate
            from 'ca-1'.'Debian guest OS'.'OpenXPKI'.issuerCertificateSupply.objects
            to 'Public-object publication role'.submission.objects;
        flow <'HL-ISSUER-ROUTINE-CRL-PUBLICATION'> 'Signed infrastructure issuer CRL' of SignedCertificateRevocationList
            from 'ca-1'.'Debian guest OS'.'OpenXPKI'.issuerCrlSupply.objects
            to 'Public-object publication role'.submission.objects;
        doc RoutinePublicSupply /* Selected OpenXPKI bundle workflows supply public issuer material
            to the existing signed trust-object intake. The current reference uses the configured
            shared public directory. Apache reads that directory under the download route. An
            authorized operator requests CA and CRL publication. The timer requests only the CRL
            workflow after explicit issuer activation. Actual workflow completion, the expected
            source and effective reader policy require inspection. A request to enqueue work does
            not establish publication or freshness. The two transfers contain only public objects.
            Signing keys, HSM or software-provider custody, database state, manual root imports and
            per-request leaf certificate results remain with their existing owners and interfaces. */
        allocation <'HL-ISSUER-PRODUCT-ENROLLMENT-POLICY'>
            allocate HomelabCertificateEnrollment::certificateEnrollment.assess
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        allocation <'HL-ISSUER-PRODUCT-ENROLLMENT-STATE'>
            allocate HomelabCertificateEnrollment::certificateEnrollment.commit
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        dependency <'HL-ISSUER-PRODUCT-ENROLLMENT-OBLIGATION'> 'Issuer assembly qualification'
            from 'Infrastructure issuer reference' to HomelabCertificateEnrollment::certificateEnrollmentBoundary;
        dependency <'HL-ISSUER-PRODUCT-BOOT-OBLIGATION'> 'Applicable boot integrity obligation'
            from 'ca-1' to PlatformBootIntegrity::bootIntegrity;
        dependency <'HL-ISSUER-PRODUCT-BOOT-ASSESSMENT'> 'Planned issuer guest boot assessment'
            from PlatformBootIntegrity::assessBootIntegrity to 'Boot boundary for ca-1';
        action <'HL-ISSUER-PRODUCT-BOOT-QUALIFICATION'> assessIssuerBoot : PlatformBootIntegrity::AssessSignedBoot {
            in item :>> attempt = 'Infrastructure issuer reference'::'Signed boot attempt for ca-1';
        }
        doc Sources /* Selected reference from tier-0/terraform/deployments/foundation/terraform.tfvars.example,
            Debian-qualified issuer guide, and tier-0/ansible/roles/openxpki/tasks/storage.yml. The same VM
            provides the native public-object path. No site-selected physical host, datastore identity,
            provider variant, commissioned Secure Boot or operational result is asserted. Direct USB
            requires the separately selected mapped hardware and matching host placement. */
    }


    part <'HL-ISSUER-RECOVERY-REFERENCE'> 'Original infrastructure issuer recovery' {
        ref part <'HL-ISSUER-REC-SOURCE'> 'Original OpenXPKI writer' : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        ref part <'HL-ISSUER-REC-DATABASE'> 'Original MariaDB history' : IssuerDatabase =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'MariaDB';
        ref part <'HL-ISSUER-REC-DISK'> 'Original scsi1 issuer data disk' : VirtualGuestDisk =
            'Infrastructure issuer reference'.'ca-1'.'scsi1 · Issuer data disk';
        ref part <'HL-ISSUER-REC-KEY'> 'Original issuer signing provider' : HomelabCapabilityArchitecture::KeyProtection =
            'Infrastructure issuer reference'.'Accepted issuer key provider';
        ref part <'HL-ISSUER-REC-CUSTODY'> 'Independent recovery custody' : HomelabLogicalArchitecture::RecoveryCustody =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody';
        ref part <'HL-ISSUER-REC-OFFHOST'> 'Independently accepted recovery copy' : HomelabCapabilityArchitecture::BackupRecovery =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy' {
            port encryptedCapture : ProtectedIssuerArchiveInput;
            port selectedArchive : ProtectedIssuerArchiveOutput;
        }
        ref part <'HL-ISSUER-REC-WRITER'> 'Approved Tier 0 issuer writer' : Parts::Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Approved tier writer';

        item <'HL-ISSUER-REC-COMPATIBLE-SET'> 'Compatible original issuer recovery inputs' : OriginalIssuerRecoverySet;
        part <'HL-ISSUER-REC-CAPTURE'> 'Quiesced issuer capture' {
            port encryptedResult : ProtectedIssuerArchiveOutput;
            doc /* Verify the original installation binding and usable signing identity. Pause
                issuer, portal and CRL writers; take a consistent logical MariaDB dump plus
                the application files. Encrypt for the independently accepted age recipient,
                clear plaintext staging and resume only the unchanged source writer. If
                capture fails, preserve the last accepted off-host copy and quarantine partial
                output. Copy and verify off-host before accepting this candidate. */
        }
        part <'HL-ISSUER-REC-ISOLATED'> 'Isolated clean issuer target' {
            port retainedArchive : ProtectedIssuerArchiveInput;
            doc /* The protected controller validates the expected manifest before transferring
                the verified decrypted set. Refuse a mismatched binding, original certificate or
                signing identity, existing issuer history, and a repeated target attempt. Persist
                the attempt receipt before import and keep all target writers stopped. On failed
                import retain the receipt and use another clean target. */
        }
        action <'HL-ISSUER-REC-ACCEPT'> 'Accept recovered issuer before activation' {
            doc /* Independently compare original fingerprint and token aliases, latest issued
                and revoked serials, public objects and DataVault readability. Confirm the former
                writer is fenced and the approved Tier 0 writer is authorized for the exact accepted
                target. A separate explicit activation can follow. An older copy is eligible only
                if no later authoritative history would be lost. */
        }
        dependency <'HL-ISSUER-REC-CAPTURE-WRITER'> 'Requires writer quiescence'
            from 'Quiesced issuer capture' to 'Original OpenXPKI writer';
        dependency <'HL-ISSUER-REC-CAPTURE-HISTORY'> 'Reads consistent logical history'
            from 'Quiesced issuer capture' to 'Original MariaDB history';
        dependency <'HL-ISSUER-REC-CAPTURE-STATE'> 'Reads bound issuer state'
            from 'Quiesced issuer capture' to 'Original scsi1 issuer data disk';
        flow <'HL-ISSUER-REC-RETAIN'> 'Retain encrypted issuer recovery archive'
            from 'Quiesced issuer capture'.encryptedResult.archive to 'Independently accepted recovery copy'.encryptedCapture.archive;
        flow <'HL-ISSUER-REC-RESTORE-ARCHIVE'> 'Select archive for isolated restore'
            from 'Independently accepted recovery copy'.selectedArchive.archive to 'Isolated clean issuer target'.retainedArchive.archive;
        dependency <'HL-ISSUER-REC-NEEDS-CUSTODY'> 'Requires independent recovery authority'
            from 'Isolated clean issuer target' to 'Independent recovery custody';
        dependency <'HL-ISSUER-REC-NEEDS-KEY'> 'Verifies original provider identity'
            from 'Isolated clean issuer target' to 'Original issuer signing provider';
        dependency <'HL-ISSUER-REC-COMPATIBILITY'> 'Requires the same accepted input set'
            from 'Isolated clean issuer target' to 'Compatible original issuer recovery inputs';
        dependency <'HL-ISSUER-REC-READBACK'> 'Checks recovered inactive target'
            from 'Accept recovered issuer before activation' to 'Isolated clean issuer target';
        dependency <'HL-ISSUER-REC-APPROVED-WRITER'> 'Requires separate acceptance before activation'
            from 'Approved Tier 0 issuer writer' to 'Accept recovered issuer before activation';
        doc Provenance /* Tier 0 openxpki backup, restore-stage, restore, recovery-key and
            activation tasks. The issuer-recovery guide retains the independent backup/custody,
            old-writer fencing and acceptance boundary. Copy, restore and activation are
            different phases. Public CA/CRL distribution and offline ORCA archive remain
            independent. Neither provider migration nor recovery performance is implied. */
    }

    dependency <'HL-ISSUER-REC-PRODUCT-ROUTE'> 'Requires original-state recovery'
        from 'Infrastructure issuer reference' to 'Original infrastructure issuer recovery';
    verification def <'HL-VC-ISSUER-ORIGINAL-RECOVERY'> assessOriginalIssuerRecovery {
        subject recovery : Parts::Part = 'Original infrastructure issuer recovery';
        objective { doc /* Check the same original online issuer, history and accepted writer. */ }
        doc Method /* Planned. Follow the isolated capture and clean restore procedure with
            the selected original provider. Exercise wrong manifest, mismatched binding and
            signing identity, existing history and partial import. Check no import on early
            refusal and preserve the attempt receipt after import starts. Independently
            inspect recovered issuance, revocation, state and DataVault, and permission to
            resume exactly one writer. Keep applicable recovery bounds and live acceptance
            separate from workflow fixtures. No backup or restoration result is claimed. */
    }
    dependency <'HL-ISSUER-REC-COMPATIBLE-CASE'> 'Refines compatible recovery set checks'
        from assessOriginalIssuerRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-ISSUER-REC-TIER0-CASE'> 'Feeds the affected Tier 0 recovery assessment'
        from HomelabRecoveryVerificationCases::assessTier0Recovery to assessOriginalIssuerRecovery;

    verification def <'HL-VC-ISSUER-PORTAL-VERIFIER-INPUTS'> assessReferencePortalVerifierInputs {
        subject issuer : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        objective { doc /* Assess the reference issuer's approved local requester and approver
            configuration without retaining any password or encoded password verifier. */ }
        doc Method /* Planned. Inspect the no-log account gate in the selected OpenXPKI bundle
            builder and the effective issuer configuration. With disposable inputs, assess
            separate approved requester/approver identities and refusal of a digest without the
            required Argon2id encoding marker before immutable bundle creation. The existing
            native bundle fixture demonstrates an accepted encoded input with its own disposable
            parameters, which does not establish a deployed parameter profile or independence. */
        doc Acceptance /* Record sanitized results only. Distinguish the existing prefix check
            from successful parsing and effective portal verification under the independently
            accepted account policy. Determine actual salts and work factors only in the approved
            private verification context, without introducing model constants or claiming they
            have been checked. No credentials, hash values or results are recorded. */
    }
    dependency <'HL-ISSUER-PORTAL-VERIFIER-COMPONENT'> 'Checks reference OpenXPKI portal inputs'
        from assessReferencePortalVerifierInputs to 'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'OpenXPKI';
}
