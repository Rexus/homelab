package HomelabTrustAndEvidenceVerification {
    doc /* Planned contract assessments for the source-backed trust/evidence increment,
        2026-12-05. No requirement or passing verdict is manufactured for trace coverage.
        All route, isolation, restoration and outage demonstrations need a separately
        authorized environment/task; defining a case authorizes no live disruption. */

    verification def <'HL-VC-TRUST-PUBLICATION'> assessPublicTrustObjects {
        subject publication : HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication =
            HomelabLogicalArchitecture::context.homelab.Trust.'Trust-object publication';
        objective {
            doc /* Assess the native public-object identity, freshness, privilege and stable
                retrieval contract; not a claim of issuer or whole-platform availability. */
        }
        doc Method /* Inspection and authorized verifier/route demonstration; not executed. */
        doc ReferenceSelection /* For the colocated OpenXPKI/Apache reference, inspect whether
            the selected installed bundle writer and read-only route agree on the effective public
            directory and embedded URLs. Follow native CA/CRL request IDs through actual completion.
            Retrieve the approved public issuer certificate and independently verify the signed
            issuer CRL and its freshness. Check the publication reader grants and designated public
            contents, including refusal of access to private custody and administrative functions.
            The configured timer, an enqueued workflow or a readable file alone is insufficient. */
        doc Setup /* Retain independent trusted signer references, original object identities,
            expected embedded locations and validity/rollback policy. Declare the required outage
            envelope and freshness deadlines. Keep issuer and publication authority distinct. */
        doc Action /* Transfer only authorized public root/issuer objects, retrieve them using a
            clean verifier without issuance-portal/IdP/cluster login, and check signature, issuer,
            identity, validity/freshness and unchanged embedded locations. Exercise invalid signer,
            expired/stale object and rollback variants. Within the declared outage envelope,
            exercise publication retrieval independently of the portal/signing workflow. */
        doc Acceptance /* Valid expected public objects are retrievable without privileged login;
            invalid, stale or wrong-identity objects are rejected by the verifier. Readers gain no
            signing key or issuer administration. Mirrored expired CRLs do not pass freshness.
            A single colocated publication host does not pass an unexercised host-loss envelope;
            undefined timing/scope or unavailable observations remain uncovered. */
    }
    dependency <'HL-VC-TRUST-PUBLICATION-CONTRACT'> 'Assesses public-object contract'
        from assessPublicTrustObjects to HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication;

    dependency <'HL-VC-TRUST-PUBLICATION-ISSUER-REFERENCE'> 'Assess selected issuer public-object supply'
        from assessPublicTrustObjects to HomelabIssuerProductArchitecture::'Infrastructure issuer reference';

    verification def <'HL-VC-PROTECTED-EVIDENCE'> assessEvidenceAuthority {
        subject archive : HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        objective { doc /* Assess authenticated append, scope, original/copy separation and
            the native privilege boundary, without asserting storage immutability. */ }
        doc Method /* Authorized producer/reader/administrator denial matrix; not executed. */
        doc Setup /* Select registered sources, receiver-derived tier/project scope, admitted
            limits and the declared snapshot/retention trust model. Prepare separate producer,
            archive-writer, reader, analytics-administrator and retention identities. */
        doc Action /* Submit valid records and forged source/scope claims. Attempt archive read,
            mutation/deletion and cross-scope access with producer and application identities.
            Alter a Tier 1 query copy under its administrator and inspect Tier 0 originals and
            independent copies. Exercise admitted rate/size and access-recording boundaries. */
        doc Acceptance /* Valid records retain authenticated source/scope/original content;
            impersonation and unauthorized scope/read/mutation/deletion are denied. Query-copy
            administration cannot alter/delete originals or obtain retention credentials.
            Privileged custodian bypass remains explicit under its selected trust model;
            a no-prune job or read-only share is not reported as WORM or read auditing. */
    }
    dependency <'HL-VC-EVIDENCE-AUTHORITY-CONTRACT'> 'Assesses evidence authority contract'
        from assessEvidenceAuthority to HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive;

    verification def <'HL-VC-TRUST-LOGGING'> assessTrustLoggingHandoff {
        subject issuer : HomelabCapabilityArchitecture::CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        objective { verify HomelabCertificateEnrollment::certificateEnrollmentBoundary; }
        doc Setup /* Planned infrastructure-issuer example. Start with retained local
            journal and audit records and the public trust path. Identify the owner
            classification for each persistent operation before allowing success.
            No first-install exemption follows from the absence of the receiver. */
        doc Method /* Follow one producer's public CSR through separate approval.
            Refuse an altered request, another workflow or unauthorized scope.
            After an uncertain response resume the same generation without repeating
            a committed issuance. A renewal has a distinct generation and workflow.
            Keep the previous installed identity until the entire replacement qualifies.
            Evaluate completion and retain a pending outcome when required audit evidence
            is absent. Exercise protected intake and receipt correlation separately. */
        doc Acceptance /* Compare the returned leaf, installed producer identity and
            receiver observation. Verify both peers, authorized source and receiver-derived
            scope. Locate the exact test event on protected storage. Reconcile the early
            records and any uncovered interval. An asynchronous checkpoint supplies
            neither a durable per-operation receipt nor a verdict about issuer recovery. */
    }
    dependency <'HL-VC-TRUST-LOGGING-FUNCTION'> from assessTrustLoggingHandoff
        to HomelabCertificateEnrollment::loggingHandoff;
    dependency <'HL-VC-TRUST-LOGGING-ISSUER'> from assessTrustLoggingHandoff
        to HomelabCertificateEnrollment::assessCertificateEnrollment;
    dependency <'HL-VC-TRUST-LOGGING-CHAIN'> from assessTrustLoggingHandoff
        to HomelabInfrastructureTrustChain::assessInfrastructureTrustPath;
    dependency <'HL-VC-TRUST-LOGGING-ORIGINAL'> from assessTrustLoggingHandoff to assessEvidenceAuthority;
    dependency <'HL-VC-TRUST-LOGGING-RECEIPT'> from assessTrustLoggingHandoff
        to HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites;

    case <'HL-VAL-TRUST-LOGGING'> validateTrustLoggingHandoff {
        subject archive : HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        actor operator : HomelabLogicalArchitecture::Administrator = HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can both roles commission and renew one producer, explain the preserved
                evidence and recover the same request without reporting a false success? */
        }
        doc Decision /* Walk the approved, refused and interrupted cases without routine
            SSO, Vault or search. Ask the operator to identify who may approve the request,
            what must wait, and how to find the original. Ask the service owner which
            evidence loss is acceptable and which writes must remain blocked. Record the
            decision and limitations separately from the technical findings. */
    }
    dependency <'HL-VAL-TRUST-LOGGING-INTENT'> from validateTrustLoggingHandoff
        to HomelabCertificateEnrollment::enrollCertificate;
    dependency <'HL-VAL-TRUST-LOGGING-FINDINGS'> from validateTrustLoggingHandoff to assessTrustLoggingHandoff;
    dependency <'HL-VAL-TRUST-LOGGING-CHECKPOINT'> from validateTrustLoggingHandoff to assessOfflineEvidenceCheckpoint;

    verification def <'HL-VC-EVIDENCE-CHECKPOINT'> assessOfflineEvidenceCheckpoint {
        subject archive : HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        objective { doc /* Assess the independently readable protected checkpoint and its
            actual source-release/protection boundary; not universal zero-RPO logging. */ }
        doc Method /* Controlled checkpoint/copy observation and read-only recovery; not executed. */
        doc Setup /* Identify an intact retained logical volume/checkpoint, complete interpretation
            and integrity material, separately held keys/tools and the declared replay window.
            Select actual protection/copy completion observations and accepted record boundary. */
        doc Action /* Observe transport submission, checkpoint publication, protection and required
            independent-copy completion separately. Record the exposed tail/lag. Read a preserved
            copy using the independent kit with directory, IdP, Kubernetes, Vault, search and
            inventory unavailable; compare records and integrity/sequence ranges to the checkpoint. */
        doc Acceptance /* The selected checkpoint remains interpretable and verifiable without
            those online services; identities, scope, original messages and timestamps remain
            available. Transport release is not relabeled durable acceptance. Missing tail data,
            same-pool copies or absent keys/tools remain gaps. The asynchronous NAS profile alone
            cannot pass HL-REQ-CONTROL-WRITES for every acknowledged Control write. */
    }
    dependency <'HL-VC-EVIDENCE-CHECKPOINT-CONTRACT'> 'Assesses checkpoint contract'
        from assessOfflineEvidenceCheckpoint to HomelabTrustAndEvidenceContracts::ProtectedEvidenceCheckpoint;

    verification def <'HL-VC-COMPATIBLE-RECOVERY'> assessCompatibleRecoverySets {
        subject recovery : HomelabTrustAndEvidenceContracts::CompatibleRecoveryService =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Recovery;
        objective { doc /* Assess the native compatible-set and independent-access contract
            for each commissioned subject; not an inferred pass for all Tier 0 recovery. */ }
        doc Method /* Set inspection and authorized isolated clean-target restore; not executed. */
        doc Setup /* Enumerate selected dataset/service targets and every required data, media,
            object, configuration, original identity, key, credential and version/schema input.
            Identify completed compatible checkpoints, independently usable recovery access and
            the authorized operator, writer, selected scope, retained set and isolated target. */
        doc Action /* With the source/normal identity/dashboard unavailable, restore the selected
            sets into approved isolated targets. Include external PVC/object/NAS material only
            where explicitly protected; verify application, data and original-identity probes.
            When qualifying loss of the first backup location, select a complete offsite set
            and recover its keys and tools independently. Check that removing access to the first
            repository leaves the offsite set readable and the isolated restore verifiable.
            In the isolated qualification, withhold approval and try an approval for a different
            scope, set or target before approving the exact restore. The writer must refuse each
            mismatch and leave the isolated target unchanged until authorized. Record measured
            time, absent records, consistency limits and retained custody. */
        doc Acceptance /* Each selected target restores from its declared compatible set with
            original identities, usable data/configuration and scoped independent access.
            Independent job successes do not replace consistency evidence. Missing commissioned
            targets or required material remain uncovered; no partial PostgreSQL/Vault result
            closes the full Control durability or Tier 0 recovery obligation. */
    }
    dependency <'HL-VC-RECOVERY-SET-CONTRACT'> 'Assesses compatible recovery contract'
        from assessCompatibleRecoverySets to HomelabTrustAndEvidenceContracts::CompatibleRecoveryService;
    dependency <'HL-VC-RECOVERY-OPERATOR-AUTHORITY'> 'Assesses scoped operator authorization before restore'
        from assessCompatibleRecoverySets to RecoveryAccessArchitecture::'Authorized recovery path'::'Authorize restore';
    dependency <'HL-VC-OFFSITE-RECOVERY-PATH'> 'Assesses the selected offsite restore'
        from assessCompatibleRecoverySets
        to RecoveryAccessArchitecture::'Authorized recovery path'::'Qualified offsite copy';

    verification def <'HL-VC-TIER0-RUNTIME-SEPARATION'> assessAuthorityRuntimeSeparation {
        subject system : HomelabLogicalArchitecture::Homelab =
            HomelabLogicalArchitecture::context.homelab;
        objective { doc /* Assess the selected Control KaaS versus dedicated authority and
            independent operations runtime contracts; not physical host independence. */ }
        doc Method /* Allocation/credential inspection and authorized isolation/startup trial;
            not executed. Keep shared Proxmox/storage/network available for this scenario. */
        doc Setup /* Enumerate the actual IdP/Inventory/Secrets cluster deployments and dedicated
            directory/issuer/logging/health runtime/access inputs. Retain independent DNS/time,
            trust, credentials and issuer/key state needed by the selected recovery paths. */
        doc Action /* Inspect role-specific allocations without placing whole Identity/Trust in
            Control KaaS. Isolate that cluster and Tier 1 normal telemetry/SSO, then exercise the
            declared directory, infrastructure-issuer, protected-logging and independent-health
            probes and authorized startup/recovery variants using their retained inputs. */
        doc Acceptance /* The dedicated/independent roles meet their declared probes without
            requiring the unavailable observed cluster or normal SSO. Cluster-hosted IdP,
            Inventory and Secrets are identified as affected rather than claimed independent.
            No guest/host count or separate physical failure domain follows from this result;
            missing runtime/access paths remain unqualified. */
    }
    dependency <'HL-VC-RUNTIME-SEPARATION-CONTRACT'> 'Assesses selected runtime placement'
        from assessAuthorityRuntimeSeparation to HomelabCapabilityArchitecture;

    verification def <'HL-VC-INDEPENDENT-HEALTH-NOTIFICATION'> assessIndependentHealthNotification {
        subject detector : HomelabCapabilityArchitecture::IndependentHealth =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Independent health';
        objective { doc /* Assess target alerts and detection of loss of the detector itself. */ }
        doc Method /* Planned independent-path inspection and authorized isolated demonstration. */
        doc Acceptance /* Record selected credentials, expected heartbeat window, observer failure
            boundary and notification acknowledgment owner. Fail an observed target while
            the detector runs, then separately stop the detector and interrupt delivery.
            Observe target alerts and separately the independently detected missed-heartbeat
            outcome. Distinguish missing liveness from diagnosis of the cause. Verify authorized
            delivery when ordinary telemetry or SSO is unavailable and that alert credentials
            grant no administration or raw evidence access. Record untested blind spots. */
    }
    dependency <'HL-VC-HEALTH-OBSERVER-CONTRACT'> from assessIndependentHealthNotification
        to HomelabCapabilityArchitecture::IndependentHeartbeatObserver;
}
