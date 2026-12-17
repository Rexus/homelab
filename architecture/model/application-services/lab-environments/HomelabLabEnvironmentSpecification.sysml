package HomelabLabEnvironmentSpecification {
    doc /* Recover the project-isolation contract from the retained workload-lab guide,
        stage 10 and the existing Tier 2 lab and Kubernetes roots. This defines a reusable
        environment scope. The three-host configuration continues to own the selected Lab
        KaaS members. No additional cluster, host, tenant, controller or size is selected. */

    enum def LabRuntimeChoice {
        enum virtualMachine;
        enum osContainer;
        enum vmBackedCluster;
        enum virtualControlPlane;
        enum sharedNamespace;
        enum dedicatedPhysicalPool;
    }
    enum def LabLifecycleOperation { enum create; enum resize; enum replace; enum retire; }

    item def LabAllocationRequest {
        ref item change : HomelabChangeFunctionalArchitecture::ChangeProposal;
        attribute operation : LabLifecycleOperation;
        attribute runtimeChoice : LabRuntimeChoice;
        attribute tenantScopeIdentity : ScalarValues::String;
        attribute environmentIdentity : ScalarValues::String;
        attribute profileIdentity : ScalarValues::String;
        doc /* One exact owner-scoped lifecycle request. The existing change proposal owns the
            desired capacity, protected profile and revision. Resource identities, address and
            network isolation, original state root and credentials are qualified per scope;
            a suffix is not allocation or enforcement. The request conveys no execution authority. */
    }
    item def LabAccessHandoff {
        attribute tenantScopeIdentity : ScalarValues::String;
        attribute environmentIdentity : ScalarValues::String;
        attribute allocatedAccessIdentity : ScalarValues::String;
        doc /* Sanitized status and scoped access to the selected environment. For a cluster,
            use its allocated Kubernetes API and scoped tenant authorization. For a selected
            VM or container, use the admitted guest access. Cluster administrator may be an
            explicit experiment role inside its allocated cluster. Hypervisor, host OS, other
            clusters, protected executor and state backend remain outside the tenant handoff. */
    }

    part def LabLxcNetworkDevice {
        port attachment : PlatformNetworkArchitecture::GuestNetworkLink;
        doc /* Proxmox LXC container interface. IaC owns the selected bridge, tag and address. */
    }
    item def LabLxcRootFilesystemImage {
        doc /* Retained and approved uploaded Proxmox LXC template file. IaC binds its actual
            artifact identity. This template supplies a root filesystem for the host kernel. */
    }
    part def LabProxmoxLxcGuest {
        part nic : LabLxcNetworkDevice;
        part rootFilesystem : PlatformProductArchitecture::VirtualGuestDisk;
        ref item source : LabLxcRootFilesystemImage;
        doc /* Proxmox operating-system container. Qualify the unprivileged policy and shared
            kernel boundary for the selected tenant workload. */
    }
    item def QualifiedLabNetworkOverride {
        ref part dedicatedNetwork : PlatformNetworkArchitecture::GuestNetworkSegment;
        doc /* Retained Tier 2 override and site verification for an untrusted Linux workload.
            Review effective attachment, no unintended cross-tenant access, and the admitted
            network policy before requesting protected execution. */
    }
    item def OriginalLabRootState {
        doc /* Tier 2 retains the original inputs and state for one independently selectable
            Terraform root. The authorized Tier 0 operator receives least-privilege execution
            access to that root and uses its original owner and state on retries. */
    }

    part def LabDeploymentReference {
        ref item <'HL-LAB-RUNTIME-TIER2'> 'Tier 2 workload owner' : HomelabTierOwnership::TierRepositoryScope =
            HomelabTierOwnership::'Homelab repository ownership reference'.'Tier 2 / edge and workloads';
        ref part <'HL-LAB-RUNTIME-TIER0'> 'Tier 0 infrastructure control' : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
        ref part <'HL-LAB-RUNTIME-EXECUTION'> 'Proxmox virtual execution' : PlatformProductArchitecture::ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        part <'HL-LAB-DIRECT-GUESTS'> 'Linux VM and LXC root'[0..1] {
            item <'HL-LAB-DIRECT-STATE'> 'Original Linux guest root state' : OriginalLabRootState;
            ref item <'HL-LAB-DIRECT-NETWORK-OVERRIDE'> 'Qualified untrusted workload override'[0..1]
                : QualifiedLabNetworkOverride;
            ref part <'HL-LAB-RUNTIME-RUNNER'> 'iac-1 protected runner option'[0..1]
                : HomelabDeliveryReferenceConfigurations::InfrastructureRunnerVm subsets
                    HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'iac-1 / trusted runner option' {
                doc /* Select either the authorized manual operator or this separately approved
                    Stage 9 automation for a registered Linux guest setup. The runner's bounded
                    project, ref, action and original state authorization still applies. */
            }
            ref part <'HL-LAB-EXAMPLE-APPLICATION-NET'> 'Application services example network'
                : PlatformNetworkArchitecture::GuestNetworkSegment =
                    PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services' {
                port guests : PlatformNetworkArchitecture::GuestNetworkLink
                    :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
                doc /* Both reference guest maps use network_zone_key application. Before
                    provisioning untrusted guests, apply and qualify the Tier 2 network override.
                    The shared example attachment alone does not establish tenant isolation. */
            }
            ref part <'HL-LAB-EXAMPLE-LOCAL-DISKS'> 'Proxmox local guest disks'
                : PlatformProductArchitecture::LocalGuestDiskService =
                    PlatformProductArchitecture::virtualization.'Local guest disks';
            part <'HL-LAB-VM-EXAMPLE'> 'lab-1 · Linux VM'[0..1] : PlatformProductArchitecture::TemplateDerivedLinuxGuest {
                part <'HL-LAB-VM-EXAMPLE-NIC'> 'VirtIO NIC' : PlatformProductArchitecture::ProxmoxVirtualNic
                    :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                    port attachment :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
                }
                part <'HL-LAB-VM-EXAMPLE-DISK'> 'OS disk' : PlatformProductArchitecture::VirtualGuestDisk
                    :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk;
                ref item <'HL-LAB-VM-EXAMPLE-IMAGE'> 'Approved VM clone source'
                    : PlatformProductArchitecture::LinuxScsiTemplate
                    :>> PlatformProductArchitecture::TemplateDerivedLinuxGuest::sourceTemplate;
                doc /* Reuse the approved Linux VM clone contract. Tier 2 supplies the actual
                    resource inputs and site chooses the eligible host. */
            }
            part <'HL-LAB-LXC-EXAMPLE'> 'util-1 · Proxmox LXC'[0..1] : LabProxmoxLxcGuest {
                part <'HL-LAB-LXC-EXAMPLE-NIC'> eth0 : LabLxcNetworkDevice :>> LabProxmoxLxcGuest::nic {
                    port attachment :>> LabLxcNetworkDevice::attachment;
                }
                part <'HL-LAB-LXC-EXAMPLE-DISK'> 'Container root filesystem' : PlatformProductArchitecture::VirtualGuestDisk
                    :>> LabProxmoxLxcGuest::rootFilesystem;
                doc /* Example requires an uploaded template_file_id. Actual image, placement,
                    capacity and attachment come from retained Tier 2 inputs. */
            }
            connection <'HL-LAB-VM-EXAMPLE-LINK'> 'VM NIC to the example network'
                connect 'lab-1 · Linux VM'.'VirtIO NIC'.attachment to 'Application services example network'.guests;
            connection <'HL-LAB-LXC-EXAMPLE-LINK'> 'LXC eth0 to the example network'
                connect 'util-1 · Proxmox LXC'.eth0.attachment to 'Application services example network'.guests;
            dependency <'HL-LAB-VM-EXAMPLE-LOCAL'> 'OS disk uses local datastore'
                from 'lab-1 · Linux VM'::'OS disk' to 'Proxmox local guest disks';
            dependency <'HL-LAB-LXC-EXAMPLE-LOCAL'> 'Container root filesystem uses local datastore'
                from 'util-1 · Proxmox LXC'::'Container root filesystem' to 'Proxmox local guest disks';
        }
        part <'HL-LAB-TALOS-ROOT'> 'Talos Kubernetes root'[0..1] {
            item <'HL-LAB-TALOS-STATE'> 'Original Talos root state' : OriginalLabRootState;
            ref part <'HL-LAB-RUNTIME-KAAS'> 'Lab KaaS' : HomelabLogicalArchitecture::KubernetesService =
                HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
            ref part <'HL-LAB-RUNTIME-TALOS'> 'Existing Lab Talos reference runtime'
                : TalosKaasMemberRealization::TalosClusterRuntime =
                    TalosKaasMemberRealization::'Lab Talos reference runtime';
            ref part <'HL-LAB-RUNTIME-WORKLOAD-NET'> 'Lab workload network'
                : PlatformNetworkArchitecture::GuestNetworkSegment =
                    PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Lab environments';
            dependency <'HL-LAB-KAAS-TALOS-REALIZATION'> 'Uses existing Talos guest realization'
                from 'Lab KaaS' to 'Existing Lab Talos reference runtime';
            dependency <'HL-LAB-KAAS-EXAMPLE-NET'> 'Existing isolated workload attachment'
                from 'Existing Lab Talos reference runtime' to 'Lab workload network';
            doc /* Use the separate Tier 2 Kubernetes root and its protected operator lifecycle.
                The authorized registered Linux guest CI path does not control this root. */
        }
        dependency <'HL-LAB-DIRECT-STATE-OWNER'> 'Linux root state retained by Tier 2'
            from 'Linux VM and LXC root'::'Original Linux guest root state' to 'Tier 2 workload owner';
        dependency <'HL-LAB-TALOS-STATE-OWNER'> 'Talos root state retained by Tier 2'
            from 'Talos Kubernetes root'::'Original Talos root state' to 'Tier 2 workload owner';
        dependency <'HL-LAB-DIRECT-AUTHORITY'> 'Uses protected execution'
            from 'Linux VM and LXC root' to 'Tier 0 infrastructure control';
        dependency <'HL-LAB-TALOS-AUTHORITY'> 'Uses protected operator execution'
            from 'Talos Kubernetes root' to 'Tier 0 infrastructure control';
        dependency <'HL-LAB-DIRECT-PROVIDER'> 'Uses Proxmox VM and container execution'
            from 'Linux VM and LXC root' to 'Proxmox virtual execution';
        dependency <'HL-LAB-TALOS-PROVIDER'> 'Uses the shared Proxmox provider'
            from 'Talos Kubernetes root' to 'Proxmox virtual execution';
        doc /* The two Stage 10 roots are independent selections. Select both only when the
            workload needs both. Tier 2 owns each root's inputs, capacity and state. Selecting
            a direct guest does not require the Lab KaaS reference or alter its system obligations.
            Deployment examples do not assert tenant admission or any installed site state. */
    }
    part <'HL-LAB-RUNTIME-REFERENCE'> 'Stage 10 workload deployment choices' : LabDeploymentReference;
    dependency <'HL-LAB-RUNTIME-DELEGATION'> 'Uses existing delegated lifecycle policy'
        from 'Stage 10 workload deployment choices' to PlatformLogicalArchitecture::'Delegated provisioning';

    action def AdmitLabLifecycleRequest {
        in item request : LabAllocationRequest;
        in attribute exactChangeAuthorized : ScalarValues::Boolean;
        in attribute tenantScopeVerified : ScalarValues::Boolean;
        in attribute runtimeIsolationVerified : ScalarValues::Boolean;
        in attribute allocationAndCapacityVerified : ScalarValues::Boolean;
        in attribute originalStateAndWriterVerified : ScalarValues::Boolean;
        in attribute destructiveEffectVerified : ScalarValues::Boolean;
        in attribute removesOrShrinksProtectedResources : ScalarValues::Boolean;
        in attribute removalAndRetentionAuthorized : ScalarValues::Boolean;
        out attribute allowed : ScalarValues::Boolean =
            exactChangeAuthorized and tenantScopeVerified and runtimeIsolationVerified and
            allocationAndCapacityVerified and originalStateAndWriterVerified and destructiveEffectVerified and
            (if (request.operation == LabLifecycleOperation::retire or
                request.operation == LabLifecycleOperation::replace or removesOrShrinksProtectedResources) ?
                removalAndRetentionAuthorized else true);
        doc /* Findings come from the protected policy/execution boundary. Classify the actual
            proposed changes, including destructive resizing, rather than a requester-supplied
            operation label. In-profile non-destructive growth may be admitted automatically.
            Expiry is an explicit lifecycle event subject to retirement and data-retention
            authorization. Absence of a request or temporary loss of a portal never authorizes
            destruction. A replacement that removes resources follows the accepted lifecycle
            and data-protection policy. */
    }
    action <'HL-FN-LAB-LIFECYCLE-ADMISSION'> admitLabLifecycle : AdmitLabLifecycleRequest;
    allocation <'HL-ALLOC-LAB-LIFECYCLE-ADMISSION'> allocate admitLabLifecycle
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control;
    dependency <'HL-LAB-CAPACITY-AUTHORITY'> from admitLabLifecycle
        to HomelabChangeFunctionalArchitecture::changeCapacity;

    use case <'HL-UC-LAB-ENVIRONMENT'> useIsolatedLab : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor tenant : HomelabLogicalArchitecture::ExternalClients;
        actor operator : HomelabLogicalArchitecture::Administrator;
        ref part deploymentReference : LabDeploymentReference = 'Stage 10 workload deployment choices';
        ref action lifecycleAdmission : AdmitLabLifecycleRequest = admitLabLifecycle;
        doc Scenario /* Select an admitted runtime and profile and qualify the tenant scope,
            capacity and isolation. Tier 2 owns the environment definition, original state and
            workload operation. Tier 0 protects lifecycle execution. After readiness checks,
            give the tenant only its environment-specific access and sanitized status. Guest
            lifecycle, application delivery and ephemeral CI jobs are separate operations. */
        doc Variations /* The reference for unsafe experiments is a dedicated VM-backed
            cluster with separated control and data planes. Virtual control planes, shared
            namespaces and dedicated hardware are scoped alternatives with separate isolation
            and capacity checks. VM hosting does not itself isolate physical failure domains.
            Stage 10 supplies distinct lab VM/LXC and one-cluster operator paths. Its scripts
            do not supply automatic multi-tenant allocation, DNS, a request portal or automatic
            retirement. Provisioning latency and site capacity remain open. */
    }

    verification def <'HL-VC-LAB-ENVIRONMENT-ISOLATION'> assessLabEnvironmentIsolation {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { doc /* Assess scoped environment admission, execution authority and access. */ }
        doc Method /* Planned policy inspection and isolated two-tenant demonstration. */
        doc Acceptance /* Admit an in-profile request and inspect the owner, original state and
            protected writer. Verify distinct guest and network allocations and narrowed access.
            Exercise cross-tenant access, target/profile change, privileged access, failed
            readiness, unauthorized destructive shrinking and absent or unauthorized retirement.
            Observe scoped denial without modifying another environment or losing its state.
            For an untrusted Linux guest confirm an effective Tier 2 network override and
            tenant isolation before admission. Confirm independent state and lifecycle scope for
            the chosen root. Stage 9 Linux CI authorization does not select the Talos lifecycle.
            Procedures and the selected
            runtime determine coverage; a single operator-created cluster supplies no result
            for multi-tenant automation. */
    }
    dependency <'HL-VC-LAB-ENVIRONMENT-SCENARIO'> from assessLabEnvironmentIsolation to useIsolatedLab;
    dependency <'HL-VC-LAB-RUNTIME-CHOICES'> 'Checks isolation and authorization at the selected root'
        from assessLabEnvironmentIsolation to 'Stage 10 workload deployment choices';
}
