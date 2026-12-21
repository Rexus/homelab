package HomelabTrustAndEvidenceContracts {
    doc /* Intended contracts recovered from f69366a capability guides and reviewed against
        their retained docs/reference/capabilities/ owners on 2026-12-05. Existing capability
        usages specialize these reusable types; no second operational inventory is introduced.
        Contracts, repository-observed profiles and planned assessments remain distinct. */

    part def DedicatedAuthorityVmExecution {
        doc /* Dedicated VM execution boundary for directory/identity issuance or infrastructure
            issuance, separate from the Control KaaS runtime. Accepted members, credentials,
            local state, DNS/time and key inputs must support independent startup/recovery.
            This aggregate provider role selects no VM count, host, operating system or physical
            failure domain. Sharing Proxmox resources does not supply physical independence. */
    }
    part def IndependentOperationsVmExecution {
        doc /* Operations execution outside the cluster being observed. Logging and independent
            health retain their own service, access and recovery path when Control KaaS or Tier 1
            telemetry/normal SSO is unavailable. This is a VM-provider contract, not another host
            or a claim of independent power, storage, network or physical failure domains. */
    }

    item def SignedPublicTrustObject {
        doc /* Public signed object, never a private signing key, unseal share or administrative
            credential. Its original signer/identity, validity and intended use remain verifiable. */
    }
    item def PublicCaCertificate specializes SignedPublicTrustObject;
    item def SignedCertificateRevocationList specializes SignedPublicTrustObject;
    port def PublicTrustObjectInput { in item objects[0..*] : SignedPublicTrustObject; }
    port def PublicTrustObjectOutput { out item objects[0..*] : SignedPublicTrustObject; }
    part def PublicTrustObjectPublication {
        port submission : PublicTrustObjectInput;
        port distribution : PublicTrustObjectOutput;
        item retainedObjects[0..*] : SignedPublicTrustObject;
        doc Contract /* Publish accepted CA certificates and signed CRLs at their stable public
            locations without issuance-portal, IdP or cluster login. Verifiers authenticate signer,
            identity, validity/freshness and rollback policy; a reachable expired object is not
            fresh revocation information. Preserve embedded locations for existing certificates.
            Publishing or mirroring does not confer signing, issuer-administration or root access.
            A mirror cannot renew a CRL while its signer is unavailable. No OCSP service is implied.
            Required outage scope, freshness deadlines and actual endpoint qualification remain
            explicit site inputs; a single combined issuer/publication host is not automatic HA. */
        doc SourceStatus /* Intended contract: 08-cryptography/01-certificate-authority.md,
            service boundaries, enrollment/publication and revocation availability. The current
            implementation can colocate publication with the issuer; independent replication
            is a qualified alternative, not a commissioned extra service or count here. */
    }

    item def EvidenceSubmission {
        doc /* Submitted original message and transport context. Producer-supplied identity,
            tier/project labels and transport acknowledgment are not protected acceptance. */
    }
    item def ProtectedEvidenceRecord {
        doc /* Retained original plus authenticated source identity, receiver-owned scope and
            source/receive timestamps. Preserve original messages and integrity interpretation. */
    }
    item def <'HL-EVIDENCE-EVENT-IDENTITY'> EvidenceEventIdentity {
        attribute operationIdentity : ScalarValues::String;
        attribute eventIdentity : ScalarValues::String;
        attribute contentIdentity : ScalarValues::String;
        doc /* Stable correlation for the receipt-qualified path. Intent and distinct terminal
            outcomes have their own event/content identities within an operation. The immutable
            content identity covers the actual accepted event, not only caller-supplied labels.
            No digest algorithm or credential value is selected. Generic raw telemetry does not
            acquire mandatory operation identifiers merely by using EvidenceSubmission. */
    }
    item def ReceiptEligibleEvidenceSubmission specializes EvidenceSubmission, EvidenceEventIdentity {
        attribute claimedProducerIdentity : ScalarValues::String;
        attribute claimedScopeIdentity : ScalarValues::String;
        doc /* Claims require independent authentication, scope derivation and content verification
            at intake. Existing uncorrelated/raw/NAS streams remain generic submissions, not
            automatically eligible for a producer-visible durable receipt. */
    }
    item def ReceiptEligibleEvidenceRecord specializes ProtectedEvidenceRecord, EvidenceEventIdentity {
        ref item original : ReceiptEligibleEvidenceSubmission;
        attribute authenticatedProducerIdentity : ScalarValues::String;
        attribute receiverScopeIdentity : ScalarValues::String;
        attribute acceptanceIdentity : ScalarValues::String;
        bind operationIdentity = original.operationIdentity;
        bind eventIdentity = original.eventIdentity;
        bind contentIdentity = original.contentIdentity;
        doc /* Receiver-derived authenticated producer/scope and durable acceptance identity.
            The original, idempotency index and acceptance identity share the qualified commit
            boundary. An already committed identical event is recognized after failover/restart;
            reusing its event identity for different content/scope is rejected, not overwritten. */
    }
    item def <'HL-EVIDENCE-DURABLE-RECEIPT'> DurableEvidenceReceipt specializes EvidenceEventIdentity {
        ref item record : ReceiptEligibleEvidenceRecord;
        attribute authenticatedProducerIdentity : ScalarValues::String;
        attribute receiverScopeIdentity : ScalarValues::String;
        attribute receiptIdentity : ScalarValues::String;
        bind operationIdentity = record.operationIdentity;
        bind eventIdentity = record.eventIdentity;
        bind contentIdentity = record.contentIdentity;
        bind authenticatedProducerIdentity = record.authenticatedProducerIdentity;
        bind receiverScopeIdentity = record.receiverScopeIdentity;
        bind receiptIdentity = record.acceptanceIdentity;
        doc /* Producer-visible acknowledgment of this original event's qualified durable intake,
            not TCP receipt, queue admission, a snapshot or completed archival backup. The producer
            verifies receipt origin/integrity and exact correlation under independently retained
            trust before releasing its pending event; a type name or self-asserted flag is not proof.
            Lost reply/retry returns the same committed acceptance identity without repeating the
            original operation. Issuing this receipt reports the same event's commit and requires
            no further receipt for receipt emission; logging administration retains its audit policy. */
    }
    item def ApprovedEvidenceProjection {
        doc /* Separately authorized, scoped/redacted query copy. It is not the protected original
            or a credential for archive reads, retention administration or source impersonation. */
    }
    item def EvidenceInterpretation {
        doc /* Portable schema, source catalogue, clock/timezone notes, sequence ranges and
            integrity manifests; trusted verification inputs remain independently retained. */
    }
    item def ProtectedEvidenceCheckpoint {
        item records[0..*] : ProtectedEvidenceRecord;
        item interpretation : EvidenceInterpretation;
        doc /* Identified checkpoint covered by the selected completed protection/copy boundary.
            Snapshot, retention lock and independent backup completion are distinct observations.
            An intact logical volume is the recovery subject, not an arbitrary RAID/Ceph disk. */
    }
    port def EvidenceSubmissionInput { in item records[0..*] : EvidenceSubmission; }
    port def EvidenceProjectionOutput { out item copies[0..*] : ApprovedEvidenceProjection; }
    port def EvidenceProjectionInput { in item copies[0..*] : ApprovedEvidenceProjection; }
    port def EvidenceCheckpointOutput { out item checkpoints[0..*] : ProtectedEvidenceCheckpoint; }
    port def EvidenceCheckpointInput { in item checkpoints[0..*] : ProtectedEvidenceCheckpoint; }
    port def DurableEvidenceSubmissionInput { in item records[0..*] : ReceiptEligibleEvidenceSubmission; }
    port def DurableEvidenceSubmissionOutput { out item records[0..*] : ReceiptEligibleEvidenceSubmission; }
    port def EvidenceReceiptOutput { out item receipts[0..*] : DurableEvidenceReceipt; }
    port def EvidenceReceiptInput { in item receipts[0..*] : DurableEvidenceReceipt; }
    part def EvidenceProducerContract {
        port submissions : DurableEvidenceSubmissionOutput;
        port receipts : EvidenceReceiptInput;
        item pending[0..*] : ReceiptEligibleEvidenceSubmission;
        doc /* Reusable qualified producer role, not a deployed agent or another inventory.
            Keep the event pending until a trusted receipt matches authenticated producer/scope,
            operation, event and immutable content. Lost/unverified replies are uncertain: retry
            the same identity and reconcile duplicates, not issue a new operation or assume failure.
            Unavailable protection or full queues apply backpressure/blocking within admitted
            bounds; no silent drop or transport success may substitute for durable acceptance.
            Spool sizing, retry windows and selected protocol remain qualification inputs. */
    }
    part def EvidenceRetentionAuthority {
        doc /* Explicit retention/expiry custodian. Separate producer, archive-writer, reader,
            analytics-administrator and retention privileges even if one person holds several
            roles. Trusted-administrator snapshots and storage-enforced locks have different
            bypass/trust assumptions; neither a read-only share nor no-prune job proves WORM. */
    }
    part def ProtectedEvidenceArchive {
        port submissions : EvidenceSubmissionInput;
        port <'HL-EVIDENCE-DURABLE-SUBMISSIONS'> durableSubmissions : DurableEvidenceSubmissionInput;
        port <'HL-EVIDENCE-DURABLE-RECEIPTS'> durableReceipts : EvidenceReceiptOutput;
        port approvedCopies : EvidenceProjectionOutput;
        port acceptedCheckpoints : EvidenceCheckpointOutput;
        ref part retentionAuthority : EvidenceRetentionAuthority;
        item originals[0..*] : ProtectedEvidenceRecord;
        item retainedReceipts[0..*] : DurableEvidenceReceipt;
        doc Authority /* Authenticate registered producers, derive their allowed scope and reject
            forged source claims. Submission is append-only service use, not archive query,
            modification/deletion or storage credentials. Isolate queues and enforce admitted
            rate/size bounds. Authorized readers receive their scope with recorded access;
            Tier 1 analytics administration cannot erase Tier 0 originals or their backups.
            Independent custody has no online submission route from offline-root ceremonies. */
        doc PortableAcceptance /* Retain native UTF-8 JSON Lines or documented syslog segments,
            interpretation/integrity material and a separately held reader/decryption kit.
            Authorized read-only inspection of an intact retained checkpoint must not require
            FreeIPA, IdP, Kubernetes, Vault, OpenSearch or the inventory service. Encryption and
            custody still apply. Search indexes are rebuildable projections, not the sole copy.
            Name the protected acceptance boundary and the durable copies before releasing source
            records; duplicates are allowed and transport acknowledgment is not archive commit. */
        doc DurableIntake /* Owner-accepted receipt contract, 2026-12-06. Only the authenticated,
            authorized, exact-content record committed under the accepted any-one-physical-host-
            failure contract may yield a durable receipt. Preserve acknowledged records and newly
            acknowledged writes during the resulting degraded operation until repair; this does
            not add a second simultaneous host-failure requirement. Never lower protection to
            acknowledge while required durability, safe writer authority or capacity is absent.
            Intake, credentials/trust, idempotency state and recovery remain usable without Control
            KaaS, IdP or Vault; observing those services must not create an audit startup cycle.
            These typed ports distinguish acceptance contracts, not selected sockets or products.
            Archive checkpoints, retention protection and independent backup remain separate;
            journal trim/handoff must preserve qualified retained copies for the declared scope. */
        doc ObservedProfileGap /* The retained initial NAS profile releases on transport submission
            and protects completed checkpoints asynchronously; its exposed tail is bounded-loss.
            Preserve source journals/files for the declared replay window and observe actual lag.
            That profile does not establish zero loss for every acknowledged Control write.
            Do not rename returned success or lower HL-REQ-CONTROL-WRITES to hide the gap; qualify
            the actual success boundary, durable protection and failure scope before satisfaction.
            Storage copies in the same pool are not independent device/site failure domains. */
        doc SourceStatus /* Intended authority/format/acceptance rules and observed-profile gap:
            11-operations/01-protected-logging.md and 02-log-retention.md; repository owners
            tier-0/ansible/roles/syslog_ng, logging_archive and logging_backup. No read, retention,
            independent-copy or host-loss acceptance result is claimed. */
    }

    part <'HL-EVIDENCE-RECEIPT-EXCHANGE'> 'Qualified audit receipt exchange' {
        ref part <'HL-EVIDENCE-ACKNOWLEDGING-SERVICE'> 'Acknowledging Control service' : EvidenceProducerContract;
        ref part <'HL-EVIDENCE-INDEPENDENT-INTAKE'> 'Independent protected intake' : ProtectedEvidenceArchive =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        flow <'HL-EVIDENCE-TERMINAL-SUBMISSION'> 'Committed terminal outcome'
            from 'Acknowledging Control service'.submissions.records
            to 'Independent protected intake'.durableSubmissions.records;
        flow <'HL-EVIDENCE-CORRELATED-RECEIPT'> 'Matching durable receipt'
            from 'Independent protected intake'.durableReceipts.receipts
            to 'Acknowledging Control service'.receipts.receipts;
        doc Scope /* Accepted to-be interaction for a service that owns an audit-required write.
            The typed interactions use the existing protected logging responsibility. They select
            no deployment realization, network route, storage product or runtime result. */
        doc Response /* Acknowledge only after the state durability and exact independent receipt
            checks defined by HL-CONTROL-AUDIT-SUCCESS-GATE. An absent, untrusted or mismatched
            receipt keeps the result pending or uncertain. Reconcile the original operation and
            event after a timeout or crash without applying the mutation again. */
    }
    dependency <'HL-EVIDENCE-RECEIPT-SUCCESS-GATE'> 'Control acknowledgment guard'
        from 'Qualified audit receipt exchange' to HomelabRecoveryRequirements::AuditRequiredControlSuccess;
    dependency <'HL-EVIDENCE-RECEIPT-INTAKE-DECISION'> 'Qualified issuance decision'
        from 'Qualified audit receipt exchange' to acceptEvidence;

    item def EvidenceAcceptanceFinding {
        item record : ReceiptEligibleEvidenceRecord;
        attribute producerAuthenticated : ScalarValues::Boolean;
        attribute scopeAuthorized : ScalarValues::Boolean;
        attribute contentVerified : ScalarValues::Boolean;
        attribute identityNotConflicting : ScalarValues::Boolean;
        attribute recordDurablyCommitted : ScalarValues::Boolean;
        attribute singleHostFailureContractMet : ScalarValues::Boolean;
        attribute writerAuthorityEstablished : ScalarValues::Boolean;
        doc /* Findings from the actual independent intake implementation, not producer-set flags
            or model test results. Durability includes original/receipt-idempotency state and the
            required persistent protection/flushes. No service quorum, storage or protocol is chosen.
            Missing/unverified findings do not establish receipt eligibility. */
    }
    action def AssessEvidenceAcceptance {
        in item submission : ReceiptEligibleEvidenceSubmission;
        out item finding : EvidenceAcceptanceFinding;
        bind finding.record.original = submission;
        doc /* Authenticate the actual producer and derive its allowed scope, verify the submitted
            immutable content and identity reuse, then establish the qualified commit. A matching
            previously committed event reuses its record/acceptance identity; conflicting reuse is
            rejected. Persist/recover that decision with the original before acknowledging. */
    }
    action def IssueDurableEvidenceReceipt {
        in item record : ReceiptEligibleEvidenceRecord;
        out item receipt : DurableEvidenceReceipt;
        bind receipt.record = record;
    }
    constraint def <'HL-EVIDENCE-ELIGIBLE'> EvidenceReceiptEligible {
        in producerAuthenticated : ScalarValues::Boolean;
        in scopeAuthorized : ScalarValues::Boolean;
        in contentVerified : ScalarValues::Boolean;
        in identityNotConflicting : ScalarValues::Boolean;
        in recordDurablyCommitted : ScalarValues::Boolean;
        in singleHostFailureContractMet : ScalarValues::Boolean;
        in writerAuthorityEstablished : ScalarValues::Boolean;
        producerAuthenticated and scopeAuthorized and contentVerified and identityNotConflicting and
            recordDurablyCommitted and singleHostFailureContractMet and writerAuthorityEstablished
    }
    action def AcceptEvidenceSubmission {
        in item submission : ReceiptEligibleEvidenceSubmission;
        out item receipt[0..1] : DurableEvidenceReceipt =
            if receiptEligible ? issue.receipt else null;
        action assess : AssessEvidenceAcceptance {
            in item :>> submission = AcceptEvidenceSubmission::submission;
        }
        attribute receiptEligible : ScalarValues::Boolean = EvidenceReceiptEligible(
            assess.finding.producerAuthenticated, assess.finding.scopeAuthorized,
            assess.finding.contentVerified, assess.finding.identityNotConflicting,
            assess.finding.recordDurablyCommitted, assess.finding.singleHostFailureContractMet,
            assess.finding.writerAuthorityEstablished);
        action issue : IssueDurableEvidenceReceipt {
            in item :>> record = AcceptEvidenceSubmission::assess.finding.record;
        }
        action withheld {
            doc /* No durable receipt: keep valid unaccepted evidence pending/backpressured or
                report rejection under policy. Neither outcome is protected durable acceptance. */
        }
        first start;
        then assess;
        then decide;
        if receiptEligible then issue;
        else withheld;
    }
    action <'HL-FN-EVIDENCE-ACCEPTANCE'> acceptEvidence : AcceptEvidenceSubmission;
    allocation <'HL-ALLOC-EVIDENCE-ACCEPTANCE'> allocate acceptEvidence
        to HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
    dependency <'HL-EVIDENCE-DURABILITY-GUARD'> from acceptEvidence
        to HomelabRecoveryRequirements::controlWriteDurability;

    item def RecoveryMaterial {
        doc /* A selected dataset's data, media/objects, versions, original identities,
            configuration, credentials, keys or independently usable code/tools. Membership
            is selected per subject; secret values do not belong in this model. */
    }
    item def CompatibleRecoverySet {
        item material[1..*] : RecoveryMaterial;
        item <'HL-RECOVERY-SOFTWARE-MATERIAL'> software[0..*] :
            SoftwareIntakeLogicalArchitecture::RetainedSoftware subsets material;
        doc /* One identified, compatible recovery set for its selected subject/checkpoint.
            Include required application/database/media state, configuration, original identities,
            keys and version/schema compatibility. Independent successful backup jobs are not
            automatically an atomic recovery point. VM jobs do not implicitly cover external PVCs,
            application objects or NAS shares. Continuous archive and periodic copies have
            different recovery limits; selected products define quiescing and restore validation. */
    }
    part def CompatibleRecoveryService {
        port checkpoints : EvidenceCheckpointInput;
        item recoverySets[0..*] : CompatibleRecoverySet;
        doc Contract /* A backup executor may read selected sources and create/verify authorized
            copies; recovery reads those copies and restores an approved isolated target.
            Retention expiry is separately authorized. Required inputs and access must survive
            the recovery target and normal identity/source/dashboard loss. Another directory,
            snapshot or RAID member in the source pool does not supply an independent copy.
            Establish compatible restore points and functional/data/identity probes per dataset.
            Record measured recovery time, missing records and actual failure bounds; configured
            schedules and successful copy jobs alone establish neither RPO nor RTO. */
        doc SourceStatus /* Intended contract: 11-operations/04-backup-recovery.md and
            docs/operations/06-resilience/backups/recovery-set.md. Dataset membership, custody,
            exact product recovery procedures and site observations remain unqualified. */
    }
}
