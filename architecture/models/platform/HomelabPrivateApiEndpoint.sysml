package HomelabPrivateApiEndpoint {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::KubernetesService;

    item def KubernetesApiExchange;

    port def PrivateApiEndpoint {
        inout item exchange : KubernetesApiExchange;
    }

    part def ApiGateway {
        port frontend : PrivateApiEndpoint;
        port backend : PrivateApiEndpoint;
    }

    part <'HL-PRIVATE-CONTROL-API-REFERENCE'> 'Private Control API reference' {
        ref part <'HL-PRIVATE-API-CLIENT'> 'Authorized private client'
            : Administrator = HomelabLogicalArchitecture::context.Administrators {
            port api : PrivateApiEndpoint;
        }
        part <'HL-PRIVATE-API-VIP'> 'Control API VIP' {
            port frontend : PrivateApiEndpoint;
            port dispatch : PrivateApiEndpoint;
        }
        part <'HL-PRIVATE-API-GW1'> 'api-gw-1 · HAProxy / Keepalived' : ApiGateway {
            port frontend : PrivateApiEndpoint :>> ApiGateway::frontend;
            port backend : PrivateApiEndpoint :>> ApiGateway::backend;
        }
        part <'HL-PRIVATE-API-GW2'> 'api-gw-2 · HAProxy / Keepalived' : ApiGateway {
            port frontend : PrivateApiEndpoint :>> ApiGateway::frontend;
            port backend : PrivateApiEndpoint :>> ApiGateway::backend;
        }
        ref part <'HL-PRIVATE-API-CONTROL'> 'Control KaaS control planes'
            : KubernetesService =
                HomelabLogicalArchitecture::context.homelab.'Control KaaS' {
            port proxyBackend : PrivateApiEndpoint;
        }
        connection <'HL-PRIVATE-API-FRONT'> 'Private TCP 6443'
            connect 'Authorized private client'.api to 'Control API VIP'.frontend;
        connection <'HL-PRIVATE-API-VIP-GW1'> 'When api-gw-1 owns the VIP'
            connect 'Control API VIP'.dispatch to 'api-gw-1 · HAProxy / Keepalived'.frontend;
        connection <'HL-PRIVATE-API-VIP-GW2'> 'When api-gw-2 owns the VIP'
            connect 'Control API VIP'.dispatch to 'api-gw-2 · HAProxy / Keepalived'.frontend;
        connection <'HL-PRIVATE-API-GW1-BACKEND'> 'Gateway 1 passes TLS to API'
            connect 'api-gw-1 · HAProxy / Keepalived'.backend to 'Control KaaS control planes'.proxyBackend;
        connection <'HL-PRIVATE-API-GW2-BACKEND'> 'Gateway 2 passes TLS to API'
            connect 'api-gw-2 · HAProxy / Keepalived'.backend to 'Control KaaS control planes'.proxyBackend;
        doc /* Reference product in tier-0/terraform/deployments/cluster-endpoint and
            tier-0/ansible/roles/cluster_endpoint/templates/haproxy.cfg.j2. An authorized client
            may use only its cluster's private API entry, which needs scoped firewall rules.
            Both gateway VMs run outside Kubernetes. Branches show possible single VIP ownership.
            TLS terminates at the selected control plane; the gateways do not hold cluster keys.
            TCP health checks do not establish etcd quorum, readiness, or physical independence.
            Other clusters have separately configured endpoints; their API and authority stay separate.
            Approved existing private endpoint providers remain an alternative. */
    }
    dependency <'HL-PRIVATE-API-POLICY'>
        from 'Private Control API reference' to HomelabNetworkPolicy::networkAdmission;
}
