package HomelabArtifactSupply {
    doc /* Intended artifact-distribution authority recovered from docs/08-reference/capabilities/
        10-delivery/01-artifact-supply.md, Components and variants and Availability and dependencies.
        Reuses the existing publication identity and accepted change/state contracts. Registry
        access, publication checks, target release authorization and retention/recovery remain
        separate responsibilities. No new product, hosted service or runtime result is selected. */

    item def OciPublishedArtifact specializes HomelabChangeFunctionalArchitecture::PublishedArtifact {
        attribute repositoryIdentity : ScalarValues::String;
        attribute manifestDigest : ScalarValues::String;
        doc /* Existing identity denotes the immutable registry/repository/manifest-digest
            reference used by the accepted change, not a mutable tag alone. Resolve and verify
            the digest against retained content. Repository/digest describe that same artifact;
            they do not create an independent approval or permit substituting another version.
            This OCI specialization does not turn generic package/template publications into OCI. */
    }
    item def RegistryAccessGrant {
        attribute principalIdentity : ScalarValues::String;
        attribute repositoryIdentity : ScalarValues::String;
        attribute authenticated : ScalarValues::Boolean;
        attribute pushPermitted : ScalarValues::Boolean;
        attribute pullPermitted : ScalarValues::Boolean;
        doc /* Findings from actual authenticated registry policy, not requester-asserted rights.
            Push and pull have separately scoped grants. Neither implies target release approval,
            retention administration, another repository's access or infrastructure authority. */
    }
    item def ArtifactPublicationRequest {
        attribute publisherIdentity : ScalarValues::String;
        ref item artifact : OciPublishedArtifact;
        item grant : RegistryAccessGrant;
    }
    item def ArtifactPullRequest {
        attribute consumerIdentity : ScalarValues::String;
        attribute repositoryIdentity : ScalarValues::String;
        attribute artifactIdentity : ScalarValues::String;
        attribute manifestDigest : ScalarValues::String;
        attribute targetIdentity : ScalarValues::String;
        attribute acceptedRevision : ScalarValues::String;
        item grant : RegistryAccessGrant;
        doc /* Runtime or image-builder request for its authorized exact input. Pull credentials
            permit retrieval within scope; the accepted target configuration selects the version.
            A cache hit or mutable tag is not proof of selected identity or release permission. */
    }
    port def ArtifactPublicationInput { in item requests[0..*] : ArtifactPublicationRequest; }
    port def ArtifactPullInput { in item requests[0..*] : ArtifactPullRequest; }
    port def ArtifactContentOutput { out item artifacts[0..*] : OciPublishedArtifact; }
    part def ArtifactRegistry {
        port publication : ArtifactPublicationInput;
        port retrieval : ArtifactPullInput;
        port content : ArtifactContentOutput;
        ref item retainedArtifacts[0..*] : OciPublishedArtifact;
        bind content.artifacts = retainedArtifacts;
        doc Contract /* Own retained authoritative OCI content and enforce separately scoped
            candidate-publication and retrieval access. Preserve immutable version identity;
            publication or a successful scan does not approve any consumer release. Admission
            applies the required authenticity/integrity checks and quarantines failed candidates.
            Retention/deletion and recovery have their own authority and operating policy; a pull
            or push token grants neither. Recovery inputs for Tier 0 and independent bootstrap
            retain approved artifact availability without depending on this live delivery service.
            Optional distribution acceleration supplies content from this authority; it cannot
            select approved versions, replace retained recovery copies or become a new authority. */
        doc RepositoryObservation /* tier-1/ansible/roles/delivery_platform/tasks/harbor.yml and
            templates/harbor-values.yml.j2 implement a single-instance Harbor profile with
            persistent data, internal database/cache and scoped secret references. This is
            observed IaC, not a selected universal product, deployed service or HA qualification.
            development_platform/templates/gitlab-values.yml.j2 disables the bundled registry;
            source-control installation alone does not provide artifact authority. Integrated
            registry, independent registry and optional acceleration remain qualified alternatives.
            An HTTP intake cache is not this OCI registry. No acceleration service is selected. */
    }

    action def AdmitArtifactPublication {
        in item request : ArtifactPublicationRequest;
        in attribute publicationChecksPassed : ScalarValues::Boolean;
        out item retained[0..1] : OciPublishedArtifact = if permitted ? request.artifact else null;
        attribute permitted : ScalarValues::Boolean = publicationChecksPassed and request.grant.authenticated and
            request.grant.pushPermitted and
            request.publisherIdentity == request.grant.principalIdentity and
            request.artifact.repositoryIdentity == request.grant.repositoryIdentity;
        doc /* publicationChecksPassed is a trusted registry/publication-side assessment of the
            applicable authenticity, integrity/content-digest and quarantine checks, including
            the canonical repository/digest identity. Neither a requester nor the PublishedArtifact
            type can assert it as proof. Verify actual content and policy before retention.
            A failed check/publication yields no new retained artifact and leaves existing accepted
            releases unchanged. Registry retention alone never emits a release-authority decision. */
    }
    action def PullAcceptedArtifact {
        in item acceptedState : HomelabChangeFunctionalArchitecture::AcceptedState;
        in item request : ArtifactPullRequest;
        in item retainedArtifact : OciPublishedArtifact;
        in attribute contentDigestVerified : ScalarValues::Boolean;
        out item retrieved[0..1] : OciPublishedArtifact = if permitted ? retainedArtifact else null;
        attribute permitted : ScalarValues::Boolean =
            contentDigestVerified and SequenceFunctions::size(acceptedState.acceptedChange) == 1 and
            request.grant.authenticated and request.grant.pullPermitted and
            request.consumerIdentity == request.grant.principalIdentity and
            request.repositoryIdentity == request.grant.repositoryIdentity and
            request.repositoryIdentity == retainedArtifact.repositoryIdentity and
            request.artifactIdentity == retainedArtifact.identity and
            request.manifestDigest == retainedArtifact.manifestDigest and
            request.artifactIdentity == acceptedState.acceptedChange.artifactIdentity and
            request.targetIdentity == acceptedState.acceptedChange.targetIdentity and
            request.acceptedRevision == acceptedState.revision;
        doc /* Retrieve only the exact authorized input for this accepted target revision, under
            the consumer's independently verified pull scope. The requester is not assumed to be
            the release writer. contentDigestVerified is a trusted registry/consumer-side check
            of actual retrieved bytes against the requested canonical repository/digest identity,
            not string agreement or a caller assertion. A denied new change leaves the previous
            accepted revision valid;
            recovery uses the validated original state and scoped writer, not a new candidate.
            Missing authorization/content, identity/digest mismatch or unavailable registry blocks
            the new pull; it does not delete running accepted state or select a replacement.
            Generic non-OCI releases keep their existing publication/reconciliation path. */
    }
    action <'HL-FN-ARTIFACT-RETAIN'> admitPublication : AdmitArtifactPublication;
    action <'HL-FN-ARTIFACT-PULL'> pullAcceptedArtifact : PullAcceptedArtifact {
        in item :>> acceptedState = HomelabChangeFunctionalArchitecture::reconcileAcceptedState.acceptedState;
        doc /* Selected OCI retrieval reads the existing scoped reconciler's accepted state.
            The generic action type remains reusable and non-OCI releases keep their own path.
            Target/repository grants and actual content checks are still assessed independently. */
    }
    allocation <'HL-ALLOC-ARTIFACT-RETAIN'> allocate admitPublication
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Registry;
    allocation <'HL-ALLOC-ARTIFACT-PULL'> allocate pullAcceptedArtifact
        to HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Registry;
    dependency <'HL-ARTIFACT-CHECKED-PUBLICATION'> 'Uses checked publication contract'
        from admitPublication to HomelabChangeFunctionalArchitecture::VerifyAndPublishCandidate;
    dependency <'HL-ARTIFACT-ACCEPTED-RELEASE'> 'Uses exact accepted target state'
        from pullAcceptedArtifact to HomelabChangeFunctionalArchitecture::ReconcileAcceptedState;
    verification def <'HL-VC-ARTIFACT-AUTHORITY'> assessArtifactAuthority {
        subject registry : ArtifactRegistry =
            HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Registry;
        objective { doc /* Assess scoped publication/retrieval and exact accepted artifact identity;
            no registry action or passing runtime result is implied by these planned functions. */ }
        doc Method /* Policy/content inspection and authorized isolated request matrix; not executed. */
        doc Setup /* Retain distinct publisher, scoped consumer, release writer and retention
            identities; checked artifacts/digests and accepted target revisions. Use a second
            repository, unapproved candidate, moved tag and altered-content variants. */
        doc Action /* Publish with correct and incorrect push scope; pull the exact admitted
            identity using authorized runtime/image-builder credentials. Attempt cross-repository
            retrieval, push using pull-only credentials, altered content/digest, unapproved candidate,
            changed target/revision and mutable-tag substitution. Exercise denied change and
            validated recovery using the original accepted state/writer. */
        doc Acceptance /* Only authenticated scoped operations succeed and retrieved content
            matches the exact accepted immutable identity/digest. Candidate publication never
            approves release. Wrong scope, revision, target or content yields no selected pull;
            denial preserves previous accepted state. Consumer access grants no retention or
            infrastructure authority. Missing observations or unknown policy remain uncovered. */
    }
    dependency <'HL-VC-ARTIFACT-PULL-CONTRACT'> 'Assesses accepted artifact retrieval'
        from assessArtifactAuthority to PullAcceptedArtifact;
    verification def <'HL-VC-ARTIFACT-RECOVERY'> assessArtifactRecovery {
        subject registry : ArtifactRegistry =
            HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Registry;
        objective { doc /* Assess declared retention/recovery and approved input availability,
            separately from access and release authority; no universal HA claim. */ }
        doc Method /* Retained-set inspection and authorized isolated restore/retrieval; not executed. */
        doc Setup /* Declare retained artifacts, content/digests, policy/configuration, required
            credentials and compatible state; identify independently usable Tier 0/bootstrap
            copies and the chosen outage envelope. Commission no acceleration implicitly. */
        doc Action /* Restore the declared set, verify retained identities/content and scoped
            access, and retrieve approved recovery/bootstrap inputs without the normal delivery
            service. If acceleration is selected later, compare its content to the authority
            and exercise its loss without treating it as release policy or a recovery copy. */
        doc Acceptance /* Selected retained identities remain verifiable and usable through the
            declared recovery path; required Tier 0 inputs do not require live Tier 1 delivery.
            Push/pull identities cannot prune protected retention. A successful install, extra
            application replica, cache hit or single-instance profile does not establish HA,
            complete recovery, undeclared outage tolerance or measured pull capacity. */
    }
    dependency <'HL-ARTIFACT-RECOVERY-INPUTS'> 'Assesses independently retained approved inputs'
        from assessArtifactRecovery to PlatformLogicalArchitecture::RetainedRecoveryInputs;

    part def ArtifactConsumer {
        doc /* Runtime or image-builder role. It requests the accepted target revision's
            exact repository and digest under its own read scope and verifies content.
            A runtime pull does not advance release state or grant write authority. */ }

    part <'HL-ARTIFACT-DELIVERY-CONTEXT'> 'Approved OCI delivery' {
        doc /* Contract arrangement for accepted OCI artifacts. The arrows identify
            qualified usage and authority dependencies, not sequence order, deployment
            topology or the authority to change infrastructure. Guarded change owns
            denial, previous accepted revision and approved-writer recovery. */
        ref part <'HL-ARTIFACT-DELIVERY-BUILD'> 'Build / publication job'
            : HomelabCapabilityArchitecture::BuildService =
                HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Build;
        ref part <'HL-ARTIFACT-DELIVERY-REGISTRY'> 'Registry authority' : ArtifactRegistry =
            HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Registry;
        ref part <'HL-ARTIFACT-DELIVERY-RELEASE'> 'Scoped release authority'
            : HomelabCapabilityArchitecture::ReleaseOrchestration =
                HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Release;
        ref part <'HL-ARTIFACT-DELIVERY-RECONCILER'> 'Approved writer / reconciler'
            : HomelabCapabilityArchitecture::DesiredStateReconciliation =
                HomelabLogicalArchitecture::context.homelab.'Software Delivery'.Reconciliation;
        ref part <'HL-ARTIFACT-DELIVERY-CONSUMER'> 'Runtime / image builder' : ArtifactConsumer;

        dependency <'HL-ARTIFACT-DELIVERY-CANDIDATE'> 'Publish candidate within push scope'
            from 'Build / publication job' to 'Registry authority';
        dependency <'HL-ARTIFACT-DELIVERY-PULL'> 'Pull exact digest within read scope'
            from 'Runtime / image builder' to 'Registry authority';
        dependency <'HL-ARTIFACT-DELIVERY-SELECTION'> 'Uses accepted target revision'
            from 'Runtime / image builder' to 'Approved writer / reconciler';
        dependency <'HL-ARTIFACT-DELIVERY-AUTHORITY'> 'Uses scoped release acceptance'
            from 'Approved writer / reconciler' to 'Scoped release authority';
    }
}
