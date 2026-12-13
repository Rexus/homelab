package HomelabDeploymentLifecycle {
    action def <'HL-DEPLOY-REFERENCE-PATH'> CommissionReferenceInstallation {
        doc ReferencePath /* Chronological commissioning path for a new Homelab installation,
            as shown by figure-deployment-sequence in docs/03-deployment/README.md. An existing
            accepted service may satisfy a stage's prerequisites. Successions record order in
            this installation guide. Runtime dependencies, automation scope, installed inventory
            and commissioning evidence remain with their respective owners. */

        action <'HL-DEPLOY-FOUNDATION'> 'Foundation' {
            doc /* Hosts, access and templates */
        }
        action <'HL-DEPLOY-INTAKE'> '1. Software intake' {
            doc /* Controlled update access */
        }
        action <'HL-DEPLOY-TRUST'> '2. Cryptographic trust' {
            doc /* Offline custody and issuance */
        }
        action <'HL-DEPLOY-LOGGING'> '3. Protected logging' {
            doc /* Independent Tier 0 evidence */
        }
        action <'HL-DEPLOY-KUBERNETES'> '4. Kubernetes' {
            doc /* Control cluster and basic platform */
        }
        action <'HL-DEPLOY-IDENTITY'> '5. Identity' {
            doc /* Directory and federation */
        }
        action <'HL-DEPLOY-SECRETS'> '6. Secrets' {
            doc /* Secret service and recovery */
        }
        action <'HL-DEPLOY-DELIVERY'> '7. Delivery' {
            doc /* Controller and artifact supply */
        }
        action <'HL-DEPLOY-OBSERVABILITY'> '8. Observability' {
            doc /* Logs, metrics, traces and queries */
        }
        action <'HL-DEPLOY-DEVELOPMENT'> '9. Development platform' {
            doc /* GitLab, CI and handover */
        }
        action <'HL-DEPLOY-LAB'> '10. Lab environments' {
            doc /* Scoped runtimes and requests */
        }

        succession <'HL-DEPLOY-NEXT-FOUNDATION'> foundationBeforeIntake
            first 'Foundation' then '1. Software intake';
        succession <'HL-DEPLOY-NEXT-INTAKE'> intakeBeforeTrust
            first '1. Software intake' then '2. Cryptographic trust';
        succession <'HL-DEPLOY-NEXT-TRUST'> trustBeforeLogging
            first '2. Cryptographic trust' then '3. Protected logging';
        succession <'HL-DEPLOY-NEXT-LOGGING'> loggingBeforeKubernetes
            first '3. Protected logging' then '4. Kubernetes';
        succession <'HL-DEPLOY-NEXT-KUBERNETES'> kubernetesBeforeIdentity
            first '4. Kubernetes' then '5. Identity';
        succession <'HL-DEPLOY-NEXT-IDENTITY'> identityBeforeSecrets
            first '5. Identity' then '6. Secrets';
        succession <'HL-DEPLOY-NEXT-SECRETS'> secretsBeforeDelivery
            first '6. Secrets' then '7. Delivery';
        succession <'HL-DEPLOY-NEXT-DELIVERY'> deliveryBeforeObservability
            first '7. Delivery' then '8. Observability';
        succession <'HL-DEPLOY-NEXT-OBSERVABILITY'> observabilityBeforeDevelopment
            first '8. Observability' then '9. Development platform';
        succession <'HL-DEPLOY-NEXT-DEVELOPMENT'> developmentBeforeLab
            first '9. Development platform' then '10. Lab environments';
    }

    dependency <'HL-DEPLOY-TRACE-FOUNDATION'>
        from CommissionReferenceInstallation::'Foundation'
        to HomelabSystemSpecification::commissionFoundation;
    dependency <'HL-DEPLOY-TRACE-INTAKE'>
        from CommissionReferenceInstallation::'1. Software intake'
        to SoftwareIntakeUseCases::retrieveAndVerify;
    dependency <'HL-DEPLOY-TRACE-TRUST'>
        from CommissionReferenceInstallation::'2. Cryptographic trust'
        to HomelabOfflineCertificateAuthority::ceremony;
    dependency <'HL-DEPLOY-TRACE-LOGGING'>
        from CommissionReferenceInstallation::'3. Protected logging'
        to IndependentOperationsProductArchitecture::'Protected logging reference path';
    dependency <'HL-DEPLOY-TRACE-KUBERNETES'>
        from CommissionReferenceInstallation::'4. Kubernetes'
        to HomelabLogicalArchitecture::Homelab::'Control KaaS';
    dependency <'HL-DEPLOY-TRACE-IDENTITY'>
        from CommissionReferenceInstallation::'5. Identity'
        to IdentityProductArchitecture::'Identity deployment reference';
    dependency <'HL-DEPLOY-TRACE-SECRETS'>
        from CommissionReferenceInstallation::'6. Secrets'
        to ControlApplicationsReference::'Control application reference placement'::Vault;
    dependency <'HL-DEPLOY-TRACE-DELIVERY'>
        from CommissionReferenceInstallation::'7. Delivery'
        to HomelabLogicalArchitecture::Homelab::'Software Delivery';
    dependency <'HL-DEPLOY-TRACE-OBSERVABILITY'>
        from CommissionReferenceInstallation::'8. Observability'
        to ObservabilityProductArchitecture::'Approved observability signal paths';
    dependency <'HL-DEPLOY-TRACE-DEVELOPMENT'>
        from CommissionReferenceInstallation::'9. Development platform'
        to HomelabDeliveryReferenceConfigurations::'GitLab reference placement';
    dependency <'HL-DEPLOY-TRACE-LAB'>
        from CommissionReferenceInstallation::'10. Lab environments'
        to HomelabLabEnvironmentSpecification::useIsolatedLab;
}
