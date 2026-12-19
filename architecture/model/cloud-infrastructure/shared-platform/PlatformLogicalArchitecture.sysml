package PlatformLogicalArchitecture {
    doc /* Migrated missing provider/backing meaning from legacy SharedPlatform.sysml
        (preserved source blob d05fc73174b9b0862d0c36c55b7243d90a01ea38), checked against
        docs/reference/capabilities/04-hosting/01-runtime.md and 06-data/README.md on 2026-12-05.
        These are logical provider and tangible equipment roles, not a discovered site inventory.
        Existing Homelab Hardware is the sole equipment-platform usage. */

    part def VirtualExecutionProvider {
        doc /* Supplies virtual execution and the guest-management observations selected by
            the approved profile. Tier 0 retains infrastructure control. Running a guest
            does not transfer consuming-tier definitions, state roots or authority. */
    }
    item def <'HL-TEMPLATE-REVISION'> TemplateRevision specializes HomelabChangeFunctionalArchitecture::ArtifactReference {
        ref item source : HomelabChangeFunctionalArchitecture::CandidateArtifact;
        attribute securityProfileRevision : ScalarValues::String;
        doc /* Immutable identity covers the template candidate, trial evidence and
            protected profile. The source locator or catalog name alone can be reused.
            Selection eligibility can change while this record remains fixed. */
    }
    part def TemplateDerivedGuest {
        attribute fullClone : ScalarValues::Boolean;
        ref item birthRevision : TemplateRevision;
    }
    part def BlockStorageAccess;
    part def GuestStorageProvider {
        part <'HL-STORAGE-LOCAL'> local : BlockStorageAccess;
        part <'HL-STORAGE-REPLICATED'> replicated : BlockStorageAccess;
        doc /* Supplies selected guest-disk access. File and object service interfaces are
            separate contracts. Local disks and replicated shared block access are distinct
            choices; owning a dataset remains with its consumer. Every database or secret-service
            member has its own volume; guest storage does not imply backup or application HA. */
    }
    part def GuestNetworkProvider {
        doc /* Supplies a guest's approved network attachment; reachability and privileged
            administration require their separately defined endpoint/enforcement contracts. */
    }
    part def LogicalTransport {
        doc /* Logical transport role. It identifies neither an actual VLAN/subnet nor a
            firewall grant. Site allocations remain with the implementation's network inputs. */
    }
    part def NameResolutionService {
        doc /* Independently usable name-resolution support for the selected commissioning
            or recovery path. An accepted resolver or bootstrap mapping remains site-selected;
            this role does not commission a DNS server or depend on an unavailable directory. */
    }
    part def TimeSource {
        doc /* Accepted time reference available along the selected bootstrap/recovery path.
            Client time synchronization and trust checks do not select a new NTP server here. */
    }
    item def RetainedRecoveryInputs {
        doc /* Independently retained approved code, artifacts, inventory, original state,
            credentials and compatible backups needed by the selected recovery procedure.
            This is an information/material role; no secret values or live inventory are stored
            in this model, and existence of a reference does not prove a usable recovery set. */
    }
    part def BootstrapExecutionHost {
        ref part <'HL-BOOTSTRAP-DNS-PROVIDER'> 'Name resolution' : NameResolutionService;
        ref part <'HL-BOOTSTRAP-TIME-PROVIDER'> 'Time source' : TimeSource;
        ref item <'HL-BOOTSTRAP-RECOVERY-INPUTS'> 'Retained recovery inputs' : RetainedRecoveryInputs;
        doc Provenance /* Sources: docs/deployment/foundation/bootstrap/README.md, static
            network/administration prerequisites and connected/offline acquisition choices;
            docs/reference/capabilities/09-identity/README.md, independent DNS/time/trust
            along startup/recovery; shared/ansible/roles/host_security for accepted chrony
            client inputs and synchronization checks. Referenced support is independent of
            the unavailable recovery target, not a newly selected provider or running service.
            An existing approved Linux host can establish execution before Proxmox is usable;
            a bootstrap VM is not its own independent recovery target. Site inputs remain open. */
    }
    part def NetworkPolicyEnforcement {
        doc Provenance /* Source: docs/reference/capabilities/05-networking/01-firewall-policy.md
            and docs/deployment/foundation/network/firewall.md. Responsibility for scoped
            default-deny policy at the selected gateway, host and workload enforcement points.
            Approved service use does not grant administration; same-subnet, reverse new-session,
            IPv6 and direct-egress bypass paths need their own acceptance observations.
            Network attachment, NIC firewall flags and proxy ACLs do not establish this contract.
            This aggregate role does not select a universal central firewall or assert applied
            rules, independent enforcement or successful acceptance at a live site. */
    }
    part def InfrastructureControl {
        doc /* Tier 0 privileged provisioning, template publication and accepted execution
            responsibility, distinct from consuming a guest's runtime/storage/network resources.
            Owner-accepted authority boundary: the creating/consuming tier owns its VM desired
            state and capacity choices, including permitted CPU, memory, storage and VM/node
            population. It can initiate VM creation and resizing through the approved platform
            interface within delegated profiles, quotas and topology/availability constraints.
            Routine in-policy changes do not require a Tier 0 operator to select or separately
            approve the VM size. Tier 0 owns the infrastructure, provisioning policy and protected
            privileged execution; it enforces capacity admission, isolation and protected reserves.
            VM replacement and retirement remain explicit coordinated lifecycle operations.
            Lab and Services also manage their respective Kubernetes clusters. Delegated VM
            capacity operations do not grant administration of the underlying hosts or fabric.
            Tier 0 defines and publishes base templates and the mandatory security/trust
            configuration, including protected root/privileged-access settings. The consuming
            tier owns maintenance and rollout of its deployed guests and workloads using
            approved software through the authorized distribution path.
            Maintenance authority does not include redefining or weakening that mandatory
            baseline. Template publication and updating an existing guest are separate actions.
            Template defaults alone do not establish enforced restrictions after deployment.
            Exact delegated operations, permitted configuration fields, artifact/profile
            acceptance and credential/enforcement boundaries still require qualification.
            The bounded Linux guest path is selected in PlatformProductArchitecture.
            Wider automation and the detailed bootstrap handoff remain separate.
            Source: docs/reference/capabilities/04-hosting/02-provisioning.md and tier-0/
            ansible/roles/infrastructure_runner/tasks/main.yml, immutable_template and
            template_refresh. The trusted control-plane guard and scoped workspace exist in
            code; this does not assert live privilege qualification or a shipped delegated
            self-service controller. General build runners gain no infrastructure authority.
            Implementation gap: the existing tier-local Kubernetes Terraform roots combine
            Proxmox VM resources and Talos cluster resources in machines.tf. Their current
            execution credentials, state and handoffs must be reconciled with this accepted
            boundary before claiming implementation. The Talos roots also accept general
            machine_config_patches and expose protected administrator/recovery outputs;
            these operator workflows do not establish the narrower delegated update policy.
            This decision changes no deployed resources. */
    }

    part def <'HL-PLATFORM-SERVICES-TYPE'> PlatformServices {
        part <'HL-INFRASTRUCTURE-CONTROL'> Control : InfrastructureControl;
        part <'HL-PLATFORM-HOSTING'> Hosting : VirtualExecutionProvider;
        part <'HL-PLATFORM-STORAGE'> 'Guest storage' : GuestStorageProvider;
        part <'HL-PLATFORM-NETWORK'> 'Guest network' : GuestNetworkProvider;
        part <'HL-PLATFORM-FABRIC'> 'Logical fabric' : LogicalTransport;
        part <'HL-NETWORK-ENFORCEMENT'> 'Network enforcement' : NetworkPolicyEnforcement;
        dependency <'HL-GUEST-STORAGE-PROVIDER'> 'Consumes virtual storage provision'
            from 'Guest storage' to Hosting;
        dependency <'HL-GUEST-NETWORK-PROVIDER'> 'Consumes virtual attachment provision'
            from 'Guest network' to Hosting;
        dependency <'HL-GUEST-TRANSPORT'> 'Uses logical transport'
            from 'Guest network' to 'Logical fabric';
        doc /* Tier 0 operates these shared providers; consumers retain their own tier authority.
            The owner-reviewed resilience design adds replicated shared block access alongside
            the preserved local-disk implementation observation; its product qualification is open.
            Shared provider identity does not establish a shared Kubernetes API or failure domain. */
    }

    port def PhysicalAttachment;
    part def <'HL-SERVER-DISK'> HostDisk specializes StorageEquipment {
        attribute mediaId : ScalarValues::String;
        attribute rawBytes : ScalarValues::Integer;
        doc /* One physical medium. Partitions, volume mappings and replicas do not
            increase its bytes. Match local and storage-service allocations by identity. */
    }
    part def <'HL-SERVER-NIC'> HostNetworkInterface {
        attribute interfaceName : ScalarValues::String;
        attribute macAddress : ScalarValues::String;
        port attachment : PhysicalAttachment;
        doc /* Physical adapter port, independent of bridges, guest NICs and SDN. */
    }
    part def <'HL-PHYSICAL-HOST-TYPE'> ServerEquipment {
        attribute systemId[0..1] : ScalarValues::String;
        part disks[0..*] : HostDisk;
        part nics[0..*] : HostNetworkInterface;
        port attachment : PhysicalAttachment;
        item installed[0..1] : PlatformConfiguration::InstalledCapacity;
        doc Inventory /* The private selection maps the approved physical host to its
            system UUID, disk set and adapters. An unpopulated design is not an
            observation. Each member can have different hardware and reserves. */
    }
    part def ServerEquipmentGroup {
        ref part configuration : PlatformConfiguration::PlatformConfiguration;
        attribute hostCount : ScalarValues::Integer = configuration.hostCount;
        part <'HL-PHYSICAL-HOSTS'> hosts : ServerEquipment[hostCount] ordered;
        port attachment : PhysicalAttachment;
        doc /* Reusable tangible host collection. A named configuration supplies the count
            and selects concrete host occurrences. Counts of KaaS members, storage hosts and
            disks are separate parameters. Equipment/capacity and failure domains require
            qualification; a larger collection is not automatic resilience evidence. */
    }
    part def StorageEquipment;
    part def NetworkEquipment { port attachment : PhysicalAttachment; }
    part def EquipmentPlatform {
        ref part configuration : PlatformConfiguration::PlatformConfiguration;
        part <'HL-EQUIPMENT-SERVERS'> 'Physical servers' : ServerEquipmentGroup {
            ref part :>> configuration = EquipmentPlatform::configuration;
        }
        part <'HL-EQUIPMENT-STORAGE'> 'Storage devices' : StorageEquipment;
        part <'HL-EQUIPMENT-NETWORK'> 'Network equipment' : NetworkEquipment;
        connection <'HL-EQUIPMENT-ATTACHMENT'> 'Reference server-network attachment'
            connect 'Physical servers'.attachment to 'Network equipment'.attachment;
        doc /* Equipment aggregates retain their identities. Physical hosts are counted by
            the selected configuration; other equipment is not a count or chosen site device.
            The connection preserves the legacy reference topology only; cabling, drive/host
            placement and physical failure separation remain unverified. It grants no access. */
    }

    part <'HL-DELEGATED-PROVISIONING'> 'Delegated provisioning' {
        ref part <'HL-PROVISIONING-LAB'> 'Lab KaaS' : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
        ref part <'HL-PROVISIONING-SERVICES'> 'Services KaaS' : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part <'HL-PROVISIONING-CONTROL'> 'Infrastructure control' : InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        dependency <'HL-PROVISIONING-LAB-REQUEST'> 'Lab VM lifecycle request'
            from 'Lab KaaS' to 'Infrastructure control';
        dependency <'HL-PROVISIONING-SERVICES-REQUEST'> 'Services VM lifecycle request'
            from 'Services KaaS' to 'Infrastructure control';
        doc /* These references select existing cluster and infrastructure roles for the
            delegated request boundary. Lab and Services own capacity choices and the
            maintenance of their separate Kubernetes clusters. Infrastructure Control
            owns protected VM execution and template/security baseline publication.
            Both dependencies apply to a requested VM lifecycle operation. Existing
            cluster operation, Tier 0 bootstrap and recovery do not require a live requester.
            The same protected admission applies to Control-owned resources.
            HomelabLabEnvironmentSpecification::useIsolatedLab owns the narrower tenant
            handoff. No new controller or API is selected by this view. */
    }
    dependency <'HL-DELEGATED-CAPACITY-DECISION'> 'Admission and refusal'
        from 'Delegated provisioning'::'Infrastructure control'
        to HomelabChangeFunctionalArchitecture::changeCapacity;
    dependency <'HL-DELEGATED-GUEST-CREATION'> 'Template-based creation path'
        from 'Delegated provisioning' to PlatformUseCases::provisionTemplateGuest;
}
