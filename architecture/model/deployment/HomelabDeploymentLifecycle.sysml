package HomelabDeploymentLifecycle {
    private import FoundationFunctionalArchitecture::AssessFoundationHandoff;

    action def <'HL-DEPLOY-INTAKE-INCREMENTS'> CommissionVerifiedIntake {
        doc /* Selected path through Foundation, Stage 1 and Stage 2 step 15b. Select
            this extension only when verified publication is needed. A site with an
            accepted equivalent supply route can enter at its verified handoff.
            Each succession assumes the previous check passed. Stop at a failed check,
            retain the accepted version and withhold the new release. These actions
            describe commissioning, not a startup chain for lower-tier services. */
        action <'HL-INCREMENT-BOOTSTRAP'> 'Foundation' : AssessFoundationHandoff {
            doc /* Verify independent supply and host access */
        }
        action <'HL-INCREMENT-ROUTE'> 'Stage 1' {
            doc /* Admit clients and approved sources */
            assert constraint <'HL-INCREMENT-FOUNDATION-READY'> {
                CommissionVerifiedIntake::'Foundation'.ready
            }
        }
        action <'HL-INCREMENT-PROBE'> 'Check retrieval' {
            doc /* Test reuse and denied requests */
        }
        action <'HL-INCREMENT-TRUST'> 'Stage 2' {
            doc /* Establish service trust and identity */
        }
        action <'HL-INCREMENT-PUBLISH'> 'Return to Intake' {
            doc /* Verify and scan before publication */
        }
        action <'HL-INCREMENT-READER'> 'Check the reader' {
            doc /* Verify the accepted version over TLS */
        }
        succession <'HL-INCREMENT-ACCESS'> enableRoute first 'Foundation' then 'Stage 1';
        succession <'HL-INCREMENT-CHECK'> exerciseRoute first 'Stage 1' then 'Check retrieval';
        succession <'HL-INCREMENT-ISSUE'> establishTrust first 'Check retrieval' then 'Stage 2';
        succession <'HL-INCREMENT-EXTEND'> extendIntake first 'Stage 2' then 'Return to Intake';
        succession <'HL-INCREMENT-READ'> confirmDelivery first 'Return to Intake' then 'Check the reader';
    }

    dependency <'HL-INCREMENT-FOUNDATION-SCOPE'> from CommissionVerifiedIntake::'Foundation'
        to CommissionReferenceInstallation::'Foundation';
    dependency <'HL-INCREMENT-INTAKE-SCOPE'> from CommissionVerifiedIntake::'Stage 1'
        to CommissionReferenceInstallation::'1. Software intake';
    dependency <'HL-INCREMENT-INTAKE-PAIR'> from CommissionVerifiedIntake::'Stage 1'
        to SoftwareIntakeProductArchitecture::referenceExample;
    dependency <'HL-INCREMENT-INTAKE-HIT'> from CommissionVerifiedIntake::'Check retrieval'
        to SoftwareIntakeUseCases::retrieveAndVerify::httpHit;
    dependency <'HL-INCREMENT-INTAKE-DENY'> from CommissionVerifiedIntake::'Check retrieval'
        to SoftwareIntakeUseCases::retrieveAndVerify::httpDenied;
    dependency <'HL-INCREMENT-TRUST-SCOPE'> from CommissionVerifiedIntake::'Stage 2'
        to CommissionReferenceInstallation::'2. Cryptographic trust';
    dependency <'HL-INCREMENT-PUBLICATION-SCOPE'> from CommissionVerifiedIntake::'Return to Intake'
        to CommissionReferenceInstallation::'2. Cryptographic trust';
    dependency <'HL-INCREMENT-PUBLICATION-GATE'> from CommissionVerifiedIntake::'Return to Intake'
        to SoftwareIntakeProductArchitecture::assessVerifiedIntakePublication;
    dependency <'HL-INCREMENT-PUBLICATION-READER'> from CommissionVerifiedIntake::'Check the reader'
        to SoftwareIntakeProductArchitecture::'Verified publication reference';
    dependency <'HL-INCREMENT-CLIENT-VERIFICATION'> from CommissionVerifiedIntake::'Check the reader'
        to SoftwareIntakeRequirements::consumerVerification;

    action def <'HL-DEPLOY-REFERENCE-PATH'> CommissionReferenceInstallation {
        doc ReferencePath /* Chronological commissioning path for a new Homelab installation,
            as shown by figure-deployment-sequence in docs/deployment/README.md. An existing
            accepted service may satisfy a stage's prerequisites. Successions record order in
            this installation guide. Runtime dependencies, automation scope, installed inventory
            and commissioning evidence remain with their respective owners. */

        action <'HL-DEPLOY-FOUNDATION'> 'Foundation' : AssessFoundationHandoff {
            doc /* Hosts, access and templates */
        }
        action <'HL-DEPLOY-INTAKE'> '1. Software intake' {
            doc /* Controlled update access */
            assert constraint <'HL-DEPLOY-FOUNDATION-READY'> {
                CommissionReferenceInstallation::'Foundation'.ready
            }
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
        to FoundationUseCases::commissionFoundation;
    dependency <'HL-DEPLOY-TRACE-INTAKE'>
        from CommissionReferenceInstallation::'1. Software intake'
        to SoftwareIntakeUseCases::retrieveAndVerify;
    dependency <'HL-DEPLOY-TRACE-TRUST'>
        from CommissionReferenceInstallation::'2. Cryptographic trust'
        to HomelabOfflineCertificateAuthority::ceremony;
    dependency <'HL-DEPLOY-TRACE-LOGGING'>
        from CommissionReferenceInstallation::'3. Protected logging'
        to IndependentOperationsProductArchitecture::'Protected logging reference path';
    dependency <'HL-DEPLOY-LOG-ENROLLMENT'> 'When the infrastructure issuer is selected'
        from CommissionReferenceInstallation::'3. Protected logging'
        to HomelabTrustAndEvidenceVerification::assessTrustLoggingHandoff;
    dependency <'HL-DEPLOY-TRACE-KUBERNETES'>
        from CommissionReferenceInstallation::'4. Kubernetes'
        to HomelabLogicalArchitecture::Homelab::'Control KaaS';
    dependency <'HL-DEPLOY-TRACE-IDENTITY'>
        from CommissionReferenceInstallation::'5. Identity'
        to IdentityProductArchitecture::'Identity deployment reference';
    dependency <'HL-DEPLOY-IDENTITY-ACCESS'> from CommissionReferenceInstallation::'5. Identity'
        to IdentityVerificationCases::assessIdentityAccess;
    dependency <'HL-DEPLOY-IDENTITY-RECOVERY'> from CommissionReferenceInstallation::'5. Identity'
        to IdentityVerificationCases::assessIdentityRecovery;
    dependency <'HL-DEPLOY-TRACE-SECRETS'>
        from CommissionReferenceInstallation::'6. Secrets'
        to ControlApplicationsReference::'Control application reference placement'::Vault;
    dependency <'HL-DEPLOY-SECRET-USE'> from CommissionReferenceInstallation::'6. Secrets'
        to HomelabSecretAccess::assessSecretLifecycle;
    dependency <'HL-DEPLOY-TRACE-DELIVERY'>
        from CommissionReferenceInstallation::'7. Delivery'
        to HomelabLogicalArchitecture::Homelab::'Software Delivery';
    dependency <'HL-DEPLOY-TRACE-OBSERVABILITY'>
        from CommissionReferenceInstallation::'8. Observability'
        to ObservabilityProductArchitecture::'Approved observability signal paths';
    dependency <'HL-DEPLOY-OBS-RESPONSE'> 'Check Tier 0 without shared services'
        from CommissionReferenceInstallation::'8. Observability'
        to OperationsVisibilityVerificationCases::assessIndependentResponse;
    dependency <'HL-DEPLOY-OBS-SCOPE'> 'Check each selected workload path'
        from CommissionReferenceInstallation::'8. Observability'
        to OperationsVisibilityVerificationCases::assessWorkloadVisibility;
    dependency <'HL-DEPLOY-TRACE-DEVELOPMENT'>
        from CommissionReferenceInstallation::'9. Development platform'
        to HomelabDeliveryReferenceConfigurations::'GitLab reference placement';
    dependency <'HL-DEPLOY-TRACE-LAB'>
        from CommissionReferenceInstallation::'10. Lab environments'
        to HomelabLabEnvironmentSpecification::useIsolatedLab;
    dependency <'HL-DEPLOY-LAB-RELEASE'> 'When the private application is selected'
        from CommissionReferenceInstallation::'10. Lab environments'
        to DeliveryVerificationCases::assessApplicationHandoff;
}
