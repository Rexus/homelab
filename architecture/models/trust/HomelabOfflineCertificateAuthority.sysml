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
}
