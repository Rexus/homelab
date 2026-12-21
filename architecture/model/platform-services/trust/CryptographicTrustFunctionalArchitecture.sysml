package CryptographicTrustFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import HomelabOfflineCertificateAuthority::PublicCeremonyReturn;
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabCapabilityArchitecture::KeyProtection;
    private import HomelabCertificateEnrollment::IssuedCertificate;
    private import HomelabCertificateEnrollment::EnrollmentDisposition;
    private import HomelabRuntimeTrust::runtimeTrust;
    private import CryptographicTrustLogicalArchitecture::LeafReview;

    item def IssuerActivationFindings {
        ref part observedIssuer : CertificateIssuance;
        ref part observedProvider : KeyProtection;
        ref item assessedChain : PublicCeremonyReturn;
        attribute activeKeyFingerprint : ScalarValues::String;
        attribute offlineCustodyIntact : Boolean;
        attribute independentStartup : Boolean;
        attribute earlyRecordsRetained : Boolean;
        doc /* One current trial. Obtain the public key fingerprint from the usable
            provider identity in the same canonical format as the certified public key.
            A certificate fingerprint identifies a different object. Withhold findings
            for missing, skipped or stale checks. Keep all private material in custody. */
    }

    action def AssessIssuerActivation {
        ref part authority : CertificateIssuance;
        ref part provider : KeyProtection;
        in item approvedChain[0..1] : PublicCeremonyReturn;
        in item findings[0..1] : IssuerActivationFindings;
        out attribute ready : Boolean =
            if approvedChain === null or findings === null ? false else (
                findings.observedIssuer === authority and findings.observedProvider === provider and
                findings.assessedChain === approvedChain and
                CryptographicTrustRequirements::IssuerActivationAllowed(
                    approvedChain.subordinate.publicKeyFingerprint, findings.activeKeyFingerprint,
                    findings.offlineCustodyIntact, findings.independentStartup, findings.earlyRecordsRetained));
        doc /* Review a prepared issuer before releasing it for use. A positive result
            covers the activation criteria alone. Recovery also needs the original
            authoritative history, a fenced former writer and separate approval.
            This assessment performs no activation and releases no certificate. */
    }

    action <'HL-FN-TRUST-ACTIVATION'> assessActivation : AssessIssuerActivation {
        ref part :>> authority = CryptographicTrustLogicalArchitecture::issuer;
        ref part :>> provider = CryptographicTrustLogicalArchitecture::keyProtection;
        in item :>> approvedChain =
            HomelabInfrastructureTrustChain::infrastructureTrustChain.'Accepted public subordinate and root';
    }
    allocation <'HL-TRUST-ACTIVATION-REVIEWER'> allocate assessActivation
        to HomelabLogicalArchitecture::context.Administrators;
    dependency <'HL-TRUST-ACTIVATION-CUSTODY'> from assessActivation::findings
        to CryptographicTrustLogicalArchitecture::offlineCustody;
    dependency <'HL-TRUST-ACTIVATION-REQUIREMENT'> 'Release rule' from assessActivation
        to CryptographicTrustRequirements::independentIssuer;

    action <'HL-FN-CERT-CHANGE'> assessLeafChange {
        in item outcome : HomelabCertificateEnrollment::CertificateEnrollmentOutcome = runtimeTrust.enrollmentOutcome;
        in item candidate[0..1] : IssuedCertificate = runtimeTrust.deliveredCertificate;
        in item installed[0..1] : HomelabRuntimeTrust::ServiceCertificateInstallation =
            runtimeTrust.'Service TLS endpoint'.activeIdentity;
        in attribute priorStateVerified : Boolean;
        in item previous[0..1] : IssuedCertificate;
        in item previousReview[0..1] : LeafReview;
        in item candidateReview[0..1] : LeafReview;
        out attribute acceptCandidate : Boolean =
            if not priorStateVerified or candidate === null or installed === null or candidateReview === null ? false else (
                candidate.request === outcome.request and installed.leafAndChain === candidate and
                candidateReview.inspected === candidate and candidateReview.usable and
                HomelabInfrastructureTrustChain::infrastructureTrustChain.assess.coherent and
                (if previous === null ? outcome.request.priorCertificateIdentity === null
                    else previous.certificateIdentity != "") and
                CryptographicTrustRequirements::LeafTransitionAllowed(
                    outcome.disposition == EnrollmentDisposition::issued, candidate.certificateIdentity,
                    if previous === null ? "" else previous.certificateIdentity,
                    if outcome.request.priorCertificateIdentity === null ? "" else outcome.request.priorCertificateIdentity,
                    outcome.request.operationIdentity, if previous === null ? "" else previous.request.operationIdentity));
        out attribute retainPrevious : Boolean =
            if not priorStateVerified or previous === null or previousReview === null ? false else (
                not acceptCandidate and previousReview.inspected === previous and previousReview.usable);
        doc /* The endpoint owner checks a trial installation before cutover. Supply the
            actual prior identity independently of the request. An empty prior denotes
            confirmed first enrollment only. A refusal or pending commit yields no new
            leaf. When neither identity qualifies, stop serving under this credential. */
    }
    allocation <'HL-CERT-CUTOVER'> allocate assessLeafChange to runtimeTrust.'Service TLS endpoint';
    dependency <'HL-CERT-CHANGE-RULE'> from assessLeafChange to CryptographicTrustRequirements::leafLifecycle;

    action def AssessRevocation {
        ref part verifier : HomelabLogicalArchitecture::ExternalClients;
        in item finding[0..1] : CryptographicTrustLogicalArchitecture::RevocationFinding;
        in item signedLists[0..*] : HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
        in item received[0..*] : HomelabTrustAndEvidenceContracts::SignedPublicTrustObject;
        out attribute confirmed : Boolean =
            if finding === null ? false else (
                finding.authorizedChangeRecorded and finding.client === verifier and
                finding.challengedLeaf === finding.approvedTarget and
                SequenceFunctions::includes(signedLists, finding.inspectedList) and
                SequenceFunctions::includes(received, finding.inspectedList) and
                CryptographicTrustRequirements::RevocationConfirmed(
                    finding.approvedTarget.certificateIdentity, finding.listedIdentity,
                    finding.issuerSignatureVerified, finding.currentList, finding.rejectedForRevocation));
        doc /* Confirm delivery and enforcement for this test client. A failed
            observation leaves revocation in force and requires investigation. */
    }
    dependency <'HL-CERT-REVOCATION-RULE'> from AssessRevocation to CryptographicTrustRequirements::leafLifecycle;

    private import ProtectedLoggingRequirements::SensitiveOperation;
    private import CryptographicTrustRequirements::IssuerTerminal;
    action def ReviewIssuerReceipt {
        action operation : ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOperation;
        ref action outcome : ProtectedLoggingFunctionalArchitecture::ReviewSensitiveOutcome = operation.outcome;
        in item selected : SensitiveOperation[1..*] ordered nonunique;
        in item observed : SensitiveOperation[0..*] ordered nonunique;
        in item expected : IssuerTerminal;
        in item readback : IssuerTerminal;
        in attribute ownerStatus : ScalarValues::String;
        in attribute atomicCommit : Boolean;
        in attribute exclusiveWriter : Boolean;
        ref action clientCheck : AssessRevocation =
            CryptographicTrustProductArchitecture::'Certificate lifecycle'.checkRevocation;
        attribute matched : Boolean =
            if outcome.receipt === null ? false else CryptographicTrustRequirements::IssuerTerminalMatches(
                expected, readback.realm, readback.generation, readback.workflow, readback.serial,
                readback.leafIdentity, readback.originalDigest, outcome.receipt.pending.contentIdentity);
        attribute routesCovered : Boolean =
            ProtectedLoggingRequirements::SensitiveSetMatches(selected, observed) and
            SequenceFunctions::includes(observed, outcome.effective);
        out attribute mayReportSuccess : Boolean = operation.qualified and
            CryptographicTrustRequirements::IssuerSuccessAllowed(
                outcome.effective, outcome.withdrawal, ownerStatus, matched,
                atomicCommit, exclusiveWriter, routesCovered, outcome.result);
        out attribute mayReleaseLeaf : Boolean = mayReportSuccess and outcome.mayRelease;
        out attribute continueRevocation : Boolean = outcome.denyWithdrawnAccess or
            ownerStatus == "CRL_ISSUANCE_PENDING" or ownerStatus == "REVOKED";
        out attribute clientRejectionObserved : Boolean =
            if clientCheck.finding === null ? false else (clientCheck.confirmed and
                clientCheck.finding.approvedTarget.certificateIdentity == expected.leafIdentity);
        doc /* One owner trial. Derive expected from the approved request and its
            original committed outcome. Independently read the current issuer state
            and recompute the retained event digest. Check transaction boundaries
            and writer fencing on recovery. Use the actual observed route inventory
            and the common bypass, recovery, response and live receipt checks.
            Keep denial and CRL publication active through receipt uncertainty.
            Client enforcement requires its own challenge against the same leaf. */
    }
    dependency from ReviewIssuerReceipt to CryptographicTrustRequirements::issuerReceipts;

    action <'HL-FN-TRUST-EVENTS'> reviewIssuerEvents : ProtectedLoggingFunctionalArchitecture::ReviewProtectedEvents {
        in item :>> scopes = CryptographicTrustProductArchitecture::'Issuer lifecycle evidence';
        doc /* Independently select the original enrollment, changed generation and
            approved revocation. Relate each workflow outcome to one source record.
            A repeated request can return the existing outcome without a second issue. */
    }
    dependency <'HL-TRUST-EVENT-OUTCOME'> from reviewIssuerEvents to assessLeafChange;
    dependency <'HL-TRUST-EVENT-REVOKE'> from reviewIssuerEvents
        to CryptographicTrustProductArchitecture::'Certificate lifecycle'::checkRevocation;
    dependency <'HL-TRUST-EVENT-REVIEW'> from reviewIssuerEvents to CryptographicTrustRequirements::issuerEvents;
}
