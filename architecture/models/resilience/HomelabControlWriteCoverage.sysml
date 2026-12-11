package <'HL-CONTROL-WRITE-COVERAGE-PACKAGE'> HomelabControlWriteCoverage {
    doc /* Design coverage for Homelab's selected reference services. Sources: retained
        docs/08-reference/capabilities/03-reference-platform.md, Data and recovery, its
        provider guides and the repository implementations identified below. This inventory
        selects coverage categories. A site must enumerate every actual commissioned Tier 0
        persistent control service and its authoritative datasets under HL-REQ-CONTROL-WRITES.
        A missing entry leaves coverage open. No status below establishes a site result. */

    enum def DesignStatus {
        enum proposedDurability;
        enum durabilityDesignOpen;
        enum boundedLossGap;
    }
    item def DatasetWriteCoverage {
        ref part owner;
        ref part proposedProduct[0..1];
        attribute designStatus : DesignStatus;
        doc /* Owner references the existing contextual responsibility. The assessment follows
            accepted writes across any one physical host loss and continued degraded operation.
            Qualify the actual success response, persistence, placement, writer authority and
            recovery for each commissioned instance. Compatible backups cover separate faults. */
    }

    item <'HL-WRITES-IDP'> 'Keycloak identity state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
        ref part :>> proposedProduct = ControlServicesProductArchitecture::identityDatabase;
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Success /* A successful persistent IdP change requires a durable synchronous commit
            under the proposed per-product PostgreSQL contract. Login success alone is not write
            evidence. Source: tier-0/ansible/roles/control_applications/templates/database.yml.j2. */
        doc Assessment /* Record successful identity-service mutations and database evidence,
            fail each host including the primary, and recover the same data and service identity.
            Exercise safe promotion and reject success when the required durable copies are lost. */
    }
    item <'HL-WRITES-INVENTORY'> 'NetBox inventory state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Inventory;
        ref part :>> proposedProduct = ControlServicesProductArchitecture::inventoryDatabase;
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Success /* An accepted inventory/IPAM change requires a durable synchronous commit
            under its own proposed PostgreSQL contract. It does not configure the network.
            Source: tier-0/ansible/roles/control_applications/templates/database.yml.j2. */
        doc Assessment /* Observe unique acknowledged inventory changes independently, verify
            their committed history after safe failover, and repeat operations while degraded. */
    }
    item <'HL-WRITES-SECRETS'> 'Vault secrets state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        ref part :>> proposedProduct = ControlServicesProductArchitecture::secretService;
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Success /* A successful persistent secret-service write requires durable quorum
            commitment under the proposed Raft arrangement. Audit delivery and unseal material
            have separate ownership. Source: control_applications/templates/vault-values.yml.j2. */
        doc Assessment /* Exercise leader loss, unsealed survivor access and quorum-limited
            writes. Verify acknowledged data and applicable version history through rejoin. */
    }
    item <'HL-WRITES-CLUSTER'> 'Control KaaS API state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Success /* Observe a successful durable Kubernetes API state mutation backed by the
            Control cluster's own etcd quorum. An accepted API object and its workload's readiness
            are separate observations. Source: retained 04-hosting/03-kubernetes.md and
            docs/05-operations/06-resilience/recovery/original-state-etcd.md. */
        doc Assessment /* Record successful object mutations independently. Exercise configured
            voter and API endpoint loss, retain history through rejoin, and check refused or
            uncertain outcomes when durable commitment cannot be established. */
    }
    item <'HL-WRITES-DIRECTORY'> 'FreeIPA directory and DNS' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Identity.Directory;
        attribute :>> designStatus = DesignStatus::durabilityDesignOpen;
        doc Success /* Scope includes authoritative directory, directory-managed DNS and the
            directory identity-issuer state where commissioned. Observe the actual successful
            persistent LDAP, DNS or identity-issuer operation at its service interface. A
            replica's presence or a successful lookup does not prove that the latest write
            survives. Source: retained 09-identity/README.md and 08-cryptography/01-certificate-authority.md. */
        doc Assessment /* Observe acknowledged updates before and after loss of each writer's
            host, then verify authoritative directory/DNS and identity-issuer histories on the
            surviving path. Current reference replication does not establish zero loss. */
    }
    item <'HL-WRITES-ISSUER'> 'OpenXPKI issuer state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        attribute :>> designStatus = DesignStatus::durabilityDesignOpen;
        doc Success /* Observe successful issuance, revocation and administrative state changes
            at the infrastructure issuer. The resulting authoritative history must survive under
            the original signing identity. The current OpenXPKI/MariaDB design requires matching
            database, policy, key and DataVault inputs. Public copies cannot replace issuer state.
            Source: retained 08-cryptography/01-certificate-authority.md and the openxpki role. */
        doc Assessment /* Compare acknowledged issuing/revocation operations against the recovered
            history and its public objects after each host loss. Qualify durability and original
            identity custody. A backed-up issuer or mirrored CRL cannot establish this result. */
    }
    item <'HL-WRITES-EVIDENCE'> 'Protected evidence originals' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        attribute :>> designStatus = DesignStatus::boundedLossGap;
        doc Success /* For an audit-required Control write, observe the independent Tier 0
            receipt for its committed terminal outcome and the corresponding retained original
            before the service acknowledges the operation. Record other protected streams'
            actual success boundaries independently. Transport submission, a local flush and
            later checkpoint/copy completion are distinct from the receipt.
            Source: retained 11-operations/01-protected-logging.md, logging_archive and logging_backup. */
        doc Assessment /* Compare the independently observed acknowledgment set with protected
            originals after host loss, including new writes accepted on the survivors and the
            tail before snapshot/backup. Exercise lost replies and replay with the same operation
            and event identities. The current asynchronous NAS profile leaves an exposed tail
            and supplies no independent durable receipt for the operation. */
    }
    item <'HL-WRITES-INFRASTRUCTURE'> 'Control infrastructure state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        attribute :>> designStatus = DesignStatus::durabilityDesignOpen;
        doc Success /* For commissioned Tier 0 provisioning, record the successful protected
            operation and its accepted original state-root revision/resource bindings. Observer
            records must distinguish this from approval, plan completion and an uncertain apply.
            Source: retained 04-hosting/02-provisioning.md and shared/scripts/deploy.sh. */
        doc Assessment /* Reconcile surviving resources with the original protected state and
            acknowledged authorizations after each configured host loss. Verify that only the
            scoped writer resumes. Backend locking alone does not establish durable success. */
    }

    dependency <'HL-CONTROL-WRITES-COVERAGE'> 'Dataset coverage for the Control write obligation'
        from HomelabControlWriteCoverage to HomelabRecoveryRequirements::controlWriteDurability;
    dependency <'HL-WRITES-EVIDENCE-AUDIT-RECEIPT'> 'Protected evidence success boundary'
        from 'Protected evidence originals' to HomelabRecoveryRequirements::controlAuditReceipt;
}
