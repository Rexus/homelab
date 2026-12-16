package RecoveryAccessArchitecture {
    doc /* Repository recovery access design. An independent retained copy and compatible authorized
        restore are distinct from workload replication and from an observation of successful
        recovery. */

    port def CustodiedRecoveryInputsInput { in item payload : HomelabTrustAndEvidenceContracts::RecoveryMaterial; }
    port def CustodiedRecoveryInputsOutput { out item payload : HomelabTrustAndEvidenceContracts::RecoveryMaterial; }
    port def RecoverySetInput { in item payload : HomelabTrustAndEvidenceContracts::CompatibleRecoverySet; }
    port def RecoverySetOutput { out item payload : HomelabTrustAndEvidenceContracts::CompatibleRecoverySet; }
    item def RestoreAuthorization {
        doc /* Approval in the recovery role for the selected scope, one compatible retained set
            and an isolated restore target. This identifies the authority boundary without
            selecting a credential format or online approval service. */
    }
    port def RestoreAuthorizationInput { in item payload : RestoreAuthorization; }
    port def RestoreAuthorizationOutput { out item payload : RestoreAuthorization; }
    item def RestoreOperation;
    port def RestoreOperationInput { in item payload : RestoreOperation; }
    port def RestoreOperationOutput { out item payload : RestoreOperation; }

    part <'HL-REC-ACCESS'> 'Authorized recovery path' {
        doc /* Sources: platform recovery contract and protected evidence retention guide. Activate
            only the affected tier’s approved writer once inputs and compatibility pass. Restore
            into an isolated compatible target first. The retained root key does not cross the
            network. */
        part <'HL-REC-ACCESS-SERVICE'> 'Tier-owned source state' {
            doc /* Produces the consistent source state and versioned metadata for recovery. */
            port recoverySetOut : RecoverySetOutput;
        }
        ref part <'HL-REC-ACCESS-COPY'> 'Independent retained copy' : HomelabCapabilityArchitecture::BackupRecovery =
            HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.Recovery {
            doc /* Accepted compatible recovery set, including qualified immutable evidence
                checkpoint when required. */
            port recoverySetIn : RecoverySetInput;
            port recoverySetOut : RecoverySetOutput;
        }
        part <'HL-REC-ACCESS-OFFSITE'> 'Qualified offsite copy'[0..1] {
            doc /* Retains its own complete copy of the selected compatible set. This path
                supplies the required offsite copy for critical data unless an accepted exception
                applies. The selected site's transfer, encryption and retained copy must survive
                loss of the source and the first backup location. Retain history even when the
                source disappears. Use independently recoverable credentials, access tools and
                keys under their existing custody rules. */
            port recoverySetIn : RecoverySetInput;
            port recoverySetOut : RecoverySetOutput;
        }
        ref part <'HL-REC-ACCESS-CUSTODY'> 'Offline custody' : HomelabLogicalArchitecture::RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody' {
            doc /* Authorized access to independent recovery inputs. Root signing key stays under
                offline custody. */
            port custodiedRecoveryInputsOut : CustodiedRecoveryInputsOutput;
        }
        ref part <'HL-REC-ACCESS-OPERATOR'> 'Recovery operator' : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators {
            doc /* Acts under independently accepted recovery authority for the selected scope.
                The role may be carried by the same person who invokes the approved writer.
                Repository administration and authority to prune retained history remain separate. */
            port authorizationOut : RestoreAuthorizationOutput;
        }
        part <'HL-REC-ACCESS-WRITER'> 'Approved tier writer' {
            doc /* Tier 0, Tier 1 or Tier 2 restores its authorized scope, with evidence of a
                compatible set and the recovery operator’s scoped authorization. */
            port authorizationIn : RestoreAuthorizationInput;
            port recoverySetIn : RecoverySetInput;
            port offsiteSetIn : RecoverySetInput;
            doc Selection /* For a restore request, authorize one compatible retained set
                from the independent repository or the offsite copy. Use the offsite path
                where the selected failure boundary removes the first repository. Verify
                completeness and access before restoring the isolated target. */
            port custodiedRecoveryInputsIn : CustodiedRecoveryInputsInput;
            port restoreOperationOut : RestoreOperationOutput;
        }
        part <'HL-REC-ACCESS-TARGET'> 'Isolated restore target' {
            doc /* Compatible restore target verifies integrity, service and access before normal
                operation. */
            port restoreOperationIn : RestoreOperationInput;
        }
        flow <'HL-REC-ACCESS-R1'> 'Retain compatible set'
            from 'Tier-owned source state'.recoverySetOut.payload
            to 'Independent retained copy'.recoverySetIn.payload;
        flow <'HL-REC-ACCESS-R2'> 'Accepted recovery set'
            from 'Independent retained copy'.recoverySetOut.payload
            to 'Approved tier writer'.recoverySetIn.payload;
        flow <'HL-REC-ACCESS-RETAIN-OFFSITE'> 'Retain complete copy offsite'
            from 'Independent retained copy'.recoverySetOut.payload
            to 'Qualified offsite copy'.recoverySetIn.payload;
        flow <'HL-REC-ACCESS-USE-OFFSITE'> 'Selected offsite set'
            from 'Qualified offsite copy'.recoverySetOut.payload
            to 'Approved tier writer'.offsiteSetIn.payload;
        flow <'HL-REC-ACCESS-R3'> 'Authorized recovery inputs'
            from 'Offline custody'.custodiedRecoveryInputsOut.payload
            to 'Approved tier writer'.custodiedRecoveryInputsIn.payload;
        flow <'HL-REC-ACCESS-AUTHORIZE'> 'Authorize restore'
            from 'Recovery operator'.authorizationOut.payload
            to 'Approved tier writer'.authorizationIn.payload;
        flow <'HL-REC-ACCESS-R4'> 'Scoped restore'
            from 'Approved tier writer'.restoreOperationOut.payload
            to 'Isolated restore target'.restoreOperationIn.payload;
    }

    use case <'HL-UC-COMPLETE-HOST-LOSS-RECOVERY'> restoreAfterCompleteHostLoss : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor operator : HomelabLogicalArchitecture::Administrator = HomelabLogicalArchitecture::context.Administrators;
        objective {
            doc /* Restore the selected platform and service scopes from compatible, independently
                retained inputs when no original Proxmox host provides an accepted foundation. */
        }
        doc Scope /* Manual path in docs/operations/06-resilience/recovery/platform.md.
            Authority to restore a scope does not authorize stale automation or a new identity.
            Prepare the minimum replacement foundation before using any otherwise applicable
            accepted-plan automation. The existing automation has its own narrower scope. */
        doc Refusal /* Missing, incompatible or untrusted inputs, unresolved state/identity,
            unqualified storage, competing writers or a failed check hold the affected path.
            Retain original media and prior recovery sets. Keep failed targets isolated and
            use another clean target after correcting the failed prerequisite. */
    }

    item def <'HL-COMPLETE-HOST-LOSS-RECOVERY-OBSERVATIONS'> CompleteHostLossRecoveryObservations {
        attribute independentAccessAndFencingQualified : ScalarValues::Boolean;
        attribute replacementFoundationQualified : ScalarValues::Boolean;
        attribute originalBootstrapInputsQualified : ScalarValues::Boolean;
        attribute originalPrerequisitesQualified : ScalarValues::Boolean;
        attribute selectedTierScopesQualified : ScalarValues::Boolean;
        attribute reconciledStateAndWriterAuthorityQualified : ScalarValues::Boolean;
        attribute approvedWritersAndOperatingReadbackQualified : ScalarValues::Boolean;
        attribute newBackupAndIsolatedRestoreQualified : ScalarValues::Boolean;
        attribute readyForApprovedWriterHandoff : ScalarValues::Boolean =
            independentAccessAndFencingQualified and replacementFoundationQualified and
            originalBootstrapInputsQualified and originalPrerequisitesQualified and selectedTierScopesQualified and
            reconciledStateAndWriterAuthorityQualified;
        attribute recoveryAccepted : ScalarValues::Boolean = readyForApprovedWriterHandoff and
            approvedWritersAndOperatingReadbackQualified and newBackupAndIsolatedRestoreQualified;
        doc /* Observations for the declared recovery scope. The approved writer contract
            remains the authorization gate. Completion also needs actual service readback,
            retained recovery point and interruption observations, and a fresh isolated
            restore from the new backup. An unknown or unobserved input leaves acceptance open. */
    }

    action def <'HL-ACT-MANUAL-RECOVERY-TIERS'> RestoreSelectedTierScopes {
        doc /* Restore the applicable scopes in dependency order. A tier outside the selected
            recovery scope supplies its existing accepted prerequisites, with evidence of their
            availability. An unqualified upstream prerequisite blocks its dependent scope. */
        action <'HL-ACT-MANUAL-RECOVERY-TIER0'> 'Restore Tier 0' {
            doc /* Recover original Control Kubernetes, directory, identity and secrets.
                Verify original identities, state and independent administration and audit. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-TIER1'> 'Restore Tier 1' {
            doc /* Recover selected Delivery, Observability and development service data.
                Verify scoped SSO and artifact access without authority over Tier 0 evidence. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-TIER2'> 'Restore Tier 2' {
            doc /* Recover selected applications and labs to the approved recovery point.
                Verify workload isolation, access and telemetry. This is manual scope. */
        }
        succession <'HL-MANUAL-RECOVERY-TIER0-THEN-TIER1'> tier0ThenTier1
            first 'Restore Tier 0' then 'Restore Tier 1';
        succession <'HL-MANUAL-RECOVERY-TIER1-THEN-TIER2'> tier1ThenTier2
            first 'Restore Tier 1' then 'Restore Tier 2';
    }

    action def <'HL-ACT-MANUAL-COMPLETE-HOST-LOSS-RECOVERY'> QualifyCompleteHostLossRecovery {
        doc /* The six checkpoints are the qualified manual path. They do not execute restore
            commands or model the alternatives inside the operating procedure. */
        action <'HL-ACT-MANUAL-RECOVERY-ACCESS'> '1. Establish independent access' {
            doc /* Fence former hosts and writers. Qualify retained sets, keys and credentials
                without original platform or hosted services. Preserve surviving evidence. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-FOUNDATION'> '2. Prepare a minimum foundation' {
            doc /* Prepare recovery host, network and storage. Confirm backup access and
                recorded attachments. Protect surviving media and establish safe cluster membership. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-BOOTSTRAP'> '3. Restore bootstrap and original records' {
            doc /* Recover every required disk and the coherent original inputs and state,
                or use an authorized alternate executor. Reverify Proxmox CA and API access. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-PREREQUISITES'> '4. Restore the early prerequisites' {
            doc /* Use independent approved software supply. Restore protected records, reader
                keys and original CA/HSM identities and state under existing custody. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-SERVICES'> '5. Recover selected services and data' : RestoreSelectedTierScopes {
            doc /* Qualify Tier 0, Tier 1, then Tier 2 as applicable. Preserve original
                identities and recover native product data separately from IaC. */
        }
        action <'HL-ACT-MANUAL-RECOVERY-RESUME'> '6. Resume and prove the next recovery point' {
            doc /* Compare original state and proposed changes. Resume one approved writer
                per scope, verify operation and prove a new backup with an isolated restore. */
        }
        succession <'HL-MANUAL-RECOVERY-ACCESS-THEN-FOUNDATION'> accessThenFoundation
            first '1. Establish independent access' then '2. Prepare a minimum foundation';
        succession <'HL-MANUAL-RECOVERY-FOUNDATION-THEN-BOOTSTRAP'> foundationThenBootstrap
            first '2. Prepare a minimum foundation' then '3. Restore bootstrap and original records';
        succession <'HL-MANUAL-RECOVERY-BOOTSTRAP-THEN-PREREQUISITES'> bootstrapThenPrerequisites
            first '3. Restore bootstrap and original records' then '4. Restore the early prerequisites';
        succession <'HL-MANUAL-RECOVERY-PREREQUISITES-THEN-SERVICES'> prerequisitesThenServices
            first '4. Restore the early prerequisites' then '5. Recover selected services and data';
        succession <'HL-MANUAL-RECOVERY-SERVICES-THEN-RESUME'> servicesThenResume
            first '5. Recover selected services and data' then '6. Resume and prove the next recovery point';
    }

    dependency <'HL-MANUAL-RECOVERY-SCENARIO-PATH'> 'Orders the qualified manual recovery path'
        from restoreAfterCompleteHostLoss to QualifyCompleteHostLossRecovery;
    dependency <'HL-MANUAL-RECOVERY-RETAINED-ACCESS'> 'Uses existing independent recovery access'
        from QualifyCompleteHostLossRecovery::'1. Establish independent access' to 'Authorized recovery path';
    dependency <'HL-MANUAL-RECOVERY-NETWORK-BASELINE'> 'Recover recorded networks through the existing commissioning boundary'
        from QualifyCompleteHostLossRecovery::'2. Prepare a minimum foundation'
        to FoundationNetworkCommissioning::CommissionFoundationNetwork;
    dependency <'HL-MANUAL-RECOVERY-REPLACEMENT-HOST'> 'Prepare accepted Proxmox capacity with the selected storage mapping'
        from QualifyCompleteHostLossRecovery::'2. Prepare a minimum foundation'
        to PlatformProductArchitecture::ProxmoxVirtualization;
    dependency <'HL-MANUAL-RECOVERY-REPLACEMENT-STORE'> 'Qualify the recovery storage provider before restoring guests'
        from QualifyCompleteHostLossRecovery::'2. Prepare a minimum foundation'
        to PlatformLogicalArchitecture::GuestStorageProvider;
    dependency <'HL-MANUAL-RECOVERY-BOOTSTRAP-REALIZATION'> 'Recover the accepted bootstrap execution and disk layout'
        from QualifyCompleteHostLossRecovery::'3. Restore bootstrap and original records'
        to BootstrapProductArchitecture::'Bootstrap execution host realization';
    dependency <'HL-MANUAL-RECOVERY-BOOTSTRAP-PROVENANCE'> 'Restore coherent retained originals and tool provenance'
        from QualifyCompleteHostLossRecovery::'3. Restore bootstrap and original records'
        to BootstrapProductArchitecture::'Bootstrap execution host realization'::'Versioned tool and image provenance';
    dependency <'HL-MANUAL-RECOVERY-BOOTSTRAP-INPUTS'> 'Recover the existing independent bootstrap backup, state and keys'
        from QualifyCompleteHostLossRecovery::'3. Restore bootstrap and original records'
        to HomelabFoundationReference::'Foundation bootstrap reference'::'Independent recovery inputs · Bootstrap backup / state / keys';
    dependency <'HL-MANUAL-RECOVERY-INDEPENDENT-SUPPLY'> 'Use independent retained software supply'
        from QualifyCompleteHostLossRecovery::'4. Restore the early prerequisites'
        to SoftwareIntakeRequirements::independentRecovery;
    dependency <'HL-MANUAL-RECOVERY-PROTECTED-ORIGINALS'> 'Reinstate original protected logging and readers'
        from QualifyCompleteHostLossRecovery::'4. Restore the early prerequisites'
        to IndependentOperationsProductArchitecture::'Protected logging reference path';
    dependency <'HL-MANUAL-RECOVERY-ORIGINAL-TRUST'> 'Reinstate the original issuer and its trust boundary'
        from QualifyCompleteHostLossRecovery::'4. Restore the early prerequisites'
        to HomelabIssuerProductArchitecture::'Infrastructure issuer reference';
    dependency <'HL-MANUAL-RECOVERY-CONTROL-SCOPE'> 'Uses the existing Control KaaS recovery scope'
        from RestoreSelectedTierScopes::'Restore Tier 0' to HomelabLogicalArchitecture::context::homelab::'Control KaaS';
    dependency <'HL-MANUAL-RECOVERY-SERVICES-SCOPE'> 'Uses the existing Services KaaS recovery scope'
        from RestoreSelectedTierScopes::'Restore Tier 1' to HomelabLogicalArchitecture::context::homelab::'Services KaaS';
    dependency <'HL-MANUAL-RECOVERY-LAB-SCOPE'> 'Uses the existing Lab KaaS recovery scope'
        from RestoreSelectedTierScopes::'Restore Tier 2' to HomelabLogicalArchitecture::context::homelab::'Lab KaaS';
    dependency <'HL-MANUAL-RECOVERY-AUTHORIZED-RESUME'> 'Uses the existing scope-specific approved writer'
        from QualifyCompleteHostLossRecovery::'6. Resume and prove the next recovery point'
        to HomelabChangeFunctionalArchitecture::resumeApprovedWriter;
    dependency <'HL-MANUAL-RECOVERY-NEXT-RETAINED-SET'> 'Prove the new compatible retained copy before retiring the old one'
        from QualifyCompleteHostLossRecovery::'6. Resume and prove the next recovery point'
        to 'Authorized recovery path'::'Independent retained copy';
}
