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
        doc BindingGap /* Existing control_applications/templates/vault-values.yml.j2 selects
            Raft and three-member defaults. Host separation, quorum/flush behaviour, unseal,
            audit and failover observations remain unverified. No seal migration is selected. */
        doc Sources /* https://developer.hashicorp.com/vault/docs/internals/integrated-storage ;
            https://developer.hashicorp.com/vault/docs/concepts/seal . */
    }

    part <'HL-PRODUCT-IDP-DB'> identityDatabase : ThreeHostBaseline::PostgreSQLTopology {
        part <'HL-IDP-DB-MEMBER-A'> memberA : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-IDP-DB-VOLUME-A'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-IDP-DB-MEMBER-B'> memberB : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-IDP-DB-VOLUME-B'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-IDP-DB-MEMBER-C'> memberC : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-IDP-DB-VOLUME-C'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
    }
    part <'HL-PRODUCT-INVENTORY-DB'> inventoryDatabase : ThreeHostBaseline::PostgreSQLTopology {
        part <'HL-INVENTORY-DB-MEMBER-A'> memberA : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-INVENTORY-DB-VOLUME-A'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-INVENTORY-DB-MEMBER-B'> memberB : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-INVENTORY-DB-VOLUME-B'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-INVENTORY-DB-MEMBER-C'> memberC : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-INVENTORY-DB-VOLUME-C'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
    }
    part <'HL-PRODUCT-VAULT-RAFT'> secretService : ThreeHostBaseline::VaultTopology {
        part <'HL-VAULT-MEMBER-A'> memberA : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberA {
            part <'HL-VAULT-VOLUME-A'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-VAULT-MEMBER-B'> memberB : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberB {
            part <'HL-VAULT-VOLUME-B'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
        part <'HL-VAULT-MEMBER-C'> memberC : StatefulMember :>> ThreeHostBaseline::StatefulTopology::memberC {
            part <'HL-VAULT-VOLUME-C'> dataVolume : RbdVolume :>> StatefulMember::dataVolume;
        }
    }
    allocation <'HL-ALLOC-IDP-DB'> allocate
        HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider'.database
        to identityDatabase;
    allocation <'HL-ALLOC-INVENTORY-DB'> allocate
        HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory.database
        to inventoryDatabase;
    allocation <'HL-ALLOC-SECRET-RAFT'> allocate
        HomelabLogicalArchitecture::context.homelab.Trust.Secrets to secretService;

    dependency <'HL-CONTROL-DURABILITY-DESIGN'> 'Control state durability objective'
        from ControlServicesProductArchitecture
        to HomelabRecoveryRequirements::controlWriteDurability;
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
