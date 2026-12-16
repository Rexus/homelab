package HomelabOfflineCertificateAuthority {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabTrustAndEvidenceContracts::PublicCaCertificate;
    private import HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
    private import HomelabTrustAndEvidenceContracts::SignedPublicTrustObject;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectInput;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication;
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabCapabilityArchitecture::DirectoryAuthority;
    private import HomelabLogicalArchitecture::RecoveryCustody;

    doc /* Selected reference external-signing profile from the November 27 trust hierarchy and
        signing exchange, reconciled with stage-02-trust/procedures/offline-root.md (second visit),
        stage-02-trust/procedures/issuer.md and stage-05-identity/procedures/freeipa.md. Native
        clca and tier-0/scripts/offline-root.sh operate the offline root. OpenXPKI Community
        owns infrastructure certificates. FreeIPA retains a distinct identity CA and CA
        replication. An already accepted identity authority is a documented alternative.
        No new identity, initialized authority, successful ceremony or tested site is asserted. */

    enum def SubordinateIssuerRoute {
        enum infrastructure;
        enum identity;
    }

    item def SubordinateCaRequest {
        attribute requestedSubject : String;
        attribute publicKeyFingerprint : String;
        doc /* Public CSR from the selected subordinate. Its private key stays with that issuer.
            This request is for one subordinate CA, not an ordinary leaf enrollment. */
    }
    item def SubordinateCeremonyApproval {
        attribute approvedIssuer : SubordinateIssuerRoute;
        attribute approvedSubject : String;
        attribute approvedKeyFingerprint : String;
        attribute expectedRootFingerprint : String;
        attribute independentlyRecorded : Boolean;
        doc /* A separate, attributable approval of issuing scope, exact subject, key and original root.
            The protected controller checks the request. Only the public CSR travels on the
            public transfer medium; the authorized custodian checks the trusted approval record. */
    }
    item def OriginalRootReadiness {
        attribute rootFingerprint : String;
        attribute originalStateAvailable : Boolean;
        attribute noIncompleteOperation : Boolean;
        attribute csrSignatureVerified : Boolean;
        attribute requestNotPreviouslySigned : Boolean;
        doc /* Observed ceremony checks under custody of the original root. A missing or
            unavailable check leaves signing unauthorized. Do not create a replacement root. */
    }
    item def SubordinateCaCertificate :> PublicCaCertificate {
        attribute fingerprint : String;
        attribute certifiedSubject : String;
        attribute publicKeyFingerprint : String;
        doc /* The signed subordinate certificate for this issuer and approved key. Qualify
            the expected CA:true, pathlen:0 and chain under the original root before installation. */
    }
    item def OriginalRootCertificate :> PublicCaCertificate {
        attribute fingerprint : String;
    }
    item def PublicCeremonyReturn {
        item subordinate : SubordinateCaCertificate;
        item rootCertificate : OriginalRootCertificate;
        item rootRevocations[0..1] : SignedCertificateRevocationList;
        doc /* Public material only. Return issuer.pem and matching root objects to the approved
            controller; root CRL refresh can be a separate controlled operation. Neither backup
            media, the original keys, passphrases nor CA databases are public transfer material. */
    }

    action def CommitApprovedSubordinate {
        in item request : SubordinateCaRequest;
        in attribute rootFingerprint : String;
        out item result : PublicCeremonyReturn;
        bind result.subordinate.certifiedSubject = request.requestedSubject;
        bind result.subordinate.publicKeyFingerprint = request.publicKeyFingerprint;
        bind result.rootCertificate.fingerprint = rootFingerprint;
        doc /* Sign using the retained original root identity and keep the original ceremony
            history. Return the resulting public certificate and root objects after checking
            CA constraints, approved key and chain. Specific operator and tool checks remain
            with the procedure. This model does not assert a real signing result. */
    }
    action def AuthorizeSubordinateSigning {
        in attribute selectedIssuer : SubordinateIssuerRoute;
        in item request : SubordinateCaRequest;
        in item approval : SubordinateCeremonyApproval;
        in item readiness : OriginalRootReadiness;
        out item result[0..1] : PublicCeremonyReturn =
            if permitted ? sign.result else null;
        attribute permitted : Boolean =
            approval.independentlyRecorded
            and approval.approvedIssuer == selectedIssuer
            and readiness.originalStateAvailable
            and readiness.noIncompleteOperation
            and readiness.csrSignatureVerified
            and readiness.requestNotPreviouslySigned
            and approval.expectedRootFingerprint == readiness.rootFingerprint
            and approval.approvedSubject == request.requestedSubject
            and approval.approvedKeyFingerprint == request.publicKeyFingerprint;
        action sign : CommitApprovedSubordinate {
            in item :>> request = AuthorizeSubordinateSigning::request;
            in attribute :>> rootFingerprint = AuthorizeSubordinateSigning::readiness.rootFingerprint;
        }
        action stop {
            doc /* Stop without returning an approved CA certificate. Investigate uncertain
                history in the original custody scope before another signing attempt. */
        }
        first start;
        then decide;
        if permitted then sign;
        else stop;
    }

    item def ReturnedChainAssessment {
        ref item assessedReturn : PublicCeremonyReturn;
        attribute assessedIssuer : SubordinateIssuerRoute;
        attribute originalTrustAnchorVerified : Boolean;
        attribute signatureAndCaConstraintsVerified : Boolean;
        doc /* Findings from the selected recipient's own accepted trust record and verifier.
            A received root certificate alone does not establish that root's trust. */
    }
    action def InstallApprovedSubordinateChain {
        in item publicResult : PublicCeremonyReturn;
        out attribute installed : Boolean;
        doc /* Install the approved chain into the selected requesting issuer scope.
            FreeIPA completes its own CA installation and replication path; this step
            does not configure or administer the sibling issuer. */
    }
    action def VerifyRelyingPartyTrust {
        in item publicResult : PublicCeremonyReturn;
        in attribute expectedRootFingerprint : String;
        out attribute verified : Boolean;
        doc /* Independently accept the root fingerprint and trust anchor, observe the
            prescribed public certificate and signed CRL publication, and verify signature,
            expected identity and freshness. A published certificate alone is not trust. */
    }
    action def AcceptReturnedSubordinateChain {
        in attribute selectedIssuer : SubordinateIssuerRoute;
        in item publicResult[0..1] : PublicCeremonyReturn;
        in item approval : SubordinateCeremonyApproval;
        in item assessment[0..1] : ReturnedChainAssessment;
        out attribute accepted : Boolean =
            if exactChainVerified ? (if install.installed ? inspectTrust.verified else false) else false;
        out item acceptedPublicResult[0..1] : PublicCeremonyReturn =
            if accepted ? publicResult else null;
        attribute exactChainVerified : Boolean =
            if publicResult === null or assessment === null ? false else (
                approval.independentlyRecorded
                and approval.approvedIssuer == selectedIssuer
                and assessment.assessedIssuer == selectedIssuer
                and assessment.assessedReturn === publicResult
                and assessment.originalTrustAnchorVerified
                and assessment.signatureAndCaConstraintsVerified
                and publicResult.rootCertificate.fingerprint == approval.expectedRootFingerprint
                and publicResult.subordinate.certifiedSubject == approval.approvedSubject
                and publicResult.subordinate.publicKeyFingerprint == approval.approvedKeyFingerprint
            );
        action install : InstallApprovedSubordinateChain {
            in item :>> publicResult = AcceptReturnedSubordinateChain::publicResult;
        }
        action inspectTrust : VerifyRelyingPartyTrust {
            in item :>> publicResult = AcceptReturnedSubordinateChain::publicResult;
            in attribute :>> expectedRootFingerprint =
                AcceptReturnedSubordinateChain::approval.expectedRootFingerprint;
        }
        action withhold {
            doc /* No successful chain acceptance. Preserve the existing authority and
                independently verify any uncertain installed state. */
        }
        first start;
        then decide;
        if exactChainVerified then install;
        else refused;
        first install;
        then decide;
        if install.installed then inspectTrust;
        else refused;
        merge refused;
        then withhold;
    }

    port def RequestOutput { out item csr : SubordinateCaRequest; }
    port def RequestInput { in item csr : SubordinateCaRequest; }
    port def ReturnOutput { out item publicResult[0..1] : PublicCeremonyReturn; }
    port def ReturnInput { in item publicResult[0..1] : PublicCeremonyReturn; }

    part def CeremonyCustodian {
        doc /* Authorized human role for the manual transfers. The attributable approval record
            is independently checked under custody and travels separately from the public objects.
            No automated authorization or separate staffed position is assumed. */
    }

    part <'HL-OFFLINE-CA-CEREMONY'> ceremony {
        attribute selectedIssuer : SubordinateIssuerRoute;
        ref part <'HL-CA-CEREMONY-INFRASTRUCTURE'> 'OpenXPKI infrastructure issuer' : CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance' {
            port request : RequestOutput;
            port signedChain : ReturnInput {
                in item publicResult[0..1] : PublicCeremonyReturn :>> ReturnInput::publicResult =
                    ceremony::'Ceremony custodian'.infrastructureResult.publicResult;
            }
            port publicObjects : PublicTrustObjectOutput :>> CertificateIssuance::publicObjects;
            doc /* OpenXPKI reference issuer. Its dedicated runtime, key and certificate
                history are separate from the directory CA and from the offline root. */
        }
        ref part <'HL-CA-CEREMONY-IDENTITY'> 'FreeIPA directory authority' : DirectoryAuthority =
            HomelabLogicalArchitecture::context.homelab.Identity.Directory {
            port request : RequestOutput;
            port signedChain : ReturnInput {
                in item publicResult[0..1] : PublicCeremonyReturn :>> ReturnInput::publicResult =
                    ceremony::'Ceremony custodian'.identityResult.publicResult;
            }
            doc /* FreeIPA identity CA. The external-signing path pauses after the primary
                CSR, completes after approved chain acceptance, then qualifies the CA replica.
                The replica shares this CA identity; it is not another signed subordinate. */
        }
        ref part <'HL-CA-CEREMONY-CUSTODIAN'> 'Ceremony custodian' : CeremonyCustodian {
            port infrastructureRequest : RequestInput {
                in item csr : SubordinateCaRequest :>> RequestInput::csr =
                    ceremony::'OpenXPKI infrastructure issuer'.request.csr;
            }
            port identityRequest : RequestInput {
                in item csr : SubordinateCaRequest :>> RequestInput::csr =
                    ceremony::'FreeIPA directory authority'.request.csr;
            }
            port offlineRequest : RequestOutput {
                out item csr : SubordinateCaRequest :>> RequestOutput::csr =
                    if ceremony::selectedIssuer == SubordinateIssuerRoute::infrastructure
                    ? 'Ceremony custodian'::infrastructureRequest.csr else 'Ceremony custodian'::identityRequest.csr;
            }
            port offlineReturn : ReturnInput {
                in item publicResult[0..1] : PublicCeremonyReturn :>> ReturnInput::publicResult =
                    ceremony::'Offline root CA (ORCA)'.returnedObjects.publicResult;
            }
            port infrastructureResult : ReturnOutput {
                out item publicResult[0..1] : PublicCeremonyReturn :>> ReturnOutput::publicResult =
                    if ceremony::selectedIssuer == SubordinateIssuerRoute::infrastructure
                    ? 'Ceremony custodian'::offlineReturn.publicResult else null;
            }
            port identityResult : ReturnOutput {
                out item publicResult[0..1] : PublicCeremonyReturn :>> ReturnOutput::publicResult =
                    if ceremony::selectedIssuer == SubordinateIssuerRoute::identity
                    ? 'Ceremony custodian'::offlineReturn.publicResult else null;
            }
            port publicRootObjects : PublicTrustObjectOutput {
                out item objects[0..*] : SignedPublicTrustObject :>> PublicTrustObjectOutput::objects;
            }
            doc /* Authorized human-mediated exchange through the protected controller and
                public transfer media. Independent approval and offline signing checks apply
                even when one person holds multiple authorized responsibilities. */
        }
        ref part <'HL-CA-CEREMONY-ROOT'> 'Offline root CA (ORCA)' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody' {
            port receivedRequest : RequestInput {
                in item csr : SubordinateCaRequest :>> RequestInput::csr =
                    ceremony::'Ceremony custodian'.offlineRequest.csr;
            }
            port returnedObjects : ReturnOutput {
                out item publicResult[0..1] : PublicCeremonyReturn :>> ReturnOutput::publicResult =
                    ceremony::signSubordinate.result;
            }
            doc /* ORCA retains the original signing identity and CA history in separate
                custody. Manual material exchange only. Protected backup media stays separate. */
        }
        ref part <'HL-CA-CEREMONY-PUBLICATION'> 'Public-object endpoint' : PublicTrustObjectPublication =
            HomelabLogicalArchitecture::context.homelab.Trust.'Trust-object publication' {
            port submission : PublicTrustObjectInput :>> PublicTrustObjectPublication::submission {
                in item objects[0..*] : SignedPublicTrustObject :>> PublicTrustObjectInput::objects;
            }
        }

        flow <'HL-CA-CEREMONY-INFRASTRUCTURE-CSR'> 'Infrastructure CSR'
            from 'OpenXPKI infrastructure issuer'.request.csr to 'Ceremony custodian'.infrastructureRequest.csr;
        flow <'HL-CA-CEREMONY-IDENTITY-CSR'> 'Identity CA CSR'
            from 'FreeIPA directory authority'.request.csr to 'Ceremony custodian'.identityRequest.csr;
        flow <'HL-CA-CEREMONY-OFFLINE-CSR'> 'Manual transfer of public CSR'
            from 'Ceremony custodian'.offlineRequest.csr to 'Offline root CA (ORCA)'.receivedRequest.csr;
        flow <'HL-CA-CEREMONY-OFFLINE-RETURN'> 'Manual signed-object return'
            from 'Offline root CA (ORCA)'.returnedObjects.publicResult to 'Ceremony custodian'.offlineReturn.publicResult;
        flow <'HL-CA-CEREMONY-INFRASTRUCTURE-RETURN'> 'Approved infrastructure chain'
            from 'Ceremony custodian'.infrastructureResult.publicResult to 'OpenXPKI infrastructure issuer'.signedChain.publicResult;
        flow <'HL-CA-CEREMONY-IDENTITY-RETURN'> 'Approved identity CA chain'
            from 'Ceremony custodian'.identityResult.publicResult to 'FreeIPA directory authority'.signedChain.publicResult;
        flow <'HL-CA-CEREMONY-ROOT-PUBLICATION'> 'Public root certificate and CRL'
            from 'Ceremony custodian'.publicRootObjects.objects to 'Public-object endpoint'.submission.objects;
        flow <'HL-CA-CEREMONY-ISSUER-PUBLICATION'> 'Infrastructure issuer certificate and CRL'
            from 'OpenXPKI infrastructure issuer'.publicObjects.objects to 'Public-object endpoint'.submission.objects;
        action <'HL-FN-OFFLINE-CA-SIGNING'> signSubordinate : AuthorizeSubordinateSigning {
            in attribute :>> selectedIssuer = ceremony::selectedIssuer;
            in item :>> request = ceremony::'Offline root CA (ORCA)'.receivedRequest.csr;
        }
        action <'HL-FN-ACCEPT-CA-CEREMONY-RETURN'> acceptReturnedChain : AcceptReturnedSubordinateChain {
            in attribute :>> selectedIssuer = ceremony::selectedIssuer;
            in item publicResult[0..1] : PublicCeremonyReturn :>> AcceptReturnedSubordinateChain::publicResult =
                if ceremony::selectedIssuer == SubordinateIssuerRoute::infrastructure
                ? ceremony::'OpenXPKI infrastructure issuer'.signedChain.publicResult
                else ceremony::'FreeIPA directory authority'.signedChain.publicResult;
            in item :>> approval = ceremony::signSubordinate.approval;
        }
        flow <'HL-CA-AUTHORIZED-RESULT-TO-INSTALL'> 'Authorized result for chain acceptance'
            from signSubordinate.result to acceptReturnedChain.publicResult;
        succession <'HL-CA-SIGN-BEFORE-CHAIN-ACCEPTANCE'> 'Sign before chain acceptance'
            first signSubordinate then acceptReturnedChain;

        doc /* Flow arrows are directed material handoffs. They neither introduce networking to
            the offline root nor merge the co-locatable publication and issuer authorities.
            Each selected issuer accepts only its approved chain; these branches are independent
            ceremony instances. Consult the guide for order, relying-party trust anchor acceptance,
            separate CRL renewal and verification, or a separately held recovery set. */
    }

    allocation <'HL-ALLOC-OFFLINE-CA-SIGNING'> allocate ceremony.signSubordinate
        to HomelabLogicalArchitecture::context.homelab.'Offline custody';

    verification def <'HL-VC-OFFLINE-CA-CEREMONY'> assessSubordinateCeremony {
        subject exchange = ceremony;
        objective {
            doc /* Planned inspection of signed returns, provenance and separate authority
                boundaries under the selected ceremony and recovery procedures. */
        }
        doc /* Observe each selected issuer's exact public CSR and its recorded approval under the
            independently accepted original root. Check subject, public-key match, CA constraints,
            chain, distinct private custody, and installed result. Check wrong identity or key,
            invalid CSR, incomplete history and repeated request cases in an authorized isolated
            fixture. Exercise a refused request, approval for the sibling issuer, a return sent to
            that sibling, and assessment of a different return or root fingerprint. Require no
            approved chain installation on those paths. Verify that only allowed public objects cross the manual handoffs. Preserve
            the independently qualified trust and recovery boundaries. No evidence result claimed. */
    }

    item def WorkingVolumeUnlockAuthority {
        doc /* Authority to open the selected encrypted working volume at its local console.
            No unlock secret is present in the model or sent outside the ceremony. */
    }
    item def RootSigningKeyAuthority {
        doc /* Separately controlled authorization to use the original encrypted CA key.
            An open working volume grants no signing authority. */
    }
    item def ArchiveRecoveryAuthority {
        doc /* Authority to decrypt a selected retained archive using independently held
            recovery material. Restoring the encrypted key grants no signing authority. */
    }
    item def EncryptedOriginalCaState :> HomelabTrustAndEvidenceContracts::RecoveryMaterial {
        doc /* Complete encrypted copy of original CA state: still-encrypted root key,
            configuration and policy, CA database, counters, CRL and ceremony history.
            Its compatible original tools and recovery authority are retained separately. */
    }
    port def RetainedCaArchiveOutput { out item archive : EncryptedOriginalCaState; }
    port def RetainedCaArchiveInput { in item archive : EncryptedOriginalCaState; }

    part <'HL-ORCA-CUSTODY-DESIGN'> 'ORCA original-state custody' {
        ref item <'HL-ORCA-CUSTODY-UNLOCK-AUTHORITY'> 'Working volume unlock authority'
            : WorkingVolumeUnlockAuthority {
            doc /* LUKS2 passphrase or optional FIDO2 key with PIN and touch. Passphrase fallback remains available. */
        }
        ref item <'HL-ORCA-CUSTODY-SIGN-AUTHORITY'> 'Separate root-key authority'
            : RootSigningKeyAuthority {
            doc /* Separate root PEM passphrase at the local clca/OpenSSL prompt. */
        }
        ref item <'HL-ORCA-CUSTODY-RESTORE-AUTHORITY'> 'Independent archive recovery authority'
            : ArchiveRecoveryAuthority {
            doc /* Private age identity held separately from the archive and working volume. */
        }
        part <'HL-ORCA-CUSTODY-CONSOLE'> 'Local ceremony console' {
            action openWorkingVolume {
                in item authorization : WorkingVolumeUnlockAuthority =
                    'ORCA original-state custody'::'Working volume unlock authority';
                doc /* Verify the original selected volume and open it only in an
                    accepted offline ceremony environment. */
            }
        }
        part <'HL-ORCA-CUSTODY-WORKING'> 'Encrypted working volume' {
            item <'HL-ORCA-CUSTODY-ROOT-KEY'> 'Original encrypted root key' {
                doc /* Original encrypted PEM retained on the mounted working volume. */
            }
            doc /* The working volume holds original CA policy, state, counters,
                history and compatible local tools on its own physical medium. */
        }
        part <'HL-ORCA-CUSTODY-SIGNER'> 'Local root signing tools' {
            ref item keyAuthority : RootSigningKeyAuthority =
                'ORCA original-state custody'::'Separate root-key authority';
            doc /* Native clca/OpenSSL realizes approved subordinate signing and root CRL
                refresh. Only permitted public signed objects leave through the public
                transfer route. No controller or relying service can use the private key. */
        }
        part <'HL-ORCA-CUSTODY-BACKUP'> 'Independent backup media' {
            ref item completeArchive : EncryptedOriginalCaState;
            port retained : RetainedCaArchiveOutput {
                out item archive : EncryptedOriginalCaState :>> RetainedCaArchiveOutput::archive =
                    'ORCA original-state custody'::'Independent backup media'.completeArchive;
            }
            doc /* Current complete age archive on independent backup media. The
                original working, public transfer and backup paths must resolve to
                three distinct physical media, including through any host mapping. */
        }
        part <'HL-ORCA-CUSTODY-RESTORE'> 'Isolated offline restore workspace' {
            port archiveInput : RetainedCaArchiveInput;
            action restoreOriginalState {
                in item authority : ArchiveRecoveryAuthority =
                    'ORCA original-state custody'::'Independent archive recovery authority';
                in item archive : EncryptedOriginalCaState =
                    'ORCA original-state custody'::'Isolated offline restore workspace'.archiveInput.archive;
                doc /* Select the accepted archive and verify its recorded integrity.
                    Recover only to empty encrypted storage on a separate offline computer. */
            }
        }
        part <'HL-ORCA-CUSTODY-RECOVERED'> 'Separate encrypted restore volume' {
            doc /* A rehearsal validates the recovered original identity and history using
                the original pinned kit and root passphrase, without publishing its return.
                An approved change of authority requires validation, a fresh retained backup
                and retirement of the former writer. */
        }
        part <'HL-ORCA-CUSTODY-PROXMOX-SESSION'> 'Optional orca-1 ISO session'[0..1] {
            ref part execution : PlatformProductArchitecture::ProxmoxVirtualization =
                PlatformProductArchitecture::virtualization;
            doc /* The reference Proxmox profile uses a console-only live ISO, no guest
                NIC, persistent VM disk, CloudInit or guest agent. Attach only qualified
                exact USB mappings. It relies on accepted hypervisor control and is an
                option alongside the physically disconnected workstation. No host,
                device mapping or successful commissioning is asserted. */
        }
        dependency <'HL-ORCA-USES-DISK-AUTHORITY'> 'Requires local unlock authority'
            from 'Local ceremony console' to 'Working volume unlock authority';
        dependency <'HL-ORCA-OPENS-WORKING-VOLUME'> 'Opens original working volume'
            from 'Local ceremony console' to 'Encrypted working volume';
        dependency <'HL-ORCA-USES-ROOT-AUTHORITY'> 'Requires separate root-key authority'
            from 'Local root signing tools' to 'Separate root-key authority';
        dependency <'HL-ORCA-USES-ORIGINAL-ROOT-KEY'> 'Uses original encrypted root key'
            from 'Local root signing tools' to 'Encrypted working volume'::'Original encrypted root key';
        dependency <'HL-ORCA-USES-RECOVERY-AUTHORITY'> 'Requires independent recovery authority'
            from 'Isolated offline restore workspace' to 'Independent archive recovery authority';
        flow <'HL-ORCA-IMPORTS-COMPLETE-ARCHIVE'> 'Reads selected encrypted archive'
            from 'Independent backup media'.retained.archive
            to 'Isolated offline restore workspace'.archiveInput.archive;
        dependency <'HL-ORCA-RESTORES-ON-SEPARATE-VOLUME'> 'Restores to separate encrypted storage'
            from 'Isolated offline restore workspace' to 'Separate encrypted restore volume';
        dependency <'HL-ORCA-OPTIONAL-CONSOLE-SESSION'> 'Optional trusted hypervisor realization'
            from 'Local ceremony console' to 'Optional orca-1 ISO session';
        doc /* Three independent local authorizations protect different operations. Credential
            arrows in the view represent dependency, not copying a credential. The only material
            flow drawn here is the encrypted archive read within the isolated restore boundary. Only the
            public age recipient may enter the public kit. */
    }
    dependency <'HL-ORCA-CUSTODY-DETAIL'> 'Original state and recovery custody'
        from ceremony::'Offline root CA (ORCA)' to 'ORCA original-state custody';
    dependency <'HL-ORCA-ORIGINAL-SIGNER'> 'Uses the selected offline signing tools'
        from ceremony::signSubordinate to 'ORCA original-state custody'::'Local root signing tools';

    verification def <'HL-VC-ORCA-ORIGINAL-STATE'> assessOrcaOriginalStateRecovery {
        subject custody = 'ORCA original-state custody';
        objective {
            doc /* Planned verification of independent custody, refusal boundaries and
                restoration of the original offline root identity and state. */
        }
        doc /* Exercise retained passphrase unlock and, where selected, FIDO2 PIN/touch and
            passphrase fallback on qualified disposable media. Refuse shared physical
            backing, absent required approval, wrong separate credentials and wrong or
            incomplete archive. On the isolated copy check the retained fingerprint,
            original policy/history and counters, compatible original tools, and verifiable
            CRL generation using the original root passphrase. Leave rehearsal results
            unpublished and permit only one authoritative root writer. Record separately
            the native fixture result and actual device/custodian acceptance. */
    }
    dependency <'HL-ORCA-COMPATIBLE-SET-CRITERIA'> 'Uses the compatible recovery-set criteria'
        from assessOrcaOriginalStateRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-ORCA-PUBLIC-BOUNDARY-CRITERIA'> 'Uses the existing ceremony boundary criteria'
        from assessOrcaOriginalStateRecovery to assessSubordinateCeremony;

    item def RootMaintenanceReadiness {
        ref item openedWith : WorkingVolumeUnlockAuthority;
        ref item signingAuthority : RootSigningKeyAuthority;
        attribute approvedLocalSession : Boolean;
        attribute retainedRootAndPolicyVerified : Boolean;
        attribute separateWritableMediaVerified : Boolean;
        attribute noIncompleteOperation : Boolean;
        attribute verifiedClockAndRootValidity : Boolean;
        attribute allowedLocalShutdownCommand : Boolean;
        doc /* Observations of the accepted image and console, original state, approved
            independent media and selected CRL lifetime. Opening the volume confers
            no permission to sign. No secret value is an input to this model. */
    }
    item def RootCrlRenewalObservation {
        item crl : SignedCertificateRevocationList;
        attribute expectedRootSignatureVerified : Boolean;
        attribute currentAtVerifiedClock : Boolean;
        doc /* This observes a local candidate. Even a fresh signed file may precede
            the encrypted backup and completion receipt. */
    }
    item def PublicRootMaintenanceReceipt {
        ref item candidate : SignedCertificateRevocationList;
        doc /* Public correlation record for the original root, matching CRL and encrypted
            archive checksums, and CRL dates. Publication is pending. The receipt is not a
            signature, a durable online logging receipt or a successful restoration result. */
    }
    item def RootMaintenanceCompletion {
        item publicReceipt : PublicRootMaintenanceReceipt;
        ref item acceptedBackup : EncryptedOriginalCaState;
        attribute checksumsAndRequiredCopiesVerified : Boolean;
        attribute historyBackupAndTransferSynced : Boolean;
        doc /* Local completion context. Only the public receipt leaves with the approved
            CRL. The archive and its private original state remain in their separate custody. */
    }

    action def RenewAndVerifyOriginalRootCrl {
        in item readiness : RootMaintenanceReadiness;
        out item observation[0..1] : RootCrlRenewalObservation;
        doc /* Invoke retained clca under the distinct local signing authority. Keep its
            original counters and operation records. Require a positive signature verdict
            from the original root and a current lastUpdate/nextUpdate interval. */
    }
    action def BackUpOriginalStateAfterRootRenewal {
        in item renewed : RootCrlRenewalObservation;
        out item acceptedArchive[0..1] : EncryptedOriginalCaState;
        doc /* Back up the current original root state and CRL history. Verify required
            archive membership, encrypt for the approved backup custodian and sync the
            copy on independent media. Decryption and restore need a separate rehearsal. */
    }
    action def RecordRootMaintenanceCompletion {
        in item renewed : RootCrlRenewalObservation;
        in item backup : EncryptedOriginalCaState;
        out item record[0..1] : RootMaintenanceCompletion;
        doc /* Write the public receipt and retain matching copies with custody history
            and the backup. Verify matching CRL/archive checksums and sync each required
            medium before making the public handoff available. */
    }
    action def MaintainOriginalRoot {
        in item readiness : RootMaintenanceReadiness;
        in attribute explicitLocalPowerOff : Boolean;
        out item releasedCrl[0..1] : SignedCertificateRevocationList =
            if handoffReady ? renew.observation.crl else null;
        out item completionReceipt[0..1] : PublicRootMaintenanceReceipt =
            if handoffReady ? recordCompletion.record.publicReceipt else null;
        attribute locallyAdmitted : Boolean = readiness.approvedLocalSession
            and readiness.retainedRootAndPolicyVerified and readiness.separateWritableMediaVerified
            and readiness.noIncompleteOperation and readiness.verifiedClockAndRootValidity
            and (not explicitLocalPowerOff or readiness.allowedLocalShutdownCommand);
        attribute crlVerified : Boolean = if renew.observation === null ? false else (
            renew.observation.expectedRootSignatureVerified and renew.observation.currentAtVerifiedClock
        );
        attribute archiveCompleted : Boolean = not (backup.acceptedArchive === null);
        attribute handoffReady : Boolean = if recordCompletion.record === null ? false else (
            locallyAdmitted and crlVerified and archiveCompleted
            and recordCompletion.record.publicReceipt.candidate === renew.observation.crl
            and recordCompletion.record.acceptedBackup === backup.acceptedArchive
            and recordCompletion.record.checksumsAndRequiredCopiesVerified
            and recordCompletion.record.historyBackupAndTransferSynced
        );

        action renew : RenewAndVerifyOriginalRootCrl {
            in item :>> readiness = MaintainOriginalRoot::readiness;
        }
        action backup : BackUpOriginalStateAfterRootRenewal {
            in item :>> renewed = MaintainOriginalRoot::renew.observation;
        }
        action recordCompletion : RecordRootMaintenanceCompletion {
            in item :>> renewed = MaintainOriginalRoot::renew.observation;
            in item :>> backup = MaintainOriginalRoot::backup.acceptedArchive;
        }
        action releaseForManualHandoff {
            doc /* Make the matching public CRL and receipt available to the authorized
                connected custodian. This does not publish to the online endpoint. */
        }
        action recheckOfflineForShutdown {
            out attribute offlineStillVerified : Boolean;
            doc /* Recheck the offline boundary immediately before the optional power request.
                Failure prevents the power request and requires review. It does not roll back
                the CRL, backup or receipt already written on local media. */
        }
        action requestLocalShutdown {
            doc /* Request local systemd shutdown only after successful completion, explicit
                request and a final offline check. This request is not an observed power-off. */
        }
        action stopForDiagnosis {
            doc /* Withhold the authorized public pair and never request shutdown. Preserve
                the local history, any partial effects and operation diagnostics. Candidate
                bytes may already exist on local transfer media after renewal; their presence
                does not authorize connected transfer or publication. Do not retry blindly. */
        }
        first start;
        then decide;
        if locallyAdmitted then renew;
        else refused;
        first renew;
        then decide;
        if crlVerified then backup;
        else refused;
        first backup;
        then decide;
        if archiveCompleted then recordCompletion;
        else refused;
        first recordCompletion;
        then decide;
        if handoffReady then releaseForManualHandoff;
        else refused;
        first releaseForManualHandoff;
        then decide;
        if explicitLocalPowerOff then recheckOfflineForShutdown;
        else completed;
        first recheckOfflineForShutdown;
        then decide;
        if recheckOfflineForShutdown.offlineStillVerified then requestLocalShutdown;
        else shutdownWithheld;
        first requestLocalShutdown;
        then completed;
        merge refused;
        then stopForDiagnosis;
        action shutdownWithheld {
            doc /* Stop without requesting power off. Preserve the completed local files
                and diagnose the final offline check before relying on any transfer. */
        }
        merge completed;
        then done;
    }

    action def ApproveConnectedRootCrlHandoff {
        in item candidate[0..1] : SignedCertificateRevocationList;
        in item receipt[0..1] : PublicRootMaintenanceReceipt;
        in attribute separatelyAuthorizedCustodian : Boolean;
        in attribute expectedRootSignatureAndFreshnessVerified : Boolean;
        out item acceptedCrl[0..1] : SignedCertificateRevocationList =
            if candidate === null or receipt === null ? null else (
                if separatelyAuthorizedCustodian and expectedRootSignatureAndFreshnessVerified
                    and receipt.candidate === candidate ? candidate else null
            );
        doc /* Accept the exact completed public pair from the manual transfer before copying
            its approved CRL to the existing public endpoint. The intended consumer verifies
            publication and expiry independently. There is no network route to ORCA. */
    }

    part <'HL-ORCA-MAINTENANCE'> 'Offline root maintenance' {
        action <'HL-ACT-ORCA-MAINTAIN'> maintain : MaintainOriginalRoot;
        bind maintain.readiness.openedWith = 'ORCA original-state custody'.'Working volume unlock authority';
        bind maintain.readiness.signingAuthority = 'ORCA original-state custody'.'Separate root-key authority';
        action <'HL-ACT-ORCA-ACCEPT-CRL-HANDOFF'> authorizePublicSubmission : ApproveConnectedRootCrlHandoff {
            in item :>> candidate = 'Offline root maintenance'::maintain.releasedCrl;
            in item :>> receipt = 'Offline root maintenance'::maintain.completionReceipt;
        }
        ref part <'HL-ORCA-MAINT-PUBLIC-ENDPOINT'> 'Existing public trust-object endpoint' : PublicTrustObjectPublication =
            ceremony.'Public-object endpoint';
        flow <'HL-ORCA-MAINT-PUBLIC-CRL'> 'Send separately accepted root CRL'
            from authorizePublicSubmission.acceptedCrl to 'Existing public trust-object endpoint'.submission.objects;
        doc Provenance /* Stage 02 ceremony-environment guidance, offline-root operations
            and tier-0/scripts/offline-root.sh maintain. No trust anchor, signing provider,
            custody identity or runtime result is changed here. */
    }
    allocation <'HL-ORCA-MAINT-LOCAL-ALLOC'> allocate 'Offline root maintenance'.maintain
        to 'ORCA original-state custody'.'Local ceremony console';
    allocation <'HL-ORCA-MAINT-PUBLIC-ALLOC'> allocate 'Offline root maintenance'.authorizePublicSubmission
        to ceremony.'Ceremony custodian';
    dependency <'HL-ORCA-MAINT-ORIGINAL-STATE'> 'Uses original working volume and recovery custody'
        from 'Offline root maintenance' to 'ORCA original-state custody';

    verification def <'HL-VC-ORCA-MAINTENANCE'> assessRootMaintenance {
        subject maintenance = 'Offline root maintenance';
        objective { doc /* Check original-state maintenance, matching public handoff,
            failure diagnosis and the success-only optional local shutdown boundary. */ }
        doc Method /* Planned. Separately test approved local completion, a wrong signature
            or stale CRL, incorrect/incomplete history, backup or receipt failure and
            blocked shutdown. In a failed-backup case inspect any local CRL bytes but
            require no completion receipt, public authorization or shutdown request.
            Check optional shutdown only after completion and explicit approval. Use the
            disposable shell fixture for tool behavior and independently qualify actual
            custody media, authority and consumer readback. A fixture does not establish a
            commissioned ceremony, successful restoration or actual publication. */
    }
    dependency <'HL-ORCA-MAINT-CASE-RECOVERY'> 'Uses original custody verification'
        from assessRootMaintenance to assessOrcaOriginalStateRecovery;
    dependency <'HL-ORCA-MAINT-CASE-PUBLIC-BOUNDARY'> 'Uses approved public transfer criteria'
        from assessRootMaintenance to assessSubordinateCeremony;
}
