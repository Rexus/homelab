package HomelabDeliveryIntegration {
    doc /* Source-backed integration of the existing delivery roles, not another controller.
        Recovered from f69366a docs/01-architecture/10-delivery and retained owners under
        docs/08-reference/capabilities/10-delivery, plus accepted D-041 in docs/07-decisions/README.md.
        Current tier-1 delivery sources retain these contracts. Publication, reconciliation,
        observed release acceptance and privileged infrastructure execution remain distinct. */

    item def DefinitionSource {
        attribute repositoryIdentity : ScalarValues::String;
        item definitions : HomelabChangeFunctionalArchitecture::ReviewedSource;
        doc /* Repository/project identity and its exact selected definition revision. A path
            within a repository is not an independent write-credential or administration boundary. */
    }
    item def PinnedDefinitionSource specializes DefinitionSource {
        doc /* Accepted exact immutable revision, advanced only through the scope's external
            authorized bootstrap/recovery or platform-maintenance path. Publishing another
            commit does not move this pin. Source availability alone does not grant maintenance. */
    }
    item def ApplicationDefinitionSource specializes DefinitionSource {
        attribute branchIdentity : ScalarValues::String;
        ref item acceptedState : HomelabChangeFunctionalArchitecture::AcceptedState;
        bind definitions.revision = acceptedState.revision;
        doc /* Protected delivery branch; its selected revision is the existing accepted state.
            The admitted application publisher may advance this source only. The reconciler
            reads it under its restricted application scope and retains sole runtime ownership. */
    }
    item def DeliverySourceBoundaries {
        item <'HL-SOURCE-BOOTSTRAP'> bootstrap : PinnedDefinitionSource;
        item <'HL-SOURCE-PLATFORM'> platform : PinnedDefinitionSource;
        item <'HL-SOURCE-APPLICATIONS'> applications : ApplicationDefinitionSource;
        ref part sourceAuthority : HomelabCapabilityArchitecture::SourceReview;
        ref part applicationPublisher : HomelabCapabilityArchitecture::ReleaseOrchestration;
        ref part applicationReconciler : HomelabCapabilityArchitecture::DesiredStateReconciliation;
        assert constraint {
            applications.repositoryIdentity != bootstrap.repositoryIdentity and
            applications.repositoryIdentity != platform.repositoryIdentity
        }
        doc Authority /* Bootstrap and platform maintenance retain their own accepted pins,
            privileges and independently retained recovery inputs. The application publisher
            has no write token, deploy key, membership or path for either protected source.
            Bootstrap and platform may share an authorized repository; both are disjoint from
            the application project. Also enforce actual credentials, reconciliation identities,
            impersonation and target scope; unequal names alone are not security evidence. */
        doc SelectedReference /* D-041 selects independent Tier 1 Flux reconciliation and
            Spinnaker release coordination, with a separate promotion credential boundary.
            Spinnaker judgment alone is not write authorization. Existing Tier 0 Flux, source
            credentials and recovery remain separate; this is not a shared cross-tier controller.
            Source names platform, tier1-platform and tier1-applications in the retained reference
            identify these three contracts, not server counts or universally required names.
            Source: docs/08-reference/tier-1-delivery.md, Three source contracts; shared/ansible/
            roles/cluster_platform/templates/{flux,tier1-sources}.yml.j2; tier-1/ansible/roles/
            delivery_promotion and tier-1/scripts/promotion_authority.py. This accepted reference
            selection and observed IaC are not a live deployment or acceptance verdict. */
    }
    item <'HL-DELIVERY-SOURCE-BOUNDARIES'> sourceBoundaries : DeliverySourceBoundaries {
        ref part :>> sourceAuthority = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Source;
        ref part :>> applicationPublisher = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release;
        ref part :>> applicationReconciler = HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation;
        bind applications.acceptedState = HomelabChangeFunctionalArchitecture::reconcileAcceptedState.acceptedState;
    }

    item def ReleaseObservation {
        attribute repositoryIdentity : ScalarValues::String;
        attribute scopeIdentity : ScalarValues::String;
        attribute targetIdentity : ScalarValues::String;
        attribute sourceRevision : ScalarValues::String;
        attribute appliedRevision : ScalarValues::String;
        attribute artifactIdentity : ScalarValues::String;
        attribute writerIdentity : ScalarValues::String;
        attribute sourceReady : ScalarValues::Boolean;
        attribute reconciliationReady : ScalarValues::Boolean;
        attribute targetReady : ScalarValues::Boolean;
        attribute serviceChecksPassed : ScalarValues::Boolean;
        attribute stillCurrent : ScalarValues::Boolean;
        doc /* Actual scoped observations, not an echo of requested intent. Reobserve current
            source/accepted revision after target checks to detect an intervening release.
            Controller/process health, source fetch and workload readiness are separate from
            the declared application/data compatibility probes. Missing observations stay open. */
    }
    action def ObserveReleaseOutcome {
        in item expectedState : HomelabChangeFunctionalArchitecture::AcceptedState;
        out item observation : ReleaseObservation;
        doc /* Read the real source, reconciler and selected target using authorized observation
            access. Retain revision/target/artifact and readiness/probe evidence. This function
            does not publish intent, approve a candidate, bypass a pause or acquire another writer.
            Source: tier-1/scripts/promotion_flux.py, exact revision and target-health observation;
            retained delivery contract additionally requires applicable service acceptance. */
    }
    action def AssessReleaseOutcome {
        in item expectedState : HomelabChangeFunctionalArchitecture::AcceptedState;
        in item sources : DeliverySourceBoundaries;
        in item observation : ReleaseObservation;
        in attribute observationsVerified : ScalarValues::Boolean;
        in attribute sourceAuthorityVerified : ScalarValues::Boolean;
        out attribute acceptable : ScalarValues::Boolean = observationsVerified and sourceAuthorityVerified and
            SequenceFunctions::size(expectedState.acceptedChange) == 1 and
            sources.applications.repositoryIdentity != sources.bootstrap.repositoryIdentity and
            sources.applications.repositoryIdentity != sources.platform.repositoryIdentity and
            observation.repositoryIdentity == sources.applications.repositoryIdentity and
            observation.scopeIdentity == expectedState.scopeIdentity and
            observation.targetIdentity == expectedState.acceptedChange.targetIdentity and
            observation.artifactIdentity == expectedState.acceptedChange.artifactIdentity and
            observation.writerIdentity == expectedState.resourceWriterIdentity and
            observation.sourceRevision == expectedState.revision and
            observation.appliedRevision == expectedState.revision and
            observation.sourceReady and observation.reconciliationReady and observation.targetReady and
            observation.serviceChecksPassed and observation.stillCurrent;
        doc /* Trusted observationsVerified and sourceAuthorityVerified findings come from
            actual observation/policy assessment, not caller assertions or string agreement.
            Check actual repository/source references, restricted writer permissions and absence
            of application write authority over bootstrap/platform. An accepted publication is
            not yet an accepted release outcome. Blocked, failed, uncertain or superseded rollout
            does not erase the committed intent or authorize rollback, deletion or a new candidate.
            Apply the existing exact-operation decision and application data compatibility rules
            to any subsequent change. A denied new request still preserves the previous accepted
            revision and its continuing authorized reconciliation. No runtime verdict here. */
    }
    action <'HL-FN-OBSERVE-RELEASE'> observeAcceptedRelease : ObserveReleaseOutcome {
        in item :>> expectedState = HomelabChangeFunctionalArchitecture::reconcileAcceptedState.acceptedState;
    }
    action <'HL-FN-ASSESS-RELEASE'> assessAcceptedRelease : AssessReleaseOutcome {
        in item :>> expectedState = HomelabChangeFunctionalArchitecture::reconcileAcceptedState.acceptedState;
        in item :>> sources = HomelabDeliveryIntegration::sourceBoundaries;
    }
    flow <'HL-DELIVERY-OBSERVED-OUTCOME'> of ReleaseObservation
        from observeAcceptedRelease.observation to assessAcceptedRelease.observation;
    allocation <'HL-ALLOC-RELEASE-OBSERVATION'> allocate observeAcceptedRelease
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation;
    allocation <'HL-ALLOC-RELEASE-ASSESSMENT'> allocate assessAcceptedRelease
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release;
    dependency <'HL-DELIVERY-PUBLISHED-OUTCOME'> 'Assesses the published target outcome'
        from assessAcceptedRelease to HomelabChangeFunctionalArchitecture::releaseChange;

    part def InfrastructureCiAuthorization;
    part def IndependentRequestAuthorization specializes InfrastructureCiAuthorization {
        ref part executor : PlatformLogicalArchitecture::InfrastructureControl;
        doc /* A separately authorizing credential holder accepts bounded request data and
            independently trusted code. Requester-controlled providers, hooks or jobs are not
            privileged executable inputs. Reuse the existing protected infrastructure owner. */
    }
    part def DirectTrustedCiAuthorization specializes InfrastructureCiAuthorization {
        ref part executor : PlatformLogicalArchitecture::InfrastructureControl;
        ref part sourceControl : HomelabCapabilityArchitecture::SourceReview;
        doc ObservedAlternative /* Optional direct trusted-CI integration in tier-0/ansible/roles/
            infrastructure_runner. Its trust_ci_control_plane guard defaults false. Enabling it
            delegates Tier 0 trust to the protected infrastructure project AND principals able
            to change GitLab signing keys, application/runtime, storage or backups. Tier 1 runtime
            placement does not reduce that trust; tags, branch/JWT checks and separate projects
            do not supply independent authorization against that compromised control plane.
            Preserve original tier-local state, stopped-writer handover and retained recovery.
            Source: retained 10-delivery/03-development-platform.md, Privileged CI, and
            infrastructure_runner/{defaults,tasks}/main.yml. Unselected design alternative,
            not permission to enable it or evidence that a site accepted its transitive trust. */
    }
    variation part <'HL-CI-AUTHORIZATION-CHOICES'> ciAuthorization : InfrastructureCiAuthorization {
        variant part independentlyAuthorized : IndependentRequestAuthorization;
        variant part directTrustedControlPlane : DirectTrustedCiAuthorization;
        doc /* No variant is selected by this declaration. Ordinary build CI is neither mode's
            privileged executor and gains no infrastructure credentials. The existing general
            runner uses a Tier 1 manager and scoped ephemeral job pods in Services KaaS, not an
            isolated cluster per job or dedicated build nodes. Manager permissions are not job
            credentials; untrusted-build isolation needs a separately qualified execution scope.
            Source: development_platform/templates/{runner-values,runner-support}.yml.j2 and
            retained 10-delivery/03-development-platform.md, Service arrangement/Build-job communication. */
    }

    verification def <'HL-VC-DELIVERY-INTEGRATION'> assessDeliveryIntegration {
        subject delivery : HomelabCapabilityArchitecture::SoftwareDelivery =
            HomelabLogicalArchitecture::context.homelab.'Software Delivery';
        objective { doc /* Assess exact observed release outcome and disjoint source/write
            authority using the existing accepted-state and scoped owners. Planned, not executed. */ }
        doc Method /* Source/credential inspection and authorized isolated integration trial. */
        doc Setup /* Identify immutable bootstrap/platform pins, the separate application project,
            actual source/write identities and the accepted target revision/artifact. Select
            meaningful service/data probes beyond controller readiness. Retain prior accepted
            state, intentional pauses and original-writer recovery inputs. */
        doc Action /* Advance only an approved application change and compare actual source,
            applied revision, artifact and target observations. Attempt wrong repository/target,
            old or intervening revision, healthy controller with failed application probe,
            unavailable/forged observation and application writes to bootstrap/platform. Exercise
            a denied new request, source loss and original-state recovery without resetting
            pins, silently changing writers or resuming unrelated intentionally paused scopes. */
        doc Acceptance /* Only the exact still-current accepted target passes its declared
            application/data checks. Publication alone, a healthy controller, wrong revision,
            superseded target or unverified scope is insufficient. Application credentials
            cannot move protected source pins or grant platform administration. Denial/source
            loss preserves accepted intent; repair/recovery uses the original scoped writer.
            Product selections, rendered RBAC and mocked responses do not establish live policy,
            service acceptance, privileged-CI opt-in or tier recovery independence. */
    }
    dependency <'HL-VC-DELIVERY-OUTCOME'> 'Assesses observed release acceptance'
        from assessDeliveryIntegration to assessAcceptedRelease;
    dependency <'HL-VC-DELIVERY-SOURCES'> 'Assesses disjoint source authority'
        from assessDeliveryIntegration to sourceBoundaries;
    dependency <'HL-DELIVERY-SCENARIO-COVERAGE'> 'Refines existing release scenario'
        from assessDeliveryIntegration to HomelabChangeUseCases::releaseAcceptedSoftware;
}
