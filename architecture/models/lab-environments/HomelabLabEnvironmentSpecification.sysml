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
        ref part workloadPlatform : HomelabLogicalArchitecture::KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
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
            Procedures and the selected
            runtime determine coverage; a single operator-created cluster supplies no result
            for multi-tenant automation. */
    }
    dependency <'HL-VC-LAB-ENVIRONMENT-SCENARIO'> from assessLabEnvironmentIsolation to useIsolatedLab;
}
