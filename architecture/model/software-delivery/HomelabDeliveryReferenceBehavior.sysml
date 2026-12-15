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

    action <'HL-DELIVERY-BUILD-JOB-SELECTED-SCENARIO'> runKubernetesBuildJob : RunKubernetesBuildJob {
        action <'HL-DELIVERY-BUILD-JOB-IMAGE-START'> startImage :>> RunKubernetesBuildJob::startImage;
        doc /* Applies to the selected Tier 1 Kubernetes runner profile. The existing job
            behavior and branch guards remain inherited. Site configuration and observed
            startup remain with their current IaC and verification owners. */
    }
    allocation <'HL-ALLOC-KUBERNETES-JOB-IMAGE-START'> 'Starts the approved Kubernetes job image'
        allocate runKubernetesBuildJob.startImage to HomelabLogicalArchitecture::context.homelab.'Services KaaS';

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
        in attribute verifiedDirectCiOptIn[0..1] : ScalarValues::Boolean;
        attribute directTrustedCiAccepted : ScalarValues::Boolean =
            if SequenceFunctions::size(verifiedDirectCiOptIn) == 1 ? verifiedDirectCiOptIn else false;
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
        action refuseUnapprovedJob {
            doc /* Missing direct trust opt-in stops before job polling. An unapproved job stops
                before reading original state or requesting Vault credentials. */
        }
        action refuseCredentialDenial { doc /* Stop before execution and preserve the original bindings. */ }

        first start;
        then decide;
        if directTrustedCiAccepted then poll;
        else unapprovedJob;
        first poll;
        if protectedJobAccepted then loadOriginalState;
        else unapprovedJob;
        first loadOriginalState then requestCredential;
        first requestCredential;
        if scopedCredentialGranted then execute;
        else refuseCredentialDenial;
        first execute then retainBindings;
        first retainBindings then reportResult;
        merge unapprovedJob;
        then refuseUnapprovedJob;
    }

    enum def SelectedPromotionPath {
        enum refuse;
        enum compareAndSwap;
        enum observeExactCandidate;
    }
    enum def SelectedPromotionPublicationResult {
        enum unqualified;
        enum leaseWriteAcknowledged;
        enum exactCandidateObserved;
    }
    item def PromotionPreviewIdentity {
        ref item change : HomelabChangeFunctionalArchitecture::ChangeBinding;
        attribute candidateRevision : ScalarValues::String;
        doc /* Identity and immutable base of the operation shown for judgment. The authority
            evaluates the actual preview and its current policy before this record is usable. */
    }
    item def PromotionAdmissionObservation {
        attribute projectedClientVerified : ScalarValues::Boolean;
        attribute previewIntegrityTimeAndPolicyVerified : ScalarValues::Boolean;
        attribute activeExecutionScopeVerified : ScalarValues::Boolean;
        attribute executionIdentity[0..1] : ScalarValues::String;
        attribute exactContinuedJudgmentVerified : ScalarValues::Boolean;
        attribute actualJudgmentActor[0..1] : ScalarValues::String;
        attribute livePermissionSubject[0..1] : ScalarValues::String;
        attribute currentApprovalRole : ScalarValues::Boolean;
        attribute currentFiatAdministrator : ScalarValues::Boolean;
        attribute exactCandidateReconstructionVerified : ScalarValues::Boolean;
        doc /* Independent findings at the protected authority. Verify the projected promotion-client
            token through the Kubernetes identity API for its expected audience and client role.
            Verify the expiring preview's HMAC, current policy and exact displayed operation. Read the
            active saved execution and its single completed continue judgment. Check the real
            recorded actor, timing, presented instructions and preview identity, then read that
            actor's current Fiat permissions. Rebuild and compare the entire candidate. Caller
            inputs cannot attest these observations. The selected policy permits one judgment,
            including an overlapping requester/approver role or a current Fiat administrator. */
    }
    action def SelectApplicationPromotionPath {
        in item preview : PromotionPreviewIdentity;
        in item evidence : PromotionAdmissionObservation;
        in attribute submittedExecutionIdentity : ScalarValues::String;
        in attribute observedBranchHead[0..1] : ScalarValues::String;
        attribute admissionVerified : ScalarValues::Boolean =
            if (SequenceFunctions::size(evidence.executionIdentity) == 1 and
                SequenceFunctions::size(evidence.actualJudgmentActor) == 1 and
                SequenceFunctions::size(evidence.livePermissionSubject) == 1) ?
                (evidence.projectedClientVerified and evidence.previewIntegrityTimeAndPolicyVerified and
                 evidence.activeExecutionScopeVerified and evidence.exactContinuedJudgmentVerified and
                 evidence.exactCandidateReconstructionVerified and
                 preview.candidateRevision != "" and preview.change.acceptedBaseRevision != "" and
                 evidence.executionIdentity != "" and evidence.actualJudgmentActor != "" and
                 preview.change.executionIdentity == submittedExecutionIdentity and
                 preview.change.executionIdentity == evidence.executionIdentity and
                 evidence.actualJudgmentActor == evidence.livePermissionSubject and
                 (evidence.currentApprovalRole or evidence.currentFiatAdministrator)) else false;
        out attribute route : SelectedPromotionPath =
            if (admissionVerified and SequenceFunctions::size(observedBranchHead) == 1) ?
                (if observedBranchHead == preview.candidateRevision ? SelectedPromotionPath::observeExactCandidate else
                    (if observedBranchHead == preview.change.acceptedBaseRevision ? SelectedPromotionPath::compareAndSwap
                     else SelectedPromotionPath::refuse)) else SelectedPromotionPath::refuse;
        doc /* This applies to the selected Tier 1 application repository only. Observe an exact
            already-published candidate under the same verified execution, with no additional
            write. Start a signed write only against the previewed base and compare that base
            atomically at the remote update. A different head requires a fresh preview and judgment.
            An absent head or admission observation qualifies no write. */
    }
    action def AssessApplicationPromotionPublication {
        in item preview : PromotionPreviewIdentity;
        in attribute route : SelectedPromotionPath;
        in attribute leaseWriteAcknowledged : ScalarValues::Boolean;
        in attribute confirmedBranchHead[0..1] : ScalarValues::String;
        out attribute result : SelectedPromotionPublicationResult =
            if (route == SelectedPromotionPath::compareAndSwap and leaseWriteAcknowledged) ?
                SelectedPromotionPublicationResult::leaseWriteAcknowledged else
                (if (route != SelectedPromotionPath::refuse and SequenceFunctions::size(confirmedBranchHead) == 1) ?
                    (if confirmedBranchHead == preview.candidateRevision ?
                        SelectedPromotionPublicationResult::exactCandidateObserved else
                        SelectedPromotionPublicationResult::unqualified) else
                    SelectedPromotionPublicationResult::unqualified);
        doc /* A lease acknowledgment is the authoritative response to the exact guarded update.
            After an uncertain push, independently confirm the exact candidate at the protected
            branch before treating the operation as published. That observation does not attribute
            the write or authorize another one. This result never establishes runtime convergence.
            The separate Flux observer checks the exact still-current revision and target health. */
    }

    action <'HL-FN-SELECT-PROMOTION-WRITE'> selectApplicationPromotion : SelectApplicationPromotionPath;
    action <'HL-FN-OBSERVE-PROMOTION-WRITE'> observeApplicationPromotion : AssessApplicationPromotionPublication {
        in item :>> preview = selectApplicationPromotion.preview;
        in attribute :>> route = selectApplicationPromotion.route;
    }
    allocation <'HL-ALLOC-PROMOTION-WRITE-DECISION'> allocate selectApplicationPromotion
        to HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.'Promotion authority';
    allocation <'HL-ALLOC-PROMOTION-WRITE-OUTCOME'> allocate observeApplicationPromotion
        to HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.'Promotion authority';
    dependency <'HL-PROMOTION-APPLICATION-REPO'> 'Fences the selected protected application branch'
        from selectApplicationPromotion to HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'::'tier1-applications';
    dependency <'HL-PROMOTION-GENERAL-WRITE-CONTRACT'> 'Uses the generic exact new-write contract'
        from selectApplicationPromotion to HomelabChangeFunctionalArchitecture::releaseChange;
    dependency <'HL-PROMOTION-FLUX-CONVERGENCE'> 'Checks runtime acceptance after publication'
        from observeApplicationPromotion to HomelabDeliveryIntegration::assessAcceptedRelease;

    verification def <'HL-VC-SELECTED-APPLICATION-PROMOTION'> assessSelectedApplicationPromotion {
        subject authority : HomelabDeliveryReferenceConfigurations::IsolatedApplicationPublisher =
            HomelabDeliveryReferenceConfigurations::'Tier 1 delivery authority'.'Promotion authority';
        objective { doc /* Check the selected release-client boundary, verified execution and
            judgment, atomic application publication, exact-candidate retry and independent
            Flux convergence. */ }
        doc Method /* Planned. Reuse tests/test_tier_delivery_promotions.py for isolated
            native manifests, substituted Gate/Fiat observations and local Git lease races.
            Confirm the actual accepted actor, request path and scope with authorized site
            evidence. The reviewed implementation remains the source of exact policy inputs. */
        doc Acceptance /* Unverified client, old or changed preview, unverified/currently
            unauthorized judgment, wrong execution or candidate and a superseded head make
            no authorized application write. Repeating the still-approved exact candidate makes
            no additional write. A competing different candidate that wins the race keeps its head.
            Credentials for the protected branch remain with the promotion authority. Any
            admitted new release needs a separate exact observed Flux and target outcome. */
    }
    dependency <'HL-VC-SELECTED-PROMOTION-INTEGRATION'> 'Refines selected implementation evidence'
        from HomelabDeliveryIntegration::assessDeliveryIntegration to assessSelectedApplicationPromotion;
    dependency <'HL-VC-SELECTED-PROMOTION-PATH'> 'Checks the verified route'
        from assessSelectedApplicationPromotion to selectApplicationPromotion;
    dependency <'HL-VC-SELECTED-PROMOTION-WRITE'> 'Checks the fenced publication result'
        from assessSelectedApplicationPromotion to observeApplicationPromotion;
}
