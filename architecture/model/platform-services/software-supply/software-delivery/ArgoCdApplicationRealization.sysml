package ArgoCdApplicationRealization {
    private import HomelabCapabilityArchitecture::DesiredStateReconciliation;
    private import HomelabCapabilityArchitecture::IdentityProvider;
    private import HomelabDeliveryIntegration::DefinitionSource;
    private import HomelabDeliveryReferenceConfigurations::ArgoCdApplicationAlternative;
    private import HomelabDeliveryReferenceConfigurations::DeliveryOperatorClient;
    private import HomelabLogicalArchitecture::KubernetesService;

    part def AppProjectPolicy {
        doc /* Controller-scoped allowlists of exact source repositories and local namespaces.
            The default project has empty sources and destinations. The selected project
            admits namespaced resources and excludes cluster-scoped resources. */
    }

    part def LocalApplicationScope {
        doc /* An explicitly admitted namespace in the existing Tier 1 cluster.
            The application has its own acceptance and recovery check. Site inputs
            own effective namespace names and the source associated with each application. */
    }

    part <'HL-ARGO-REFERENCE'> 'Argo CD scoped application alternative' {
        doc /* An optional Stage 07 reference. D-041 retains Flux and Spinnaker as the fresh
            deployment baseline. Use this alternative only with an accepted scope and a single
            writer. No release, additional cluster or target namespace is provisioned by this model. */

        ref part <'HL-ARGO-RUNTIME'> 'Existing Tier 1 Services KaaS'
            : KubernetesService =
                HomelabLogicalArchitecture::context.homelab.'Services KaaS';
        ref part <'HL-ARGO-RECONCILIATION'> 'Application reconciliation contract'
            : DesiredStateReconciliation =
                HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation;
        part <'HL-ARGO-ADMIN'> 'Authorized Tier 1 operators'
            : DeliveryOperatorClient;
        ref part <'HL-ARGO-OIDC'> 'Existing Keycloak OIDC'
            : IdentityProvider =
                IdentityProductArchitecture::'Identity deployment reference'.Keycloak;
        ref item <'HL-ARGO-APPROVED-SOURCE'> 'Approved bootstrap Git source'[1..*]
            : DefinitionSource {
            doc /* Approved source identities, trust material and read-only access belong to
                Tier 1 integration. Bootstrap access is available independently before the
                Stage 09 GitLab installation. Actual URLs and revisions are configuration. */
        }

        part <'HL-ARGO-CHART'> 'Argo CD Helm release'
            : ArgoCdApplicationAlternative {
            part <'HL-ARGO-PRIVATE-ENDPOINT'> 'argocd-server · private HTTPS' {
                doc /* Existing private ingress terminates TLS with the accepted public identity.
                    The server connection behind ingress is cluster-internal. */
            }
            part <'HL-ARGO-PROJECT'> 'platform AppProject' : AppProjectPolicy;
            part <'HL-ARGO-DEFAULT-PROJECT'> 'Default project · denied' : AppProjectPolicy;
            doc /* Ansible owns installation of the pinned chart and policy into argocd by
                default or the approved namespace override. Reconciliation follows authorization
                for the application scope. Reader and administrator groups remain distinct. */
        }
        part <'HL-ARGO-LOCAL-TARGET'> 'Allowed local namespaces'[1..*] : LocalApplicationScope;

        allocation <'HL-ARGO-REALIZES-APP-ROLE'> 'Runs approved application reconciliation' allocate
            'Application reconciliation contract' to 'Argo CD Helm release';
        allocation <'HL-ARGO-CHART-PLACEMENT'> 'Installed in the existing cluster' allocate
            'Argo CD Helm release' to 'Existing Tier 1 Services KaaS';
        allocation <'HL-ARGO-TARGET-PLACEMENT'> 'Limited to local Tier 1 namespaces' allocate
            'Allowed local namespaces' to 'Existing Tier 1 Services KaaS';
        dependency <'HL-ARGO-ACCESS'> 'Private HTTPS'
            from 'Authorized Tier 1 operators' to 'Argo CD Helm release'::'argocd-server · private HTTPS';
        dependency <'HL-ARGO-IDENTITY-USE'> 'Scoped OIDC claims'
            from 'Argo CD Helm release'::'argocd-server · private HTTPS' to 'Existing Keycloak OIDC';
        dependency <'HL-ARGO-GIT-READ'> 'Reads approved Git over HTTPS'
            from 'Argo CD Helm release' to 'Approved bootstrap Git source';
        dependency <'HL-ARGO-APP-SYNC'> 'Namespace-scoped sync'
            from 'Argo CD Helm release' to 'Allowed local namespaces';
        dependency <'HL-ARGO-POLICY-APPLIES'> 'Scopes the application writer'
            from 'Argo CD Helm release' to 'Argo CD Helm release'::'platform AppProject';
        dependency <'HL-ARGO-POLICY-SOURCES'> 'Scopes source admission'
            from 'Argo CD Helm release'::'platform AppProject' to 'Approved bootstrap Git source';
        dependency <'HL-ARGO-POLICY-TARGETS'> 'Scopes destination admission'
            from 'Argo CD Helm release'::'platform AppProject' to 'Allowed local namespaces';
    }

    verification def <'HL-VC-ARGO-APPLICATION-SCOPE'> assessArgoCdApplicationScope {
        subject reference = 'Argo CD scoped application alternative';
        objective { doc /* Qualify scope and recovery of the explicit Stage 07 alternative. */ }
        doc Method /* Planned. Record the selected application scope and transfer ownership
            before allowing any sync over resources held by another writer. Compare chart,
            AppProject and role render with effective state in the existing Tier 1 cluster. */
        doc Acceptance /* Require private HTTPS and approved versus denied identity, source
            and destination tests. Check default-project denial and rejection of cluster-scoped
            applications. Observe one bounded sync, rollback and separately exercised recovery.
            Confirm the previous controller does not write the same objects. */
    }
    dependency <'HL-ARGO-VERIFY-WRITE-AUTHORITY'> 'Uses existing protected change criteria'
        from assessArgoCdApplicationScope to HomelabChangeVerification::assessChangeAuthority;
    dependency <'HL-ARGO-VERIFY-RECOVERY-WRITER'> 'Uses existing state custody criteria'
        from assessArgoCdApplicationScope to HomelabChangeVerification::assessChangeStateCustody;
}
