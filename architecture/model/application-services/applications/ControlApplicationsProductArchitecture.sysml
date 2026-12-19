package ControlApplicationsProductArchitecture {
    private import ControlApplicationsReference::'Control application reference placement';
    private import ControlApplicationsFunctionalArchitecture::CheckApplicationService;

    doc /* Bind operation checks to the existing Stage 5/6 placement. The Tier 0
        control_applications role selects components through control_applications_components.
        Its tasks/main.yml, preflight.yml and health.yml at 0d56d44 distinguish render,
        database preparation, release and endpoint checks. These selections describe
        responsibilities, not four mandatory installations or evidence of live service. */

    part def ControlOperation specializes ControlApplicationsLogicalArchitecture::ApplicationOperationScope {
        ref part :>> runtime = 'Control application reference placement'.'Talos Kubernetes API';
        ref part :>> evidence = 'Control application reference placement'.'log-1 (syslog-ng)';
    }

    part <'HL-CTRL-OP-FEDERATION'> federation : ControlOperation {
        ref part :>> application = 'Control application reference placement'.Keycloak;
        ref part :>> enforcer = 'Control application reference placement'.Keycloak;
        doc /* Realm access and client policy. The receiving API separately enforces
            resource grants. Verify actual directory federation after database setup. */
    }
    part <'HL-CTRL-OP-INVENTORY'> inventory : ControlOperation {
        ref part :>> application = 'Control application reference placement'.'NetBox web and worker';
        ref part :>> enforcer = 'Control application reference placement'.'NetBox web and worker';
        doc /* Authorize inventory objects locally. Check worker results, cache, database,
            shared media and the object-change export separately from container logs. */
    }
    part <'HL-CTRL-OP-SECRETS'> credentialAccess : ControlOperation {
        ref part :>> application = 'Control application reference placement'.Vault;
        ref part :>> enforcer = 'Control application reference placement'.Vault;
        doc /* The protected path uses the configured policy after the separate operator
            ceremony. Running sealed processes cannot supply an accepted operation. */
    }
    part <'HL-CTRL-OP-VIEWER'> namespaceRead : ControlOperation {
        ref part :>> application = 'Control application reference placement'.Headlamp;
        ref part :>> enforcer = 'Control application reference placement'.'Talos Kubernetes API';
        doc /* The API checks the user's authorization. Restore the accepted API,
            client and binding configuration. This viewer has no application database. */
    }
    allocation <'HL-CTRL-OP-VIEWER-HOST'> 'Host viewer' allocate
        'Control application reference placement'.Headlamp
        to HomelabLogicalArchitecture::context.homelab.'Control KaaS';
    action <'HL-CTRL-CHECK-FEDERATION'> checkFederation : CheckApplicationService {
        ref part :>> selection = federation;
    }
    action <'HL-CTRL-CHECK-INVENTORY'> checkInventory : CheckApplicationService {
        ref part :>> selection = inventory;
    }
    action <'HL-CTRL-CHECK-SECRETS'> checkCredentialAccess : CheckApplicationService {
        ref part :>> selection = credentialAccess;
    }
    action <'HL-CTRL-CHECK-VIEWER'> checkNamespaceRead : CheckApplicationService {
        ref part :>> selection = namespaceRead;
    }
    dependency <'HL-CTRL-OP-API'> 'Cluster authority' from ControlOperation to KubernetesVerificationCases::checkControl;
    dependency <'HL-CTRL-OP-FEDERATION-STATE'> 'Recover realm'
        from checkFederation to PersistenceRecoveryVerificationCases::checkKeycloakRecovery;
    dependency <'HL-CTRL-OP-INVENTORY-STATE'> 'Recover inventory'
        from checkInventory to PersistenceRecoveryVerificationCases::checkNetBoxRecovery;
    dependency <'HL-CTRL-OP-INVENTORY-PATH'> 'Verify dependencies'
        from checkInventory to ControlWorkloadArchitecture::assessNetBoxNetworkBindings;
    dependency <'HL-CTRL-OP-INVENTORY-WRITES'> 'Confirm writes'
        from checkInventory to HomelabRecoveryVerificationCases::assessNetBoxAcknowledgedWrites;
    dependency <'HL-CTRL-OP-SECRET-STATE'> 'Credential lifecycle'
        from checkCredentialAccess to HomelabSecretAccess::assessSecretLifecycle;
    dependency <'HL-CTRL-OP-API-GRANT'> 'API permissions'
        from checkNamespaceRead to IdentityProductArchitecture::controlHumanAccess;
}
