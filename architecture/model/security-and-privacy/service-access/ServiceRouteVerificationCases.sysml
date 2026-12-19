package ServiceRouteVerificationCases {
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabNetworkPolicy::ExactNewConnectionAllowed;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import PlatformLogicalArchitecture::NameResolutionService;

    doc /* Qualify one named HTTPS route for a specific client and use. The private
        Lab application and the optional public website are independent selections.
        No public origin, DNS service, applied rule or acceptance result is assumed. */

    item def ConnectionFinding {
        item requested : HomelabNetworkPolicy::NewConnection;
        item exceptionRule[0..1] : HomelabNetworkPolicy::AllowedConnection;
        attribute approvedAndCurrent : Boolean;
        attribute effectiveAtBoundary : Boolean;
        attribute admitted : Boolean = ExactNewConnectionAllowed(requested, exceptionRule,
            approvedAndCurrent, effectiveAtBoundary);
        doc /* Independently identify the policy owner and the actual enforcing boundary
            for this initiation. An established reply creates no new exception. */
    }

    constraint def <'HL-SERVICE-ROUTE-CRITERION'> RouteQualified {
        in approvedScope : String;
        in observedScope : String;
        in expectedAnswers : String;
        in observedAnswers : String;
        in selectedBackend : String;
        in servingBackend : String;
        in lookupAdmitted : Boolean;
        in listenerAdmitted : Boolean;
        in backendAdmitted : Boolean;
        in listenerPeerAccepted : Boolean;
        in requireOriginTls : Boolean;
        in originPeerAccepted : Boolean;
        in operationConfirmed : Boolean;
        in refusalsConfirmed : Boolean;
        in stillCurrent : Boolean;
        approvedScope != "" and approvedScope == observedScope and
            expectedAnswers != "" and expectedAnswers == observedAnswers and
            selectedBackend != "" and selectedBackend == servingBackend and
            lookupAdmitted and listenerAdmitted and backendAdmitted and listenerPeerAccepted and
            (not requireOriginTls or originPeerAccepted) and
            operationConfirmed and refusalsConfirmed and stillCurrent
    }

    action def CheckServiceRoute {
        ref part consumer : ExternalClients;
        ref part resolver : NameResolutionService;
        ref part enforcement : PlatformLogicalArchitecture::NetworkPolicyEnforcement =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement';
        in item lookup : ConnectionFinding;
        in item frontend : ConnectionFinding;
        in item backend : ConnectionFinding;
        in attribute approvedScope : String;
        in attribute observedScope : String;
        in attribute expectedAnswers : String;
        in attribute observedAnswers : String;
        in attribute selectedBackend : String;
        in attribute servingBackend : String;
        in attribute listenerPeerAccepted : Boolean;
        in attribute requireOriginTls : Boolean;
        in attribute originPeerAccepted : Boolean;
        in attribute operationConfirmed : Boolean;
        in attribute refusalsConfirmed : Boolean;
        in attribute stillCurrent : Boolean;
        out attribute qualified : Boolean = RouteQualified(approvedScope, observedScope,
            expectedAnswers, observedAnswers, selectedBackend, servingBackend,
            lookup.admitted, frontend.admitted, backend.admitted, listenerPeerAccepted,
            requireOriginTls, originPeerAccepted, operationConfirmed, refusalsConfirmed, stillCurrent);
        doc Scope /* Compare independent identities of the approved and observed client,
            resolver view, hostname, listener, operation and revision. Compare canonical
            answer sets including address family. Follow each address through any translation
            to the selected listener, then identify the serving target and port. Repeat for
            each permitted path and eligible owner. A missing result leaves that scope open. */
        doc Outcomes /* Confirm the requested service result and all required denials.
            A timeout alone cannot identify a refusal boundary. Protected operations need
            the service's own authorization result. This check grants no authority. */
    }

    action <'HL-FN-PRIVATE-LAB-ROUTE'> privateLabRoute : CheckServiceRoute {
        ref part :>> consumer =
            HomelabAccessProductArchitecture::'Private lab application reference'.'Approved service consumer';
        ref part ingress : Parts::Part = LabWorkloadProductArchitecture::lab.'lab-demo'.'lab-app Ingress';
        ref part service : KubernetesWorkloadArchitecture::KubernetesServiceObject =
            LabWorkloadProductArchitecture::lab.'lab-demo'.'lab-app Service';
        attribute backendUsesTls : Boolean = false;
        attribute backendPeerVerified : Boolean = false;
        bind requireOriginTls = backendUsesTls;
        bind originPeerAccepted = backendPeerVerified;
        doc /* The lab_environment template terminates HTTPS at the private Ingress.
            Its ClusterIP selects HTTP backends. Verify actual ingress namespace and
            destination port policy. Namespace reader access grants no application role. */
    }
    action <'HL-FN-PUBLIC-EDGE-ROUTE'> publicEdgeRoute : CheckServiceRoute {
        ref part :>> consumer = HomelabAccessProductArchitecture::'Public edge reference'.'Approved clients';
        ref part listener : HomelabAccessProductArchitecture::EdgeListenerVip =
            HomelabAccessProductArchitecture::'Public edge reference'.'Configured listener VIP';
        ref part origin[0..1] : HomelabLogicalArchitecture::ApplicationService =
            HomelabAccessProductArchitecture::'Public edge reference'.'Approved origin';
        attribute backendUsesTls : Boolean = true;
        bind requireOriginTls = backendUsesTls;
        doc /* The public_https and haproxy templates select the accepted host list,
            one named backend and verified origin TLS. An unselected origin cannot supply
            a selectedBackend identity. DNS, any translation and VIP delivery remain site inputs. */
    }
    dependency <'HL-ROUTE-GATEWAY'> 'Where traffic traverses the gateway'
        from CheckServiceRoute::enforcement to
        FoundationNetworkCommissioning::'Foundation network commissioning'::'Gateway and independent controller';
    dependency <'HL-ROUTE-NAMESPACE'> from privateLabRoute::backend
        to HomelabAccessProductArchitecture::'Private lab application reference'::'Namespace controls';
    dependency <'HL-ROUTE-WORKLOAD'> from privateLabRoute::servingBackend
        to LabWorkloadProductArchitecture::checkLabApplication;
    dependency <'HL-ROUTE-RELEASE'> from HomelabDeliveryIntegration::checkLabRelease
        to privateLabRoute;
    dependency <'HL-ROUTE-OWNER'> from publicEdgeRoute::backend
        to HomelabAccessProductArchitecture::ReferenceEdgeMember::'Enterprise Linux guest OS'::HAProxy;
    dependency <'HL-ROUTE-PEER'> from publicEdgeRoute::originPeerAccepted
        to HomelabRuntimeTrust::assessRuntimePeerIdentity;

    verification <'HL-VC-SERVICE-ROUTE'> assessServiceRoute {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref action privatePath : CheckServiceRoute = privateLabRoute;
        ref action publishedPath : CheckServiceRoute = publicEdgeRoute;
        objective {
            verify HomelabNetworkPolicy::networkAdmission;
            verify HomelabServiceAccess::serviceAccessBoundary;
        }
        doc Setup /* Start with approved DNS and policy, a functioning resolver for this
            client, trusted time and roots, and independently reachable backend health.
            Verify the first cold start without assuming a populated DNS cache. */
        doc Method /* In authorized isolation correlate each selected path with effective
            policy and accepted peer findings. Verify private isolation. For a protected
            published operation also require service identity and permission, plus an
            authenticated refusal without protected content. A public page or private
            sample without login cannot qualify protected operation authorization. */
        doc ChangeAndRecovery /* On change compare the reviewed revision with the active
            route and recheck old answers after the approved transition. Test independent
            gateway access and restoration of retained zone, policy, trust and listener
            inputs without using the affected website. Record service return and complete
            protection separately against the owner's plan and SLA. */
    }
    dependency <'HL-ROUTE-ADMISSION'> from assessServiceRoute to HomelabNetworkPolicy::assessNetworkAdmission;
    dependency <'HL-ROUTE-AUTHORIZATION'> from assessServiceRoute to HomelabServiceAccess::assessPublishedServiceAccess;
    dependency <'HL-ROUTE-ISOLATION'> from assessServiceRoute to HomelabLabEnvironmentSpecification::assessLabEnvironmentIsolation;
    dependency <'HL-ROUTE-CHANGE'> from assessServiceRoute to HomelabChangeVerification::assessChangeAuthority;
    dependency <'HL-ROUTE-RECOVERY'> from assessServiceRoute to HomelabRecoveryVerificationCases::assessFailureRestoration;

    case <'HL-VAL-SERVICE-ROUTE'> validateServiceRoute {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor client : ExternalClients = HomelabLogicalArchitecture::context.Clients;
        actor owner : HomelabLogicalArchitecture::ServiceOwner = HomelabLogicalArchitecture::context.'Service owners';
        objective { frame HomelabConcept::operationalNeeds; }
        doc Decision /* Ask the client to complete the intended task. Have the owner review
            the audience, denial behavior and safe recovery route before accepting exposure.
            Retain the decision independently of the technical route check. */
    }
    dependency <'HL-ROUTE-VALIDATION'> from validateServiceRoute to assessServiceRoute;
}
