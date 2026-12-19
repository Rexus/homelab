package KubernetesFunctionalArchitecture {
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;
    private import ScalarValues::String;
    private import HomelabLogicalArchitecture::KubernetesService;
    private import HomelabChangeFunctionalArchitecture::GuardedChange;
    private import HomelabChangeFunctionalArchitecture::CapacityChange;
    private import HomelabChangeFunctionalArchitecture::AcceptedState;

    constraint def <'HL-K8S-EXECUTION-CRITERION'> WorkloadServing {
        in expectedScope : String;
        in observedScope : String;
        in expectedImage : String;
        in observedImage : String;
        in desired : Integer;
        in ready : Integer;
        in authorized : Boolean;
        in currentGeneration : Boolean;
        in ownershipVerified : Boolean;
        in placementVerified : Boolean;
        in endpointsMatch : Boolean;
        authorized and currentGeneration and expectedScope != "" and expectedScope == observedScope and
            expectedImage != "" and expectedImage == observedImage and desired > 0 and ready == desired and
            ownershipVerified and placementVerified and endpointsMatch
    }

    action def <'HL-FN-K8S-OBSERVE-WORKLOAD'> ConfirmServingRevision {
        ref part target : KubernetesService;
        ref part workload : KubernetesWorkloadArchitecture::KubernetesDeployment;
        ref part route : KubernetesWorkloadArchitecture::KubernetesServiceObject;
        in attribute expectedScope : String;
        in attribute observedScope : String;
        in attribute expectedImage : String;
        in attribute observedImage : String;
        in attribute desired : Integer;
        in attribute ready : Integer;
        in attribute authorized : Boolean;
        in attribute currentGeneration : Boolean;
        in attribute ownershipVerified : Boolean;
        in attribute placementVerified : Boolean;
        in attribute endpointsMatch : Boolean;
        out attribute serving : Boolean = WorkloadServing(expectedScope, observedScope,
            expectedImage, observedImage, desired, ready, authorized, currentGeneration,
            ownershipVerified, placementVerified, endpointsMatch);
        doc /* Scope includes cluster, namespace and workload. Use the same image identity on
            all selected Pods. Match UID sets, not just totals. A Service selector establishes
            routing intent only. Recheck the accepted generation after inspecting endpoints. */
    }

    action def <'HL-FN-K8S-PROVISION'> ProvisionCluster specializes CapacityChange {
        in item proposal : HomelabChangeFunctionalArchitecture::ChangeProposal :>> GuardedChange::proposal;
        in item currentState : AcceptedState :>> GuardedChange::currentState;
        ref part cluster : KubernetesService;
        attribute owningTier : HomelabLogicalArchitecture::TierKind;
        attribute planBoundToCluster : Boolean;
        attribute membershipAndPlacementAccepted : Boolean;
        attribute schedulingAvailable : Boolean;
        attribute operationReady : Boolean :>> GuardedChange::operationReady =
            currentState.owningTier == owningTier and planBoundToCluster and
            membershipAndPlacementAccepted and schedulingAvailable;
        doc /* The protected writer checks the approved tier, exact plan, base, provider capacity,
            members, voter placement, surviving quorum and a scheduling path. The inherited change
            decision refuses an unsafe or unauthorized plan before a write. Only the operator
            may run the combined infrastructure and cluster operation in this implementation. */

        action <'HL-FN-K8S-OBSERVE'> inspectResult {
            in part target : KubernetesService = ProvisionCluster::cluster;
            out attribute confirmed : Boolean;
            doc /* Compare fresh provider inventory and cluster membership with this change.
                Check API response, control state, independent authority, effective node security
                and workload scheduling. Missing or conflicting findings withhold release. */
        }
        action <'HL-FN-K8S-RELEASE'> releaseCluster {
            doc /* Supply scoped status and approved access, preserving administrator custody.
                Qualify add-ons, workload access and each service separately. */
        }
        action <'HL-FN-K8S-HOLD'> reconcileCluster {
            doc /* Preserve the original bindings and any partial result. Resolve conflicts
                before a fresh inspection. No implicit replacement or second bootstrap. */
        }
        first apply;
        then decide;
        if (apply.newRevisionCommitted) then inspectResult;
        else incomplete;
        first inspectResult;
        then decide;
        if (inspectResult.confirmed) then releaseCluster;
        else incomplete;
        merge incomplete;
        then reconcileCluster;
    }

    dependency <'HL-K8S-REVIEW-AUTHORITY'> from ProvisionCluster::assess to HomelabSystemSpecification::changeAuthority;
    dependency <'HL-K8S-REVIEW-PLACEMENT'> from ProvisionCluster::operationReady to HomelabRecoveryRequirements::kaasHostLoss;
    dependency <'HL-K8S-REVIEW-CLUSTER'> from ProvisionCluster::inspectResult to KubernetesRequirements::independentAuthority;
    dependency <'HL-K8S-REVIEW-STATE'> from ProvisionCluster::reconcileCluster to HomelabSystemSpecification::changeStateCustody;
}
