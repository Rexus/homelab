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
        doc Acceptance /* Only the permitted exact public request receives its corresponding
            certificate/chain at the qualified success boundary. Denials/signing failures return
            none. Committed outcomes retain original identity/state and remain pending without
            required durable acknowledgment; reconciliation returns the same result without
            duplicate mutation. No enrollment operation gains CA administration or custody. */
    }

    dependency <'HL-ENROLL-CASE-SCENARIO'> from assessCertificateEnrollment to enrollCertificate;

    doc ImplementationProvenance /* Repository observations, not live enforcement: tier-0/
        ansible/roles/openxpki/tasks/policy.yml constrains independent local realm/authentication
        and qualified custody; portal-request.yml creates a public CSR from the retained leaf
        key and requires the existing requester/approver workflow. These recipes do not supply
        a universal automated enrollment adapter. Exact protocols and commissioning evidence
        remain open; the existing public trust-object and recovery contracts keep their owner. */
}
