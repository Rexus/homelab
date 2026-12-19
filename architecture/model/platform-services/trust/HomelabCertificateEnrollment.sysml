package HomelabCertificateEnrollment {
    doc /* Source-recovered trust consumption, reviewed 2026-12-06: retained capabilities/
        08-cryptography/01-certificate-authority.md#routine-online-issuance. Reuses the existing
        issuer, signing provider, protected logging and representative Applications consumer.
        Other consumers retain their own selected authentication and enrollment scope. No new
        protocol, endpoint, HSM, installed population or operational dependency is selected. */

    item def CertificateRequest {
        attribute operationIdentity : ScalarValues::String;
        attribute claimedRequesterIdentity : ScalarValues::String;
        attribute publicKeyIdentity : ScalarValues::String;
        attribute requestedNamesIdentity : ScalarValues::String;
        attribute profileUsageValidityIdentity : ScalarValues::String;
        attribute priorCertificateIdentity[0..1] : ScalarValues::String;
        doc /* Identifies the public CSR/key, exact requested names and profile/usages/validity.
            Identity fields denote retained content, not mutable labels or permission claims.
            The private leaf key stays with its accepted owner. A renewal identifies its prior
            certificate and follows its selected enrollment policy; it grants no broader scope. */
    }
    item def EnrollmentAssessment {
        ref item request : CertificateRequest;
        attribute authenticatedPrincipalIdentity : ScalarValues::String;
        attribute authenticated : ScalarValues::Boolean;
        attribute identityRequestBindingVerified : ScalarValues::Boolean;
        attribute namesPermitted : ScalarValues::Boolean;
        attribute profileUsageValidityPermitted : ScalarValues::Boolean;
        attribute requiredApprovalSatisfied : ScalarValues::Boolean;
        attribute renewalContractRespected : ScalarValues::Boolean;
        attribute permitted : ScalarValues::Boolean = authenticated and
            identityRequestBindingVerified and namesPermitted and profileUsageValidityPermitted and
            requiredApprovalSatisfied and renewalContractRespected;
        doc /* Findings from the issuer's authenticated entry and actual policy, not requester
            flags. Bind the exact public request to allowed names, leaf profile, usages, validity
            and any approval required by that policy. Portal approval and an automated adapter
            are distinct qualified workflows; no manual approval is imposed on every renewal.
            A submitted profile, authentication alone or possession of an enrollment token never
            grants CA administration, subordinate signing or another subject's certificate. */
    }
    item def SigningResult {
        ref item request : CertificateRequest;
        attribute signatureProduced : ScalarValues::Boolean;
        doc /* Actual permitted leaf-signing result for the assessed public request and accepted
            issuer key. A provider error produces no issued certificate. This logical result
            does not export private signing material or select its provider protocol. */
    }
    item def IssuedCertificate {
        ref item request : CertificateRequest;
        attribute certificateIdentity : ScalarValues::String;
        attribute chainIdentity : ScalarValues::String;
    }
    item def CertificateIssuanceRecord specializes
        HomelabTrustAndEvidenceContracts::ReceiptEligibleEvidenceSubmission {
        ref item request : CertificateRequest;
        ref item certificate : IssuedCertificate;
        bind operationIdentity = request.operationIdentity;
        doc /* Retained issuer/workflow outcome and exact public certificate identity. The
            inherited event/content identities denote this committed terminal outcome, not the
            earlier request or signing intent. Pending audit correlation survives a crash in
            the protected change or qualified reconciliation path, as required by the existing
            Control receipt contract. Claimed producer/scope remain untrusted at log intake. */
    }
    item def PublicCertificateProfileReadback {
        attribute expectedSubjectKeyProfile : ScalarValues::String;
        attribute observedSubjectKeyProfile : ScalarValues::String;
        attribute expectedCertificateSignatureProfile : ScalarValues::String;
        attribute observedCertificateSignatureProfile : ScalarValues::String;
        attribute matchesRole : ScalarValues::Boolean = expectedSubjectKeyProfile != "" and
            expectedCertificateSignatureProfile != "" and expectedSubjectKeyProfile == observedSubjectKeyProfile and
            expectedCertificateSignatureProfile == observedCertificateSignatureProfile;
        doc /* The subject key profile identifies its algorithm and parameters, such as a
            curve or modulus size. A certificate signature profile identifies the actual
            signing algorithm and digest under its issuing authority. Keep these separate. */
    }
    item def InfrastructureEnrollmentProfileReadback {
        ref item request : CertificateRequest;
        ref item issued : IssuedCertificate;
        bind issued.request = request;
        item trustAnchor : PublicCertificateProfileReadback;
        item signingAuthority : PublicCertificateProfileReadback;
        item issuedLeaf : PublicCertificateProfileReadback;
        attribute expectedSubordinateCsrSignatureProfile : ScalarValues::String;
        attribute observedSubordinateCsrSignatureProfile : ScalarValues::String;
        attribute effectiveIssuerProfileMatchesAcceptedPolicy : ScalarValues::Boolean;
        attribute leafSubjectKeyMatchesRequest : ScalarValues::Boolean;
        attribute profileReadbackAccepted : ScalarValues::Boolean = trustAnchor.matchesRole and
            signingAuthority.matchesRole and issuedLeaf.matchesRole and
            expectedSubordinateCsrSignatureProfile != "" and
            expectedSubordinateCsrSignatureProfile == observedSubordinateCsrSignatureProfile and
            effectiveIssuerProfileMatchesAcceptedPolicy and leafSubjectKeyMatchesRequest;
        doc /* Compare the effective reference profile and existing public artifacts with
            accepted role settings. The root signs the subordinate certificate. The
            subordinate CSR's proof of possession uses its own key and separate signature.
            The issuer signs the leaf certificate for the requester's public key. An allowed
            leaf profile is specific to its consumer. Read parameters from their owners.
            These are public-artifact qualification findings, separate from TLS negotiation. */
    }
    item <'HL-ENROLL-SELECTED-CRYPTO-PROFILE'> referencePemEnrollmentProfile : InfrastructureEnrollmentProfileReadback {
        doc /* Scope these observations to the retained offline-root and OpenXPKI encrypted PEM
            reference. Other selected key providers and client profiles qualify their own
            native parameters without inheriting these reference defaults. */
    }

    item def IssuanceCompletion {
        ref item record : CertificateIssuanceRecord;
        attribute stateDurabilityVerified : ScalarValues::Boolean;
        attribute auditRequired : ScalarValues::Boolean;
        attribute receiptAuthorityVerified : ScalarValues::Boolean;
        attribute expectedProducerIdentity : ScalarValues::String;
        attribute expectedScopeIdentity : ScalarValues::String;
        ref item receipt[0..1] : HomelabTrustAndEvidenceContracts::DurableEvidenceReceipt;
        attribute permitted : ScalarValues::Boolean = stateDurabilityVerified and
            (if auditRequired ? HomelabRecoveryRequirements::AuditRequiredControlSuccess(
                stateDurabilityVerified, receiptAuthorityVerified, record.operationIdentity,
                record.eventIdentity, record.contentIdentity, expectedProducerIdentity,
                expectedScopeIdentity, receipt) else true);
        doc /* The issuer derives audit classification from its owning policy and expected
            identities from its protected terminal state/configured logging scope. They are
            not request-supplied switches. A commissioned persistent Control write also meets
            controlWriteDurability; an audit-required success additionally needs the trusted
            exact terminal-outcome receipt. Unknown verification does not establish permission. */
    }
    enum def EnrollmentDisposition { enum refused; enum pending; enum issued; }
    item def CertificateEnrollmentOutcome {
        ref item request : CertificateRequest;
        attribute disposition : EnrollmentDisposition;
        ref item certificate[0..1] : IssuedCertificate;
        ref item terminalRecord[0..1] : CertificateIssuanceRecord;
    }

    action def AssessEnrollment {
        in item request : CertificateRequest;
        out item assessment : EnrollmentAssessment;
        bind assessment.request = request;
    }
    action def SignAuthorizedLeaf {
        in item request : CertificateRequest;
        in item assessment : EnrollmentAssessment;
        out item signature : SigningResult;
        bind assessment.request = request;
        bind signature.request = request;
        doc /* Invoke only after issuer admission. The signer uses its accepted original key
            for this exact permitted request; ordinary enrollment supplies no custody rights. */
    }
    action def CommitCertificateIssuance {
        in item request : CertificateRequest;
        in item signature : SigningResult;
        out item certificate : IssuedCertificate;
        out item record : CertificateIssuanceRecord;
        bind signature.request = request;
        bind certificate.request = request;
        bind record.request = request;
        bind record.certificate = certificate;
        doc /* Construct and retain the issued certificate/chain and original issuer/workflow
            records after successful signing. Signing alone is not acknowledged completion.
            Recover the same operation/result after an uncertain reply; do not blindly sign again. */
    }
    action def AssessIssuanceCompletion {
        in item record : CertificateIssuanceRecord;
        out item completion : IssuanceCompletion;
        bind completion.record = record;
        doc /* Verify actual durable issuer state and, where required, the independent logging
            receipt. The existing logging contract owns authenticated durable intake; this
            assessment neither creates a receipt nor interprets transport delivery as one. */
    }
    action def ReturnIssuedCertificate {
        in item record : CertificateIssuanceRecord;
        in item completion : IssuanceCompletion;
        out item outcome : CertificateEnrollmentOutcome;
        bind completion.record = record;
        bind outcome.request = record.request;
        bind outcome.certificate = record.certificate;
        bind outcome.terminalRecord = record;
        attribute disposition : EnrollmentDisposition = EnrollmentDisposition::issued;
        bind outcome.disposition = disposition;
    }
    action def AwaitIssuanceCompletion {
        in item record : CertificateIssuanceRecord;
        out item withheld[0] : IssuedCertificate;
        out item outcome : CertificateEnrollmentOutcome;
        bind outcome.request = record.request;
        bind outcome.certificate = withheld;
        bind outcome.terminalRecord = record;
        attribute disposition : EnrollmentDisposition = EnrollmentDisposition::pending;
        bind outcome.disposition = disposition;
        doc /* Preserve the committed outcome and its audit correlation, return no success
            certificate yet. Retry/reconcile the same operation after restart or a lost receipt
            reply. Pending is neither proof of failed mutation nor authority to repeat it. */
    }
    action def RefuseEnrollment {
        in item request : CertificateRequest;
        out item certificates[0] : IssuedCertificate;
        out item records[0] : CertificateIssuanceRecord;
        out item outcome : CertificateEnrollmentOutcome;
        bind outcome.request = request;
        bind outcome.certificate = certificates;
        bind outcome.terminalRecord = records;
        attribute disposition : EnrollmentDisposition = EnrollmentDisposition::refused;
        bind outcome.disposition = disposition;
        doc /* Policy denial or an explicit signing failure returns no issued certificate.
            This does not erase denial/audit records or invent a wire status/error protocol. */
    }
    action def EnrollCertificate {
        in item request : CertificateRequest;
        out item outcome : CertificateEnrollmentOutcome =
            if not assess.assessment.permitted ? refuse.outcome else
            (if not sign.signature.signatureProduced ? refuse.outcome else
            (if complete.completion.permitted ? deliver.outcome else pending.outcome));
        action assess : AssessEnrollment { in item :>> request = EnrollCertificate::request; }
        action sign : SignAuthorizedLeaf {
            in item :>> request = EnrollCertificate::request;
            in item :>> assessment = EnrollCertificate::assess.assessment;
        }
        action commit : CommitCertificateIssuance {
            in item :>> request = EnrollCertificate::request;
            in item :>> signature = EnrollCertificate::sign.signature;
        }
        action complete : AssessIssuanceCompletion { in item :>> record = EnrollCertificate::commit.record; }
        action deliver : ReturnIssuedCertificate {
            in item :>> record = EnrollCertificate::commit.record;
            in item :>> completion = EnrollCertificate::complete.completion;
        }
        action pending : AwaitIssuanceCompletion { in item :>> record = EnrollCertificate::commit.record; }
        action refuse : RefuseEnrollment { in item :>> request = EnrollCertificate::request; }
        first start;
        then assess;
        then decide;
        if assess.assessment.permitted then sign;
        else rejected;
        first sign;
        then decide;
        if sign.signature.signatureProduced then commit;
        else rejected;
        first commit;
        then complete;
        then decide;
        if complete.completion.permitted then deliver;
        else pending;
        merge rejected;
        then refuse;
    }

    action <'HL-FN-CERTIFICATE-ENROLLMENT'> certificateEnrollment : EnrollCertificate;

    allocation <'HL-ENROLL-POLICY'> allocate certificateEnrollment.assess
        to HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
    allocation <'HL-ENROLL-SIGNING'> allocate certificateEnrollment.sign
        to HomelabLogicalArchitecture::context.homelab.Trust.'Key protection';
    allocation <'HL-ENROLL-STATE'> allocate certificateEnrollment.commit
        to HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
    allocation <'HL-ENROLL-COMPLETION'> allocate certificateEnrollment.complete
        to HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
    allocation <'HL-ENROLL-RESULT'> allocate certificateEnrollment.deliver
        to HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';

    flow <'HL-ENROLL-TERMINAL-EVIDENCE'> 'Committed issuance terminal evidence'
        from certificateEnrollment.commit.record to
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging'.durableSubmissions.records;

    dependency <'HL-ENROLL-CONTROL-SUCCESS'> 'Applicable Control write success boundary'
        from IssuanceCompletion to HomelabRecoveryRequirements::controlAuditReceipt;

    use case <'HL-UC-CERTIFICATE-ENROLLMENT'> enrollCertificate : SYSMOD::SystemUseCase {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        actor consumer : HomelabLogicalArchitecture::ApplicationService =
            HomelabLogicalArchitecture::context.homelab.Applications;
        actor operator : HomelabLogicalArchitecture::Administrator = HomelabLogicalArchitecture::context.Administrators;
        ref action workflow : EnrollCertificate = certificateEnrollment;
        doc Scenario /* A selected application consumer or authorized operator submits a public
            leaf request through its qualified entry. Issuer policy binds authenticated identity
            to exact permitted names/profile/usages/validity and required approval. The accepted
            provider signs; the issuer retains original records and returns certificate/chain
            only at its qualified success boundary. Routine renewal retains its allowed scope.
            Failed policy/signing returns no certificate; committed-but-unqualified completion
            stays pending and resumes the same operation. Offline-root/subordinate ceremonies
            and public-object retrieval remain separate existing contracts. */
    }

    requirement <'HL-REQ-CERTIFICATE-ENROLLMENT'> certificateEnrollmentBoundary : SYSMOD::ExtendedRequirement {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance;
        frame HomelabConcept::operationalNeeds;
        require constraint { doc /* The infrastructure issuer shall issue a leaf certificate
            only for the exact public request permitted by authenticated identity, names,
            profile/usages/validity and applicable approval/renewal policy. It shall retain the
            issuer/workflow outcome and apply the existing qualified Control-write success
            boundary before acknowledging an applicable committed operation as successful. */ }
    }

    verification def <'HL-VC-NARROW-CA-SCOPE'> assessScopedCertificateAuthority {
        subject authority : HomelabCapabilityArchitecture::ScopedCertificateAuthority;
        objective { doc /* Check one separately adopted application or lab authority's consumer,
            trust-store, allowed-name, signing custody and recovery boundaries. */ }
        doc Method /* Planned. Select one authorized consumer and its actual trust store,
            then check its exact permitted names/usages and accepted trust anchors. Exercise
            a sibling scope's name, key recovery and relying-party trust, with no inherited
            approval. Confirm that merely introducing the optional CA supplies no chain to
            the infrastructure root. If a delegation is proposed, assess missing and
            mismatched reviews and verify the actual accepted name/path constraints and
            resulting trust stores before any signing or installation. Check the original
            scoped key and authority state can be restored separately. No site choice,
            issued certificate, successful restore or deployed authority is asserted. */
    }
    dependency <'HL-NARROW-CA-DELEGATION-CASE'> 'Checks exact proposed delegation and trust scope'
        from assessScopedCertificateAuthority to HomelabCapabilityArchitecture::ReviewScopedCertificateDelegation;
    dependency <'HL-NARROW-CA-APPLICATION-CASE'> 'Qualifies a selected application scope'
        from assessScopedCertificateAuthority to HomelabLogicalArchitecture::Homelab::'Shared application CA';
    dependency <'HL-NARROW-CA-LAB-CASE'> 'Qualifies a selected laboratory scope'
        from assessScopedCertificateAuthority to HomelabLogicalArchitecture::Homelab::'Lab-local CA';

    verification def <'HL-VC-CERTIFICATE-ENROLLMENT'> assessCertificateEnrollment {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        objective { verify certificateEnrollmentBoundary; }
        doc Method /* Planned policy/record inspection and authorized isolated request/fault
            demonstration, not executed. No general enrollment adapter or availability pass. */
        doc Setup /* Record exact request/CSR, allowed principal/names/profile/usages/validity,
            renewal and approval policy, accepted issuer/key and retained workflow state. For
            applicable Control writes, identify terminal evidence, qualified logging receipt and
            independent durability/recovery configuration; missing qualification stays open. */
        doc Action /* Exercise normal enrollment/renewal; failed authentication, other subject's
            names, forbidden profiles/usages/validity, missing required approval and broader
            renewal scope. Fail signing; lose completion/reply after commit; present absent,
            untrusted or mismatched receipt where required, then reconcile the same operation. */
        doc PublicProfileReadback /* For the reference PEM profile, compare the effective realm
            profile and exact public CSR/certificates with the accepted root, issuing authority
            and requester key policies. Check role-specific key parameters, certificate versus
            CSR signatures, returned leaf key, approved validity/usages and applicable CRL.
            Qualify an out-of-profile request on the authorized isolated test route. Do not
            infer negotiated TLS settings or conclude any other key-provider profile passed. */
        doc Acceptance /* Only the permitted exact public request receives its corresponding
            certificate/chain at the qualified success boundary. Denials/signing failures return
            none. Committed outcomes retain original identity/state and remain pending without
            required durable acknowledgment; reconciliation returns the same result without
            duplicate mutation. No enrollment operation gains CA administration or custody. */
    }

    dependency <'HL-ENROLL-PROFILE-QUALIFICATION'> 'Check accepted role settings and actual public artifacts'
        from assessCertificateEnrollment to referencePemEnrollmentProfile;
    dependency <'HL-ENROLL-PROFILE-ROOT'> 'Uses the prior authorized subordinate chain'
        from referencePemEnrollmentProfile to HomelabOfflineCertificateAuthority::ceremony;
    dependency <'HL-ENROLL-PROFILE-ISSUER'> 'Uses the selected issuer and effective realm policy'
        from referencePemEnrollmentProfile to HomelabIssuerProductArchitecture::'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'OpenXPKI';

    dependency <'HL-ENROLL-CASE-SCENARIO'> from assessCertificateEnrollment to enrollCertificate;

    doc ImplementationProvenance /* Repository observations, not live enforcement: tier-0/
        ansible/roles/openxpki/tasks/policy.yml constrains independent local realm/authentication
        and qualified custody; portal-request.yml creates a public CSR from the retained leaf
        key and requires the existing requester/approver workflow. These recipes do not supply
        a universal automated enrollment adapter. Exact protocols and commissioning evidence
        remain open; the existing public trust-object and recovery contracts keep their owner. */

    item def LoggingNativeWorkflowIdentity {
        ref item request : CertificateRequest;
        attribute requestDigest : ScalarValues::String;
        attribute workflowId : ScalarValues::String;
        doc /* One exact public request under the accepted issuer and generation. The
            bounded requester keeps its workflow identity in the issuer-side private
            workspace and uses the native workflow lock to resume after lost replies. */
    }
    item def LoggingEnrollmentSubmission {
        ref item request : CertificateRequest;
        doc /* Initial submission or retry of the same accepted public request. The
            issuer-side requester resolves the recorded workflow instead of accepting
            a replacement workflow ID from the caller. It neither signs nor approves. */
    }
    item def LoggingRaReview {
        ref item workflow : LoggingNativeWorkflowIdentity;
        doc /* Approval from the separate registration authority role in the issuer
            portal. The requester cannot exercise the approval. Approval applies to
            this exact leaf workflow and confers no signing or key-custody role. */
    }
    item def VerifiedLoggingPublicBundle {
        item leaf : IssuedCertificate;
        item issuingCa : HomelabTrustAndEvidenceContracts::PublicCaCertificate;
        item rootCa : HomelabTrustAndEvidenceContracts::PublicCaCertificate;
        item issuerCrl : HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
        doc /* Public only. Native verification checks key, leaf purpose and requested
            names, accepted chain and applicable current signed issuer CRL. */
    }
    item def LoggingInstallationFinding {
        attribute allExpectedRequestsVerified : ScalarValues::Boolean;
        attribute retainedKeyMatches : ScalarValues::Boolean;
        attribute publicTrustAndPolicyVerified : ScalarValues::Boolean;
        attribute installationPermitted : ScalarValues::Boolean =
            allExpectedRequestsVerified and retainedKeyMatches and publicTrustAndPolicyVerified;
        doc /* Verification findings from this deployment. A pending, denied, failed,
            partial or mismatched enrollment does not change installed trust. */
    }
    port def LoggingCsrOut { out item csr : CertificateRequest; }
    port def LoggingCsrIn { in item csr : CertificateRequest; }
    port def LoggingSubmitOut { out item submission : LoggingEnrollmentSubmission; }
    port def LoggingSubmitIn { in item submission : LoggingEnrollmentSubmission; }
    port def LoggingWorkflowStatusOut { out item workflow : LoggingNativeWorkflowIdentity; }
    port def LoggingWorkflowStatusIn { in item workflow : LoggingNativeWorkflowIdentity; }
    port def LoggingRaReviewOut { out item authorization : LoggingRaReview; }
    port def LoggingRaReviewIn { in item authorization : LoggingRaReview; }
    port def LoggingPublicBundleOut { out item bundle[0..1] : VerifiedLoggingPublicBundle; }
    port def LoggingPublicBundleIn { in item bundle[0..1] : VerifiedLoggingPublicBundle; }

    part <'HL-LOG-ENROLL-REFERENCE'> 'Logging certificate deployment through the infrastructure issuer' {
        ref part <'HL-LOG-ENROLL-PRODUCER'> 'Enrolled logging producer scope' =
            IndependentOperationsProductArchitecture::'Protected logging reference path'.'Enrolled sources' {
            port request : LoggingCsrOut;
            port installedPublic : LoggingPublicBundleIn;
            doc /* One selected producer retains its private leaf key on the producer.
                Only its public client CSR enters the deployment path. */
        }
        part <'HL-LOG-ENROLL-CONTROLLER'> 'Logging deployment controller' {
            port incomingCsr : LoggingCsrIn;
            port issuerRequest : LoggingSubmitOut;
            port workflowStatus : LoggingWorkflowStatusIn;
            port verifiedPublic : LoggingPublicBundleIn;
            ref item installationFinding : LoggingInstallationFinding;
            port installation : LoggingPublicBundleOut {
                out item bundle[0..1] : VerifiedLoggingPublicBundle :>> LoggingPublicBundleOut::bundle =
                    if 'Logging certificate deployment through the infrastructure issuer'::'Logging deployment controller'.installationFinding.installationPermitted
                    ? 'Logging certificate deployment through the infrastructure issuer'::'Logging deployment controller'.verifiedPublic.bundle
                    else null;
            }
            doc /* Verify all requested public certificates before installing any trust.
                Preserve installed trust when approval or verification is missing.
                The controller holds the separate receiver server key in its protected
                workspace. The producer's private key does not enter that workspace. */
        }
        ref part <'HL-LOG-ENROLL-ISSUER'> 'Existing OpenXPKI issuer'
            : HomelabIssuerProductArchitecture::OpenXPKIIssuer =
                HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI' {
            port deploymentRequest : LoggingSubmitIn;
            port requestStatus : LoggingWorkflowStatusOut;
            port approval : LoggingRaReviewIn;
            port checkedPublic : LoggingPublicBundleOut;
            doc /* The protected deployment delegates to the existing issuer. The local
                bounded CLI supports requester actions and exact workflow resumption.
                A separate RA approves through the portal before permitted signing. */
        }
        ref part <'HL-LOG-ENROLL-INDEPENDENT-RA'> 'Separate RA Operator' {
            port reviewable : LoggingWorkflowStatusIn;
            port review : LoggingRaReviewOut;
            bind review.authorization.workflow = reviewable.workflow;
            doc /* Review the exact CN, profile and SAN in the native portal.
                An infrastructure deployment approval is separate from RA approval. */
        }
        flow <'HL-LOG-ENROLL-PUBLIC-CSR'> 'Public CSR'
            from 'Enrolled logging producer scope'.request.csr to 'Logging deployment controller'.incomingCsr.csr;
        flow <'HL-LOG-ENROLL-SUBMIT-RESUME'> 'Submits or resumes exact workflow'
            from 'Logging deployment controller'.issuerRequest.submission to 'Existing OpenXPKI issuer'.deploymentRequest.submission;
        flow <'HL-LOG-ENROLL-WORKFLOW-IDENTITY'> 'Returns resumable workflow identity'
            from 'Existing OpenXPKI issuer'.requestStatus.workflow to 'Logging deployment controller'.workflowStatus.workflow;
        flow <'HL-LOG-ENROLL-RA-REVIEW'> 'Shows the exact workflow for review'
            from 'Existing OpenXPKI issuer'.requestStatus.workflow to 'Separate RA Operator'.reviewable.workflow;
        flow <'HL-LOG-ENROLL-RA-APPROVAL'> 'Approves via the portal'
            from 'Separate RA Operator'.review.authorization to 'Existing OpenXPKI issuer'.approval.authorization;
        flow <'HL-LOG-ENROLL-PUBLIC-RETURN'> 'Returns verified public material'
            from 'Existing OpenXPKI issuer'.checkedPublic.bundle to 'Logging deployment controller'.verifiedPublic.bundle;
        flow <'HL-LOG-ENROLL-PUBLIC-INSTALL'> 'Installs verified public material'
            from 'Logging deployment controller'.installation.bundle to 'Enrolled logging producer scope'.installedPublic.bundle;
        doc /* Infrastructure-issuer deployment reference from Stage 03. The receiver
            also requires a verified public leaf bound to its retained server key. Other
            configured authorities remain outside this reference. RA approval pending
            precedes issuance. It is distinct from pending committed issuance under
            the qualified Control receipt obligation. Setup does not establish a receipt. */
    }
    dependency <'HL-LOG-ENROLL-GUARDED-ISSUANCE'> 'Uses existing guarded issuance'
        from 'Logging certificate deployment through the infrastructure issuer'::'Existing OpenXPKI issuer'
        to certificateEnrollment;
    dependency <'HL-LOG-ENROLL-VERIFICATION'> 'Uses enrollment verification criteria'
        from 'Logging certificate deployment through the infrastructure issuer' to assessCertificateEnrollment;

    constraint def <'HL-LOG-WORKFLOW-MATCH'> LoggingWorkflowMatches {
        in generation : ScalarValues::String;
        in retainedGeneration : ScalarValues::String;
        in requestDigest : ScalarValues::String;
        in retainedDigest : ScalarValues::String;
        in workflowId : ScalarValues::String;
        in reviewedWorkflowId : ScalarValues::String;
        in priorGeneration : ScalarValues::String;
        in priorWorkflowId : ScalarValues::String;
        in independentlyApproved : ScalarValues::Boolean;
        independentlyApproved and generation != "" and generation == retainedGeneration and
            requestDigest != "" and requestDigest == retainedDigest and
            workflowId != "" and workflowId == reviewedWorkflowId and
            ((priorGeneration == "" and priorWorkflowId == "") or
             (priorGeneration != "" and priorWorkflowId != "" and
              generation != priorGeneration and workflowId != priorWorkflowId))
    }
    constraint def <'HL-LOG-ISSUANCE-READY'> LoggingIssuanceReady {
        in workflowMatches : ScalarValues::Boolean;
        in classificationKnown : ScalarValues::Boolean;
        in completionPermitted : ScalarValues::Boolean;
        in issued : ScalarValues::Boolean;
        workflowMatches and classificationKnown and completionPermitted and issued
    }
    constraint def <'HL-LOG-PRODUCER-ACCEPTED'> LoggingProducerAccepted {
        in issuedLeaf : ScalarValues::String;
        in installedLeaf : ScalarValues::String;
        in observedLeaf : ScalarValues::String;
        in expectedStream : ScalarValues::String;
        in receivedStream : ScalarValues::String;
        in localEvidenceRetained : ScalarValues::Boolean;
        in installationPermitted : ScalarValues::Boolean;
        in peerAndScopeVerified : ScalarValues::Boolean;
        in originalRetained : ScalarValues::Boolean;
        issuedLeaf != "" and issuedLeaf == installedLeaf and installedLeaf == observedLeaf and
            expectedStream != "" and expectedStream == receivedStream and localEvidenceRetained and
            installationPermitted and peerAndScopeVerified and originalRetained
    }

    action def AssessLoggingProducerHandoff {
        doc /* Assess one infrastructure-issuer enrollment through protected intake.
            In a retry compare the retained workflow to the resumed request. For renewal
            supply both prior identities from the last accepted generation. Both empty
            denotes first enrollment. The issuer enforces authorization and renewal scope.
            Keep the early journal until its disposition has been accounted for. A retained
            producer event establishes ordinary intake only. */
        in item retained : LoggingNativeWorkflowIdentity;
        in item review[0..1] : LoggingRaReview;
        in attribute generation : ScalarValues::String;
        in attribute retainedGeneration : ScalarValues::String;
        in attribute priorGeneration : ScalarValues::String;
        in attribute priorWorkflowId : ScalarValues::String;
        in attribute requestDigest : ScalarValues::String;
        in attribute independentlyApproved : ScalarValues::Boolean;
        in attribute classificationKnown : ScalarValues::Boolean;
        in item result : CertificateEnrollmentOutcome;
        in item completion[0..1] : IssuanceCompletion;
        in item installation : LoggingInstallationFinding;
        in item sourceBinding[0..1] : ProtectedLogProducerRealization::EnrolledSourceBinding;
        in item observedClient[0..1] : HomelabInfrastructureTrustChain::ObservedInfrastructureTrustPath;
        in attribute receivedStream : ScalarValues::String;
        in attribute localEvidenceRetained : ScalarValues::Boolean;
        in attribute peerAndScopeVerified : ScalarValues::Boolean;
        in attribute originalRetained : ScalarValues::Boolean;
        out attribute workflowMatches : ScalarValues::Boolean =
            if review === null ? false else (
                review.workflow === retained and retained.request === result.request and
                LoggingWorkflowMatches(generation, retainedGeneration, requestDigest, retained.requestDigest,
                    retained.workflowId, review.workflow.workflowId, priorGeneration, priorWorkflowId,
                    independentlyApproved));
        out attribute issuanceReady : ScalarValues::Boolean =
            if completion === null or result.certificate === null ? false else (
                completion.record === result.terminalRecord and completion.record.certificate === result.certificate and
                LoggingIssuanceReady(workflowMatches, classificationKnown, completion.permitted,
                    result.disposition == EnrollmentDisposition::issued));
        out attribute accepted : ScalarValues::Boolean =
            if not issuanceReady or sourceBinding === null or observedClient === null
            ? false else LoggingProducerAccepted(
                result.certificate.certificateIdentity, sourceBinding.clientLeaf.certificateIdentity,
                observedClient.observedLeaf.certificateIdentity, sourceBinding.streamName, receivedStream,
                localEvidenceRetained, installation.installationPermitted,
                peerAndScopeVerified and observedClient.observedPeer.accepted, originalRetained);
    }
    action <'HL-FN-LOG-ENROLL-HANDOFF'> loggingHandoff : AssessLoggingProducerHandoff {
        bind retained = 'Logging certificate deployment through the infrastructure issuer'
            .'Logging deployment controller'.workflowStatus.workflow;
        bind review = 'Logging certificate deployment through the infrastructure issuer'
            .'Separate RA Operator'.review.authorization;
        bind installation = 'Logging certificate deployment through the infrastructure issuer'
            .'Logging deployment controller'.installationFinding;
        bind sourceBinding =
            ProtectedLogProducerRealization::'Authenticated producer and reader paths'.'ca-1-os'.enrollment;
        bind result = certificateEnrollment.outcome;
        bind completion = certificateEnrollment.complete.completion;
    }
    dependency <'HL-LOG-HANDOFF-RECEIPT'> from loggingHandoff
        to HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
    dependency <'HL-LOG-HANDOFF-RECEIVER'> from loggingHandoff
        to ProtectedLogProducerRealization::'Authenticated producer and reader paths'::'log-1 · syslog-ng TLS';
}
