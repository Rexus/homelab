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
    item def SecretAccessAssessment {
        ref item request : SecretAccessRequest;
        attribute authenticatedPrincipalIdentity : ScalarValues::String;
        attribute trustedServiceConnection : ScalarValues::Boolean;
        attribute authenticated : ScalarValues::Boolean;
        attribute identityScopeBindingVerified : ScalarValues::Boolean;
        attribute pathPermitted : ScalarValues::Boolean;
        attribute operationPermitted : ScalarValues::Boolean;
        attribute permitted : ScalarValues::Boolean = trustedServiceConnection and authenticated and
            identityScopeBindingVerified and pathPermitted and operationPermitted;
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

    doc ImplementationProvenance /* Repository observations, not live enforcement: tier-0/
        ansible/roles/control_applications/tasks/vault.yml and vault-oidc.yml configure audit and
        bounded human roles/policies; they do not prove every workload/path integration.
        Certificate renewal and secret rotation retain separate lifecycle responsibilities;
        exact product protocols and commissioning evidence remain open. */
}
