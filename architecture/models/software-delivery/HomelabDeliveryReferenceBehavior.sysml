package HomelabDeliveryReferenceBehavior {
    doc /* Ordered behavior for the named delivery reference configurations. The guides retain
        the lifeline presentations and deployment commands. Each admitted path depends on the
        applicable observed authority, and these definitions report no runtime test results. */

    action def <'HL-DELIVERY-BUILD-JOB-LIFECYCLE'> RunKubernetesBuildJob {
        doc /* Stage 09 Kubernetes-profile job exchange. Source: docs/08-reference/capabilities/
            10-delivery/03-development-platform.md, Build-job communication, and
            tier-1/ansible/roles/development_platform/templates/{runner-values,runner-support}.yml.j2. */
        in item sourceRevision : HomelabChangeFunctionalArchitecture::ReviewedSource;
        in attribute jobAuthorized : ScalarValues::Boolean;
        ref part manager : HomelabCapabilityArchitecture::BuildService =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'gitlab-runner manager';
        ref part job : HomelabDeliveryReferenceConfigurations::EphemeralBuildJob =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'ci-jobs / job pods';
        ref part source : HomelabCapabilityArchitecture::SourceReview =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'GitLab CE';

        action poll { doc /* The manager polls for assigned work over HTTPS. */ }
        action preparePod { doc /* The manager scopes and creates a job pod in ci-jobs. */ }
        action startImage { doc /* Tier 1 Kubernetes starts the approved job image. */ }
        action retrieveRevision {
            in item revision : HomelabChangeFunctionalArchitecture::ReviewedSource = sourceRevision;
            doc /* The job retrieves the selected revision with its own scoped access. */
        }
        action buildAndTest { doc /* Execute the assigned work within the job's permissions. */ }
        action reportResult { doc /* The manager reports the job result to GitLab. */ }
        action removeResources { doc /* The manager removes the temporary job resources. */ }
        action refuse { doc /* Without an authorized assignment, do not start a job pod. */ }

        first start then poll;
        first poll;
        if jobAuthorized then preparePod;
        else refuse;
        first preparePod then startImage;
        first startImage then retrieveRevision;
        first retrieveRevision then buildAndTest;
        first buildAndTest then reportResult;
        first reportResult then removeResources;
    }

    action def <'HL-DELIVERY-SPINNAKER-FILE-BACKUP'> ExportSpinnakerFileBackup {
        doc /* Scheduled backup export from the live reference stores. Application SQL and
            Redis access are independent of this sequence; the provisioning Job establishes
            the SQL schemas before normal use. Source: Stage 07 Spinnaker, Application and
            backup interfaces, and delivery_platform/templates/spinnaker/backup.yml.j2. */
        ref part backup : HomelabDeliveryReferenceConfigurations::BackupAndVerificationJobs =
            HomelabDeliveryReferenceConfigurations::'Spinnaker runtime and recovery'.'Backup and verify jobs';
        ref part sql : HomelabCapabilityArchitecture::RelationalDataAccess =
            HomelabDeliveryReferenceConfigurations::'Spinnaker runtime and recovery'.'MySQL / five schemas';
        ref part redis : HomelabDeliveryReferenceConfigurations::SpinnakerCacheState =
            HomelabDeliveryReferenceConfigurations::'Spinnaker runtime and recovery'.'Redis / AOF volume';
        ref part destination : HomelabCapabilityArchitecture::FileDataAccess =
            HomelabDeliveryReferenceConfigurations::'Spinnaker runtime and recovery'.'NAS / restic repository';

        action exportData {
            doc /* Read the scoped SQL and Redis RDB exports over authenticated TLS.
                The temporary staging volume holds the export inside Tier 1. */
        }
        action retainBackup {
            doc /* Write encrypted restic files to the independent NAS repository.
                Restore and verification remain separate observations. */
        }
        first start then exportData;
        first exportData then retainBackup;
    }

    action def <'HL-DELIVERY-TRUSTED-INFRASTRUCTURE-JOB'> RunTrustedInfrastructureJob {
        doc /* Applies only after explicit selection of DirectTrustedCiAuthorization and
            acceptance of the protected GitLab project, trusted control plane and original
            state handover. Run one authorized writer. Preserve the independent workstation
            recovery route. Source: Stage 09 Step 18, infrastructure_runner role, and
            tier-0/ci/gitlab-iac.yml.example. */
        in attribute protectedJobAccepted : ScalarValues::Boolean;
        in attribute scopedCredentialGranted : ScalarValues::Boolean;
        ref part runner : PlatformLogicalArchitecture::InfrastructureControl =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'iac-1 / trusted runner option';
        ref part source : HomelabCapabilityArchitecture::SourceReview =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'GitLab CE';
        ref part vault : HomelabCapabilityArchitecture::SecretService =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.Vault;
        ref part ciAuthority : HomelabDeliveryIntegration::InfrastructureCiAuthorization =
            HomelabDeliveryIntegration::ciAuthorization;

        action poll { doc /* The dedicated Tier 0 runner polls the trusted GitLab project. */ }
        action loadOriginalState {
            doc /* Read accepted original inputs and resource bindings within the Tier 0 runner. */
        }
        action requestCredential {
            doc /* Ask Vault over HTTPS for the exact authorized job scope. */
        }
        action execute {
            doc /* Use the accepted Terraform or Ansible job and scoped credentials.
                Keep the selected writer and its inputs within the trusted Tier 0 execution boundary. */
        }
        action retainBindings { doc /* Retain the resulting authoritative resource bindings. */ }
        action reportResult { doc /* Send the protected job result to GitLab over HTTPS. */ }
        action refuseUnapprovedJob { doc /* Do not read the original state or execute. */ }
        action refuseCredentialDenial { doc /* Stop before execution and preserve the original bindings. */ }

        first start then poll;
        first poll;
        if protectedJobAccepted then loadOriginalState;
        else refuseUnapprovedJob;
        first loadOriginalState then requestCredential;
        first requestCredential;
        if scopedCredentialGranted then execute;
        else refuseCredentialDenial;
        first execute then retainBindings;
        first retainBindings then reportResult;
    }
}
