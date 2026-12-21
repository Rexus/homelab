package CryptographicTrustRequirements {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;

    requirement <'HL-REQ-TRUST-INDEPENDENT-ISSUER'> independentIssuer : SYSMOD::ExtendedRequirement {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* The infrastructure issuer shall enter service only with its approved
                subordinate chain and matching signing identity, with the original root
                key and history under separate offline custody. It shall retain recoverable
                local journal and audit records from the first request. It shall start and
                recover the original issuer without a live root, directory, federated login,
                secrets service, cluster ingress, central log intake or higher tiers. */
        }
        doc Scope /* Stage 2 trust guide, First issuer evidence, and the certificate
            authority reference, Service boundaries. Use independent administration,
            resolution, time, issuer state and key access. Independent startup confers
            no permission to acknowledge a write without its required evidence. */
    }
    dependency <'HL-TRUST-ISSUER-ORIGIN'> 'First start' from independentIssuer to CryptographicTrustUseCases::commissionIssuer;
    dependency <'HL-TRUST-ISSUER-RETURN'> 'Restart' from independentIssuer to CryptographicTrustUseCases::recoverIssuer;
    dependency <'HL-TRUST-ISSUER-RECOVERY'> from independentIssuer to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-TRUST-ISSUER-CRITERIA'> from independentIssuer to IssuerActivationAllowed;

    constraint def <'HL-TRUST-ACTIVATION-ALLOWED'> IssuerActivationAllowed {
        in attribute acceptedKeyFingerprint : String;
        in attribute activeKeyFingerprint : String;
        in attribute offlineCustodyIntact : Boolean;
        in attribute independentStartup : Boolean;
        in attribute earlyRecordsRetained : Boolean;
        acceptedKeyFingerprint != "" and acceptedKeyFingerprint == activeKeyFingerprint and
            offlineCustodyIntact and independentStartup and earlyRecordsRetained
    }

    requirement <'HL-REQ-TRUST-LEAF-LIFECYCLE'> leafLifecycle : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall release only the verified leaf from the approved issuance
                or renewal for the intended endpoint. A pending or refused request shall
                release no replacement. An expired, revoked or suspect identity shall
                be ineligible for continued use and rollback. For the enforcing client
                profile, revocation acceptance shall require the exact issuer and serial
                in a verified current issuer CRL and observed rejection of that leaf. */
        }
        doc Scope /* Certificate authority operations guide, service renewal and revocation.
            Client enforcement requires explicit qualification. Publication alone cannot
            establish rejection. Offline root CRLs cover subordinate CAs separately. */
    }
    dependency <'HL-CERT-LIFECYCLE-ORIGIN'> from leafLifecycle to CryptographicTrustUseCases::replaceOrWithdrawLeaf;
    dependency <'HL-CERT-LIFECYCLE-ENROLL'> from leafLifecycle to HomelabCertificateEnrollment::certificateEnrollmentBoundary;
    dependency <'HL-CERT-LIFECYCLE-ACCESS'> from leafLifecycle to HomelabServiceAccess::serviceAccessBoundary;

    requirement <'HL-REQ-TRUST-RECEIPTS'> issuerReceipts : SYSMOD::ExtendedRequirement {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For issuance including renewal and for revocation, the issuer shall
                atomically retain the owner change, original workflow result and
                terminal event. Fence alternate writers. Before reporting success
                on any route verify the current state, exact immutable original
                and fresh independent durable receipt for the same operation.
                Withhold new credentials while pending. Preserve revocation and
                continue distribution and denial while reconciling. Recover evidence
                without signing again, repeating revocation or releasing a credential. */
        }
    }
    dependency from issuerReceipts to issuerEvents;
    dependency from issuerReceipts to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency from issuerReceipts to CryptographicTrustUseCases::replaceOrWithdrawLeaf;
    dependency from issuerReceipts to ProtectedLoggingUseCases::reconcileSensitiveOperations;

    item def IssuerTerminal {
        attribute realm : String;
        attribute generation : String;
        attribute workflow : String;
        attribute serial : String;
        attribute leafIdentity : String;
        attribute originalDigest : String;
        doc /* One private owner record. Bind the complete certificate identity and
            approved operation to the immutable terminal bytes. The digest identifies
            the submitted event content. Keep mutable lifecycle status separate. */
    }
    constraint def <'HL-TRUST-TERMINAL-MATCH'> IssuerTerminalMatches {
        in item expected : IssuerTerminal;
        in realm : String;
        in generation : String;
        in workflow : String;
        in serial : String;
        in leafIdentity : String;
        in originalDigest : String;
        in contentIdentity : String;
        expected.realm != "" and expected.realm == realm and
            expected.generation != "" and expected.generation == generation and
            expected.workflow != "" and expected.workflow == workflow and
            expected.serial != "" and expected.serial == serial and
            expected.leafIdentity != "" and expected.leafIdentity == leafIdentity and
            expected.originalDigest != "" and expected.originalDigest == originalDigest and
            originalDigest == contentIdentity
    }
    constraint def <'HL-TRUST-TERMINAL-SUCCESS'> IssuerSuccessAllowed {
        in item effective : ProtectedLoggingRequirements::SensitiveOperation;
        in withdrawal : Boolean;
        in ownerStatus : String;
        in matched : Boolean;
        in atomicCommit : Boolean;
        in exclusiveWriter : Boolean;
        in routesCovered : Boolean;
        in disposition : ProtectedLoggingRequirements::SensitiveResult;
        disposition == ProtectedLoggingRequirements::SensitiveResult::success and
            matched and atomicCommit and exclusiveWriter and routesCovered and
            (if withdrawal ? effective.kind == "issuer.revoke" and ownerStatus == "REVOKED"
                else effective.kind == "issuer.issue" and ownerStatus == "ISSUED")
    }

    requirement <'HL-REQ-TRUST-EVENTS'> issuerEvents : SYSMOD::ExtendedRequirement {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* The issuer shall retain attributable decisions for issuance, renewal
                and revocation, including refusal and pending outcomes. When claiming
                protected coverage, correlate each selected application event with its
                workflow, approved issuer stream and exact retained original. Keep
                credential material out of the evidence. Report missing events. */
        }
        doc Scope /* Reconcile early records without requiring central intake for startup.
            Enforce any required independent receipt before reporting operation success. */
    }
    dependency <'HL-TRUST-EVENT-START'> from issuerEvents to independentIssuer;
    dependency <'HL-TRUST-EVENT-CHANGE'> from issuerEvents to leafLifecycle;
    dependency <'HL-TRUST-EVENT-ISSUE'> from issuerEvents to CryptographicTrustUseCases::useInfrastructureTrust;
    dependency <'HL-TRUST-EVENT-REPLACE'> from issuerEvents to CryptographicTrustUseCases::replaceOrWithdrawLeaf;
    dependency <'HL-TRUST-EVENT-RECEIPT'> from issuerEvents to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-TRUST-EVENT-INTAKE'> from issuerEvents to ProtectedLoggingRequirements::producerContinuity;

    constraint def <'HL-CERT-TRANSITION'> LeafTransitionAllowed {
        in attribute issued : Boolean;
        in attribute leaf : String;
        in attribute prior : String;
        in attribute requestedPrior : String;
        in attribute operation : String;
        in attribute priorOperation : String;
        issued and leaf != "" and operation != "" and prior == requestedPrior and
            (if prior == "" ? priorOperation == "" else
                priorOperation != "" and operation != priorOperation and leaf != prior)
    }
    constraint def <'HL-CERT-USE'> LeafUsable {
        in attribute verified : Boolean;
        in attribute validNow : Boolean;
        in attribute revoked : Boolean;
        in attribute suspect : Boolean;
        verified and validNow and not revoked and not suspect
    }
    constraint def <'HL-CERT-REJECT'> RevocationConfirmed {
        in attribute target : String;
        in attribute listed : String;
        in attribute issuerVerified : Boolean;
        in attribute fresh : Boolean;
        in attribute rejected : Boolean;
        target != "" and target == listed and issuerVerified and fresh and rejected
    }
}
