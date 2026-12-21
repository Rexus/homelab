package CryptographicTrustUseCases {
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::context;

    use case <'HL-UC-TRUST-COMMISSION'> commissionIssuer : SYSMOD::SystemUseCase {
        subject authority : CertificateIssuance = CryptographicTrustLogicalArchitecture::issuer;
        actor administrator : Administrator = context.Administrators;
        actor custodian : HomelabOfflineCertificateAuthority::CeremonyCustodian =
            HomelabOfflineCertificateAuthority::ceremony.'Ceremony custodian';
        objective { doc /* Establish a usable online issuer while the root stays offline. */ }
        ref action acceptChain : HomelabOfflineCertificateAuthority::AcceptReturnedSubordinateChain =
            HomelabOfflineCertificateAuthority::ceremony.acceptReturnedChain;
        ref action review : CryptographicTrustFunctionalArchitecture::AssessIssuerActivation =
            CryptographicTrustFunctionalArchitecture::assessActivation;
        doc Scenario /* Prepare an inactive authority and retain its original key.
            Independently approve the public request. Carry only the request into root
            custody. Bring back the public result and check the exact infrastructure
            chain, key and independent operating inputs. Hold release on mismatch.
            Review startup, local evidence and recovery before handing over service. */
    }
    dependency <'HL-TRUST-COMMISSION-AUTHORITY'> from commissionIssuer
        to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-TRUST-COMMISSION-ACCESS'> from commissionIssuer
        to FoundationLogicalArchitecture::commissioning::executionHost;

    use case <'HL-UC-TRUST-USE'> useInfrastructureTrust : SYSMOD::SystemUseCase {
        subject trust : HomelabLogicalArchitecture::TrustService = context.homelab.Trust;
        actor consumer : HomelabLogicalArchitecture::ApplicationService = context.homelab.Applications;
        actor client : HomelabLogicalArchitecture::ExternalClients = CryptographicTrustLogicalArchitecture::relyingParty;
        objective { doc /* Authenticate the intended service without involving a live signer in each session. */ }
        ref action checkPath : HomelabInfrastructureTrustChain::AssessInfrastructureTrustChain =
            HomelabInfrastructureTrustChain::infrastructureTrustChain.assess;
        doc Scenario /* The service enrolls or renews within its approved scope. Hold a
            committed request pending until its completion evidence qualifies. Install only
            the delivered identity. The client checks this peer against independent trust
            and current public material. Refuse mismatched or stale required evidence.
            The service still authorizes each operation separately. */
        doc Evidence /* Record the issuer's decision against the original request.
            When protected intake is available reconcile the application record with
            the issuer workflow and the retained original. Keep any gap visible.
            Apply the independent receipt rule to each operation that requires it. */
    }
    dependency <'HL-TRUST-USE-ENROLLMENT'> from useInfrastructureTrust
        to HomelabCertificateEnrollment::enrollCertificate;
    dependency <'HL-TRUST-USE-PUBLICATION'> from useInfrastructureTrust
        to CryptographicTrustLogicalArchitecture::'CA certificates and signed revocation lists';
    dependency <'HL-TRUST-USE-ACCESS'> from useInfrastructureTrust to HomelabServiceAccess::serviceAccessBoundary;

    use case <'HL-UC-TRUST-LEAF-LIFECYCLE'> replaceOrWithdrawLeaf : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = context.homelab;
        actor operator : Administrator = context.Administrators;
        actor client : HomelabLogicalArchitecture::ExternalClients = CryptographicTrustLogicalArchitecture::relyingParty;
        objective { doc /* Preserve trusted access as a leaf expires or becomes unsafe. */ }
        doc Renewal /* Before expiry submit a distinct approved request referring to the
            previous leaf. Resume an interrupted request under its original operation.
            Retire the prior identity after checking the new endpoint from a real client.
            If replacement fails, use the old identity only while it remains qualified.
            Otherwise withdraw service and invoke the applicable restoration plan. */
        doc Revocation /* Withdraw a suspect leaf immediately. Authorize revocation for
            its exact serial and workflow. Publish the resulting issuer CRL at the
            existing location. Repair stale delivery without reversing revocation.
            Verify rejection separately for each enforcing client. */
        doc Evidence /* Trace renewal to its prior certificate and revocation to the
            approved target. Distinguish an issuer decision from replacement at an
            endpoint, publication and observed rejection by a client. */
    }
    dependency <'HL-CERT-RENEWAL-USE'> from replaceOrWithdrawLeaf to useInfrastructureTrust;
    dependency <'HL-CERT-RENEWAL-PLAN'> from replaceOrWithdrawLeaf to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-CERT-RENEWAL-STATE'> from replaceOrWithdrawLeaf to HomelabControlWriteCoverage::'OpenXPKI issuer state';

    use case <'HL-UC-TRUST-RECOVER'> recoverIssuer : SYSMOD::SystemUseCase {
        subject authority : CertificateIssuance = CryptographicTrustLogicalArchitecture::issuer;
        actor administrator : Administrator = context.Administrators;
        objective { doc /* Resume the original issuance and revocation history under one authorized writer. */ }
        doc Scenario /* Fence the former writer. Recover the accepted identity, current
            history, policy and original key access from compatible independent inputs.
            Refuse an incomplete set or uncertain history. Review readiness again before
            resuming writes. Time service return and restored protection separately.
            A lost issuer gives no authority to initialize a replacement root or issuer. */
    }
    dependency <'HL-TRUST-RECOVER-AUTHORITY'> from recoverIssuer to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-TRUST-RECOVER-PLAN'> from recoverIssuer to HomelabRecoveryRequirements::failureRestoration;
    dependency <'HL-TRUST-RECOVER-INPUTS'> from recoverIssuer
        to BootstrapLogicalArchitecture::execution::recoveryInputs;
    dependency <'HL-TRUST-RECOVER-REVIEW'> from recoverIssuer
        to CryptographicTrustFunctionalArchitecture::AssessIssuerActivation;
}
