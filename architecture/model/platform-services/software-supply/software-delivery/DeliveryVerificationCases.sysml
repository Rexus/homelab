package DeliveryVerificationCases {
    verification <'HL-VC-APPLICATION-HANDOFF'> assessApplicationHandoff {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        ref part application : HomelabLogicalArchitecture::ApplicationService =
            HomelabLogicalArchitecture::context.homelab.Applications;
        ref action assessment : HomelabDeliveryIntegration::AssessApplicationHandoff =
            HomelabDeliveryIntegration::checkLabRelease;
        objective {
            verify HomelabSystemSpecification::changeAuthority;
            verify HomelabSystemSpecification::changeStateCustody;
        }
        doc Setup /* Start with a retained approved image, target scope, writer and
            current configuration. Select the Tier 2 private Lab recipe. Review the
            cluster, namespace, deployment and container, authorized reader, service
            probe and compatible recovery inputs before the attempt. */
        doc Method /* Follow releaseAcceptedSoftware through publication and the exact
            target decision. Compare retained content, the effective manifest and every
            ready replica with the decision. Exercise private HTTPS and a denied foreign
            reader. Check the selection again after the probes. Repeat with an expired
            decision, a different target, stale revision, wrong image and failed probe. */
        doc Acceptance /* Only the still-current authorized release can pass. On denial
            preserve prior intent and its writer. Keep an unhealthy committed rollout
            open. Exercise reversion to a retained digest under a new decision against
            the current base, then repeat the same checks. Verify any required data
            restore separately. Record recovery against the affected service plan. */
        doc Implementation /* tier-2/ansible/roles/lab_environment/tasks/main.yml checks
            digest syntax, applies the selected manifest and waits on the apply path.
            It does not implement independent release authorization, live image
            reconciliation, private application probes or automatic rollback. */
    }
    dependency <'HL-VC-APPLICATION-RELEASE'> from assessApplicationHandoff
        to HomelabChangeUseCases::releaseAcceptedSoftware;
    dependency <'HL-VC-APPLICATION-ARTIFACT'> from assessApplicationHandoff
        to HomelabArtifactSupply::assessArtifactAuthority;
    dependency <'HL-VC-APPLICATION-WRITER'> from assessApplicationHandoff
        to HomelabChangeVerification::assessChangeAuthority;
    dependency <'HL-VC-APPLICATION-EXECUTION'> 'Runtime' from assessApplicationHandoff
        to LabWorkloadProductArchitecture::checkLabApplication;
    dependency <'HL-VC-APPLICATION-ISOLATION'> 'Isolation' from assessApplicationHandoff
        to HomelabLabEnvironmentSpecification::assessLabEnvironmentIsolation;
    dependency <'HL-VC-APPLICATION-RECOVERY'> from assessApplicationHandoff
        to HomelabChangeVerification::assessAcceptedChangeRecovery;
    dependency <'HL-VC-APPLICATION-RESTORATION'> from assessApplicationHandoff
        to HomelabRecoveryVerificationCases::assessFailureRestoration;

    case <'HL-VAL-APPLICATION-HANDOFF'> validateApplicationHandoff {
        subject application : HomelabLogicalArchitecture::ApplicationService =
            HomelabLogicalArchitecture::context.homelab.Applications;
        actor operator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor owner : HomelabLogicalArchitecture::ServiceOwner =
            HomelabLogicalArchitecture::context.'Service owners';
        objective {
            frame HomelabConcept::operationalNeeds;
            doc /* Can the owner use the intended version in the granted scope and
                recognize when to request recovery? */
        }
        doc Decision /* Present publication, refusal, an unhealthy deployment and
            an authorized rollback. Have the owner demonstrate the expected service
            result. Ask the operator to identify the active release, the writer and
            safe recovery path. Record each judgment apart from technical results. */
    }
    dependency <'HL-VAL-APPLICATION-INTENT'> from validateApplicationHandoff
        to HomelabLabEnvironmentSpecification::useIsolatedLab;
    dependency <'HL-VAL-APPLICATION-FINDINGS'> from validateApplicationHandoff to assessApplicationHandoff;
}
