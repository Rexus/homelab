package <'HL-CONTROL-WRITE-COVERAGE-PACKAGE'> HomelabControlWriteCoverage {
    private import ControlKaasTalosReference::EtcdMemberRuntime;
    private import PlatformProductArchitecture::ProxmoxGuestDatastore;
    private import IdentityProductArchitecture::FreeIpaDirectoryRuntime;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import HomelabIssuerProductArchitecture::OpenXPKIIssuer;
    private import HomelabIssuerProductArchitecture::IssuerDatabase;
    private import ControlApplicationsReference::NetBoxSharedMediaClaim;
    private import GuestProvisioningInputs::LinuxDeploymentStateBinding;
    private import HomelabChangeFunctionalArchitecture::ChangeOutcome;
    private import IndependentOperationsProductArchitecture::ProtectedLogDataDisk;
    private import IndependentOperationsProductArchitecture::SyslogNgReceiver;
    private import Parts::Part;
    doc /* Design coverage for Homelab's selected reference services. Sources: retained
        docs/reference/capabilities/03-reference-platform.md, Data and recovery, its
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
        ref part referenceWriteRuntime[0..*];
        ref part referenceStateBacking[0..*];
        doc ReferenceScope /* A typed reference names the source-backed implementation or
            state holder for inspection. Host placement, effective backing and durability
            still need site evidence. These references add no deployment or acceptance. */
        attribute designStatus : DesignStatus;
        doc /* Owner references the existing contextual responsibility. The assessment follows
            accepted writes across any one physical host loss and continued degraded operation.
            Qualify the actual success response, persistence, placement, writer authority and
            recovery for each commissioned instance. Compatible backups cover separate faults. */
    }

    item def Tier0InfrastructureWriteReadback {
        ref item stateBinding : LinuxDeploymentStateBinding;
        ref item acknowledgedOutcome : ChangeOutcome;
        ref part actualStateBacking : Part;
        doc /* One attributed observation, including the original backend lineage and resource
            bindings, accepted revision, identity of the scoped writer and success boundary.
            Follow the selected state filesystem/backend through its actual device and host
            failure domains. Record the protection and flush boundary that precede success.
            The backup endpoint, plan approval, local apply marker and backend lock each
            supply distinct evidence. This record selects no storage or writer. */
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
        ref part <'HL-WRITES-INVENTORY-RWX'> 'Live NetBox RWX media claim' : NetBoxSharedMediaClaim
            subsets DatasetWriteCoverage::referenceStateBacking =
                ControlApplicationsReference::'Control application reference placement'.'NetBox shared RWX media';
        attribute :>> designStatus = DesignStatus::proposedDurability;
        attribute mediaDurabilityStatus : DesignStatus = DesignStatus::durabilityDesignOpen;
        doc Success /* Trace relational inventory/IPAM success to its proposed synchronous
            PostgreSQL commit. For commissioned persistent media operations read back the
            actual success returned by NetBox and the corresponding bytes on the separate
            ReadWriteMany claim. When an admitted operation changes both, observe both
            records and reconcile partial or uncertain outcomes. Source: Tier 0 control
            application database.yml.j2, netbox-values.yml.j2 and files-mode preflight. */
        doc Assessment /* Only the database has a proposed synchronous contract here. The
            media write/flush boundary, effective RWX backing and any coordination between
            database and media remain open. Independent paired backup and restore checks
            establish a selected recovery point under their own acceptance. */
    }
    item <'HL-WRITES-SECRETS'> 'Vault secrets state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Trust.Secrets;
        ref part :>> proposedProduct = ControlServicesProductArchitecture::secretService;
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Success /* A successful persistent secret-service write requires durable quorum
            commitment under the proposed Raft arrangement. Audit-required operations also wait
            for the matching independent protected receipt. The per-member local audit claim
            neither carries Raft state nor supplies the independent receipt. Unseal material
            retains its own custody. Source: control_applications/templates/vault-values.yml.j2. */
        doc Assessment /* Exercise leader loss, unsealed survivor access and quorum-limited writes.
            Verify acknowledged data and applicable version history through rejoin. Independently
            validate the selected CSI class/claim mounts and receipt-before-acknowledgment. */
    }
    item <'HL-WRITES-CLUSTER'> 'Control KaaS API state' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        ref part <'HL-WRITES-BACKING-ETCD-1'> 'k8ctl-1 etcd voter' : EtcdMemberRuntime
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                ControlKaasTalosReference::'Signed Control starter example'.
                'k8ctl-1'.'Talos OS'.'etcd voting member';
        ref part <'HL-WRITES-BACKING-ETCD-2'> 'k8ctl-2 etcd voter' : EtcdMemberRuntime
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                ControlKaasTalosReference::'Signed Control starter example'.
                'k8ctl-2'.'Talos OS'.'etcd voting member';
        ref part <'HL-WRITES-BACKING-ETCD-3'> 'k8ctl-3 etcd voter' : EtcdMemberRuntime
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                ControlKaasTalosReference::'Signed Control starter example'.
                'k8ctl-3'.'Talos OS'.'etcd voting member';
        ref part <'HL-WRITES-BACKING-ETCD-STORE'> 'Starter datastore · vm-data' : ProxmoxGuestDatastore
            subsets DatasetWriteCoverage::referenceStateBacking =
                ControlKaasTalosReference::'Starter Proxmox datastore';
        attribute :>> designStatus = DesignStatus::proposedDurability;
        doc Backing /* Inspect each voter's persistent state on its own system disk's
            EPHEMERAL volume. The checked-in starter names the vm-data Proxmox datastore directly.
            Read the effective backing and failure domains for each selected member. */
        doc Success /* Observe a successful durable Kubernetes API state mutation backed by the
            Control cluster's own etcd quorum. An accepted API object and its workload's readiness
            are separate observations. Source: retained 04-hosting/03-kubernetes.md and
            docs/operations/06-resilience/recovery/original-state-etcd.md. */
        doc Assessment /* Record successful object mutations independently. Exercise configured
            voter and API endpoint loss, retain history through rejoin, and check refused or
            uncertain outcomes when durable commitment cannot be established. */
    }
    item <'HL-WRITES-DIRECTORY'> 'FreeIPA directory and DNS' : DatasetWriteCoverage {
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.Identity.Directory;
        ref part <'HL-WRITES-BACKING-LDAP-1'> 'idm-1 FreeIPA runtime' : FreeIpaDirectoryRuntime
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                IdentityProductArchitecture::'Identity deployment reference'.
                'idm-1 · FreeIPA primary'.'EL guest OS'.FreeIPA;
        ref part <'HL-WRITES-BACKING-LDAP-2'> 'idm-2 FreeIPA runtime' : FreeIpaDirectoryRuntime
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                IdentityProductArchitecture::'Identity deployment reference'.
                'idm-2 · FreeIPA CA replica'.'EL guest OS'.FreeIPA;
        ref part <'HL-WRITES-BACKING-LDAP-1-STORE'> 'idm-1 directory state · scsi0' : VirtualGuestDisk
            subsets DatasetWriteCoverage::referenceStateBacking =
                IdentityProductArchitecture::'Identity deployment reference'.
                'idm-1 · FreeIPA primary'.'scsi0 · OS and directory state';
        ref part <'HL-WRITES-BACKING-LDAP-2-STORE'> 'idm-2 directory state · scsi0' : VirtualGuestDisk
            subsets DatasetWriteCoverage::referenceStateBacking =
                IdentityProductArchitecture::'Identity deployment reference'.
                'idm-2 · FreeIPA CA replica'.'scsi0 · OS and directory state';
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
        ref part <'HL-WRITES-BACKING-ISSUER-RUNTIME'> 'ca-1 OpenXPKI' : OpenXPKIIssuer
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.
                'ca-1'.'Debian guest OS'.'OpenXPKI';
        ref part <'HL-WRITES-BACKING-ISSUER-DB'> 'ca-1 MariaDB' : IssuerDatabase
            subsets DatasetWriteCoverage::referenceStateBacking =
                HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.
                'ca-1'.'Debian guest OS'.'MariaDB';
        ref part <'HL-WRITES-BACKING-ISSUER-DISK'> 'ca-1 issuer data · scsi1' : VirtualGuestDisk
            subsets DatasetWriteCoverage::referenceStateBacking =
                HomelabIssuerProductArchitecture::'Infrastructure issuer reference'.
                'ca-1'.'scsi1 · Issuer data disk';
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
        ref part :>> proposedProduct = ProtectedLoggingProductArchitecture::'Independent receipt authority';
        ref part :>> owner = HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        ref part <'HL-WRITES-EVIDENCE-RECEIVER'> 'log-1 syslog-ng receiver' : SyslogNgReceiver
            subsets DatasetWriteCoverage::referenceWriteRuntime =
                IndependentOperationsProductArchitecture::'Protected logging reference path'.
                'log-1'.'EL10 guest OS'.'syslog-ng';
        ref part <'HL-WRITES-EVIDENCE-LOCAL-ORIGINALS'> 'log-1 local originals and queue' : ProtectedLogDataDisk
            subsets DatasetWriteCoverage::referenceStateBacking =
                IndependentOperationsProductArchitecture::'Protected logging reference path'.
                'log-1'.'scsi1 · originals and queue';
        ref part <'HL-WRITES-EVIDENCE-NAS-CHECKPOINTS'> 'Asynchronous NAS checkpoints' : Part
            subsets DatasetWriteCoverage::referenceStateBacking =
                IndependentOperationsProductArchitecture::'Protected logging reference path'.'Qualified NAS archive';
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
        item <'HL-WRITES-INFRASTRUCTURE-STATE-ROOT'> 'Tier 0 original deployment-state binding'
            : LinuxDeploymentStateBinding {
            doc /* Tier 0 sources the original backend path from the deployment repository,
                setup and environment. The Linux wrapper currently uses a local Terraform
                state path. Scope, configured physical backing and independent protection
                still require site evidence. */
        }
        item <'HL-WRITES-INFRASTRUCTURE-ACK-READBACK'> 'State and successful operation readback'[0..1]
            : Tier0InfrastructureWriteReadback {
            ref item :>> stateBinding = 'Tier 0 original deployment-state binding';
        }
        attribute :>> designStatus = DesignStatus::durabilityDesignOpen;
        doc Success /* For commissioned Tier 0 provisioning, record the successful protected
            operation and its accepted original state-root revision/resource bindings. Observer
            records must distinguish this from approval, plan completion and an uncertain apply.
            Source: retained 04-hosting/02-provisioning.md and shared/scripts/deploy.sh. */
        doc Assessment /* Reconcile surviving resources with the original protected state and
            acknowledged authorizations after each configured host loss. Verify that only the
            scoped writer resumes. Backend locking alone does not establish durable success. */
    }

    dependency <'HL-WRITES-CHECK-ETCD-1'> 'Observe first voter'
        from 'Control KaaS API state' to 'Control KaaS API state'::'k8ctl-1 etcd voter';
    dependency <'HL-WRITES-CHECK-ETCD-2'> 'Observe second voter'
        from 'Control KaaS API state' to 'Control KaaS API state'::'k8ctl-2 etcd voter';
    dependency <'HL-WRITES-CHECK-ETCD-3'> 'Observe third voter'
        from 'Control KaaS API state' to 'Control KaaS API state'::'k8ctl-3 etcd voter';
    dependency <'HL-WRITES-CHECK-ETCD-STORE'> 'Check starter datastore'
        from 'Control KaaS API state' to 'Control KaaS API state'::'Starter datastore · vm-data';
    dependency <'HL-WRITES-CHECK-LDAP-1'> 'Observe primary writes'
        from 'FreeIPA directory and DNS' to 'FreeIPA directory and DNS'::'idm-1 FreeIPA runtime';
    dependency <'HL-WRITES-CHECK-LDAP-2'> 'Observe replica service'
        from 'FreeIPA directory and DNS' to 'FreeIPA directory and DNS'::'idm-2 FreeIPA runtime';
    dependency <'HL-WRITES-CHECK-LDAP-1-STORE'> 'Check primary state disk'
        from 'FreeIPA directory and DNS' to 'FreeIPA directory and DNS'::'idm-1 directory state · scsi0';
    dependency <'HL-WRITES-CHECK-LDAP-2-STORE'> 'Check replica state disk'
        from 'FreeIPA directory and DNS' to 'FreeIPA directory and DNS'::'idm-2 directory state · scsi0';
    dependency <'HL-WRITES-CHECK-ISSUER-RUNTIME'> 'Observe issuer operations'
        from 'OpenXPKI issuer state' to 'OpenXPKI issuer state'::'ca-1 OpenXPKI';
    dependency <'HL-WRITES-CHECK-ISSUER-DB'> 'Compare database history'
        from 'OpenXPKI issuer state' to 'OpenXPKI issuer state'::'ca-1 MariaDB';
    dependency <'HL-WRITES-CHECK-ISSUER-DISK'> 'Check issuer data disk'
        from 'OpenXPKI issuer state' to 'OpenXPKI issuer state'::'ca-1 issuer data · scsi1';

    dependency <'HL-CONTROL-WRITES-COVERAGE'> 'Dataset coverage for the Control write obligation'
        from HomelabControlWriteCoverage to HomelabRecoveryRequirements::controlWriteDurability;
    dependency <'HL-WRITES-EVIDENCE-AUDIT-RECEIPT'> 'Protected evidence success boundary'
        from 'Protected evidence originals' to HomelabRecoveryRequirements::controlAuditReceipt;
    dependency <'HL-WRITES-EVIDENCE-PROPOSED-EXCHANGE'> 'Planned independent receipt exchange'
        from 'Protected evidence originals' to HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
}
