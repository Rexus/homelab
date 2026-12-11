package HomelabAccessProductArchitecture {
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::DeliveryService;
    private import HomelabLogicalArchitecture::PublicEdgeService;

    item def ProtectedServiceExchange;
    port def ServiceEndpoint { inout item exchange : ProtectedServiceExchange; }

    part def ReferenceEdgeMember {
        port listen : ServiceEndpoint;
        port origin : ServiceEndpoint;
    }

    part <'HL-PUBLIC-EDGE-REFERENCE'> 'Public edge reference' {
        ref part <'HL-PUBLIC-EDGE-REFERENCE-CLIENT'> 'Approved clients'
            : ExternalClients = HomelabLogicalArchitecture::context.Clients {
            port https : ServiceEndpoint;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-VIP'> 'Configured listener VIP' {
            port frontend : ServiceEndpoint;
            port activeMember : ServiceEndpoint;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB1'> 'lb-1 · HAProxy / Keepalived' : ReferenceEdgeMember {
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB2'> 'lb-2 · HAProxy / Keepalived' : ReferenceEdgeMember {
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        part <'HL-PUBLIC-EDGE-REFERENCE-LB3'> 'lb-3 · HAProxy / Keepalived' : ReferenceEdgeMember {
            port listen : ServiceEndpoint :>> ReferenceEdgeMember::listen;
            port origin : ServiceEndpoint :>> ReferenceEdgeMember::origin;
        }
        ref part <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN'> 'Approved origin'
            : ApplicationService = HomelabLogicalArchitecture::context.homelab.Applications {
            port backend : ServiceEndpoint;
        }
        connection <'HL-PUBLIC-EDGE-REFERENCE-LISTEN'> 'Selected HTTPS listener'
            connect 'Approved clients'.https to 'Configured listener VIP'.frontend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP1'> 'When lb-1 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-1 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP2'> 'When lb-2 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-2 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-VIP3'> 'When lb-3 owns this VIP'
            connect 'Configured listener VIP'.activeMember to 'lb-3 · HAProxy / Keepalived'.listen;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN1'> 'Verify origin TLS via lb-1'
            connect 'lb-1 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN2'> 'Verify origin TLS via lb-2'
            connect 'lb-2 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        connection <'HL-PUBLIC-EDGE-REFERENCE-ORIGIN3'> 'Verify origin TLS via lb-3'
            connect 'lb-3 · HAProxy / Keepalived'.origin to 'Approved origin'.backend;
        doc /* One conditional listener path in the Tier 2 edge VM reference. Source:
            tier-2/terraform/deployments/edge/terraform.tfvars.example,
            tier-2/ansible/playbooks/deployment/edge-proxy.yml and the edge-proxy guide.
            Each configured VIP has one active owner at a time; the reference pool can distribute
            different VIPs across preferred owners. Guards and scoped network rules apply to both
            hops. The starter enables no application listener; neither this topology nor VIP
            ownership establishes availability, and no new path to Control is selected. */
    }
    allocation <'HL-PUBLIC-EDGE-REFERENCE-REALIZATION'> allocate 'Public edge reference'
        to HomelabLogicalArchitecture::context.homelab.'Public edge';
    dependency <'HL-PUBLIC-EDGE-REFERENCE-POLICY'>
        from 'Public edge reference' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-PUBLIC-EDGE-REFERENCE-TRUST'>
        from 'Public edge reference' to HomelabRuntimeTrust::runtimeTrust;

    part <'HL-LAB-APPLICATION-REFERENCE'> 'Private lab application reference' {
        ref part <'HL-LAB-APP-CLIENT'> 'Approved service consumer'
            : ExternalClients = HomelabLogicalArchitecture::context.Clients {
            port https : ServiceEndpoint;
        }
        ref part <'HL-LAB-APP-SOURCE'> 'Allowed release origin'
            : DeliveryService = HomelabLogicalArchitecture::context.homelab.'Software Delivery';
        part <'HL-LAB-APP-INGRESS'> 'Private Ingress / ClusterIP' {
            port https : ServiceEndpoint;
            port backend : ServiceEndpoint;
        }
        part <'HL-LAB-APP-DEPLOYMENT'> 'lab-app Deployment' {
            port service : ServiceEndpoint;
            attribute referenceReplicas : ScalarValues::Integer = 2;
        }
        part <'HL-LAB-APP-CONTROLS'> 'Namespace controls' {
            doc /* Quota/budget, default deny network policy, Pod Security and scoped reader RBAC.
                Required enforcement is independent of route or approved source configuration. */
        }
        connection <'HL-LAB-APP-CLIENT-ROUTE'> 'Selected private HTTPS'
            connect 'Approved service consumer'.https to 'Private Ingress / ClusterIP'.https;
        connection <'HL-LAB-APP-BACKEND'> 'Selected service backend'
            connect 'Private Ingress / ClusterIP'.backend to 'lab-app Deployment'.service;
        dependency <'HL-LAB-APP-ORIGIN'> 'Uses approved digest'
            from 'lab-app Deployment' to 'Allowed release origin';
        dependency <'HL-LAB-APP-BOUNDARY'> 'Constrained by'
            from 'lab-app Deployment' to 'Namespace controls';
        doc /* Stage 10 bounded private Kubernetes sample in namespace lab-demo.
            Requires an accepted ingress, application image, trusted TLS Secret and schedulable
            nodes. See tier-2/ansible/group_vars/lab_environment.yml.example and the
            lab_environment role template. Two example replicas do not imply availability.
            Private networking confers no infrastructure authority; public publication is separate. */
    }
    allocation <'HL-LAB-APP-REFERENCE-APP'> allocate 'Private lab application reference'.'lab-app Deployment'
        to HomelabLogicalArchitecture::context.homelab.Applications;
    allocation <'HL-LAB-APP-REFERENCE-EXECUTION'> allocate 'Private lab application reference'.'lab-app Deployment'
        to HomelabLogicalArchitecture::context.homelab.'Lab KaaS';
    dependency <'HL-LAB-APP-NATIVE-CONTRACT'>
        from 'Private lab application reference' to HomelabLabEnvironmentSpecification::useIsolatedLab;

    part def PublicCertificateController {
        port acmeAccount : ServiceEndpoint;
        port deploy : ServiceEndpoint;
    }

    part <'HL-PUBLIC-CERT-REFERENCE'> 'Optional public certificate distribution' {
        part <'HL-PUBLIC-CERT-AUTHORITY'> 'Public ACME authority' {
            doc /* Stage 10 example: Let's Encrypt. */
            port acme : ServiceEndpoint;
            port validation : ServiceEndpoint;
        }
        part <'HL-PUBLIC-CERT-CONTROLLER'> 'Tier 2 Ansible controller' : PublicCertificateController {
            port acmeAccount : ServiceEndpoint :>> PublicCertificateController::acmeAccount;
            port deploy : ServiceEndpoint :>> PublicCertificateController::deploy;
            doc /* Holds private order/account state and the optional renewal timer. */
        }
        ref part <'HL-PUBLIC-CERT-EDGE'> 'Selected edge pool'
            : PublicEdgeService = HomelabLogicalArchitecture::context.homelab.'Public edge' {
            port httpOne : ServiceEndpoint;
            port deploy : ServiceEndpoint;
        }
        connection <'HL-PUBLIC-CERT-ORDER'> 'ACME order and issue'
            connect 'Tier 2 Ansible controller'.acmeAccount to 'Public ACME authority'.acme;
        connection <'HL-PUBLIC-CERT-CHALLENGE'> 'HTTP-01 through selected VIP'
            connect 'Public ACME authority'.validation to 'Selected edge pool'.httpOne;
        connection <'HL-PUBLIC-CERT-DEPLOY-CHANNEL'> 'Challenge files / verified PEM'
            connect 'Tier 2 Ansible controller'.deploy to 'Selected edge pool'.deploy;
        doc /* Optional Stage 10 action using existing edge members and existing certificate service.
            The typed channels select the structural participants. The Stage 10 issuance sequence
            defines order, verified PEM deployment and denied outcomes. The edge holds no root signing
            key, and browser trust does not replace separately verified private PKI on the origin hop.
            Sources: tier-2/ansible/playbooks/maintenance/public-certificates.yml and the Stage 10
            public HTTPS guide. No public issuance, DNS, access or runtime availability is inferred. */
    }
    action <'HL-PUBLIC-CERT-ISSUANCE-WORKFLOW'> distributePublicCertificate {
        action orderCertificate;
        action serveChallenges;
        action validateHttpChallenge;
        action finalizeOrder;
        action checkLeaf {
            out attribute deployable : ScalarValues::Boolean;
            doc /* Require production chain, subject alternative names, key match, and validity.
                The staging path may validate authorization without deploying a production leaf. */
        }
        action installVerifiedPem;
        action withholdInstallation;
        first start;
        then orderCertificate;
        then serveChallenges;
        then validateHttpChallenge;
        then finalizeOrder;
        then checkLeaf;
        then decide;
        if checkLeaf.deployable then installVerifiedPem;
        else withholdInstallation;
        doc /* Stage 10 publishes challenge files on selected edge members before the external
            authority checks the selected VIP. A staged or invalid leaf does not install.
            See docs/03-deployment/stage-10-lab-environments/step-4b-public-https.md and
            tier-2/ansible/playbooks/maintenance/public-certificates.yml. */
    }
    allocation <'HL-PUBLIC-CERT-ORDER-AUTHORITY'> allocate distributePublicCertificate.orderCertificate
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    allocation <'HL-PUBLIC-CERT-SERVE-CHALLENGE'> allocate distributePublicCertificate.serveChallenges
        to 'Optional public certificate distribution'.'Selected edge pool';
    allocation <'HL-PUBLIC-CERT-VALIDATE-CHALLENGE'> allocate distributePublicCertificate.validateHttpChallenge
        to 'Optional public certificate distribution'.'Public ACME authority';
    allocation <'HL-PUBLIC-CERT-FINALIZE-ORDER'> allocate distributePublicCertificate.finalizeOrder
        to 'Optional public certificate distribution'.'Public ACME authority';
    allocation <'HL-PUBLIC-CERT-CHECK-LEAF'> allocate distributePublicCertificate.checkLeaf
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    allocation <'HL-PUBLIC-CERT-INSTALL-PEM'> allocate distributePublicCertificate.installVerifiedPem
        to 'Optional public certificate distribution'.'Tier 2 Ansible controller';
    dependency <'HL-PUBLIC-CERT-WORKFLOW-BINDING'>
        from distributePublicCertificate to 'Optional public certificate distribution';
    dependency <'HL-PUBLIC-CERT-EDGE-REFERENCE'>
        from 'Optional public certificate distribution' to 'Public edge reference';
}
