package HomelabSecretAccess {
    doc /* Source-recovered trust consumption, reviewed 2026-12-06: retained capabilities/
        08-cryptography/08-secrets.md#certificate-and-secret-consumption. Reuses the existing
        secret service, protected logging and representative Applications consumer; this is
        not a mandate that every application uses that service or one authentication method.
        No product, endpoint, installed population or operational dependency is selected. */

    item def SecretAccessRequest {
        attribute operationIdentity : ScalarValues::String;
        attribute claimedConsumerIdentity : ScalarValues::String;
        attribute secretScopeIdentity : ScalarValues::String;
        attribute pathIdentity : ScalarValues::String;
        attribute requestedOperationIdentity : ScalarValues::String;
    }
    constraint def <'HL-SECRET-READ-ALLOWED'> SecretReadAllowed {
        in attribute trustedServiceConnection : ScalarValues::Boolean;
        in attribute authenticated : ScalarValues::Boolean;
        in attribute identityScopeBindingVerified : ScalarValues::Boolean;
        in attribute pathPermitted : ScalarValues::Boolean;
        in attribute operationPermitted : ScalarValues::Boolean;
        trustedServiceConnection and authenticated and identityScopeBindingVerified and
            pathPermitted and operationPermitted
    }
    item def SecretAccessAssessment {
        ref item request : SecretAccessRequest;
        attribute authenticatedPrincipalIdentity : ScalarValues::String;
        attribute trustedServiceConnection : ScalarValues::Boolean;
        attribute authenticated : ScalarValues::Boolean;
        attribute identityScopeBindingVerified : ScalarValues::Boolean;
        attribute pathPermitted : ScalarValues::Boolean;
        attribute operationPermitted : ScalarValues::Boolean;
        attribute permitted : ScalarValues::Boolean = SecretReadAllowed(trustedServiceConnection,
            authenticated, identityScopeBindingVerified, pathPermitted, operationPermitted);
        doc /* Findings from the consumer's validated service trust and the secret service's
            actual authentication/path-operation policy. Login, connectivity or a claimed
            tenant label alone never authorizes another scope, management or retention access. */
    }
    item def ProtectedCredentialResult {
        ref item request : SecretAccessRequest;
        doc /* Opaque authorized result, not a secret value stored in the model or audit event.
            This read scenario does not select dynamic-secret creation, rotation or a common
            workload/human authentication method. Those lifecycle operations retain their
            selected ownership, policy and any applicable Control write/receipt obligations. */
    }
    item def SecretAccessOutcome {
        ref item request : SecretAccessRequest;
        ref item credential[0..1] : ProtectedCredentialResult;
    }
    item def SecretAccessAuditEvent specializes HomelabTrustAndEvidenceContracts::EvidenceSubmission {
        ref item request : SecretAccessRequest;
        attribute resultProvided : ScalarValues::Boolean;
        doc /* Non-secret operation/scope/path correlation and provided/refused result only.
            Requester identity/scope claims remain untrusted. No reference reaches a protected
            credential result or reusable authentication material. Protected intake derives its
            trusted producer scope; this generic read audit claims no durable-write receipt. */
    }
    action def ValidateSecretServiceTrust {
        in item request : SecretAccessRequest;
        out attribute trusted : ScalarValues::Boolean;
        doc /* The consumer verifies its selected service identity/trust before presenting
            authentication material. Connectivity alone or an arbitrary reachable endpoint
            cannot establish trusted service identity. No credential value is modeled. */
    }
    action def AssessSecretAccess {
        in item request : SecretAccessRequest;
        in attribute trustedServiceConnection : ScalarValues::Boolean;
        out item assessment : SecretAccessAssessment;
        bind assessment.request = request;
        bind assessment.trustedServiceConnection = trustedServiceConnection;
    }
    action def ProvideScopedCredential {
        in item request : SecretAccessRequest;
        in item assessment : SecretAccessAssessment;
        out item credential : ProtectedCredentialResult;
        out item outcome : SecretAccessOutcome;
        bind assessment.request = request;
        bind credential.request = request;
        bind outcome.request = request;
        bind outcome.credential = credential;
    }
    action def RefuseSecretAccess {
        in item request : SecretAccessRequest;
        out item credential[0] : ProtectedCredentialResult;
        out item outcome : SecretAccessOutcome;
        bind outcome.request = request;
        bind outcome.credential = credential;
    }
    action def RecordSecretAccess {
        in item outcome : SecretAccessOutcome;
        out item auditEvent : SecretAccessAuditEvent;
        attribute resultProvided : ScalarValues::Boolean = SequenceFunctions::size(outcome.credential) == 1;
        bind auditEvent.request = outcome.request;
        bind auditEvent.resultProvided = resultProvided;
    }
    action def RetrieveScopedSecret {
        in item request : SecretAccessRequest;
        out item outcome : SecretAccessOutcome =
            if not trust.trusted ? refuse.outcome else
            (if assess.assessment.permitted ? retrieve.outcome else refuse.outcome);
        out item audit : SecretAccessAuditEvent = recordAccess.auditEvent;
        action trust : ValidateSecretServiceTrust { in item :>> request = RetrieveScopedSecret::request; }
        action assess : AssessSecretAccess {
            in item :>> request = RetrieveScopedSecret::request;
            in attribute :>> trustedServiceConnection = RetrieveScopedSecret::trust.trusted;
        }
        action retrieve : ProvideScopedCredential {
            in item :>> request = RetrieveScopedSecret::request;
            in item :>> assessment = RetrieveScopedSecret::assess.assessment;
        }
        action refuse : RefuseSecretAccess { in item :>> request = RetrieveScopedSecret::request; }
        action recordAccess : RecordSecretAccess { in item :>> outcome = RetrieveScopedSecret::outcome; }
        first start;
        then trust;
        then decide;
        if trust.trusted then assess;
        else rejected;
        first assess;
        then decide;
        if assess.assessment.permitted then retrieve;
        else rejected;
        merge rejected;
        then refuse;
        first retrieve;
        then audited;
        first refuse;
        then audited;
        merge audited;
        then recordAccess;
        doc /* Alternative permitted/refused results converge on access-audit generation.
            Actual audit availability/failure handling follows the selected service policy;
            this read-only path does not universally require a Control-write success receipt. */
    }

    action <'HL-FN-SCOPED-SECRET-ACCESS'> scopedSecretAccess : RetrieveScopedSecret;

    allocation <'HL-SECRET-POLICY'> allocate scopedSecretAccess.assess
        to HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
    allocation <'HL-SECRET-CONSUMER-TRUST'> allocate scopedSecretAccess.trust
        to HomelabLogicalArchitecture::context.homelab.Applications;
    allocation <'HL-SECRET-RETRIEVAL'> allocate scopedSecretAccess.retrieve
        to HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
    doc SecretAuditOwnership /* Secret-service access decisions are recorded by that service;
        a consumer-side trust refusal is recorded at its rejecting consumer boundary. This
        shared outcome-envelope step is not universally allocated to an unreachable server.
        Actual producers retain their existing authenticated protected-intake scopes. */

    flow <'HL-SECRET-ACCESS-EVIDENCE'> 'Scoped secret access audit'
        from scopedSecretAccess.audit to
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging'.submissions.records;

    use case <'HL-UC-SCOPED-SECRET-ACCESS'> retrieveScopedSecret : SYSMOD::SystemUseCase {
        subject secrets : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        actor consumer : HomelabLogicalArchitecture::ApplicationService =
            HomelabLogicalArchitecture::context.homelab.Applications;
        ref action workflow : RetrieveScopedSecret = scopedSecretAccess;
        doc Scenario /* The selected consumer validates service trust and authenticates using its
            selected workload/operator integration. Actual service policy permits the requested
            path and operation within that authenticated scope. Return only that opaque result
            and record access; failed trust/authentication/scope/path/operation returns no secret.
            The consumer retains its own authorization and credential lifecycle. Ordinary access
            never grants secret-service administration, another tenant or signing authority. */
    }

    requirement <'HL-REQ-SCOPED-SECRET-ACCESS'> scopedSecretBoundary : SYSMOD::ExtendedRequirement {
        subject secrets : HomelabCapabilityArchitecture::SecretService;
        frame HomelabConcept::operationalNeeds;
        require constraint { doc /* The secret service shall return credential material only
            through its accepted trusted connection and authenticated consumer's permitted
            scope, path and operation, and record access through the selected audit integration.
            Authentication or access shall grant neither another scope nor administration. */ }
    }

    verification def <'HL-VC-SCOPED-SECRET-ACCESS'> assessScopedSecretAccess {
        subject secrets : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        objective { verify scopedSecretBoundary; }
        doc Method /* Planned isolated trust/authentication/permission and audit inspection;
            not executed. Use actual selected workload/human integration, not asserted flags. */
        doc Setup /* Select one accepted consumer, service trust, scope/path/operation policy
            and protected audit route. Prepare wrong trust/identity, second scope, forbidden
            path/operation and administration attempts. Keep credential payload out of evidence. */
        doc Action /* Exercise permitted retrieval and every refusal, including authenticated
            but forbidden requests and forged scope claims. Inspect actual service decisions,
            returned content and correlated audit records. Review selected audit-failure policy
            and independent recovery separately from ordinary login; no IdP dependency is added. */
        doc Acceptance /* Only the permitted result is returned. Denials expose no protected
            credential or administrative authority, and access outcomes have the required audit
            evidence without credential payload. Missing policy, audit or trust observations
            remain uncovered; successful read access proves no rotation or recovery result. */
    }

    dependency <'HL-SECRET-CASE-SCENARIO'> from assessScopedSecretAccess to retrieveScopedSecret;

    use case <'HL-UC-SECRET-LIFECYCLE'> replaceScopedCredential : SYSMOD::SystemUseCase {
        subject secrets : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        doc Scenario /* The owner identifies the issuing authority, protected binding, exact
            consumer set, independent recovery material and retirement deadline. For planned
            overlap, qualify the replacement at every consumer before retiring the old grant.
            On suspected exposure first contain the authority under the incident plan, then
            reissue. After revocation or exposure never roll back to the old credential. */
    }
    dependency <'HL-SECRET-LIFECYCLE-READ'> from replaceScopedCredential to retrieveScopedSecret;

    requirement <'HL-REQ-SECRET-LIFECYCLE'> secretLifecycleBoundary : SYSMOD::ExtendedRequirement {
        subject secrets : HomelabCapabilityArchitecture::SecretService;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* The secret service shall restrict replacement distribution to the approved
                scope and prevent release of retired authority after recovery. The owner
                shall verify actual acceptance by the intended consumers and withdrawal at
                the issuing service before declaring the transition complete. */
        }
    }
    dependency <'HL-SECRET-LIFECYCLE-ORIGIN'> from secretLifecycleBoundary to replaceScopedCredential;
    dependency <'HL-SECRET-LIFECYCLE-CUSTODY'> from secretLifecycleBoundary
        to HomelabRecoveryRequirements::tier0Recovery;

    constraint def <'HL-SECRET-REPLACEMENT'> ReplacementDistributed {
        in attribute previousBinding : ScalarValues::String;
        in attribute replacementBinding : ScalarValues::String;
        in attribute approvedConsumers : ScalarValues::String;
        in attribute verifiedConsumers : ScalarValues::String;
        in attribute ownerAuthorized : ScalarValues::Boolean;
        in attribute writesQualified : ScalarValues::Boolean;
        doc /* Use opaque version identifiers and independently observed manifests of
            consumer identities, scopes and operations. Include only consumers proven
            to use the replacement with required denial and protected audit checks.
            Equal population counts alone cannot establish the same set. */
        ownerAuthorized and writesQualified and previousBinding != "" and replacementBinding != ""
            and previousBinding != replacementBinding and approvedConsumers != ""
            and approvedConsumers == verifiedConsumers
    }
    constraint def <'HL-SECRET-RETIREMENT'> RetirementVerified {
        in attribute exposureSuspected : ScalarValues::Boolean;
        in attribute cutoverBeforeRevocation : ScalarValues::Boolean;
        in attribute containedBeforeReissue : ScalarValues::Boolean;
        in attribute oldReadDenied : ScalarValues::Boolean;
        in attribute oldUseDenied : ScalarValues::Boolean;
        in attribute copiesAccountedFor : ScalarValues::Boolean;
        in attribute deadlineMet : ScalarValues::Boolean;
        doc /* One planned overlap or one incident. Withdrawal of read permission cannot
            invalidate an already distributed value. Verify refusal at the resource that
            accepts it, including outstanding sessions and leases under the selected policy.
            Retained backups may still hold protected copies. */
        (if exposureSuspected ? containedBeforeReissue else cutoverBeforeRevocation)
            and oldReadDenied and oldUseDenied and copiesAccountedFor and deadlineMet
    }
    constraint def <'HL-SECRET-RECOVERED-BINDING'> RestoredBindingSafe {
        in attribute replacementBinding : ScalarValues::String;
        in attribute reconciledBinding : ScalarValues::String;
        in attribute independentRestore : ScalarValues::Boolean;
        in attribute retiredAuthorityDenied : ScalarValues::Boolean;
        independentRestore and retiredAuthorityDenied and replacementBinding != ""
            and replacementBinding == reconciledBinding
    }
    action <'HL-FN-SECRET-LIFECYCLE'> checkSecretLifecycle {
        in attribute previousBinding : ScalarValues::String;
        in attribute replacementBinding : ScalarValues::String;
        in attribute approvedConsumers : ScalarValues::String;
        in attribute verifiedConsumers : ScalarValues::String;
        in attribute ownerAuthorized : ScalarValues::Boolean;
        in attribute writesQualified : ScalarValues::Boolean;
        in attribute exposureSuspected : ScalarValues::Boolean;
        in attribute cutoverBeforeRevocation : ScalarValues::Boolean;
        in attribute containedBeforeReissue : ScalarValues::Boolean;
        in attribute oldReadDenied : ScalarValues::Boolean;
        in attribute oldUseDenied : ScalarValues::Boolean;
        in attribute copiesAccountedFor : ScalarValues::Boolean;
        in attribute deadlineMet : ScalarValues::Boolean;
        in attribute reconciledBinding : ScalarValues::String;
        in attribute independentRestore : ScalarValues::Boolean;
        in attribute retiredAuthorityDenied : ScalarValues::Boolean;
        out attribute distributed : ScalarValues::Boolean = ReplacementDistributed(previousBinding,
            replacementBinding, approvedConsumers, verifiedConsumers, ownerAuthorized, writesQualified);
        out attribute retired : ScalarValues::Boolean = RetirementVerified(exposureSuspected,
            cutoverBeforeRevocation, containedBeforeReissue, oldReadDenied, oldUseDenied,
            copiesAccountedFor, deadlineMet);
        out attribute recovered : ScalarValues::Boolean = RestoredBindingSafe(replacementBinding,
            reconciledBinding, independentRestore, retiredAuthorityDenied);
        out attribute qualified : ScalarValues::Boolean = distributed and retired and recovered;
        doc /* Assess one selected transition. Independent restore qualifies recovery
            separately from the live cutover. Never delay containment for a failed check.
            Withhold writesQualified for unknown classifications, uncertain commits or
            missing required receipts. Reconcile the original operation before retrying. */
    }
    dependency <'HL-SECRET-DISTRIBUTION-EVIDENCE'> from checkSecretLifecycle::verifiedConsumers
        to assessScopedSecretAccess;
    dependency <'HL-SECRET-WRITE-OUTCOME'> from checkSecretLifecycle::writesQualified
        to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;
    dependency <'HL-SECRET-WRITE-DURABILITY'> from checkSecretLifecycle::writesQualified
        to HomelabRecoveryVerificationCases::assessControlHostLossWrites;
    dependency <'HL-SECRET-RESTORE-SET'> from checkSecretLifecycle::independentRestore
        to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;

    verification <'HL-VC-SECRET-LIFECYCLE'> assessSecretLifecycle {
        subject secrets : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        objective { verify secretLifecycleBoundary; }
        doc Method /* Exercise planned overlap and incident containment separately. Keep
            opaque references to the approved and observed binding and consumer sets.
            Try a different consumer with the same population size, a stale client and a
            removed grant whose previously issued value still works at the target.
            Withhold closure on each mismatch. Verify the deadline and retain misses.
            For a failed cutover use the owner's restoration plan and approved SLA. */
        doc Recovery /* In isolation recover the original service identity, state and
            seal access without routine SSO or the failed service. Reconcile leases and
            current issuer state before reconnecting. Check revoked authority remains
            unusable and only the approved replacement works. Redact all secret material.
            The synthetic fixture checks decision logic only. Site evidence is open. */
    }
    dependency <'HL-SECRET-LIFECYCLE-CHECK'> from assessSecretLifecycle to checkSecretLifecycle;
    dependency <'HL-SECRET-LIFECYCLE-PLACEMENT'> 'For the Stage 6 Vault selection'
        from assessSecretLifecycle to VaultServerDeploymentProfiles::'Stage 06 secret service deployment';
    dependency <'HL-SECRET-LIFECYCLE-RECOVERY'> from assessSecretLifecycle
        to HomelabRecoveryVerificationCases::assessTier0Recovery;
    dependency <'HL-SECRET-LIFECYCLE-SLA'> from assessSecretLifecycle
        to HomelabRecoveryVerificationCases::assessFailureRestoration;
    case <'HL-VAL-SECRET-LIFECYCLE'> validateSecretLifecycle {
        subject secrets : HomelabCapabilityArchitecture::SecretService =
            HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner and operator identify affected consumers, contain an
                exposure and recover without restoring a withdrawn grant? */
        }
        doc Decision /* Present an interrupted cutover and an older recovery copy.
            Ask which recovery route is safe, who can authorize it and what remains
            inaccessible. Retain their judgment separately from the technical findings. */
    }
    dependency <'HL-SECRET-LIFECYCLE-VALIDATION'> from validateSecretLifecycle to assessSecretLifecycle;
    dependency <'HL-SECRET-LIFECYCLE-INTENT'> from validateSecretLifecycle to replaceScopedCredential;

    doc ImplementationProvenance /* Repository observations, not live enforcement: tier-0/
        ansible/roles/control_applications/tasks/vault.yml and vault-oidc.yml configure audit and
        bounded human roles/policies; they do not prove every workload/path integration.
        Certificate renewal and secret rotation retain separate lifecycle responsibilities;
        exact product protocols and commissioning evidence remain open. */
}
