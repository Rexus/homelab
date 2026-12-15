package ControlServicesProductArchitecture {
    doc /* Owner-reviewed Control resilience proposal, 2026-12-05. PostgreSQL/CloudNativePG
        and Vault are existing reference choices; this captures their proposed durable HA
        realization, not a deployed population or completed product qualification. Logical
        ownership remains with Identity, Inventory and Secrets; no global database is created. */

    part def RbdVolume {
        ref part provider : PlatformProductArchitecture::CephReplicatedBlockService;
        doc /* One member's exclusive persistent volume. Database data/WAL or Vault Raft data
            must honour durable flushes through the filesystem, CSI/RBD and storage devices.
            The volume is not concurrently mounted as several instances' shared data directory. */
    }
    part def StatefulMember {
        part dataVolume : RbdVolume;
    }

    item def <'HL-CNPG-CLASS-INPUT'> CnpgStorageClassSelection {
        attribute applicationClass : ScalarValues::String;
        attribute databaseClassOverride : ScalarValues::String;
        attribute effectiveClass : ScalarValues::String =
            if databaseClassOverride != "" ? databaseClassOverride else applicationClass;
        doc /* These are readback inputs from the selected Control application role invocation.
            database.yml.j2 prefers control_applications_database_storage_class, then uses
            control_applications_storage_class. Both selected databases receive the same input
            names in one role invocation. The IaC supplies the values.
            Files-mode preflight requires an explicit separately accepted database override;
            the template fallback does not authorize applying files mode. */
    }

    enum def CnpgObservedBacking {
        enum cephRbd;
        enum localPerMember;
        enum otherOrUnknown;
    }
    item def <'HL-CNPG-CLAIM-READBACK'> CnpgClaimStorageReadback {
        attribute observedPvcClass : ScalarValues::String;
        attribute observedBacking : CnpgObservedBacking;
        attribute backingQualified : ScalarValues::Boolean;
        doc /* Record the actual bound member PVC/PV and qualified block class. CSI driver
            identity alone does not distinguish an actual RBD pool, Proxmox local disk or
            shared datastore. Verify the actual volume mapping and its physical backing before
            accepting its local/replicated classification. Keep site identifiers in evidence. */
    }
    part def <'HL-CNPG-PROPOSED-VOLUME'> CnpgProposedDataVolume specializes RbdVolume {
        ref item <'HL-CNPG-CLAIM-CLASS-REFERENCE'> classInputs : CnpgStorageClassSelection;
        item <'HL-CNPG-PER-CLAIM-READBACK'> readback[0..1] : CnpgClaimStorageReadback;
        attribute claimClassMatches : ScalarValues::Boolean =
            if SequenceFunctions::size(readback) == 1 ?
                (classInputs.effectiveClass != "" and readback.observedPvcClass == classInputs.effectiveClass)
            else false;
        doc /* RBD remains the selected to-be proposal for this claim. A site may record a
            qualified local observation separately from the proposed relationship. Assess
            backing, synchronous replication, storage durability and zero loss independently
            of a matching class name. */
    }

    part def VaultRaftDataClaim specializes RbdVolume {
        ref part blockStorageClass : ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
        doc /* Dedicated member claim carrying integrated Raft state at /vault/data. The existing
            provider reference belongs to the proposed RBD realization. Resolving a qualified
            StorageClass does not establish that its commissioned backend is that proposed pool. */
    }
    item def VaultLocalAuditRecord;
    part def VaultLocalAuditClaim {
        ref part blockStorageClass : ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
        item records[0..*] : VaultLocalAuditRecord;
        doc /* Separate persistent claim for the member's native file audit at
            /vault/audit/audit.json. The file is local to the Vault member's mount, independent
            of the choice of physical backing. These records are distinct from Raft state,
            the stdout audit stream, protected originals and producer-visible durable receipts. */
    }
    part def VaultMember specializes StatefulMember {
        ref part blockStorageClass : ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
        part dataVolume : VaultRaftDataClaim :>> StatefulMember::dataVolume;
        part auditVolume : VaultLocalAuditClaim;
        bind dataVolume.blockStorageClass = blockStorageClass;
        bind auditVolume.blockStorageClass = blockStorageClass;
        doc /* The Helm reference supplies separate dataStorage and auditStorage claim templates,
            both from control_applications_storage_class. Two claim roles are required per
            member; no claim identity, storage capacity or physical separation is inferred. */
    }

    part def ReplicatedControlService {
        ref part storageProvider : PlatformProductArchitecture::CephReplicatedBlockService;
        attribute memberCount : ScalarValues::Integer;
        part members[memberCount] : StatefulMember;
        bind members.dataVolume.provider = storageProvider;
        assert constraint { memberCount >= 1 }
        doc /* Reusable service population; named configurations select membership and
            placement on Control execution. Leaders are dynamic. Native allocations and
            their host-failure-domain checks remain distinct from composition. */
    }
    part def SynchronousPostgreSQL specializes ReplicatedControlService {
        item storageClassInputs : CnpgStorageClassSelection;
        attribute observedClusterClass[0..1] : ScalarValues::String;
        attribute clusterClassMatches : ScalarValues::Boolean =
            if SequenceFunctions::size(observedClusterClass) == 1 ?
                (storageClassInputs.effectiveClass != "" and observedClusterClass == storageClassInputs.effectiveClass)
            else false;
        attribute requiredSynchronousStandbys : ScalarValues::Integer;
        assert constraint { requiredSynchronousStandbys >= 1 and requiredSynchronousStandbys < memberCount }
        doc CommitContract /* Return COMMIT success only after durable primary WAL plus at
            least one synchronous standby on another host. Require synchronous durability;
            do not silently fall back to asynchronous acknowledgment. Application success must
            follow the database commit, and callers must not weaken this setting. On primary
            loss, promote only with the required committed history and safe single-writer
            authority; use qualified failover-quorum and former-writer fencing safeguards.
            In ThreeHostBaseline, the surviving pair can provide one primary and one standby.
            Block success if that durability cannot be established. A timeout is an uncertain
            outcome and needs safe retry/reconciliation, not an assumption of transaction loss. */
        doc BindingGap /* Existing tier-0/ansible/roles/control_applications/templates/
            database.yml.j2 creates per-product CNPG clusters with three-instance defaults
            and Kubernetes-host anti-affinity, but lacks synchronous replication and failover
            quorum settings. Operator/version compatibility, physical placement, fencing and
            client commit behaviour require qualification. No IaC change or runtime pass here. */
        doc Sources /* https://www.postgresql.org/docs/18/runtime-config-wal.html ;
            https://cloudnative-pg.io/docs/1.28/replication/ ;
            https://cloudnative-pg.io/docs/1.28/failover/ . These describe semantics, not an
            accepted deployment/version pin or proof that a particular operator is qualified. */
    }
    part def VaultRaft specializes ReplicatedControlService {
        ref part blockStorageClass : ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
        part vaultMembers[memberCount] : VaultMember subsets members;
        bind vaultMembers.blockStorageClass = blockStorageClass;
        attribute votingQuorum : ScalarValues::Integer;
        assert constraint { 2 * votingQuorum > memberCount and 2 * (votingQuorum - 1) <= memberCount }
        doc CommitContract /* Configured voting Raft members, with host-separated durable state and
            its own data volume. Successful persistent writes wait for quorum commitment and
            application. A surviving unsealed voting quorum can elect a leader and continue;
            insufficient quorum must stop writes. Vault owns its Raft state independently of
            PostgreSQL. Audit records have a separately qualified protected-retention contract. */
        doc StartupRecovery /* Preserve independently held Shamir unseal shares as the existing
            reference. Already unsealed surviving members need no new unseal ceremony solely
            because another host failed; a restarted member needs authorized unsealing. An
            alternative auto-unseal provider needs separate qualification and independent
            recovery. Ceph startup/unlock, CSI credentials, Kubernetes/bootstrap access,
            DNS/time/trust and Vault's own seal inputs must not be obtainable only from this
            Vault. Neither backups alone nor unseal material alone restores the whole service. */
        doc BindingGap /* The Helm template enables Raft, a member-owned data claim and a separate
            audit claim, with three example voters. The Pod stdout collector follows a separate
            forwarding path; the local audit claim supplies no independent acknowledgment.
            Host separation, quorum/flush behaviour, unseal, receipt integration and failover
            observations remain open. No seal migration is selected. See vault-values.yml.j2,
            tasks/vault.yml and docs/03-deployment/stage-06-secrets/procedures/vault-kubernetes.md. */
        doc Sources /* https://developer.hashicorp.com/vault/docs/internals/integrated-storage ;
            https://developer.hashicorp.com/vault/docs/concepts/seal . */
    }

    item def CnpgApplicationDatabase {
        ref part application : Parts::Part;
        doc /* PostgreSQL bootstrap creates the product's named application database and owning
            PostgreSQL role. This is the data asset served by the cluster. Existing service and
            write-coverage entities own access and durability obligations. IaC owns the names and
            the chosen credentials. A replica retains the same application database state. */
    }

    part <'HL-PRODUCT-IDP-DB'> identityDatabase : ThreeHostBaseline::PostgreSQLTopology {
        item <'HL-CNPG-IDP-APPLICATION-DB'> 'keycloak' : CnpgApplicationDatabase {
            ref part :>> application = HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
            doc /* Reference product bootstrap names both the application database and owner
                role keycloak. The application uses the existing keycloak-db-rw service. */
        }
        ref part <'HL-CNPG-IDP-INSTANCE-COLLECTION'> 'PostgreSQL instances'[memberCount]
            : StatefulMember = members {
            doc /* Existing member collection of this CNPG cluster. Each member has its own
                data PVC. Standbys replicate the same PostgreSQL database state. */
        }
        item <'HL-CNPG-IDP-EFFECTIVE-CLASS'> storageClassInputs : CnpgStorageClassSelection
            :>> SynchronousPostgreSQL::storageClassInputs;
        part <'HL-IDP-DB-MEMBER-A'> memberA : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-IDP-DB-VOLUME-A'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-IDP-DB-MEMBER-B'> memberB : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-IDP-DB-VOLUME-B'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-IDP-DB-MEMBER-C'> memberC : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-IDP-DB-VOLUME-C'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        binding <'HL-CNPG-IDP-CLASS-BIND-A'> 'Uses effective class A'
            bind memberA.dataVolume.classInputs = storageClassInputs;
        binding <'HL-CNPG-IDP-CLASS-BIND-B'> 'Uses effective class B'
            bind memberB.dataVolume.classInputs = storageClassInputs;
        binding <'HL-CNPG-IDP-CLASS-BIND-C'> 'Uses effective class C'
            bind memberC.dataVolume.classInputs = storageClassInputs;
    }
    part <'HL-PRODUCT-INVENTORY-DB'> inventoryDatabase : ThreeHostBaseline::PostgreSQLTopology {
        item <'HL-CNPG-INVENTORY-APPLICATION-DB'> 'netbox' : CnpgApplicationDatabase {
            ref part :>> application = HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory;
            doc /* Reference product bootstrap names both the application database and owner
                role netbox. The application uses the existing netbox-db-rw service. */
        }
        ref part <'HL-CNPG-INVENTORY-INSTANCE-COLLECTION'> 'PostgreSQL instances'[memberCount]
            : StatefulMember = members {
            doc /* Existing member collection of this CNPG cluster. Each member has its own
                data PVC. Standbys replicate the same PostgreSQL database state. */
        }
        item <'HL-CNPG-INVENTORY-EFFECTIVE-CLASS'> storageClassInputs : CnpgStorageClassSelection
            :>> SynchronousPostgreSQL::storageClassInputs;
        part <'HL-INVENTORY-DB-MEMBER-A'> memberA : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-INVENTORY-DB-VOLUME-A'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-INVENTORY-DB-MEMBER-B'> memberB : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-INVENTORY-DB-VOLUME-B'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-INVENTORY-DB-MEMBER-C'> memberC : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-INVENTORY-DB-VOLUME-C'> dataVolume : CnpgProposedDataVolume :>> StatefulMember::dataVolume;
        }
        binding <'HL-CNPG-INVENTORY-CLASS-BIND-A'> 'Uses effective class A'
            bind memberA.dataVolume.classInputs = storageClassInputs;
        binding <'HL-CNPG-INVENTORY-CLASS-BIND-B'> 'Uses effective class B'
            bind memberB.dataVolume.classInputs = storageClassInputs;
        binding <'HL-CNPG-INVENTORY-CLASS-BIND-C'> 'Uses effective class C'
            bind memberC.dataVolume.classInputs = storageClassInputs;
    }
    part <'HL-PRODUCT-VAULT-RAFT'> secretService : ThreeHostBaseline::VaultTopology {
        bind blockStorageClass = ControlPlatformProductArchitecture::'Basic Control platform reference'.
            'Control platform add-ons'.'Selected block StorageClass';
        part <'HL-VAULT-MEMBER-A'> memberA : VaultMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-VAULT-VOLUME-A'> dataVolume : VaultRaftDataClaim :>> VaultMember::dataVolume;
            part <'HL-VAULT-AUDIT-VOLUME-A'> auditVolume : VaultLocalAuditClaim :>> VaultMember::auditVolume;
        }
        part <'HL-VAULT-MEMBER-B'> memberB : VaultMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-VAULT-VOLUME-B'> dataVolume : VaultRaftDataClaim :>> VaultMember::dataVolume;
            part <'HL-VAULT-AUDIT-VOLUME-B'> auditVolume : VaultLocalAuditClaim :>> VaultMember::auditVolume;
        }
        part <'HL-VAULT-MEMBER-C'> memberC : VaultMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-VAULT-VOLUME-C'> dataVolume : VaultRaftDataClaim :>> VaultMember::dataVolume;
            part <'HL-VAULT-AUDIT-VOLUME-C'> auditVolume : VaultLocalAuditClaim :>> VaultMember::auditVolume;
        }
        part :>> VaultRaft::vaultMembers = (memberA, memberB, memberC);
    }
    allocation <'HL-ALLOC-IDP-DB'> allocate
        HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider'.database
        to identityDatabase;
    allocation <'HL-ALLOC-INVENTORY-DB'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory.database
        to inventoryDatabase;
    allocation <'HL-ALLOC-SECRET-RAFT'> allocate
        HomelabLogicalArchitecture::context.homelab.Trust.Secrets to secretService;

    dependency <'HL-VAULT-PROPOSED-RAFT-BACKING-A'> 'Proposed Raft data backing'
        from secretService::memberA::dataVolume to PlatformProductArchitecture::replicatedBlock;
    dependency <'HL-VAULT-WRITE-AUDIT-GUARD'> 'Audit-required persistent write acceptance'
        from secretService to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-VAULT-CASE-HOST-LOSS'> 'Planned Vault host-loss assessment scope'
        from HomelabRecoveryVerificationCases::assessControlHostLossWrites to secretService;
    dependency <'HL-VAULT-CASE-AUDIT-RECEIPT'> 'Planned Vault receipt assessment scope'
        from HomelabRecoveryVerificationCases::assessAuditRequiredControlWrites to secretService;

    dependency <'HL-CONTROL-DURABILITY-DESIGN'> 'Control state durability objective'
        from ControlServicesProductArchitecture
        to HomelabRecoveryRequirements::controlWriteDurability;
    verification def <'HL-VC-CNPG-CLAIM-STORAGE'> assessCnpgClaimStorage {
        subject database : SynchronousPostgreSQL;
        objective {
            doc /* Match each selected CNPG database and its member claims to its effective
                IaC class and qualify the actual backing independently. */
        }
        doc Method /* Planned source inspection and authorized site readback. Record the
            selected role inputs, backup mode and expected class for keycloak-db and netbox-db.
            Check both override and fallback template routes. For an apply in files mode require
            the explicit qualified database class and control_applications_database_storage_accepted.
            Respect the existing class and WAL-mode migration refusals.
            Compare the rendered and actual CNPG Cluster spec.storage.storageClass, every
            selected PVC storageClassName, bound PV and StorageClass provisioner. Follow the
            volume mapping to its actual pool/devices or host-local datastore and observe
            the pod-to-node-to-physical-host path for each selected instance. */
        doc Acceptance /* Agreement requires a named resolved class and matching current
            Cluster and member claim readbacks. Keep missing or ambiguous observations open.
            Treat a qualified local path as an alternate backing observation. Qualify backing,
            capacity, physical separation and actual synchronous commit and failover under the
            existing Control durability case. Class agreement covers only selection and readback. */
        doc Source /* tier-0/ansible/roles/control_applications/templates/database.yml.j2,
            tier-0/ansible/roles/control_applications/tasks/preflight.yml and
            shared/ansible/roles/postgresql_file_backup/tasks/qualify-database.yml. */
    }
    dependency <'HL-VC-CNPG-KEYCLOAK-CLAIMS'> 'Read back Keycloak claims'
        from assessCnpgClaimStorage to identityDatabase;
    dependency <'HL-VC-CNPG-NETBOX-CLAIMS'> 'Read back NetBox claims'
        from assessCnpgClaimStorage to inventoryDatabase;
    dependency <'HL-VC-CNPG-BLOCK-CLASS'> 'Qualify the effective class'
        from assessCnpgClaimStorage to ControlPlatformProductArchitecture::QualifiedBlockStorageClass;
    dependency <'HL-VC-CNPG-COMPARE-RBD'> 'Compare with proposed RBD backing'
        from assessCnpgClaimStorage to PlatformProductArchitecture::replicatedBlock;
    dependency <'HL-CONTROL-HOST-LOSS-CNPG-STORAGE'> 'Qualify individual database claims before host-loss assessment'
        from HomelabRecoveryVerificationCases::assessControlHostLossWrites to assessCnpgClaimStorage;

    doc Scope /* These selected PostgreSQL clusters support Keycloak and NetBox; Vault is
        separate. Directory/issuer state, infrastructure state, other Control services and
        protected audit records still need dataset-specific realizations against the same
        system obligation. Replication does not replace independent application-consistent
        backups or prove atomicity across database changes and external secret rotations.
        Ceph below native service replication adds capacity/I/O cost and a common dependency;
        qualify latency, space and degraded/backfill reservations before accepting this
        proposal for a site. Local per-member disks remain an alternative requiring the same
        durable replication and host separation, not an automatic weakening of the requirement. */
}
