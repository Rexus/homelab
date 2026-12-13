package ControlWorkloadArchitecture {
    private import KubernetesWorkloadArchitecture::KubernetesClusterScope;
    private import KubernetesWorkloadArchitecture::KubernetesNamespaceScope;
    private import KubernetesWorkloadArchitecture::KubernetesDeployment;
    private import KubernetesWorkloadArchitecture::KubernetesReplicaSet;
    private import KubernetesWorkloadArchitecture::KubernetesDaemonSet;
    private import KubernetesWorkloadArchitecture::KubernetesStatefulSet;
    private import KubernetesWorkloadArchitecture::KubernetesWorkloadObject;
    private import KubernetesWorkloadArchitecture::KubernetesPodTemplate;
    private import KubernetesWorkloadArchitecture::KubernetesServiceObject;
    private import KubernetesWorkloadArchitecture::KubernetesPod;
    private import TalosKaasMemberRealization::TierLocalTalosRoot;
    private import TalosKaasMemberRealization::TalosKubePrismEndpoint;

    doc /* Reference realization from the Control applications and basic cluster-platform roles.
        This slice covers the NetBox cache, its service discovery, admitted Pod traffic, the
        generated PostgreSQL writer endpoint and the selected private ingress rule. Application
        chart workloads, API UIDs, actual DNS answers and installed storage remain separate checks. */

    item def KubernetesContainerTemplate;
    item def KubernetesClaimTemplate;
    item def KubernetesEndpointSliceObservation;
    item def PrivateApplicationHostname;
    part def KubernetesIngressRule;

    ref part <'HL-K8S-NETBOX-CACHE-ROLE'> 'NetBox cache role' : Parts::Part =
        ControlApplicationsReference::'Control application reference placement'.'netbox-cache (Valkey)';
    ref part <'HL-K8S-NETBOX-APP-ROLE'> 'NetBox web and worker' : HomelabCapabilityArchitecture::InventoryManagement =
        ControlApplicationsReference::'Control application reference placement'.'NetBox web and worker';
    ref part <'HL-K8S-NETBOX-OIDC-ISSUER'> 'Keycloak OIDC issuer role' : HomelabCapabilityArchitecture::IdentityProvider =
        ControlApplicationsReference::'Control application reference placement'.Keycloak {
        doc /* The NetBox web sign-in uses the approved issuer configured in the role inputs.
            Qualify its actual HTTPS host, discovery, realm and trust at the site. */
    }
    ref part <'HL-K8S-CONTROL-TRAEFIK-ROLE'> 'Control private Traefik role' : ControlPlatformProductArchitecture::ControlPlatformAddon =
        ControlPlatformProductArchitecture::'Basic Control platform reference'::'Control platform add-ons'::'Traefik private NodePorts';
    ref part <'HL-K8S-CONTROL-KUBE-PRISM'> 'Node-local KubePrism endpoints'[0..*] : TalosKubePrismEndpoint {
        doc /* The selected Cilium values address the local Talos proxy (localhost:7445).
            Read back each selected VM's effective machine configuration. These endpoints belong
            to the Talos VM runtime and are distinct from the private management API VIP. */
    }
    item <'HL-K8S-NETBOX-PRIVATE-HOST'> 'Site-owned NetBox hostname' : PrivateApplicationHostname {
        doc /* The Control application inputs own the HTTPS host. Site DNS, routing and firewall
            must deliver that host to the private ingress frontend. Test DNS, route and client
            trust as site evidence. The hostname is not the Kubernetes management API endpoint. */
    }

    part <'HL-K8S-CONTROL-SCOPE'> 'Control Kubernetes cluster' : KubernetesClusterScope {
        ref part :>> clusterRole = HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        ref part <'HL-K8S-CONTROL-TALOS'> runtime : TierLocalTalosRoot :>> KubernetesClusterScope::runtime =
            TalosKaasMemberRealization::'Control Talos root contract';
        part <'HL-K8S-NS-KUBE-SYSTEM'> 'kube-system' : KubernetesNamespaceScope {
            part <'HL-K8S-CONTROL-COREDNS'> 'CoreDNS Deployment' : KubernetesDeployment {
                doc /* The cluster-platform Cilium gate waits for kube-system Deployment coredns.
                    Read back actual DNS and selected Service endpoints from the consuming namespace. */
            }
            part <'HL-K8S-CONTROL-CILIUM'> 'Cilium DaemonSet' : KubernetesDaemonSet {
                doc /* The selected chart uses Kubernetes IPAM and kube-proxy replacement.
                    This operating path requires eligible nodes, CNI and admitted Pod traffic. */
            }
        }
        part <'HL-K8S-NS-INGRESS-SYSTEM'> 'ingress-system' : KubernetesNamespaceScope {
            part <'HL-K8S-CONTROL-TRAEFIK'> 'Traefik Deployment' : KubernetesDeployment {
                doc /* Selected by the cluster-platform Traefik release and readiness gate.
                    The Kubernetes Ingress provider accepts the configured private class. */
            }
            part <'HL-K8S-CONTROL-TRAEFIK-NODEPORT'> 'Traefik NodePort Service' : KubernetesServiceObject {
                doc /* Rendered by the selected chart with the role's websecure NodePort.
                    Site DNS, routing, firewall and TLS termination need their own checks. */
            }
            part 'Traefik ReplicaSets'[0..*] : KubernetesReplicaSet {
                ref part deployment : KubernetesDeployment = 'Traefik Deployment';
                doc /* Each observed revision retains the Pod template used by that ReplicaSet. */
            }
            part <'HL-K8S-CONTROL-TRAEFIK-PODS'> 'Traefik Pods'[0..*] : KubernetesPod {
                ref part ownerRevision : KubernetesReplicaSet subsets 'Traefik ReplicaSets';
                ref item :>> sourceTemplate = ownerRevision.podTemplate;
                ref part scheduledNode[0..1] :>> KubernetesPod::scheduledNode
                    subsets 'Control Kubernetes cluster'.nodes;
                doc /* Deployment reconciliation uses ReplicaSets. Read back the owner chain
                    and the targets of the NodePort Service on the selected cluster. */
            }
            dependency <'HL-K8S-CONTROL-TRAEFIK-SELECTOR'> 'NodePort selects Traefik Pods'
                from 'Traefik NodePort Service' to 'Traefik Pods';
        }

        part <'HL-K8S-NS-NETBOX'> netbox : KubernetesNamespaceScope {
            part 'NetBox chart Deployments'[0..*] : KubernetesDeployment;
            part 'NetBox web Deployment' : KubernetesDeployment subsets 'NetBox chart Deployments' {
                doc /* Selected chart web Deployment named netbox. Verify the effective Helm
                    render and actual Pod revisions before qualifying it. */
            }
            part 'NetBox worker Deployment' : KubernetesDeployment subsets 'NetBox chart Deployments' {
                doc /* Selected chart worker Deployment named netbox-worker. It is not a backend
                    of the web Service. Check the actual chart and Service selection separately. */
            }
            part 'NetBox ReplicaSets'[0..*] : KubernetesReplicaSet {
                ref part deployment : KubernetesDeployment subsets 'NetBox chart Deployments';
            }
            part <'HL-K8S-NETBOX-CLIENT-PODS'> 'NetBox web and worker Pods'[0..*] : KubernetesPod {
                ref part ownerRevision : KubernetesReplicaSet subsets 'NetBox ReplicaSets';
                ref item :>> sourceTemplate = ownerRevision.podTemplate;
                ref part scheduledNode[0..1] :>> KubernetesPod::scheduledNode
                    subsets 'Control Kubernetes cluster'.nodes;
                doc /* Controller-managed clients in the selected namespace. Apply runtime checks
                    to the observed web/worker revisions and their Service/DNS access. */
            }
            ref part <'HL-K8S-NETBOX-WEB-POD-TARGETS'> 'NetBox web Pod targets'[0..*] : KubernetesPod
                subsets 'NetBox web and worker Pods' {
                doc /* Only web Deployment descendants are expected to match the web Service.
                    Verify the actual render and ready endpoints. */
            }
            part <'HL-K8S-NETBOX-CACHE-SERVICE'> 'netbox-cache Service' : KubernetesServiceObject {
                doc /* Headless Service. Its selector addresses the cache Pods. The accepted
                    render must join the selector and TLS target port to the Valkey template. */
            }
            item <'HL-K8S-NETBOX-CACHE-ENDPOINT-SLICES'> 'Cache EndpointSlice addresses'[0..*]
                : KubernetesEndpointSliceObservation {
                doc /* A headless Service with a selector yields dynamic EndpointSlices. CoreDNS
                    resolves netbox-cache to selected Pod addresses. Its full service name uses
                    netbox-cache.netbox.svc and the cluster's effective DNS suffix. */
            }
            part <'HL-K8S-NETBOX-DB-WRITER'> 'netbox-db-rw Service' : KubernetesServiceObject {
                doc /* CloudNativePG supplies the writer endpoint for the selected netbox-db cluster.
                    The role values require PostgreSQL TLS verification and a read-write session. */
            }
            ref part <'HL-K8S-NETBOX-PG-RESOURCE'> 'NetBox PostgreSQL cluster' : ThreeHostBaseline::PostgreSQLTopology =
                ControlServicesProductArchitecture::inventoryDatabase;
            part <'HL-K8S-NETBOX-INGRESS-RULE'> 'NetBox private ingress rule' : KubernetesIngressRule {
                doc /* Ansible supplies the accepted hostname, ingress class and TLS secret for
                    namespace netbox. The rule selects Service netbox on port 80. The chart's own
                    Ingress is disabled. Upstream DNS, admission and TLS need separate readback. */
            }
            part <'HL-K8S-NETBOX-WEB-SERVICE'> 'netbox web Service' : KubernetesServiceObject {
                doc /* Backend named by the authored NetBox Ingress. Confirm the selected chart's
                    rendered Service, its selector/TCP port and the web Pod endpoint. */
            }
            part <'HL-K8S-NETBOX-CACHE-STS'> 'netbox-cache StatefulSet' : KubernetesStatefulSet {
                item <'HL-K8S-NETBOX-CACHE-TEMPLATE'> 'Valkey Pod template' : KubernetesPodTemplate
                    :>> KubernetesWorkloadObject::podTemplate {
                    item <'HL-K8S-NETBOX-CACHE-CONTAINER'> valkey : KubernetesContainerTemplate;
                    doc /* The current role supplies the image, TLS container port, config and
                        secret references, and a mounted data volume. No secret values belong here. */
                }
                item <'HL-K8S-NETBOX-CACHE-CLAIM'> data : KubernetesClaimTemplate {
                    doc /* A per-Pod ReadWriteOnce claim template. The selected storage class and
                        size are resolved from the IaC before claiming planned backing. */
                }
                doc /* The effective manifest supplies the desired count. Scheduling and actual
                    membership are separate from StatefulSet desired replicas. */
            }
            part <'HL-K8S-NETBOX-CACHE-PODS'> 'NetBox cache Pods'[0..*] : KubernetesPod {
                ref part ownerStatefulSet : KubernetesStatefulSet = 'netbox-cache StatefulSet';
                ref item :>> sourceTemplate = ownerStatefulSet.podTemplate;
                ref part scheduledNode[0..1] :>> KubernetesPod::scheduledNode
                    subsets 'Control Kubernetes cluster'.nodes;
                doc /* Reconciled members with stable identities under the selected StatefulSet.
                    Determine actual Pod names, UIDs, readiness and placement by live readback. */
            }

            dependency <'HL-K8S-NETBOX-CACHE-OWNER'> 'Owned by this StatefulSet'
                from 'NetBox cache Pods' to 'netbox-cache StatefulSet';
            dependency <'HL-K8S-NETBOX-CACHE-GOVERNING-SERVICE'> 'Governing headless Service'
                from 'netbox-cache StatefulSet' to 'netbox-cache Service';
            dependency <'HL-K8S-NETBOX-CACHE-ENDPOINTS'> 'Selects Pods for TLS endpoints'
                from 'netbox-cache Service' to 'NetBox cache Pods';
            dependency <'HL-K8S-NETBOX-CACHE-SLICES'> 'Selected Service yields Pod endpoint addresses'
                from 'Cache EndpointSlice addresses' to 'netbox-cache Service';
            dependency <'HL-K8S-NETBOX-CACHE-DATA'> 'Requests a data claim per replica'
                from 'netbox-cache StatefulSet'::'Valkey Pod template' to 'netbox-cache StatefulSet'::data;
            dependency <'HL-K8S-NETBOX-DB-WRITER-SCOPE'> 'Uses the PostgreSQL cluster writer selection'
                from 'netbox-db-rw Service' to 'NetBox PostgreSQL cluster';
            dependency <'HL-K8S-NETBOX-INGRESS-TO-WEB'> 'Routes the selected host to the NetBox Service'
                from 'NetBox private ingress rule' to 'netbox web Service';
        }
    }

    allocation <'HL-K8S-NETBOX-CACHE-REALIZATION'> 'NetBox cache realization'
        allocate 'NetBox cache role' to 'Control Kubernetes cluster'.netbox.'netbox-cache StatefulSet';
    allocation <'HL-K8S-NETBOX-WORKLOAD-ALLOCATION'> 'NetBox application realization'
        allocate 'NetBox web and worker' to 'Control Kubernetes cluster'.netbox.'NetBox chart Deployments';

    verification def <'HL-VC-K8S-NETBOX-CACHE-RENDER'> assessNetBoxCacheRender {
        subject apiNamespace : KubernetesNamespaceScope;
        doc /* Render the actual Control application role with the selected inputs. Within
            netbox check the named Service and StatefulSet, their Pod template selectors and
            TLS port resolution, the Valkey container, and its mount from the StatefulSet
            claim template. Runtime owner UIDs, endpoints, scheduling and backing need a
            separate authorized site observation. */
    }
    verification def <'HL-VC-K8S-NETBOX-NETWORK-BINDINGS'> assessNetBoxNetworkBindings {
        subject apiNamespace : KubernetesNamespaceScope;
        doc /* Compare the rendered ingress host, TLS reference and web Service backend with
            accepted inputs and the selected chart. Join the SQL settings to the named CNPG
            Cluster and the operator's writer-service contract. Check the effective Talos
            KubePrism setting against the Cilium API inputs for each eligible node. */
        doc Site /* On the commissioned cluster, verify resolution from a NetBox Pod, cache
            EndpointSlice Service ownership and target Pod identities, authenticated cache/SQL access to the intended
            endpoints, routes and admitted traffic. Check incoming HTTPS from the private
            client and the expected ingress certificate. These are separate observations. */
    }
    dependency <'HL-BIND-K8S-NETBOX-CACHE-RENDER'> 'Checks rendered cache ownership and routing'
        from assessNetBoxCacheRender to 'Control Kubernetes cluster'::netbox;
    dependency <'HL-BIND-K8S-NETBOX-NETWORK-BINDINGS'> 'Checks declared and observed NetBox network paths'
        from assessNetBoxNetworkBindings to 'Control Kubernetes cluster';
    dependency <'HL-K8S-CONTROL-RUNTIME-BINDING'> 'Resolves workload eligibility through Talos'
        from 'Control Kubernetes cluster' to 'Control Kubernetes cluster'::runtime;
    dependency <'HL-K8S-CONTROL-CILIUM-API'> 'Uses the node-local Kubernetes API endpoint'
        from 'Control Kubernetes cluster'::'kube-system'::'Cilium DaemonSet'
        to 'Node-local KubePrism endpoints';
    dependency <'HL-K8S-CONTROL-PRISM-ROLE'> 'Reaches the Control Kubernetes API'
        from 'Node-local KubePrism endpoints' to 'Control Kubernetes cluster'::runtime;
    dependency <'HL-K8S-NETBOX-DNS-LOOKUP'> 'Uses namespace service DNS'
        from 'Control Kubernetes cluster'::netbox::'NetBox web and worker Pods'
        to 'Control Kubernetes cluster'::'kube-system'::'CoreDNS Deployment';
    dependency <'HL-K8S-NETBOX-DNS-ENDPOINTS'> 'Reads cache endpoints for DNS'
        from 'Control Kubernetes cluster'::'kube-system'::'CoreDNS Deployment'
        to 'Control Kubernetes cluster'::netbox::'Cache EndpointSlice addresses';
    dependency <'HL-K8S-NETBOX-POD-ROUTING'> 'Requires admitted Pod traffic for the internal endpoints'
        from 'Control Kubernetes cluster'::netbox::'NetBox web and worker Pods'
        to 'Control Kubernetes cluster'::'kube-system'::'Cilium DaemonSet';
    dependency <'HL-K8S-NETBOX-CACHE-CLIENT'> 'Uses the netbox-cache DNS name and verified TLS'
        from 'Control Kubernetes cluster'::netbox::'NetBox web and worker Pods'
        to 'Control Kubernetes cluster'::netbox::'netbox-cache Service';
    dependency <'HL-K8S-NETBOX-DB-CLIENT'> 'PostgreSQL writer via DNS and TLS'
        from 'Control Kubernetes cluster'::netbox::'NetBox web and worker Pods'
        to 'Control Kubernetes cluster'::netbox::'netbox-db-rw Service';
    dependency <'HL-K8S-NETBOX-OIDC-CLIENT'> 'Web sign-in via the configured HTTPS OIDC issuer'
        from 'NetBox web and worker' to 'Keycloak OIDC issuer role';
    dependency <'HL-K8S-NETBOX-INGRESS-CLASS'> 'Uses the private ingress class'
        from 'Control Kubernetes cluster'::netbox::'NetBox private ingress rule'
        to 'Control Kubernetes cluster'::'ingress-system'::'Traefik Deployment';
    allocation <'HL-K8S-CONTROL-TRAEFIK-REALIZATION'> 'Private ingress realization'
        allocate 'Control private Traefik role' to 'Control Kubernetes cluster'.'ingress-system'.'Traefik Deployment';
    dependency <'HL-K8S-NETBOX-PRIVATE-ENTRY'> 'Site routing reaches the private NodePort'
        from 'Site-owned NetBox hostname' to 'Control Kubernetes cluster'::'ingress-system'::'Traefik NodePort Service';
    dependency <'HL-K8S-NETBOX-TRAEFIK-RULE'> 'Routes by the selected NetBox Ingress'
        from 'Control Kubernetes cluster'::'ingress-system'::'Traefik Pods'
        to 'Control Kubernetes cluster'::netbox::'NetBox private ingress rule';
    dependency <'HL-K8S-NETBOX-INGRESS-HOST'> 'Binds the selected private host and TLS identity'
        from 'Control Kubernetes cluster'::netbox::'NetBox private ingress rule' to 'Site-owned NetBox hostname';
    dependency <'HL-K8S-NETBOX-WEB-BACKEND'> 'Selects NetBox web Pod endpoints'
        from 'Control Kubernetes cluster'::netbox::'netbox web Service'
        to 'Control Kubernetes cluster'::netbox::'NetBox web Pod targets';
}
