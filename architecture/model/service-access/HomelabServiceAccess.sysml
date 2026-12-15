package HomelabServiceAccess {
    private import HomelabCapabilityArchitecture::IdentityProvider;
    private import HomelabLogicalArchitecture::ApplicationService;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabTrustAndEvidenceContracts::ProtectedEvidenceArchive;
    private import PlatformLogicalArchitecture::NetworkPolicyEnforcement;

    doc /* Source-recovered ordinary access contract: docs/08-reference/capabilities/09-identity/
        README.md#service-access and 05-networking/01-firewall-policy.md, reviewed 2026-12-06.
        This bounded scenario uses a named published application and a fresh, supported IdP login.
        Existing sessions, non-OIDC services, machine credentials and administration retain their
        own contracts; OIDC is not required for every service. No endpoint, credential, applied
        firewall, installed application population or availability result is selected here. */

    item def ServiceRequest {
        attribute requestIdentity : ScalarValues::String;
        attribute serviceIdentity : ScalarValues::String;
        attribute operationIdentity : ScalarValues::String;
    }
    item def RouteAssessment {
        ref item request : ServiceRequest;
        attribute admitted : ScalarValues::Boolean;
        doc /* Findings for the named frontend/backend and required identity exchange paths,
            including accepted transport/trust. Separate new connections need their own scoped
            endpoint rules; replies do not grant reverse initiation or administration. */
    }
    item def ClientAuthenticationRequest {
        ref item request : ServiceRequest;
        attribute exchangeIdentity : ScalarValues::String;
        doc /* Opaque selected client-to-IdP login exchange. No password, private key or reusable
            token is stored in this model or implicitly passed to the application or public edge. */
    }
    item def DirectoryQuery { ref item authentication : ClientAuthenticationRequest; }
    item def DirectoryEvidence {
        ref item query : DirectoryQuery;
        doc /* Authoritative identity/group information within the accepted directory scope.
            Possession of this information grants no service role or directory administration. */
    }
    item def IdentityResult {
        ref item authentication : ClientAuthenticationRequest;
        attribute authenticated : ScalarValues::Boolean;
        doc /* Actual IdP authentication outcome for the selected client flow. An application
            must still validate its own accepted identity/session evidence and permissions. */
    }
    item def <'HL-ACCESS-LOGIN-COMPLETION'> ClientLoginCompletion {
        ref item request : ServiceRequest;
        attribute exchangeIdentity : ScalarValues::String;
        doc /* Observed return for the selected fresh login with opaque attempt correlation.
            Its presence alone carries no identity or permission grant. No raw code, token,
            credential, callback URI or browser-supplied identity claim is modeled here. */
    }
    item def ServiceIdentity {
        ref item request : ServiceRequest;
        ref item authentication : IdentityResult;
        attribute accepted : ScalarValues::Boolean;
    }
    item def OperationPermission {
        ref item request : ServiceRequest;
        ref item identity : ServiceIdentity;
        attribute permitted : ScalarValues::Boolean;
    }
    item def ApplicationResponse;
    item def AccessOutcome {
        ref item request : ServiceRequest;
        ref item protectedResponse[0..1] : ApplicationResponse;
        doc /* Correlated service result or refusal. Challenges/errors are not protected
            application content. A successful response confers no infrastructure authority. */
    }

    action def AssessPublishedPath {
        in item request : ServiceRequest;
        out item assessment : RouteAssessment;
        bind assessment.request = request;
        doc /* Check the actual selected source/destination/listener and frontend/backend trust
            contract. Network admission is separate from application authentication/authorization.
            Default-deny includes same-zone/subnet and applicable IPv6 paths. This is an external
            enforcement finding, not a requester-provided permission flag or an applied ruleset. */
    }
    action def ForwardPublishedRequest {
        in item request : ServiceRequest;
        out item forwarded : ServiceRequest;
        bind forwarded = request;
        doc /* The existing Public edge forwards only the admitted named service operation.
            Frontend and backend connections retain separate transport/trust contracts. The
            selected publication does not expose administrative listeners or bridge networks. */
    }
    action def BeginClientLogin {
        in item request : ServiceRequest;
        out item authentication : ClientAuthenticationRequest;
        bind authentication.request = request;
        doc /* Client starts the selected IdP login after the service's authentication-required
            challenge. Exchange identity correlates this attempt and is independent of the
            requested operation identity. */
    }
    action def PrepareDirectoryQuery {
        in item authentication : ClientAuthenticationRequest;
        out item query : DirectoryQuery;
        bind query.authentication = authentication;
    }
    action def LookupDirectoryIdentity {
        in item query : DirectoryQuery;
        out item evidence : DirectoryEvidence;
        bind evidence.query = query;
        doc /* IdP uses its configured verified directory federation/lookup. Ordinary clients
            gain no direct directory protocol or administrative grant from the published route. */
    }
    action def AuthenticateAtIdentityProvider {
        in item authentication : ClientAuthenticationRequest;
        in item directoryEvidence : DirectoryEvidence;
        out item identity : IdentityResult;
        bind identity.authentication = authentication;
        doc /* Complete the selected fresh login with authoritative identity information.
            Missing/untrusted required federation inputs or failed credentials must not become
            an authenticated success. Cached sessions and alternative integrations are outside
            this fresh-login branch, rather than a claim that every request queries the directory. */
    }
    action def CompleteClientLogin {
        in item request : ServiceRequest;
        in item authentication : IdentityResult;
        out item completion[0..1] : ClientLoginCompletion;
        doc /* The client or user agent completes the selected exchange for the application.
            Record the actual returned correlation and requested operation. A missing return
            produces no completion. The IdP outcome here is a logical input, not a token the
            user agent must carry to the service. */
        doc ReferenceGitLab /* The Stage 09 confidential client selects authorization code
            and PKCE. The user agent returns the response through the registered application
            callback. GitLab performs the selected token-endpoint exchange and validates
            identity evidence. Registration, host, issuer and credentials remain with their
            deployment owners. No exact URI or token protocol is selected for general access. */
    }
    action def ValidateServiceIdentity {
        in item request : ServiceRequest;
        in item authentication : IdentityResult;
        in item completion[0..1] : ClientLoginCompletion;
        out item identity : ServiceIdentity;
        bind identity.request = request;
        bind identity.authentication = authentication;
        doc /* Application validates the selected issuer/client/audience, integrity and flow/session
            freshness checks appropriate to its integration. Use the actual correlated completion
            and independently validate the selected IdP evidence at the application. A client
            report or an IdP success indicator alone is insufficient. Local authorization remains
            a separate decision and no universal token protocol is selected. */
    }
    action def AuthorizeServiceOperation {
        in item request : ServiceRequest;
        in item identity : ServiceIdentity;
        out item permission : OperationPermission;
        bind permission.request = request;
        bind permission.identity = identity;
        doc /* The consuming service applies its own resource/action roles and explicit group
            mappings. Authentication and network access grant no permission by themselves. */
    }
    action def ProvideAuthorizedResponse {
        in item request : ServiceRequest;
        in item permission : OperationPermission;
        out item response : ApplicationResponse;
        out item outcome : AccessOutcome;
        bind outcome.request = request;
        bind outcome.protectedResponse = response;
    }
    action def RefuseServiceAccess {
        in item request : ServiceRequest;
        out item response[0] : ApplicationResponse;
        out item outcome : AccessOutcome;
        bind outcome.request = request;
        bind outcome.protectedResponse = response;
        doc /* Return a correlated refusal/challenge/error without the protected operation result.
            No particular HTTP status or unavailable-service fallback is invented. */
    }
    constraint def <'HL-GATE-SCOPED-TLS-PEER'> ScopedTlsPeerAccepted {
        in item request : ServiceRequest;
        in item expected[0..1] : HomelabRuntimeTrust::TlsEndpointSession;
        in item finding[0..1] : HomelabRuntimeTrust::TlsPeerFinding;

        if SequenceFunctions::size(expected) == 1 and SequenceFunctions::size(finding) == 1 ?
            (finding.accepted and request.requestIdentity != "" and
                request.serviceIdentity != "" and request.operationIdentity != "" and
                expected.endpointIdentity != "" and expected.sessionIdentity != "" and
                expected.request.requestIdentity == request.requestIdentity and
                expected.request.serviceIdentity == request.serviceIdentity and
                expected.request.operationIdentity == request.operationIdentity and
                finding.presentation.session.request.requestIdentity == request.requestIdentity and
                finding.presentation.session.request.serviceIdentity == request.serviceIdentity and
                finding.presentation.session.request.operationIdentity == request.operationIdentity and
                finding.presentation.session.endpointIdentity == expected.endpointIdentity and
                finding.presentation.session.sessionIdentity == expected.sessionIdentity)
            else false
    }

    action def PublishedServiceAccess {
        in item request : ServiceRequest;
        in attribute requireScopedTlsPeer : ScalarValues::Boolean default false {
            doc /* Selected by the owning scenario and trusted route policy; a caller does not
                enable or disable this gate. Other access paths retain their existing trust checks. */
        }
        in item expectedTlsSession[0..1] : HomelabRuntimeTrust::TlsEndpointSession;
        in item tlsPeerFinding[0..1] : HomelabRuntimeTrust::TlsPeerFinding;
        attribute accessPathAccepted : ScalarValues::Boolean =
            route.assessment.admitted and
                (if requireScopedTlsPeer ?
                    ScopedTlsPeerAccepted(request, expectedTlsSession, tlsPeerFinding) else true);
        attribute loginCompletionMatches : ScalarValues::Boolean =
            if SequenceFunctions::size(completeLogin.completion) == 1 ?
                (login.authentication.exchangeIdentity != "" and
                 request.requestIdentity != "" and request.serviceIdentity != "" and
                 request.operationIdentity != "" and
                 completeLogin.completion.exchangeIdentity == login.authentication.exchangeIdentity and
                 completeLogin.completion.request.requestIdentity == request.requestIdentity and
                 completeLogin.completion.request.serviceIdentity == request.serviceIdentity and
                 completeLogin.completion.request.operationIdentity == request.operationIdentity)
            else false;
        out item outcome : AccessOutcome =
            if not accessPathAccepted ? refuse.outcome else
            (if not authenticate.identity.authenticated ? refuse.outcome else
            (if not loginCompletionMatches ? refuse.outcome else
            (if not validate.identity.accepted ? refuse.outcome else
            (if authorize.permission.permitted ? serve.outcome else refuse.outcome))));
        action route : AssessPublishedPath { in item :>> request = PublishedServiceAccess::request; }
        action forward : ForwardPublishedRequest { in item :>> request = PublishedServiceAccess::request; }
        action login : BeginClientLogin { in item :>> request = PublishedServiceAccess::forward.forwarded; }
        action prepareQuery : PrepareDirectoryQuery {
            in item :>> authentication = PublishedServiceAccess::login.authentication;
        }
        action directory : LookupDirectoryIdentity { in item :>> query = PublishedServiceAccess::prepareQuery.query; }
        action authenticate : AuthenticateAtIdentityProvider {
            in item :>> authentication = PublishedServiceAccess::login.authentication;
            in item :>> directoryEvidence = PublishedServiceAccess::directory.evidence;
        }
        action <'HL-FN-COMPLETE-CLIENT-LOGIN'> completeLogin : CompleteClientLogin {
            in item :>> request = PublishedServiceAccess::forward.forwarded;
            in item :>> authentication = PublishedServiceAccess::authenticate.identity;
        }
        action validate : ValidateServiceIdentity {
            in item :>> request = PublishedServiceAccess::forward.forwarded;
            in item :>> authentication = PublishedServiceAccess::authenticate.identity;
            in item :>> completion = PublishedServiceAccess::completeLogin.completion;
        }
        action authorize : AuthorizeServiceOperation {
            in item :>> request = PublishedServiceAccess::forward.forwarded;
            in item :>> identity = PublishedServiceAccess::validate.identity;
        }
        action serve : ProvideAuthorizedResponse {
            in item :>> request = PublishedServiceAccess::forward.forwarded;
            in item :>> permission = PublishedServiceAccess::authorize.permission;
        }
        action refuse : RefuseServiceAccess { in item :>> request = PublishedServiceAccess::request; }
        first start;
        then route;
        then decide;
        if accessPathAccepted then forward;
        else rejected;
        first forward;
        then login;
        then prepareQuery;
        then directory;
        then authenticate;
        then decide;
        if authenticate.identity.authenticated then completeLogin;
        else rejected;
        first completeLogin;
        then decide;
        if loginCompletionMatches then validate;
        else rejected;
        first validate;
        then decide;
        if validate.identity.accepted then authorize;
        else rejected;
        first authorize;
        then decide;
        if authorize.permission.permitted then serve;
        else rejected;
        merge rejected;
        then refuse;
        doc /* Alternative refusals merge; they do not synchronize as parallel prerequisites.
            These are specified typed handoffs/control paths, not an executed login simulation. */
    }

    action <'HL-FN-SERVICE-ACCESS'> serviceAccess : PublishedServiceAccess {
        doc /* Existing generic access scenario, with its own accepted transport/trust
            observations in route assessment. The explicitly scoped TLS scenario supplies
            its independent peer qualification in HomelabRuntimeTrust. */
    }
    allocation <'HL-ACCESS-NETWORK'> allocate serviceAccess.route
        to HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement';
    allocation <'HL-ACCESS-EDGE'> allocate serviceAccess.forward
        to HomelabLogicalArchitecture::context.homelab.'Public edge';
    allocation <'HL-ACCESS-CLIENT'> allocate serviceAccess.login to HomelabLogicalArchitecture::context.Clients;
    allocation <'HL-ACCESS-CLIENT-COMPLETES-LOGIN'> allocate serviceAccess.completeLogin
        to HomelabLogicalArchitecture::context.Clients;
    allocation <'HL-ACCESS-IDP-QUERY'> allocate serviceAccess.prepareQuery
        to HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
    allocation <'HL-ACCESS-DIRECTORY'> allocate serviceAccess.directory
        to HomelabLogicalArchitecture::context.homelab.Identity.Directory;
    allocation <'HL-ACCESS-IDP'> allocate serviceAccess.authenticate
        to HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
    allocation <'HL-ACCESS-VALIDATE'> allocate serviceAccess.validate
        to HomelabLogicalArchitecture::context.homelab.Applications;
    allocation <'HL-ACCESS-AUTHORIZE'> allocate serviceAccess.authorize
        to HomelabLogicalArchitecture::context.homelab.Applications;
    allocation <'HL-ACCESS-RESPONSE'> allocate serviceAccess.serve
        to HomelabLogicalArchitecture::context.homelab.Applications;
    doc DenialOwnership /* The refusal result abstracts transport/authentication/application
        refusal points; it is not allocated universally to one component. The rejecting boundary
        reports its scoped outcome without invoking the protected operation. */

    use case <'HL-UC-SERVICE-ACCESS'> accessPublishedService : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor client : HomelabLogicalArchitecture::ExternalClients = HomelabLogicalArchitecture::context.Clients;
        ref action workflow : PublishedServiceAccess = serviceAccess;
        doc Goal /* Use a named protected application operation through its published route. */
        doc Scenario /* Start without an accepted application session. Check the named route,
            include the correlated peer check when the scoped TLS profile applies, forward to the
            application, complete the selected client/IdP/directory login, validate the identity
            at the service and apply its local permissions before returning protected content.
            Publishing the application never publishes its administration. */
        doc Alternatives /* A disallowed route, missing or rejected required peer evidence,
            failed fresh authentication, a missing or mismatched login completion, invalid
            service-bound identity or an authenticated subject lacking permission yields refusal,
            not the protected result. A denial grants no alternate direct backend/admin route.
            Exact site listeners, federation/client configuration, role mappings and observations
            remain to be qualified; no authentication availability or HA result is asserted. */
    }
    requirement <'HL-REQ-SERVICE-ACCESS'> serviceAccessBoundary : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* For a protected published application operation, Homelab shall return its
                protected result only through an admitted named route after the service accepts
                the applicable identity evidence and its own authorization permits that operation.
                The scoped TLS profile also requires an accepted peer finding for the same
                protected request, service operation, admitted endpoint and actual session.
                Publication, network admission and authentication alone shall grant no
                administrative access or otherwise unauthorized application permission. */
        }
        doc SourceStatus /* Existing adopted default-deny listener and service-local authorization
            contracts, not a universal OIDC mandate. Source references are above. Candidate IaC
            owners: tier-2/ansible/roles/edge_load_balancer/templates/public_https.cfg.j2 (named host
            admission); tier-0/ansible/roles/control_applications/tasks/keycloak.yml (read-only
            directory federation, preflight LDAPS checks); tier-1/ansible/roles/development_platform/
            templates/gitlab-values.yml.j2 (OIDC and separate local account-admission configuration).
            Those examples do not establish this generic service's configured RBAC, network
            enforcement or successful login/denial; no new product allocation is inferred. */
    }
    verification def <'HL-VC-SERVICE-ACCESS'> assessPublishedServiceAccess {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify serviceAccessBoundary; }
        doc Method /* Planned inspection/demonstration in an authorized isolated environment;
            not executed. Validate the selected application integration rather than UI labels. */
        doc Setup /* Record model/IaC revisions, selected named frontend/backend and IdP/directory
            paths, trusted session/client settings and service-local resource/role mappings.
            Prepare a permitted subject, authenticated subject lacking the operation, failed
            credentials/invalid service-bound evidence and disallowed route/admin targets. */
        doc Action /* Exercise the complete normal path and each denial independently. Inspect
            actual enforcement, completion for the original login attempt, service identity
            validation, local permission decision and returned protected content. Supply a missing
            completion and one from a different attempt, service or operation. For the selected
            GitLab code flow, inspect the effective issuer and registered callback, observe the
            user-agent return and the application's separate token exchange and validation, with
            no secrets or raw authorization values in the receipt. Attempt direct backend/admin
            access and forged identity/header evidence independently. */
        doc Acceptance /* Only the declared authorized operation returns its protected result.
            Denied route, failed authentication, missing or mismatched completion, invalid identity
            and authenticated-but-forbidden operation return no protected result and acquire no
            alternate administrative authority.
            Record each boundary/variant separately; missing policy/client/role setup or unobserved
            outcomes remain blocked/uncovered. No general HA or all-service acceptance follows. */
    }
    dependency <'HL-ACCESS-SCENARIO-GUARD'> from accessPublishedService to serviceAccessBoundary;
    dependency <'HL-ACCESS-CASE-SCENARIO'> from assessPublishedServiceAccess to accessPublishedService;
    dependency <'HL-ACCESS-SCOPED-TLS-CASE'> 'Scoped TLS assessment complements existing access checks'
        from assessPublishedServiceAccess to HomelabRuntimeTrust::assessRuntimePeerIdentity;

    part <'HL-ACCESS-PRINCIPLES'> 'Resource authorization boundaries' {
        doc /* Logical responsibilities for a protected application operation. A route and
            an authenticated identity are inputs to access, with local authority at the service.
            This view abstracts the published path and the authentication exchange; it neither
            selects a public route nor allows the client to bypass any selected edge listener. */
        ref part <'HL-ACCESS-PRINCIPLES-REQUESTER'> 'Requester' : ExternalClients =
            HomelabLogicalArchitecture::context.Clients;
        ref part <'HL-ACCESS-PRINCIPLES-RESOURCE'> 'Resource authorization' : ApplicationService =
            HomelabLogicalArchitecture::context.homelab.Applications {
            doc /* The application validates trusted identity evidence and authorizes the operation. */
        }
        ref part <'HL-ACCESS-PRINCIPLES-IDENTITY'> 'Identity authority' : IdentityProvider =
            HomelabLogicalArchitecture::context.homelab.Identity.'Identity provider';
        ref part <'HL-ACCESS-PRINCIPLES-NETWORK'> 'Network policy enforcement' : NetworkPolicyEnforcement =
            HomelabLogicalArchitecture::context.homelab.'Shared platform'.'Network enforcement';
        ref part <'HL-ACCESS-PRINCIPLES-EVIDENCE'> 'Protected evidence' : ProtectedEvidenceArchive =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';

        dependency <'HL-ACCESS-PRINCIPLES-REQUEST'> 'Requests a scoped operation' from 'Requester' to 'Resource authorization';
        dependency <'HL-ACCESS-PRINCIPLES-CHECK-IDENTITY'> 'Validates identity evidence'
            from 'Resource authorization' to 'Identity authority';
        dependency <'HL-ACCESS-PRINCIPLES-CHECK-PATH'> 'Requires an admitted path'
            from 'Resource authorization' to 'Network policy enforcement';
        dependency <'HL-ACCESS-PRINCIPLES-RECORD'> 'Retains applicable audit evidence'
            from 'Resource authorization' to 'Protected evidence' {
            doc /* Evidence depends on the operation's contract. The independent durable
                acknowledgment receipt applies only to scoped Control writes. */
        }
    }
    dependency <'HL-ACCESS-PRINCIPLES-SCENARIO'> 'Formal access scenario'
        from 'Resource authorization boundaries' to accessPublishedService;
    dependency <'HL-ACCESS-PRINCIPLES-LOCAL-AUTHORITY'> 'Resource access obligation'
        from 'Resource authorization boundaries' to serviceAccessBoundary;
    dependency <'HL-ACCESS-PRINCIPLES-ADMISSION'> 'Independent network admission obligation'
        from 'Resource authorization boundaries'::'Network policy enforcement' to HomelabNetworkPolicy::networkAdmission;
    dependency <'HL-ACCESS-PRINCIPLES-RECEIPT'> 'Separate Control audit receipt contract'
        from 'Resource authorization boundaries'::'Protected evidence'
        to HomelabTrustAndEvidenceContracts::'Qualified audit receipt exchange';
}
